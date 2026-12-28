#include "gtk_native_menus.h"

#include <algorithm>
#include <cmath>
#include <cstdint>
#include <cstring>

#include "native_channel_values.h"

constexpr char kNativeMenuChannel[] = "busymax/native_menus";
constexpr char kMenuAccelAttribute[] = "accel";
constexpr char kNativeMenuActionNamespace[] = "busymax-native-menu";
constexpr char kNativeMenuActionIndexKey[] = "busymax-native-menu-index";

static gchar* gtk_accelerator_from_shortcut_label(const gchar* shortcut) {
  if (shortcut == nullptr || shortcut[0] == '\0') {
    return nullptr;
  }

  guint key = 0;
  GdkModifierType modifiers = static_cast<GdkModifierType>(0);
  gtk_accelerator_parse(shortcut, &key, &modifiers);
  if (key != 0) {
    return g_strdup(shortcut);
  }

  gchar** parts = g_strsplit(shortcut, "+", -1);
  const gsize part_count = g_strv_length(parts);
  GString* accelerator = g_string_new(nullptr);
  gboolean valid = part_count > 0;
  for (gsize index = 0; valid && index + 1 < part_count; index++) {
    const gchar* part = g_strstrip(parts[index]);
    if (g_strcmp0(part, "Ctrl") == 0 ||
        g_strcmp0(part, "Control") == 0) {
      g_string_append(accelerator, "<Control>");
    } else if (g_strcmp0(part, "Alt") == 0) {
      g_string_append(accelerator, "<Alt>");
    } else if (g_strcmp0(part, "Shift") == 0) {
      g_string_append(accelerator, "<Shift>");
    } else if (g_strcmp0(part, "Super") == 0) {
      g_string_append(accelerator, "<Super>");
    } else if (g_strcmp0(part, "Meta") == 0) {
      g_string_append(accelerator, "<Meta>");
    } else {
      valid = FALSE;
    }
  }
  if (valid) {
    const gchar* key_label = g_strstrip(parts[part_count - 1]);
    g_string_append(accelerator,
                    g_strcmp0(key_label, "Esc") == 0 ? "Escape" : key_label);
    key = 0;
    modifiers = static_cast<GdkModifierType>(0);
    gtk_accelerator_parse(accelerator->str, &key, &modifiers);
    valid = key != 0;
  }

  g_strfreev(parts);
  return g_string_free(accelerator, !valid);
}

static void set_menu_item_accelerator(GMenuItem* item,
                                      const gchar* shortcut) {
  g_autofree gchar* accelerator =
      gtk_accelerator_from_shortcut_label(shortcut);
  if (accelerator != nullptr) {
    g_menu_item_set_attribute(item, kMenuAccelAttribute, "s", accelerator);
  }
}

struct NativeMenuHandlerData;

struct NativeMenuSession {
  NativeMenuHandlerData* owner;
  gint64 id;
  size_t entry_count;
  GtkWidget* menu;
  GMenu* model;
  GSimpleActionGroup* action_group;
  FlMethodCall* method_call;
  gulong deactivate_signal_id;
  guint cleanup_source_id;
  gint pending_selected_index;
};

struct NativeMenuHandlerData {
  GtkWidget* view;
  NativeMenuSession* active;
  GdkEvent* trigger_event;
  gulong trigger_event_signal_id;
};

static void native_menu_event_after_cb(GtkWidget*,
                                       GdkEvent* event,
                                       gpointer user_data) {
  switch (event->type) {
    case GDK_BUTTON_PRESS:
    case GDK_BUTTON_RELEASE:
    case GDK_KEY_PRESS:
    case GDK_KEY_RELEASE:
    case GDK_TOUCH_BEGIN:
    case GDK_TOUCH_END:
      break;
    default:
      return;
  }
  auto* data = static_cast<NativeMenuHandlerData*>(user_data);
  g_clear_pointer(&data->trigger_event, gdk_event_free);
  data->trigger_event = gdk_event_copy(event);
}

static void native_menu_session_respond(NativeMenuSession* session,
                                        gint selected_index) {
  if (session->method_call == nullptr) {
    return;
  }
  g_autoptr(FlValue) result = selected_index < 0
                                  ? fl_value_new_null()
                                  : fl_value_new_int(selected_index);
  fl_method_call_respond_success(session->method_call, result, nullptr);
  g_clear_object(&session->method_call);
}

static void native_menu_session_dispose(NativeMenuSession* session) {
  if (session == nullptr) {
    return;
  }

  NativeMenuHandlerData* owner = session->owner;
  if (owner != nullptr && owner->active == session) {
    owner->active = nullptr;
  }

  if (session->cleanup_source_id != 0) {
    g_source_remove(session->cleanup_source_id);
    session->cleanup_source_id = 0;
  }
  if (session->menu != nullptr) {
    if (session->deactivate_signal_id != 0) {
      g_signal_handler_disconnect(session->menu,
                                  session->deactivate_signal_id);
      session->deactivate_signal_id = 0;
    }
    if (gtk_widget_get_visible(session->menu)) {
      gtk_menu_shell_deactivate(GTK_MENU_SHELL(session->menu));
    }
  }
  if (owner != nullptr && owner->view != nullptr) {
    gtk_widget_insert_action_group(owner->view,
                                   kNativeMenuActionNamespace, nullptr);
  }
  if (session->menu != nullptr && GTK_IS_MENU(session->menu) &&
      gtk_menu_get_attach_widget(GTK_MENU(session->menu)) != nullptr) {
    gtk_menu_detach(GTK_MENU(session->menu));
  }
  g_clear_object(&session->menu);
  if (owner != nullptr && owner->view != nullptr) {
    if (gtk_widget_get_realized(owner->view)) {
      gtk_widget_grab_focus(owner->view);
    }
  }
  g_clear_object(&session->model);
  g_clear_object(&session->action_group);
  // Resolve the Dart future only after the native session is fully retired.
  // A resumed caller may immediately open another menu.
  native_menu_session_respond(session, session->pending_selected_index);
  g_free(session);
}

static gboolean native_menu_cleanup_idle_cb(gpointer user_data) {
  auto* session = static_cast<NativeMenuSession*>(user_data);
  session->cleanup_source_id = 0;
  native_menu_session_dispose(session);
  return G_SOURCE_REMOVE;
}

static void native_menu_deactivate_cb(GtkMenuShell*, gpointer user_data) {
  auto* session = static_cast<NativeMenuSession*>(user_data);
  if (session->cleanup_source_id == 0) {
    // GtkMenu deactivates before it invokes the selected GAction. Resolve the
    // Dart result after GTK has released its grab and the action has run.
    session->cleanup_source_id = g_idle_add_full(
        G_PRIORITY_DEFAULT_IDLE, native_menu_cleanup_idle_cb, session, nullptr);
  }
}

static void native_menu_action_activated_cb(GSimpleAction* action,
                                            GVariant*,
                                            gpointer user_data) {
  auto* session = static_cast<NativeMenuSession*>(user_data);
  g_autoptr(GVariant) state = g_action_get_state(G_ACTION(action));
  if (state != nullptr &&
      g_variant_is_of_type(state, G_VARIANT_TYPE_BOOLEAN)) {
    g_simple_action_set_state(
        action, g_variant_new_boolean(!g_variant_get_boolean(state)));
  }
  session->pending_selected_index =
      GPOINTER_TO_INT(
          g_object_get_data(G_OBJECT(action), kNativeMenuActionIndexKey)) -
      1;
}

static void native_menu_selection_activated_cb(GSimpleAction* action,
                                               GVariant* parameter,
                                               gpointer user_data) {
  if (parameter == nullptr ||
      !g_variant_is_of_type(parameter, G_VARIANT_TYPE_STRING)) {
    return;
  }
  const gchar* target = g_variant_get_string(parameter, nullptr);
  gchar* end = nullptr;
  const guint64 parsed = g_ascii_strtoull(target, &end, 10);
  auto* session = static_cast<NativeMenuSession*>(user_data);
  if (target[0] == '\0' || end == nullptr || *end != '\0' ||
      parsed > static_cast<guint64>(G_MAXINT) ||
      parsed >= session->entry_count) {
    return;
  }

  g_simple_action_set_state(action, parameter);
  session->pending_selected_index = static_cast<gint>(parsed);
}

static gboolean native_menu_dismiss_active(NativeMenuHandlerData* data,
                                           gint64 session_id) {
  NativeMenuSession* session = data->active;
  if (session == nullptr || session->id != session_id) {
    return FALSE;
  }

  if (session->menu != nullptr && gtk_widget_get_visible(session->menu)) {
    gtk_menu_shell_deactivate(GTK_MENU_SHELL(session->menu));
  } else {
    native_menu_session_dispose(session);
  }
  return TRUE;
}

static gboolean fl_lookup_optional_bool_arg(FlValue* args,
                                            const gchar* key,
                                            gboolean fallback,
                                            gboolean* value_out) {
  if (args == nullptr || fl_value_get_type(args) != FL_VALUE_TYPE_MAP) {
    return FALSE;
  }
  FlValue* value = fl_value_lookup_string(args, key);
  if (value == nullptr) {
    *value_out = fallback;
    return TRUE;
  }
  if (fl_value_get_type(value) != FL_VALUE_TYPE_BOOL) {
    return FALSE;
  }
  *value_out = fl_value_get_bool(value);
  return TRUE;
}

static gboolean fl_lookup_positive_int64_arg(FlValue* args,
                                             const gchar* key,
                                             gint64* value_out) {
  if (args == nullptr || fl_value_get_type(args) != FL_VALUE_TYPE_MAP) {
    return FALSE;
  }
  FlValue* value = fl_value_lookup_string(args, key);
  if (value == nullptr || fl_value_get_type(value) != FL_VALUE_TYPE_INT) {
    return FALSE;
  }
  const gint64 parsed = fl_value_get_int(value);
  if (parsed <= 0) {
    return FALSE;
  }
  *value_out = parsed;
  return TRUE;
}

static void respond_native_menu_argument_error(FlMethodCall* method_call,
                                               const gchar* message) {
  fl_method_call_respond_error(method_call, "invalid-arguments", message,
                               nullptr, nullptr);
}

static gboolean parse_native_menu_anchor(FlValue* args,
                                         GdkRectangle* rectangle_out) {
  if (args == nullptr || fl_value_get_type(args) != FL_VALUE_TYPE_MAP) {
    return FALSE;
  }
  FlValue* anchor = fl_value_lookup_string(args, "anchor");
  if (anchor == nullptr || fl_value_get_type(anchor) != FL_VALUE_TYPE_MAP) {
    return FALSE;
  }
  gdouble x = 0;
  gdouble y = 0;
  gdouble width = 0;
  gdouble height = 0;
  const gboolean has_x = fl_lookup_number_arg(anchor, "x", &x) ||
                         fl_lookup_number_arg(anchor, "left", &x);
  const gboolean has_y = fl_lookup_number_arg(anchor, "y", &y) ||
                         fl_lookup_number_arg(anchor, "top", &y);
  if (!has_x || !has_y ||
      !fl_lookup_number_arg(anchor, "width", &width) ||
      !fl_lookup_number_arg(anchor, "height", &height) || width < 0 ||
      height < 0 || !std::isfinite(x + width) ||
      !std::isfinite(y + height)) {
    return FALSE;
  }

  const gdouble left = std::floor(x);
  const gdouble top = std::floor(y);
  const gdouble right = std::ceil(x + width);
  const gdouble bottom = std::ceil(y + height);
  const gdouble pixel_width = std::max(1.0, right - left);
  const gdouble pixel_height = std::max(1.0, bottom - top);
  if (left < G_MININT || left > G_MAXINT || top < G_MININT ||
      top > G_MAXINT || right < G_MININT || right > G_MAXINT ||
      bottom < G_MININT || bottom > G_MAXINT || pixel_width > G_MAXINT ||
      pixel_height > G_MAXINT) {
    return FALSE;
  }

  rectangle_out->x = static_cast<gint>(left);
  rectangle_out->y = static_cast<gint>(top);
  rectangle_out->width = static_cast<gint>(pixel_width);
  rectangle_out->height = static_cast<gint>(pixel_height);
  return TRUE;
}

static void show_native_menu(NativeMenuHandlerData* data,
                             FlMethodCall* method_call,
                             FlValue* args) {
  if (data->view == nullptr || !gtk_widget_get_realized(data->view) ||
      gtk_widget_get_window(data->view) == nullptr) {
    fl_method_call_respond_error(method_call, "unavailable",
                                 "The native menu host is unavailable.",
                                 nullptr, nullptr);
    return;
  }

  GdkRectangle anchor = {};
  gint64 session_id = 0;
  if (!fl_lookup_positive_int64_arg(args, "sessionId", &session_id) ||
      !parse_native_menu_anchor(args, &anchor)) {
    respond_native_menu_argument_error(
        method_call,
        "sessionId must be a positive integer and anchor must contain finite "
        "x, y, width, and height.");
    return;
  }

  GtkWidget* toplevel = gtk_widget_get_toplevel(data->view);
  GdkWindow* rect_window =
      GTK_IS_WINDOW(toplevel) ? gtk_widget_get_window(toplevel) : nullptr;
  GdkRectangle window_anchor = anchor;
  if (rect_window == nullptr ||
      !gtk_widget_translate_coordinates(
          data->view, toplevel, anchor.x, anchor.y, &window_anchor.x,
          &window_anchor.y)) {
    fl_method_call_respond_error(
        method_call, "unavailable",
        "GTK could not translate the menu anchor into window coordinates.",
        nullptr, nullptr);
    return;
  }

  FlValue* entries = fl_value_lookup_string(args, "entries");
  GtkPositionType preferred_position = GTK_POS_BOTTOM;
  const gchar* preferred_position_arg =
      fl_lookup_string_arg(args, "preferredPosition");
  if (g_strcmp0(preferred_position_arg, "top") == 0) {
    preferred_position = GTK_POS_TOP;
  } else if (preferred_position_arg != nullptr &&
             g_strcmp0(preferred_position_arg, "bottom") != 0) {
    respond_native_menu_argument_error(
        method_call, "preferredPosition must be top or bottom.");
    return;
  }
  gboolean focus_first = FALSE;
  if (entries == nullptr ||
      fl_value_get_type(entries) != FL_VALUE_TYPE_LIST ||
      fl_value_get_length(entries) == 0 ||
      fl_value_get_length(entries) > static_cast<size_t>(G_MAXINT) ||
      !fl_lookup_optional_bool_arg(args, "focusFirst", FALSE,
                                   &focus_first)) {
    respond_native_menu_argument_error(
        method_call,
        "entries must be a non-empty list and focusFirst must be boolean.");
    return;
  }

  size_t radio_entry_count = 0;
  size_t selected_radio_entry_count = 0;
  gboolean has_disabled_radio_entry = FALSE;
  gboolean has_sections = FALSE;
  for (size_t index = 0; index < fl_value_get_length(entries); index++) {
    FlValue* entry = fl_value_get_list_value(entries, index);
    const gchar* label = fl_lookup_string_arg(entry, "label");
    FlValue* icon = fl_value_lookup_string(entry, "icon");
    FlValue* shortcut = fl_value_lookup_string(entry, "shortcut");
    const gchar* role = fl_lookup_string_arg(entry, "role");
    gboolean enabled = TRUE;
    gboolean selected = FALSE;
    gboolean separator_before = FALSE;
    if (label == nullptr ||
        (icon != nullptr && fl_value_get_type(icon) != FL_VALUE_TYPE_STRING) ||
        (shortcut != nullptr &&
         fl_value_get_type(shortcut) != FL_VALUE_TYPE_STRING) ||
        (role != nullptr && g_strcmp0(role, "command") != 0 &&
         g_strcmp0(role, "radio") != 0 && g_strcmp0(role, "toggle") != 0) ||
        !fl_lookup_optional_bool_arg(entry, "enabled", TRUE, &enabled) ||
        !fl_lookup_optional_bool_arg(entry, "separatorBefore", FALSE,
                                     &separator_before) ||
        !fl_lookup_optional_bool_arg(entry, "selected", FALSE, &selected)) {
      respond_native_menu_argument_error(
          method_call,
          "each entry must contain a label, optional string icon and shortcut, "
          "a command, radio, or toggle role, and optional boolean enabled, "
          "selected, and separatorBefore values.");
      return;
    }
    has_sections |= index > 0 && separator_before;
    const gboolean is_radio = g_strcmp0(role, "radio") == 0;
    const gboolean is_toggle = g_strcmp0(role, "toggle") == 0;
    if (selected && !is_radio && !is_toggle) {
      respond_native_menu_argument_error(
          method_call, "command entries cannot be selected.");
      return;
    }
    if (is_radio) {
      radio_entry_count++;
      selected_radio_entry_count += selected ? 1 : 0;
      has_disabled_radio_entry = has_disabled_radio_entry || !enabled;
    }
  }
  if ((radio_entry_count > 0 && selected_radio_entry_count != 1) ||
      has_disabled_radio_entry) {
    respond_native_menu_argument_error(
        method_call,
        "single-choice menus require exactly one selected radio entry and all "
        "radio entries enabled.");
    return;
  }

  if (data->active != nullptr) {
    native_menu_session_dispose(data->active);
  }

  auto* session = g_new0(NativeMenuSession, 1);
  session->owner = data;
  session->id = session_id;
  session->entry_count = fl_value_get_length(entries);
  session->pending_selected_index = -1;
  session->method_call =
      FL_METHOD_CALL(g_object_ref(G_OBJECT(method_call)));
  session->action_group = g_simple_action_group_new();
  session->model = g_menu_new();
  data->active = session;

  GSimpleAction* selection_action = nullptr;
  g_autofree gchar* detailed_selection_action = nullptr;
  if (radio_entry_count > 0) {
    g_autofree gchar* selected_target = nullptr;
    for (size_t index = 0; index < fl_value_get_length(entries); index++) {
      FlValue* entry = fl_value_get_list_value(entries, index);
      gboolean selected = FALSE;
      fl_lookup_optional_bool_arg(entry, "selected", FALSE, &selected);
      if (selected &&
          g_strcmp0(fl_lookup_string_arg(entry, "role"), "radio") == 0) {
        selected_target = g_strdup_printf("%zu", index);
        break;
      }
    }
    selection_action = g_simple_action_new_stateful(
        "select", G_VARIANT_TYPE_STRING,
        g_variant_new_string(selected_target != nullptr ? selected_target
                                                        : ""));
    g_signal_connect(selection_action, "activate",
                     G_CALLBACK(native_menu_selection_activated_cb), session);
    g_action_map_add_action(G_ACTION_MAP(session->action_group),
                            G_ACTION(selection_action));
    detailed_selection_action =
        g_strdup_printf("%s.select", kNativeMenuActionNamespace);
  }

  g_autoptr(GMenu) section = has_sections ? g_menu_new() : nullptr;
  for (size_t index = 0; index < fl_value_get_length(entries); index++) {
    FlValue* entry = fl_value_get_list_value(entries, index);
    const gchar* label = fl_lookup_string_arg(entry, "label");
    const gchar* icon_name = fl_lookup_string_arg(entry, "icon");
    const gchar* shortcut = fl_lookup_string_arg(entry, "shortcut");
    const gchar* role = fl_lookup_string_arg(entry, "role");
    gboolean enabled = TRUE;
    gboolean selected = FALSE;
    gboolean separator_before = FALSE;
    fl_lookup_optional_bool_arg(entry, "enabled", TRUE, &enabled);
    fl_lookup_optional_bool_arg(entry, "selected", FALSE, &selected);
    fl_lookup_optional_bool_arg(entry, "separatorBefore", FALSE,
                                &separator_before);
    if (section != nullptr && index > 0 && separator_before) {
      g_menu_append_section(session->model, nullptr, G_MENU_MODEL(section));
      g_clear_object(&section);
      section = g_menu_new();
    }

    g_autoptr(GMenuItem) item = g_menu_item_new(label, nullptr);
    if (g_strcmp0(role, "radio") == 0) {
      g_autofree gchar* target = g_strdup_printf("%zu", index);
      g_menu_item_set_action_and_target_value(
          item, detailed_selection_action, g_variant_new_string(target));
    } else {
      g_autofree gchar* action_name = g_strdup_printf("select-%zu", index);
      GSimpleAction* action = g_strcmp0(role, "toggle") == 0
                                  ? g_simple_action_new_stateful(
                                        action_name, nullptr,
                                        g_variant_new_boolean(selected))
                                  : g_simple_action_new(action_name, nullptr);
      g_simple_action_set_enabled(action, enabled);
      g_object_set_data(G_OBJECT(action), kNativeMenuActionIndexKey,
                        GINT_TO_POINTER(static_cast<gint>(index) + 1));
      g_signal_connect(action, "activate",
                       G_CALLBACK(native_menu_action_activated_cb), session);
      g_action_map_add_action(G_ACTION_MAP(session->action_group),
                              G_ACTION(action));
      g_autofree gchar* detailed_action =
          g_strdup_printf("%s.%s", kNativeMenuActionNamespace, action_name);
      g_menu_item_set_detailed_action(item, detailed_action);
      g_object_unref(action);
    }
    if (icon_name != nullptr && icon_name[0] != '\0') {
      g_autoptr(GIcon) icon = nullptr;
      if (g_str_equal(icon_name, "busymax-task-list-add-symbolic")) {
        // GTK themes use a bare plus for list-add-symbolic.
        g_autoptr(GIcon) list = g_themed_icon_new("view-list-bullet-symbolic");
        g_autoptr(GIcon) plus = g_themed_icon_new("list-add-symbolic");
        g_autoptr(GEmblem) emblem = g_emblem_new(plus);
        icon = g_emblemed_icon_new(list, emblem);
      } else {
        icon = g_themed_icon_new(icon_name);
      }
      g_menu_item_set_icon(item, icon);
    }
    if (shortcut != nullptr && shortcut[0] != '\0') {
      set_menu_item_accelerator(item, shortcut);
    }
    g_menu_append_item(section != nullptr ? section : session->model, item);
  }
  if (section != nullptr) {
    g_menu_append_section(session->model, nullptr, G_MENU_MODEL(section));
  }
  if (selection_action != nullptr) {
    g_object_unref(selection_action);
  }

  // GTK 3 maps GtkPopover as a Wayland subsurface. Mutter can leave that
  // surface's frame callback pending while Flutter's parent surface is idle,
  // freezing GDK redraws after hover state changes. GtkMenu is GTK's native
  // menu backend and maps as an independent xdg_popup instead.
  gtk_widget_insert_action_group(
      data->view, kNativeMenuActionNamespace,
      G_ACTION_GROUP(session->action_group));
  session->menu = gtk_menu_new_from_model(G_MENU_MODEL(session->model));
  if (session->menu == nullptr || !GTK_IS_MENU(session->menu)) {
    fl_method_call_respond_error(method_call, "unavailable",
                                 "GTK could not create the native menu.",
                                 nullptr, nullptr);
    g_clear_object(&session->method_call);
    native_menu_session_dispose(session);
    return;
  }
  g_object_ref_sink(session->menu);
  gtk_menu_attach_to_widget(GTK_MENU(session->menu), data->view, nullptr);
  gtk_widget_show_all(session->menu);
  session->deactivate_signal_id = g_signal_connect(
      session->menu, "deactivate", G_CALLBACK(native_menu_deactivate_cb),
      session);

  const gboolean open_above = preferred_position == GTK_POS_TOP;
  g_object_set(session->menu, "anchor-hints",
               GDK_ANCHOR_FLIP_Y | GDK_ANCHOR_SLIDE | GDK_ANCHOR_RESIZE,
               nullptr);
  if (!open_above) {
    g_object_set(session->menu, "menu-type-hint",
                 GDK_WINDOW_TYPE_HINT_DROPDOWN_MENU, nullptr);
  }
  // Flutter reports view-local coordinates, while FlView is a no-window
  // widget whose GdkWindow belongs to the toplevel. Anchor to the translated
  // rectangle directly: moving a hidden proxy widget would only queue a later
  // size allocation, so an immediate popup would still see its old position.
  g_autoptr(GdkEvent) current_event = gtk_get_current_event();
  const GdkEvent* trigger_event = current_event != nullptr
                                      ? current_event
                                      : data->trigger_event;
  gtk_menu_popup_at_rect(
      GTK_MENU(session->menu), rect_window, &window_anchor,
      open_above ? GDK_GRAVITY_NORTH_WEST : GDK_GRAVITY_SOUTH_WEST,
      open_above ? GDK_GRAVITY_SOUTH_WEST : GDK_GRAVITY_NORTH_WEST,
      trigger_event);
  g_clear_pointer(&data->trigger_event, gdk_event_free);
  if (focus_first) {
    gtk_menu_shell_select_first(GTK_MENU_SHELL(session->menu), TRUE);
  } else {
    // A pointer-opened menu should not start with a keyboard-selected row.
    gtk_menu_shell_deselect(GTK_MENU_SHELL(session->menu));
  }
}

static void native_menu_handler_data_free(gpointer user_data) {
  auto* data = static_cast<NativeMenuHandlerData*>(user_data);
  if (data->active != nullptr) {
    native_menu_session_dispose(data->active);
  }
  if (data->view != nullptr) {
    if (data->trigger_event_signal_id != 0) {
      g_signal_handler_disconnect(data->view,
                                  data->trigger_event_signal_id);
    }
    g_object_remove_weak_pointer(
        G_OBJECT(data->view),
        reinterpret_cast<gpointer*>(&data->view));
  }
  g_clear_pointer(&data->trigger_event, gdk_event_free);
  g_free(data);
}

static void native_menu_method_call_cb(FlMethodChannel*,
                                       FlMethodCall* method_call,
                                       gpointer user_data) {
  auto* data = static_cast<NativeMenuHandlerData*>(user_data);
  const gchar* method = fl_method_call_get_name(method_call);
  if (strcmp(method, "show") == 0) {
    show_native_menu(data, method_call, fl_method_call_get_args(method_call));
  } else if (strcmp(method, "dismiss") == 0) {
    gint64 session_id = 0;
    if (!fl_lookup_positive_int64_arg(fl_method_call_get_args(method_call),
                                      "sessionId", &session_id)) {
      respond_native_menu_argument_error(
          method_call, "sessionId must be a positive integer.");
      return;
    }
    respond_bool(method_call,
                 native_menu_dismiss_active(data, session_id));
  } else {
    fl_method_call_respond_not_implemented(method_call, nullptr);
  }
}

FlMethodChannel* create_native_menu_channel(FlView* view) {
  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  FlMethodChannel* channel = fl_method_channel_new(
      fl_engine_get_binary_messenger(fl_view_get_engine(view)),
      kNativeMenuChannel, FL_METHOD_CODEC(codec));
  auto* data = g_new0(NativeMenuHandlerData, 1);
  data->view = GTK_WIDGET(view);
  g_object_add_weak_pointer(G_OBJECT(data->view),
                            reinterpret_cast<gpointer*>(&data->view));
  data->trigger_event_signal_id = g_signal_connect(
      data->view, "event-after", G_CALLBACK(native_menu_event_after_cb), data);
  fl_method_channel_set_method_call_handler(
      channel, native_menu_method_call_cb, data,
      native_menu_handler_data_free);
  return channel;
}
