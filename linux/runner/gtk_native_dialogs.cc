#include "gtk_native_dialogs.h"

#include <handy.h>

#include <cmath>
#include <cstdio>
#include <cstring>

#include "native_channel_values.h"
#include "time_picker.h"

constexpr char kNativeDateTimePickerChannel[] =
    "busymax/native_date_time_picker";
constexpr char kNativeDialogChannel[] = "busymax/native_dialogs";
constexpr char kNativeTimeZoneResultsStyleClass[] =
    "busymax-time-zone-results";
constexpr char kNativeTimeZoneGroupStyleClass[] =
    "busymax-time-zone-group";
constexpr char kNativeTimeZoneRowStyleClass[] = "busymax-time-zone-row";
constexpr gint kNativeTimeZoneDialogWidth = 520;
constexpr gint kNativeTimeZoneDialogContentHeight = 420;
constexpr size_t kNativeTimeZoneResultLimit = 250;

static gboolean fl_lookup_int_arg(FlValue* args,
                                  const gchar* key,
                                  gint64* value_out) {
  if (args == nullptr || fl_value_get_type(args) != FL_VALUE_TYPE_MAP) {
    return FALSE;
  }
  FlValue* value = fl_value_lookup_string(args, key);
  if (value == nullptr || fl_value_get_type(value) != FL_VALUE_TYPE_INT) {
    return FALSE;
  }
  *value_out = fl_value_get_int(value);
  return TRUE;
}

static gboolean parse_time(const gchar* value, guint* hour, guint* minute) {
  return busymax_time_picker::ParseCanonical(value, hour, minute);
}

static void respond_string(FlMethodCall* method_call, const gchar* value) {
  g_autoptr(FlValue) result =
      value == nullptr ? fl_value_new_null() : fl_value_new_string(value);
  fl_method_call_respond_success(method_call, result, nullptr);
}

static void style_native_dialog(GtkWidget* dialog) {
  gtk_style_context_add_class(gtk_widget_get_style_context(dialog),
                              kNativeDialogStyleClass);
  if (GTK_IS_DIALOG(dialog)) {
    GtkStyleContext* content_context =
        gtk_widget_get_style_context(gtk_dialog_get_content_area(GTK_DIALOG(dialog)));
    gtk_style_context_add_class(content_context, "busymax-native-dialog-content");
  }
}

static void handle_pick_time(FlMethodCall* method_call,
                             FlValue* args,
                             GtkWindow* parent) {
  const gchar* title = fl_lookup_string_arg(args, "title");
  const gchar* initial_time = fl_lookup_string_arg(args, "initialTime");
  const gchar* cancel_label = fl_lookup_string_arg(args, "cancelLabel");
  const gchar* ok_label = fl_lookup_string_arg(args, "okLabel");

  GtkWidget* dialog = gtk_dialog_new_with_buttons(
      title != nullptr ? title : "Time", parent,
      static_cast<GtkDialogFlags>(GTK_DIALOG_MODAL |
                                  GTK_DIALOG_DESTROY_WITH_PARENT |
                                  GTK_DIALOG_USE_HEADER_BAR),
      cancel_label != nullptr && cancel_label[0] != '\0' ? cancel_label : "Cancel",
      GTK_RESPONSE_CANCEL,
      ok_label != nullptr && ok_label[0] != '\0' ? ok_label : "OK",
      GTK_RESPONSE_OK,
      nullptr);
  style_native_dialog(dialog);
  gtk_dialog_set_default_response(GTK_DIALOG(dialog), GTK_RESPONSE_OK);
  gtk_window_set_resizable(GTK_WINDOW(dialog), FALSE);

  GtkWidget* content = gtk_dialog_get_content_area(GTK_DIALOG(dialog));
  gtk_container_set_border_width(GTK_CONTAINER(content), 12);

  guint hour = 0;
  guint minute = 0;
  if (!parse_time(initial_time, &hour, &minute)) {
    GDateTime* now = g_date_time_new_now_local();
    if (now != nullptr) {
      hour = g_date_time_get_hour(now);
      minute = g_date_time_get_minute(now);
      g_date_time_unref(now);
    }
  }

  gboolean use24 = TRUE;
  fl_lookup_bool_value(args, "use24Hour", &use24);
  auto label = [args](const char* key, const char* fallback) {
    const char* value = fl_lookup_string_arg(args, key);
    return value && value[0] ? value : fallback;
  };
  busymax_time_picker::Controls controls(use24, hour, minute,
      label("hourLabel", "Hour"), label("minuteLabel", "Minute"),
      label("periodLabel", "AM/PM"), label("amLabel", "AM"), label("pmLabel", "PM"));
  gtk_container_add(GTK_CONTAINER(content), controls.row);
  gtk_widget_show_all(dialog);
  unsigned selected_hour, selected_minute;
  if (busymax_time_picker::RunDialog(GTK_DIALOG(dialog), controls,
      label("invalidTimeLabel", "Enter a valid time"),
      &selected_hour, &selected_minute)) {
    g_autofree gchar* result = g_strdup_printf(
        "%02u:%02u", selected_hour, selected_minute);
    respond_string(method_call, result);
  } else {
    respond_string(method_call, nullptr);
  }

  gtk_widget_destroy(dialog);
}

static void native_date_time_picker_method_call_cb(FlMethodChannel* channel,
                                                   FlMethodCall* method_call,
                                                   gpointer user_data) {
  GtkWindow* parent = GTK_WINDOW(user_data);
  const gchar* method = fl_method_call_get_name(method_call);
  FlValue* args = fl_method_call_get_args(method_call);
  if (strcmp(method, "pickTime") == 0) {
    handle_pick_time(method_call, args, parent);
  } else {
    fl_method_call_respond_not_implemented(method_call, nullptr);
  }
}

FlMethodChannel* create_native_date_time_picker_channel(
    FlView* view,
    GtkWindow* window) {
  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  FlMethodChannel* channel = fl_method_channel_new(
      fl_engine_get_binary_messenger(fl_view_get_engine(view)),
      kNativeDateTimePickerChannel, FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(
      channel, native_date_time_picker_method_call_cb, g_object_ref(window),
      g_object_unref);
  return channel;
}

struct NativeTimeZoneOption {
  gchar* id;
  gchar* region;
  gchar* normalized_name;
  gchar* normalized_english_name;
  gchar* title;
  gchar* subtitle;
  gchar* search_text;
  gint match_rank;
  gint region_match_rank;
};

struct NativeGroupedListStyle {
  const gchar* surface_color;
  const gchar* divider_color;
  const gchar* section_header_color;
  const gchar* primary_text_color;
  const gchar* secondary_text_color;
  const gchar* hover_color;
  const gchar* shadow_color;
  const gchar* outline_color;
  gboolean high_contrast;
  gint radius;
  gint section_top_spacing;
  gint section_horizontal_padding;
  gint title_bottom_spacing;
};

struct NativeTimeZoneDialogState {
  GtkWidget* window;
  GtkWidget* results;
  GPtrArray* options;
  const gchar* selected_time_zone;
  const gchar* no_results_label;
  GMainLoop* loop;
  gchar* result;
};

static void native_time_zone_option_free(gpointer data) {
  auto* option = static_cast<NativeTimeZoneOption*>(data);
  if (option == nullptr) {
    return;
  }
  g_free(option->id);
  g_free(option->region);
  g_free(option->normalized_name);
  g_free(option->normalized_english_name);
  g_free(option->title);
  g_free(option->subtitle);
  g_free(option->search_text);
  g_free(option);
}

static void clear_native_time_zone_results(GtkWidget* results) {
  GList* children = gtk_container_get_children(GTK_CONTAINER(results));
  for (GList* child = children; child != nullptr; child = child->next) {
    gtk_widget_destroy(GTK_WIDGET(child->data));
  }
  g_list_free(children);
}

static gint native_time_zone_option_match_rank(
    const NativeTimeZoneOption* option,
    const gchar* normalized_query) {
  if (g_strcmp0(option->normalized_name, normalized_query) == 0 ||
      g_strcmp0(option->normalized_english_name, normalized_query) == 0) {
    return 0;
  }
  if (g_str_has_prefix(option->normalized_name, normalized_query) ||
      g_str_has_prefix(option->normalized_english_name, normalized_query)) {
    return 1;
  }
  if (strstr(option->normalized_name, normalized_query) != nullptr ||
      strstr(option->normalized_english_name, normalized_query) != nullptr) {
    return 2;
  }
  return strstr(option->search_text, normalized_query) != nullptr ? 3 : -1;
}

static gint compare_native_time_zone_options(gconstpointer first,
                                             gconstpointer second,
                                             gpointer) {
  const auto* first_option =
      *static_cast<NativeTimeZoneOption* const*>(first);
  const auto* second_option =
      *static_cast<NativeTimeZoneOption* const*>(second);
  if (first_option->region_match_rank != second_option->region_match_rank) {
    return first_option->region_match_rank -
           second_option->region_match_rank;
  }
  const gint region_order =
      g_strcmp0(first_option->region, second_option->region);
  if (region_order != 0) {
    return region_order;
  }
  if (first_option->match_rank != second_option->match_rank) {
    return first_option->match_rank - second_option->match_rank;
  }
  const gint name_order =
      g_strcmp0(first_option->normalized_name,
                second_option->normalized_name);
  return name_order != 0
             ? name_order
             : g_strcmp0(first_option->id, second_option->id);
}

static void native_time_zone_row_activated_cb(HdyActionRow* row,
                                              gpointer user_data) {
  auto* state = static_cast<NativeTimeZoneDialogState*>(user_data);
  const gchar* id = static_cast<const gchar*>(
      g_object_get_data(G_OBJECT(row), "busymax-time-zone-id"));
  if (id == nullptr) {
    return;
  }
  g_free(state->result);
  state->result = g_strdup(id);
  if (g_main_loop_is_running(state->loop)) {
    g_main_loop_quit(state->loop);
  }
}

static gboolean native_time_zone_window_delete_event_cb(
    GtkWidget*,
    GdkEvent*,
    gpointer user_data) {
  auto* state = static_cast<NativeTimeZoneDialogState*>(user_data);
  if (g_main_loop_is_running(state->loop)) {
    g_main_loop_quit(state->loop);
  }
  return TRUE;
}

static gboolean native_time_zone_window_key_press_event_cb(
    GtkWidget*,
    GdkEventKey* event,
    gpointer user_data) {
  if (event->keyval != GDK_KEY_Escape) {
    return FALSE;
  }
  auto* state = static_cast<NativeTimeZoneDialogState*>(user_data);
  if (g_main_loop_is_running(state->loop)) {
    g_main_loop_quit(state->loop);
  }
  return TRUE;
}

static void native_time_zone_window_destroy_cb(GtkWidget*,
                                               gpointer user_data) {
  auto* state = static_cast<NativeTimeZoneDialogState*>(user_data);
  state->window = nullptr;
  if (g_main_loop_is_running(state->loop)) {
    g_main_loop_quit(state->loop);
  }
}

static gboolean native_time_zone_present_after_parent_activation_cb(
    gpointer user_data) {
  GtkWindow* window = GTK_WINDOW(user_data);
  GtkWindow* parent = gtk_window_get_transient_for(window);
  if (parent == nullptr || !gtk_window_is_active(parent) ||
      !gtk_widget_get_visible(GTK_WIDGET(window)) ||
      gtk_window_is_active(window)) {
    return G_SOURCE_REMOVE;
  }

  gtk_window_present_with_time(window, GDK_CURRENT_TIME);
  return G_SOURCE_REMOVE;
}

static void native_time_zone_parent_is_active_notify_cb(
    GtkWindow* parent,
    GParamSpec*,
    gpointer user_data) {
  GtkWindow* window = GTK_WINDOW(user_data);
  if (!gtk_window_is_active(parent) ||
      !gtk_widget_get_visible(GTK_WIDGET(window))) {
    return;
  }

  // GTK can briefly activate the transient parent while focus is leaving the
  // application. Wait until that transition settles before deciding whether
  // the modal needs focus again, otherwise the dialog steals focus on
  // alternating activation cycles.
  g_idle_add_full(
      G_PRIORITY_DEFAULT_IDLE,
      native_time_zone_present_after_parent_activation_cb,
      g_object_ref(window), g_object_unref);
}

static void rebuild_native_time_zone_results(
    NativeTimeZoneDialogState* state,
    const gchar* query) {
  clear_native_time_zone_results(state->results);

  g_autofree gchar* query_copy = g_strdup(query != nullptr ? query : "");
  const gchar* stripped_query = g_strstrip(query_copy);
  if (stripped_query[0] == '\0') {
    gtk_widget_show_all(state->results);
    return;
  }
  g_autofree gchar* normalized_query =
      g_utf8_casefold(stripped_query, -1);

  GPtrArray* matches = g_ptr_array_new();
  GHashTable* region_match_ranks =
      g_hash_table_new(g_str_hash, g_str_equal);
  for (size_t index = 0; index < state->options->len; index++) {
    auto* option = static_cast<NativeTimeZoneOption*>(
        g_ptr_array_index(state->options, index));
    option->match_rank =
        native_time_zone_option_match_rank(option, normalized_query);
    if (option->match_rank < 0) {
      continue;
    }
    g_ptr_array_add(matches, option);
    const gpointer stored_rank =
        g_hash_table_lookup(region_match_ranks, option->region);
    if (stored_rank == nullptr ||
        option->match_rank < GPOINTER_TO_INT(stored_rank) - 1) {
      g_hash_table_insert(region_match_ranks, option->region,
                          GINT_TO_POINTER(option->match_rank + 1));
    }
  }
  for (size_t index = 0; index < matches->len; index++) {
    auto* option = static_cast<NativeTimeZoneOption*>(
        g_ptr_array_index(matches, index));
    option->region_match_rank =
        GPOINTER_TO_INT(
            g_hash_table_lookup(region_match_ranks, option->region)) -
        1;
  }
  g_ptr_array_sort_with_data(matches, compare_native_time_zone_options,
                             nullptr);
  g_hash_table_unref(region_match_ranks);

  GtkWidget* current_group = nullptr;
  const gchar* current_region = nullptr;
  size_t result_count = 0;
  for (size_t index = 0;
       index < matches->len &&
       result_count < kNativeTimeZoneResultLimit;
       index++) {
    auto* option = static_cast<NativeTimeZoneOption*>(
        g_ptr_array_index(matches, index));

    if (current_region == nullptr ||
        g_strcmp0(current_region, option->region) != 0) {
      current_region = option->region;
      current_group = hdy_preferences_group_new();
      gtk_style_context_add_class(
          gtk_widget_get_style_context(current_group),
          kNativeTimeZoneGroupStyleClass);
      gtk_widget_set_hexpand(current_group, TRUE);
      gtk_widget_set_halign(current_group, GTK_ALIGN_FILL);
      hdy_preferences_group_set_title(
          HDY_PREFERENCES_GROUP(current_group), current_region);
      gtk_box_pack_start(GTK_BOX(state->results), current_group, FALSE, FALSE,
                         0);
    }

    GtkWidget* row = hdy_action_row_new();
    gtk_style_context_add_class(gtk_widget_get_style_context(row),
                                kNativeTimeZoneRowStyleClass);
    gtk_widget_set_hexpand(row, TRUE);
    gtk_widget_set_halign(row, GTK_ALIGN_FILL);
    hdy_preferences_row_set_title(HDY_PREFERENCES_ROW(row), option->title);
    hdy_action_row_set_subtitle(HDY_ACTION_ROW(row), option->subtitle);
    hdy_action_row_set_title_lines(HDY_ACTION_ROW(row), 1);
    hdy_action_row_set_subtitle_lines(HDY_ACTION_ROW(row), 1);
    hdy_action_row_set_icon_name(HDY_ACTION_ROW(row),
                                 "mark-location-symbolic");
    gtk_list_box_row_set_activatable(GTK_LIST_BOX_ROW(row), TRUE);
    g_object_set_data_full(G_OBJECT(row), "busymax-time-zone-id",
                           g_strdup(option->id), g_free);
    g_signal_connect(row, "activated",
                     G_CALLBACK(native_time_zone_row_activated_cb), state);

    if (g_strcmp0(option->id, state->selected_time_zone) == 0) {
      GtkWidget* selected_icon = gtk_image_new_from_icon_name(
          "emblem-ok-symbolic", GTK_ICON_SIZE_BUTTON);
      gtk_container_add(GTK_CONTAINER(row), selected_icon);
    }
    gtk_container_add(GTK_CONTAINER(current_group), row);
    result_count++;
  }
  g_ptr_array_unref(matches);

  if (result_count == 0) {
    GtkWidget* no_results = gtk_label_new(state->no_results_label);
    gtk_widget_set_margin_top(no_results, 72);
    gtk_style_context_add_class(gtk_widget_get_style_context(no_results),
                                GTK_STYLE_CLASS_DIM_LABEL);
    gtk_box_pack_start(GTK_BOX(state->results), no_results, FALSE, FALSE, 0);
  }
  gtk_widget_show_all(state->results);
}

static void native_time_zone_search_changed_cb(GtkSearchEntry* search,
                                               gpointer user_data) {
  auto* state = static_cast<NativeTimeZoneDialogState*>(user_data);
  rebuild_native_time_zone_results(
      state, gtk_entry_get_text(GTK_ENTRY(search)));
}

static GPtrArray* parse_native_time_zone_options(FlValue* args) {
  if (args == nullptr || fl_value_get_type(args) != FL_VALUE_TYPE_MAP) {
    return nullptr;
  }
  FlValue* entries = fl_value_lookup_string(args, "options");
  if (entries == nullptr ||
      fl_value_get_type(entries) != FL_VALUE_TYPE_LIST) {
    return nullptr;
  }

  GPtrArray* options =
      g_ptr_array_new_with_free_func(native_time_zone_option_free);
  for (size_t index = 0; index < fl_value_get_length(entries); index++) {
    FlValue* entry = fl_value_get_list_value(entries, index);
    const gchar* id = fl_lookup_string_arg(entry, "id");
    const gchar* region = fl_lookup_string_arg(entry, "region");
    const gchar* name = fl_lookup_string_arg(entry, "name");
    const gchar* english_name =
        fl_lookup_string_arg(entry, "englishName");
    const gchar* title = fl_lookup_string_arg(entry, "title");
    const gchar* subtitle = fl_lookup_string_arg(entry, "subtitle");
    const gchar* search_text = fl_lookup_string_arg(entry, "searchText");
    if (id == nullptr || region == nullptr || name == nullptr ||
        english_name == nullptr || title == nullptr || subtitle == nullptr ||
        search_text == nullptr) {
      g_ptr_array_unref(options);
      return nullptr;
    }

    auto* option = g_new0(NativeTimeZoneOption, 1);
    option->id = g_strdup(id);
    option->region = g_strdup(region);
    option->normalized_name = g_utf8_casefold(name, -1);
    option->normalized_english_name = g_utf8_casefold(english_name, -1);
    option->title = g_strdup(title);
    option->subtitle = g_strdup(subtitle);
    option->search_text = g_utf8_casefold(search_text, -1);
    g_ptr_array_add(options, option);
  }
  return options;
}

static gboolean is_native_grouped_list_color(const gchar* value) {
  if (value == nullptr) {
    return FALSE;
  }
  GdkRGBA parsed = {};
  return gdk_rgba_parse(&parsed, value);
}

static gboolean parse_native_grouped_list_style(
    FlValue* args,
    NativeGroupedListStyle* style) {
  if (args == nullptr || fl_value_get_type(args) != FL_VALUE_TYPE_MAP) {
    return FALSE;
  }
  FlValue* value = fl_value_lookup_string(args, "groupedListStyle");
  if (value == nullptr || fl_value_get_type(value) != FL_VALUE_TYPE_MAP) {
    return FALSE;
  }

  style->surface_color = fl_lookup_string_arg(value, "surfaceColor");
  style->divider_color = fl_lookup_string_arg(value, "dividerColor");
  style->section_header_color =
      fl_lookup_string_arg(value, "sectionHeaderColor");
  style->primary_text_color =
      fl_lookup_string_arg(value, "primaryTextColor");
  style->secondary_text_color =
      fl_lookup_string_arg(value, "secondaryTextColor");
  style->hover_color = fl_lookup_string_arg(value, "hoverColor");
  style->shadow_color = fl_lookup_string_arg(value, "shadowColor");
  style->outline_color = fl_lookup_string_arg(value, "outlineColor");

  gint64 radius = 0;
  gint64 section_top_spacing = 0;
  gint64 section_horizontal_padding = 0;
  gint64 title_bottom_spacing = 0;
  if (!fl_lookup_bool_value(value, "highContrast", &style->high_contrast) ||
      !fl_lookup_int_arg(value, "radius", &radius) ||
      !fl_lookup_int_arg(value, "sectionTopSpacing",
                         &section_top_spacing) ||
      !fl_lookup_int_arg(value, "sectionHorizontalPadding",
                         &section_horizontal_padding) ||
      !fl_lookup_int_arg(value, "titleBottomSpacing",
                         &title_bottom_spacing)) {
    return FALSE;
  }

  const gchar* colors[] = {
      style->surface_color,        style->divider_color,
      style->section_header_color, style->primary_text_color,
      style->secondary_text_color, style->hover_color,
      style->shadow_color,         style->outline_color,
  };
  for (const gchar* color : colors) {
    if (!is_native_grouped_list_color(color)) {
      return FALSE;
    }
  }

  if (radius < 0 || radius > 64 ||
      section_top_spacing < 0 || section_top_spacing > 128 ||
      section_horizontal_padding < 0 ||
      section_horizontal_padding > 128 ||
      title_bottom_spacing < 0 || title_bottom_spacing > 128) {
    return FALSE;
  }
  style->radius = static_cast<gint>(radius);
  style->section_top_spacing = static_cast<gint>(section_top_spacing);
  style->section_horizontal_padding =
      static_cast<gint>(section_horizontal_padding);
  style->title_bottom_spacing = static_cast<gint>(title_bottom_spacing);
  return TRUE;
}

static GtkCssProvider* create_native_grouped_list_provider(
    const NativeGroupedListStyle* style,
    GError** error) {
  g_autofree gchar* css = g_strdup_printf(
      "window.%s .%s {"
      "background-color: transparent;"
      "background-image: none;"
      "}"
      "window.%s .%s {"
      "margin-top: %dpx;"
      "}"
      "window.%s .%s > box > label.heading,"
      "window.%s .%s > box > label.h4 {"
      "color: %s;"
      "margin-bottom: %dpx;"
      "}"
      "window.%s .%s list {"
      "background-color: %s;"
      "background-image: none;"
      "border: %dpx solid %s;"
      "border-radius: %dpx;"
      "box-shadow: 0 2px 6px 2px alpha(%s, 0.03),"
      "0 1px 3px 1px alpha(%s, 0.07),"
      "0 0 0 1px alpha(%s, 0.03);"
      "}"
      "window.%s row.%s,"
      "window.%s row.%s:backdrop {"
      "background-color: transparent;"
      "background-image: none;"
      "border: none;"
      "box-shadow: none;"
      "color: %s;"
      "}"
      "window.%s row.%s:not(:last-child) {"
      "border-bottom: 1px solid %s;"
      "}"
      "window.%s row.%s label.title {"
      "color: %s;"
      "}"
      "window.%s row.%s label.subtitle,"
      "window.%s row.%s label.dim-label {"
      "color: %s;"
      "}"
      "window.%s row.%s:hover:not(:disabled) {"
      "background-color: %s;"
      "background-image: none;"
      "}",
      kNativeTimeZoneDialogStyleClass, kNativeTimeZoneResultsStyleClass,
      kNativeTimeZoneDialogStyleClass, kNativeTimeZoneGroupStyleClass,
      style->section_top_spacing,
      kNativeTimeZoneDialogStyleClass, kNativeTimeZoneGroupStyleClass,
      kNativeTimeZoneDialogStyleClass, kNativeTimeZoneGroupStyleClass,
      style->section_header_color, style->title_bottom_spacing,
      kNativeTimeZoneDialogStyleClass, kNativeTimeZoneGroupStyleClass,
      style->surface_color, style->high_contrast ? 1 : 0,
      style->outline_color, style->radius, style->shadow_color,
      style->shadow_color, style->shadow_color,
      kNativeTimeZoneDialogStyleClass, kNativeTimeZoneRowStyleClass,
      kNativeTimeZoneDialogStyleClass, kNativeTimeZoneRowStyleClass,
      style->primary_text_color,
      kNativeTimeZoneDialogStyleClass, kNativeTimeZoneRowStyleClass,
      style->divider_color,
      kNativeTimeZoneDialogStyleClass, kNativeTimeZoneRowStyleClass,
      style->primary_text_color,
      kNativeTimeZoneDialogStyleClass, kNativeTimeZoneRowStyleClass,
      kNativeTimeZoneDialogStyleClass, kNativeTimeZoneRowStyleClass,
      style->secondary_text_color,
      kNativeTimeZoneDialogStyleClass, kNativeTimeZoneRowStyleClass,
      style->hover_color);
  GtkCssProvider* provider = gtk_css_provider_new();
  gtk_css_provider_load_from_data(provider, css, -1, error);
  if (error != nullptr && *error != nullptr) {
    g_object_unref(provider);
    return nullptr;
  }
  return provider;
}

static void handle_native_time_zone_selection(FlMethodCall* method_call,
                                              FlValue* args,
                                              GtkWindow* parent) {
  const gchar* title = fl_lookup_string_arg(args, "title");
  const gchar* search_placeholder =
      fl_lookup_string_arg(args, "searchPlaceholder");
  const gchar* no_results_label =
      fl_lookup_string_arg(args, "noResultsLabel");
  const gchar* selected_time_zone =
      fl_lookup_string_arg(args, "selectedTimeZone");
  GPtrArray* options = parse_native_time_zone_options(args);
  NativeGroupedListStyle grouped_list_style = {};
  if (title == nullptr || search_placeholder == nullptr ||
      no_results_label == nullptr || selected_time_zone == nullptr ||
      options == nullptr || options->len == 0 ||
      !parse_native_grouped_list_style(args, &grouped_list_style)) {
    if (options != nullptr) {
      g_ptr_array_unref(options);
    }
    fl_method_call_respond_error(
        method_call, "invalid-arguments",
        "The timezone dialog requires localized labels, a selected timezone, "
        "a non-empty option list, and valid grouped-list presentation values.",
        nullptr, nullptr);
    return;
  }

  g_autoptr(GError) css_error = nullptr;
  g_autoptr(GtkCssProvider) grouped_list_provider =
      create_native_grouped_list_provider(&grouped_list_style, &css_error);
  if (grouped_list_provider == nullptr) {
    g_ptr_array_unref(options);
    fl_method_call_respond_error(
        method_call, "invalid-arguments",
        css_error != nullptr ? css_error->message
                             : "The grouped-list presentation is invalid.",
        nullptr, nullptr);
    return;
  }

  GtkWidget* window = hdy_window_new();
  style_native_dialog(window);
  GtkStyleContext* dialog_context = gtk_widget_get_style_context(window);
  gtk_style_context_add_class(dialog_context,
                              kNativeTimeZoneDialogStyleClass);
  gtk_window_set_title(GTK_WINDOW(window), title);
  gtk_window_set_transient_for(GTK_WINDOW(window), parent);
  gtk_window_set_modal(GTK_WINDOW(window), TRUE);
  gtk_window_set_destroy_with_parent(GTK_WINDOW(window), TRUE);
  gtk_window_set_type_hint(GTK_WINDOW(window), GDK_WINDOW_TYPE_HINT_DIALOG);
  gtk_window_set_skip_taskbar_hint(GTK_WINDOW(window), TRUE);
  gtk_window_set_skip_pager_hint(GTK_WINDOW(window), TRUE);
  gtk_window_set_position(GTK_WINDOW(window), GTK_WIN_POS_CENTER_ON_PARENT);
  gtk_window_set_resizable(GTK_WINDOW(window), FALSE);
  gtk_window_set_default_size(GTK_WINDOW(window),
                              kNativeTimeZoneDialogWidth, -1);
  GdkScreen* screen = gtk_widget_get_screen(window);
  gtk_style_context_add_provider_for_screen(
      screen, GTK_STYLE_PROVIDER(grouped_list_provider),
      GTK_STYLE_PROVIDER_PRIORITY_APPLICATION + 1);

  GtkWidget* window_root = gtk_box_new(GTK_ORIENTATION_VERTICAL, 0);
  gtk_container_add(GTK_CONTAINER(window), window_root);

  GtkWidget* header_bar = hdy_header_bar_new();
  hdy_header_bar_set_title(HDY_HEADER_BAR(header_bar), title);
  hdy_header_bar_set_has_subtitle(HDY_HEADER_BAR(header_bar), FALSE);
  hdy_header_bar_set_show_close_button(HDY_HEADER_BAR(header_bar), TRUE);
  hdy_header_bar_set_decoration_layout(HDY_HEADER_BAR(header_bar), ":close");
  hdy_header_bar_set_centering_policy(HDY_HEADER_BAR(header_bar),
                                      HDY_CENTERING_POLICY_STRICT);
  gtk_box_pack_start(GTK_BOX(window_root), header_bar, FALSE, FALSE, 0);

  GtkWidget* content = gtk_box_new(GTK_ORIENTATION_VERTICAL, 0);
  gtk_style_context_add_class(gtk_widget_get_style_context(content),
                              "busymax-native-dialog-content");
  gtk_box_pack_start(GTK_BOX(window_root), content, TRUE, TRUE, 0);

  GtkWidget* root = gtk_box_new(GTK_ORIENTATION_VERTICAL, 12);
  gtk_widget_set_size_request(root, kNativeTimeZoneDialogWidth - 36,
                              kNativeTimeZoneDialogContentHeight);
  gtk_container_set_border_width(GTK_CONTAINER(root), 18);
  gtk_container_add(GTK_CONTAINER(content), root);

  GtkWidget* search = gtk_search_entry_new();
  gtk_entry_set_placeholder_text(GTK_ENTRY(search), search_placeholder);
  gtk_box_pack_start(GTK_BOX(root), search, FALSE, FALSE, 0);

  GtkWidget* scrolled = gtk_scrolled_window_new(nullptr, nullptr);
  gtk_scrolled_window_set_policy(GTK_SCROLLED_WINDOW(scrolled),
                                 GTK_POLICY_NEVER, GTK_POLICY_AUTOMATIC);
  gtk_scrolled_window_set_shadow_type(GTK_SCROLLED_WINDOW(scrolled),
                                      GTK_SHADOW_NONE);
  gtk_scrolled_window_set_propagate_natural_width(
      GTK_SCROLLED_WINDOW(scrolled), FALSE);
  gtk_scrolled_window_set_max_content_width(
      GTK_SCROLLED_WINDOW(scrolled), kNativeTimeZoneDialogWidth - 36);
  gtk_widget_set_hexpand(scrolled, TRUE);
  gtk_widget_set_vexpand(scrolled, TRUE);
  gtk_box_pack_start(GTK_BOX(root), scrolled, TRUE, TRUE, 0);

  GtkWidget* results = gtk_box_new(GTK_ORIENTATION_VERTICAL, 0);
  gtk_style_context_add_class(gtk_widget_get_style_context(results),
                              kNativeTimeZoneResultsStyleClass);
  gtk_widget_set_margin_start(
      results, grouped_list_style.section_horizontal_padding);
  gtk_widget_set_margin_end(
      results, grouped_list_style.section_horizontal_padding);
  gtk_container_add(GTK_CONTAINER(scrolled), results);

  GMainLoop* loop = g_main_loop_new(nullptr, FALSE);
  NativeTimeZoneDialogState state = {
      window,
      results,
      options,
      selected_time_zone,
      no_results_label,
      loop,
      nullptr,
  };
  g_signal_connect(search, "search-changed",
                   G_CALLBACK(native_time_zone_search_changed_cb), &state);
  g_signal_connect(window, "delete-event",
                   G_CALLBACK(native_time_zone_window_delete_event_cb), &state);
  g_signal_connect(window, "key-press-event",
                   G_CALLBACK(native_time_zone_window_key_press_event_cb),
                   &state);
  g_signal_connect(window, "destroy",
                   G_CALLBACK(native_time_zone_window_destroy_cb), &state);
  g_signal_connect_object(
      parent, "notify::is-active",
      G_CALLBACK(native_time_zone_parent_is_active_notify_cb), window,
      static_cast<GConnectFlags>(0));

  gtk_widget_show_all(window);
  gtk_window_present_with_time(GTK_WINDOW(window), GDK_CURRENT_TIME);
  gtk_widget_grab_focus(search);
  g_main_loop_run(loop);
  respond_string(method_call, state.result);

  if (state.window != nullptr) {
    gtk_widget_destroy(state.window);
  }
  g_main_loop_unref(loop);
  g_free(state.result);
  g_ptr_array_unref(options);
  gtk_style_context_remove_provider_for_screen(
      screen, GTK_STYLE_PROVIDER(grouped_list_provider));
}

static void handle_pick_color(FlMethodCall* method_call,
                              FlValue* args,
                              GtkWindow* parent) {
  const gchar* title = fl_lookup_string_arg(args, "title");
  const gchar* initial = fl_lookup_string_arg(args, "initialColor");
  GtkWidget* dialog = gtk_color_chooser_dialog_new(title, parent);
  g_object_ref_sink(dialog);
  gtk_window_set_modal(GTK_WINDOW(dialog), TRUE);
  gtk_window_set_destroy_with_parent(GTK_WINDOW(dialog), TRUE);
  style_native_dialog(dialog);
  GtkColorChooser* chooser = GTK_COLOR_CHOOSER(dialog);
  gtk_color_chooser_set_use_alpha(chooser, FALSE);
  g_object_set(dialog, "show-editor", TRUE, nullptr);
  GdkRGBA color;
  if (initial != nullptr && gdk_rgba_parse(&color, initial)) {
    gtk_color_chooser_set_rgba(chooser, &color);
  }

  if (gtk_dialog_run(GTK_DIALOG(dialog)) == GTK_RESPONSE_OK) {
    gtk_color_chooser_get_rgba(chooser, &color);
    gchar hex[8];
    g_snprintf(hex, sizeof(hex), "#%02X%02X%02X",
               static_cast<unsigned>(std::lround(color.red * 255)),
               static_cast<unsigned>(std::lround(color.green * 255)),
               static_cast<unsigned>(std::lround(color.blue * 255)));
    respond_string(method_call, hex);
  } else {
    respond_string(method_call, nullptr);
  }
  gtk_widget_destroy(dialog);
  g_object_unref(dialog);
}

struct NativeDialogHandlerData {
  GtkWindow* window;
};

static void native_dialog_handler_data_free(gpointer user_data) {
  auto* data = static_cast<NativeDialogHandlerData*>(user_data);
  if (data->window != nullptr) {
    g_object_remove_weak_pointer(
        G_OBJECT(data->window),
        reinterpret_cast<gpointer*>(&data->window));
  }
  g_free(data);
}

static void native_dialog_method_call_cb(FlMethodChannel* channel,
                                         FlMethodCall* method_call,
                                         gpointer user_data) {
  auto* data = static_cast<NativeDialogHandlerData*>(user_data);
  GtkWindow* parent = data->window;
  if (parent == nullptr) {
    fl_method_call_respond_not_implemented(method_call, nullptr);
    return;
  }
  const gchar* method = fl_method_call_get_name(method_call);
  if (strcmp(method, "selectTimeZone") == 0) {
    handle_native_time_zone_selection(
        method_call, fl_method_call_get_args(method_call), parent);
  } else if (strcmp(method, "pickColor") == 0) {
    handle_pick_color(method_call, fl_method_call_get_args(method_call), parent);
  } else {
    fl_method_call_respond_not_implemented(method_call, nullptr);
  }
}

FlMethodChannel* create_native_dialog_channel(FlView* view,
                                              GtkWindow* window) {
  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  FlMethodChannel* channel = fl_method_channel_new(
      fl_engine_get_binary_messenger(fl_view_get_engine(view)),
      kNativeDialogChannel, FL_METHOD_CODEC(codec));
  auto* data = g_new0(NativeDialogHandlerData, 1);
  data->window = window;
  g_object_add_weak_pointer(G_OBJECT(window),
                            reinterpret_cast<gpointer*>(&data->window));
  fl_method_channel_set_method_call_handler(
      channel, native_dialog_method_call_cb, data,
      native_dialog_handler_data_free);
  return channel;
}
