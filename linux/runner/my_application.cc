#include "my_application.h"
#include "first_weekday_preference.h"
#include "gtk_header_icons.h"
#include "gtk_native_dialogs.h"
#include "gtk_native_menus.h"
#include "gtk_theme_settings.h"
#include "native_channel_values.h"
#include "gtk_search_entry_theme.h"
#include "gtk_window_preferences.h"

#include <flutter_linux/flutter_linux.h>
#include <gdk-pixbuf/gdk-pixbuf.h>
#include <gio/gio.h>
#include <handy.h>
#include <langinfo.h>
#include <pango/pango.h>
#include <algorithm>
#include <cmath>
#include <cstdio>
#include <cstdint>
#include <cstring>
#include <memory>
#include "flutter/generated_plugin_registrant.h"

constexpr char kApplicationDisplayName[] = "BusyMax";
constexpr char kWindowChannel[] = "io.busystack.busymax/window";
constexpr char kGtkSettingsChannel[] = "io.busystack.busymax/gtk_settings";
constexpr char kGtkHeaderIconsChannel[] =
    "io.busystack.busymax/gtk_header_icons";
constexpr char kGtkHeaderIconsChangedEventChannel[] =
    "io.busystack.busymax/gtk_header_icons_changed";
constexpr char kExternalCalendarOpenChannel[] =
    "io.busystack.busymax/external_calendar_open";
constexpr char kExternalUriLauncherChannel[] =
    "io.busystack.busymax/external_uri_launcher";
constexpr char kGtkFontSettingsEventChannel[] =
    "io.busystack.busymax/gtk_font_settings";
constexpr char kGtkThemeColorsEventChannel[] =
    "io.busystack.busymax/gtk_theme_colors";
constexpr char kGtkAnimationSettingsEventChannel[] =
    "io.busystack.busymax/gtk_animation_settings";
constexpr char kGtkWindowPreferencesEventChannel[] =
    "io.busystack.busymax/gtk_window_preferences";
constexpr char kFirstWeekdayEventChannel[] =
    "io.busystack.busymax/first_weekday";
constexpr gint kMainWindowDefaultWidth = 1280;
constexpr gint kMainWindowDefaultHeight = 720;
constexpr char kDefaultWindowBackgroundColor[] = "#2C2C2C";
constexpr char kDefaultDialogOutlineColor[] = "rgba(255,255,255,0.07)";
constexpr char kDefaultTooltipBackground[] = "rgba(0,0,0,0.8)";
constexpr char kDefaultTooltipForeground[] = "#FFFFFF";
constexpr char kDefaultTooltipBorder[] = "rgba(255,255,255,0.1)";
constexpr gdouble kDefaultTooltipRadius = 8.0;
constexpr gdouble kDefaultTooltipFontSize = 14.0;
constexpr gdouble kDefaultTooltipHorizontalPadding = 10.0;
constexpr gdouble kDefaultTooltipVerticalPadding = 6.0;
constexpr gdouble kDefaultTooltipMinimumHeight = 30.0;
constexpr gdouble kTooltipBorderWidth = 1.0;
// GtkTooltipWindow applies a private GtkContainer border-width of 6 px around
// its content. Compensate for it so retained GTK hints have the same visible
// border-to-text padding as Flutter tooltips.
constexpr gdouble kGtkTooltipContainerInset = 6.0;
// Mirrors Yaru's shared window/dialog radius used by the Flutter fallback.
constexpr gint kNativeDialogCornerRadius = 14;

struct _MyApplication {
  GtkApplication parent_instance;
  char** dart_entrypoint_arguments;
  gboolean start_minimized;
  FlMethodChannel* native_date_time_picker_channel;
  FlMethodChannel* native_dialog_channel;
  FlMethodChannel* native_menu_channel;
  FlMethodChannel* window_channel;
  FlMethodChannel* gtk_settings_channel;
  FlMethodChannel* gtk_header_icons_channel;
  FlMethodChannel* external_calendar_open_channel;
  FlMethodChannel* external_uri_launcher_channel;
  GQueue* pending_external_opens;
  gboolean external_calendar_open_ready;
  FlEventChannel* gtk_font_settings_event_channel;
  FlEventChannel* gtk_theme_colors_event_channel;
  FlEventChannel* gtk_animation_settings_event_channel;
  FlEventChannel* gtk_window_preferences_event_channel;
  FlEventChannel* gtk_header_icons_changed_event_channel;
  FlEventChannel* first_weekday_event_channel;
  BusyMaxLinuxFirstWeekdayPreference* first_weekday_preference;
  BusyMaxGtkWindowPreferencesWatcher* gtk_window_preferences;
  BusyMaxGtkHeaderIcons* gtk_header_icons;
  gulong gtk_font_settings_signal_id;
  gulong gtk_theme_name_signal_id;
  gulong gtk_theme_dark_signal_id;
  gulong gtk_animation_settings_signal_id;
  gboolean gtk_font_settings_listening;
  gboolean gtk_theme_colors_listening;
  gboolean gtk_animation_settings_listening;
  gboolean gtk_window_preferences_listening;
  gboolean gtk_header_icons_listening;
  gint64 gtk_header_icons_revision;
  gboolean first_weekday_listening;
  GtkCssProvider* native_surface_css_provider;
  gchar* native_surface_window_background_color;
  gchar* native_surface_dialog_background_color;
  gchar* native_surface_dialog_outline_color;
  gchar* native_surface_tooltip_background_color;
  gchar* native_surface_tooltip_foreground_color;
  gchar* native_surface_tooltip_border_color;
  gdouble native_surface_tooltip_radius;
  gdouble native_surface_tooltip_font_size;
  gdouble native_surface_tooltip_horizontal_padding;
  gdouble native_surface_tooltip_vertical_padding;
  gdouble native_surface_tooltip_minimum_height;
  gboolean native_surface_high_contrast;
  gboolean native_surface_theme_received;
  GtkWindow* main_window;
  GtkWidget* flutter_view;
  gboolean hide_on_close;
};

struct PendingExternalOpen {
  gchar* kind;
  gchar* value;
};

struct PendingExternalUriLaunch {
  FlMethodCall* method_call;
};

static void pending_external_open_free(gpointer data) {
  auto* item = static_cast<PendingExternalOpen*>(data);
  if (item == nullptr) return;
  g_free(item->kind);
  g_free(item->value);
  g_free(item);
}

G_DEFINE_TYPE(MyApplication, my_application, GTK_TYPE_APPLICATION)

static GdkPixbuf* load_application_icon_at_size(gint size) {
  g_autofree gchar* executable_path =
      g_file_read_link("/proc/self/exe", nullptr);
  if (executable_path == nullptr) {
    return nullptr;
  }

  g_autofree gchar* executable_dir = g_path_get_dirname(executable_path);
  g_autofree gchar* icon_path =
      g_build_filename(executable_dir, "data", "flutter_assets", "assets",
                       "branding", "busymax-logo.svg", nullptr);

  g_autoptr(GError) error = nullptr;
  GdkPixbuf* icon =
      gdk_pixbuf_new_from_file_at_size(icon_path, size, size, &error);
  if (icon == nullptr) {
    const gchar* message = error != nullptr ? error->message : "unknown error";
    g_warning("Failed to load application icon: %s", message);
  }
  return icon;
}

static GdkPixbuf* load_application_icon() {
  return load_application_icon_at_size(256);
}

static void set_gtk_theme_preference(gboolean prefer_dark) {
  GtkSettings* settings = gtk_settings_get_default();
  if (settings == nullptr) {
    return;
  }

  // Express the app preference through GTK. Do not replace the user's GTK or
  // icon theme: GTK remains responsible for resolving the installed theme's
  // light/dark presentation and its native assets.
  g_object_set(settings, "gtk-application-prefer-dark-theme", prefer_dark,
               nullptr);
}

static void update_bounded_double_arg(FlValue* args,
                                      const gchar* key,
                                      gdouble minimum,
                                      gdouble maximum,
                                      gdouble* target) {
  gdouble value = 0;
  if (fl_lookup_number_arg(args, key, &value) && value >= minimum &&
      value <= maximum) {
    *target = value;
  }
}

static void respond_success(FlMethodCall* method_call) {
  g_autoptr(FlValue) result = fl_value_new_null();
  fl_method_call_respond_success(method_call, result, nullptr);
}

static gboolean fl_method_bool_arg(FlValue* args) {
  return args != nullptr && fl_value_get_type(args) == FL_VALUE_TYPE_BOOL
             ? fl_value_get_bool(args)
             : FALSE;
}

static gboolean is_css_hex_color(const gchar* value) {
  if (value == nullptr || strlen(value) != 7 || value[0] != '#') return FALSE;
  for (int i = 1; i < 7; i++) {
    if (!g_ascii_isxdigit(value[i])) return FALSE;
  }
  return TRUE;
}

static gboolean is_css_rgba_color(const gchar* value) {
  if (value == nullptr || !g_str_has_prefix(value, "rgba(")) return FALSE;
  gint red = -1;
  gint green = -1;
  gint blue = -1;
  gdouble alpha = -1;
  gchar extra = 0;
  if (sscanf(value, "rgba(%d,%d,%d,%lf)%c", &red, &green, &blue, &alpha,
             &extra) != 4) {
    return FALSE;
  }
  return red >= 0 && red <= 255 && green >= 0 && green <= 255 && blue >= 0 &&
         blue <= 255 && alpha >= 0 && alpha <= 1;
}

static gboolean is_css_color_token(const gchar* value) {
  return is_css_hex_color(value) || is_css_rgba_color(value);
}

static const gchar* css_color_or(const gchar* value, const gchar* fallback) {
  return is_css_color_token(value) ? value : fallback;
}

static void set_css_color_field(gchar** target, const gchar* value) {
  if (!is_css_color_token(value)) return;
  g_free(*target);
  *target = g_strdup(value);
}

static void set_main_flutter_view_background(MyApplication* self) {
  if (self->flutter_view == nullptr || !FL_IS_VIEW(self->flutter_view)) return;
  const gchar* color = css_color_or(
      self->native_surface_window_background_color,
      kDefaultWindowBackgroundColor);
  GdkRGBA background;
  if (gdk_rgba_parse(&background, color)) {
    fl_view_set_background_color(FL_VIEW(self->flutter_view), &background);
  }
}

static gboolean current_gtk_theme_uses_legacy_yaru_shadow() {
  GtkSettings* settings = gtk_settings_get_default();
  if (settings == nullptr) return FALSE;
  g_autofree gchar* theme_name = nullptr;
  g_object_get(settings, "gtk-theme-name", &theme_name, nullptr);
  return busymax_gtk_theme_is_standard_yaru(theme_name);
}

static void refresh_native_surface_css(MyApplication* self) {
  const gchar* window_background = css_color_or(
      self->native_surface_window_background_color,
      kDefaultWindowBackgroundColor);
  const gchar* dialog_background = css_color_or(
      self->native_surface_dialog_background_color, window_background);
  const gchar* dialog_outline = css_color_or(
      self->native_surface_dialog_outline_color, kDefaultDialogOutlineColor);
  const gchar* tooltip_background = css_color_or(
      self->native_surface_tooltip_background_color,
      kDefaultTooltipBackground);
  const gchar* tooltip_foreground = css_color_or(
      self->native_surface_tooltip_foreground_color,
      kDefaultTooltipForeground);
  const gchar* tooltip_border = css_color_or(
      self->native_surface_tooltip_border_color, kDefaultTooltipBorder);
  const gdouble tooltip_horizontal_padding = std::max(
      0.0, self->native_surface_tooltip_horizontal_padding -
               (kGtkTooltipContainerInset - kTooltipBorderWidth));
  const gdouble tooltip_vertical_padding = std::max(
      0.0, self->native_surface_tooltip_vertical_padding -
               (kGtkTooltipContainerInset - kTooltipBorderWidth));
  const gdouble tooltip_minimum_height = std::max(
      0.0, self->native_surface_tooltip_minimum_height -
               kGtkTooltipContainerInset * 2 -
               tooltip_vertical_padding * 2);
  const gboolean legacy_yaru = !self->native_surface_high_contrast &&
                                current_gtk_theme_uses_legacy_yaru_shadow();
  g_autofree gchar* decoration_css = legacy_yaru
      ? g_strdup_printf(
            "window#busymax-window.csd:not(.solid-csd):not(.maximized):"
            "not(.fullscreen):not(.tiled):not(.tiled-top):not(.tiled-right):"
            "not(.tiled-bottom):not(.tiled-left) > decoration {"
            "box-shadow: 0 3px 9px 1px rgba(0,0,0,0.5);"
            "}"
            "window#busymax-window.csd:not(.solid-csd):not(.maximized):"
            "not(.fullscreen):not(.tiled):not(.tiled-top):not(.tiled-right):"
            "not(.tiled-bottom):not(.tiled-left) > decoration:backdrop {"
            "box-shadow: 0 3px 9px 1px transparent,"
            "0 2px 6px 2px rgba(0,0,0,0.2);"
            "}"
            "messagedialog.%s.csd:not(.solid-csd):not(.maximized):"
            "not(.fullscreen) > decoration,"
            "window.%s.%s.csd:not(.solid-csd):not(.maximized):"
            "not(.fullscreen) > decoration {"
            "box-shadow: 0 0 14px 2px rgba(0,0,6,0.03),"
            "0 0 5px 2px rgba(0,0,6,0.10),"
            "0 0 0 1px rgba(0,0,0,0.05);"
            "}",
            kNativeDialogStyleClass, kNativeDialogStyleClass,
            kNativeTimeZoneDialogStyleClass)
      : g_strdup("");
  g_autofree gchar* css = g_strdup_printf(
      "window#busymax-window,window#busymax-window:backdrop {"
      "background-color: %s;background-image: none;"
      "}"
      ".%s,.%s:backdrop {"
      "background-color: %s;background-image: none;"
      "}"
      ".%s headerbar,.%s headerbar:backdrop {"
      "background-color: %s;background-image: none;box-shadow: none;"
      "border-bottom-width: 0;border-bottom-style: none;"
      "}"
      ".%s .busymax-native-dialog-content,"
      ".%s .busymax-native-dialog-content:backdrop {"
      "background-color: %s;background-image: none;border-radius: %dpx;"
      "}"
      ".%s.csd:not(.solid-csd):not(.maximized):not(.fullscreen) {"
      "box-shadow: inset 0 0 0 1px %s;"
      "}"
      "window.%s.%s.csd:not(.solid-csd):not(.maximized):not(.fullscreen),"
      "window.%s.%s.csd:not(.solid-csd):not(.maximized):"
      "not(.fullscreen):backdrop {"
      "background-color: %s;background-image: none;border: none;"
      "border-radius: %dpx;box-shadow: none;"
      "}"
      "window.%s.%s .busymax-native-dialog-content,"
      "window.%s.%s .busymax-native-dialog-content:backdrop {"
      "background-color: %s;background-image: none;"
      "border-radius: 0 0 %dpx %dpx;"
      "}"
      "tooltip,tooltip.background,tooltip box,tooltip.background box {"
      "margin: 0;padding: 0;min-width: 0;min-height: 0;"
      "}"
      "tooltip.background {"
      "background-color: %s;background-image: none;"
      "background-clip: padding-box;border: %.2fpx solid %s;"
      "border-radius: %.2fpx;"
      "}"
      "tooltip decoration,tooltip.csd decoration {"
      "background-color: transparent;border-radius: %.2fpx;box-shadow: none;"
      "}"
      "tooltip * {background-color: transparent;color: %s;}"
      "tooltip label,tooltip.background label {"
      "margin: 0;padding: %.2fpx %.2fpx;min-width: 0;min-height: %.2fpx;"
      "font-size: %.2fpx;font-weight: 400;"
      "}"
      "%s",
      window_background, kNativeDialogStyleClass, kNativeDialogStyleClass,
      dialog_background, kNativeDialogStyleClass, kNativeDialogStyleClass,
      dialog_background, kNativeDialogStyleClass, kNativeDialogStyleClass,
      dialog_background, kNativeDialogCornerRadius, kNativeDialogStyleClass,
      dialog_outline, kNativeDialogStyleClass,
      kNativeTimeZoneDialogStyleClass, kNativeDialogStyleClass,
      kNativeTimeZoneDialogStyleClass, dialog_background,
      kNativeDialogCornerRadius, kNativeDialogStyleClass,
      kNativeTimeZoneDialogStyleClass, kNativeDialogStyleClass,
      kNativeTimeZoneDialogStyleClass, dialog_background,
      kNativeDialogCornerRadius, kNativeDialogCornerRadius,
      tooltip_background, kTooltipBorderWidth, tooltip_border,
      self->native_surface_tooltip_radius,
      self->native_surface_tooltip_radius, tooltip_foreground,
      tooltip_vertical_padding, tooltip_horizontal_padding,
      tooltip_minimum_height, self->native_surface_tooltip_font_size,
      decoration_css);

  g_autoptr(GError) error = nullptr;
  GtkCssProvider* provider = gtk_css_provider_new();
  gtk_css_provider_load_from_data(provider, css, -1, &error);
  if (error != nullptr) {
    g_warning("Failed to load native surface CSS: %s", error->message);
    g_object_unref(provider);
    return;
  }
  GdkScreen* screen = gdk_screen_get_default();
  if (screen == nullptr) {
    g_object_unref(provider);
    return;
  }
  if (self->native_surface_css_provider != nullptr) {
    gtk_style_context_remove_provider_for_screen(
        screen, GTK_STYLE_PROVIDER(self->native_surface_css_provider));
    g_clear_object(&self->native_surface_css_provider);
  }
  self->native_surface_css_provider = provider;
  gtk_style_context_add_provider_for_screen(
      screen, GTK_STYLE_PROVIDER(provider),
      GTK_STYLE_PROVIDER_PRIORITY_APPLICATION);
}

static void set_native_surface_theme(MyApplication* self, FlValue* args) {
  if (args == nullptr || fl_value_get_type(args) != FL_VALUE_TYPE_MAP) return;
  self->native_surface_theme_received = TRUE;
  fl_lookup_bool_value(args, "highContrast",
                       &self->native_surface_high_contrast);
  set_css_color_field(
      &self->native_surface_window_background_color,
      fl_lookup_string_arg(args, "windowBackgroundColor"));
  set_css_color_field(
      &self->native_surface_dialog_background_color,
      fl_lookup_string_arg(args, "dialogBackgroundColor"));
  set_css_color_field(
      &self->native_surface_dialog_outline_color,
      fl_lookup_string_arg(args, "dialogOutlineColor"));
  set_css_color_field(
      &self->native_surface_tooltip_background_color,
      fl_lookup_string_arg(args, "tooltipBackgroundColor"));
  set_css_color_field(
      &self->native_surface_tooltip_foreground_color,
      fl_lookup_string_arg(args, "tooltipForegroundColor"));
  set_css_color_field(
      &self->native_surface_tooltip_border_color,
      fl_lookup_string_arg(args, "tooltipBorderColor"));
  update_bounded_double_arg(args, "tooltipRadius", 0, 64,
                            &self->native_surface_tooltip_radius);
  update_bounded_double_arg(args, "tooltipFontSize", 1, 64,
                            &self->native_surface_tooltip_font_size);
  update_bounded_double_arg(args, "tooltipHorizontalPadding", 0, 64,
                            &self->native_surface_tooltip_horizontal_padding);
  update_bounded_double_arg(args, "tooltipVerticalPadding", 0, 64,
                            &self->native_surface_tooltip_vertical_padding);
  update_bounded_double_arg(args, "tooltipMinimumHeight", 1, 128,
                            &self->native_surface_tooltip_minimum_height);
  set_main_flutter_view_background(self);
  refresh_native_surface_css(self);
}

static void apply_gtk_theme_to_native_surfaces(MyApplication* self) {
  g_autoptr(FlValue) colors = get_gtk_theme_colors();
  const gchar* window_color = fl_lookup_string_arg(colors, "window");

  // Dart sends the complete semantic palette after its first build. Until
  // then, use GTK's resolved active variant for retained GTK surfaces and the
  // Flutter backing surface.
  set_css_color_field(&self->native_surface_window_background_color,
                      window_color);
  set_css_color_field(&self->native_surface_dialog_background_color,
                      fl_lookup_string_arg(colors, "dialog"));
}

static FlValue* gtk_window_preferences_to_fl_value(
    const BusyMaxGtkWindowPreferences& preferences) {
  FlValue* result = fl_value_new_map();
  fl_value_set_string_take(
      result, "decorationLayout",
      fl_value_new_string(preferences.decoration_layout.c_str()));
  fl_value_set_string_take(
      result, "doubleClick",
      fl_value_new_string(preferences.double_click.c_str()));
  fl_value_set_string_take(
      result, "middleClick",
      fl_value_new_string(preferences.middle_click.c_str()));
  fl_value_set_string_take(
      result, "rightClick",
      fl_value_new_string(preferences.right_click.c_str()));
  return result;
}

static FlValue* get_gtk_window_preferences(MyApplication* self) {
  return gtk_window_preferences_to_fl_value(
      self->gtk_window_preferences->Read());
}

static void gtk_settings_method_call_cb(FlMethodChannel* channel,
                                        FlMethodCall* method_call,
                                        gpointer user_data) {
  MyApplication* self = MY_APPLICATION(user_data);
  const gchar* method = fl_method_call_get_name(method_call);
  FlValue* args = fl_method_call_get_args(method_call);
  if (strcmp(method, "getGtkFont") == 0) {
    g_autoptr(FlValue) result = get_gtk_font_settings();
    fl_method_call_respond_success(method_call, result, nullptr);
  } else if (strcmp(method, "getFirstWeekday") == 0) {
    auto pending = std::shared_ptr<FlMethodCall>(
        static_cast<FlMethodCall*>(g_object_ref(method_call)),
        [](FlMethodCall* call) { g_object_unref(call); });
    self->first_weekday_preference->Read(
        [pending](std::optional<int> weekday) {
          g_autoptr(FlValue) result =
              weekday ? fl_value_new_int(*weekday) : nullptr;
          fl_method_call_respond_success(pending.get(), result, nullptr);
        });
  } else if (strcmp(method, "cancelFirstWeekdayReads") == 0) {
    self->first_weekday_preference->CancelRead();
    fl_method_call_respond_success(method_call, nullptr, nullptr);
  } else if (strcmp(method, "getGtkThemeColors") == 0) {
    g_autoptr(FlValue) result = get_gtk_theme_colors();
    fl_method_call_respond_success(method_call, result, nullptr);
  } else if (strcmp(method, "getGtkAnimationsEnabled") == 0) {
    g_autoptr(FlValue) result =
        fl_value_new_bool(get_gtk_animations_enabled());
    fl_method_call_respond_success(method_call, result, nullptr);
  } else if (strcmp(method, "setGtkThemePreference") == 0) {
    set_gtk_theme_preference(fl_method_bool_arg(args));
    fl_method_call_respond_success(method_call, nullptr, nullptr);
  } else if (strcmp(method, "setNativeSurfaceTheme") == 0) {
    set_native_surface_theme(self, args);
    fl_method_call_respond_success(method_call, nullptr, nullptr);
  } else if (strcmp(method, "getGtkWindowPreferences") == 0) {
    g_autoptr(FlValue) result = get_gtk_window_preferences(self);
    fl_method_call_respond_success(method_call, result, nullptr);
  } else if (strcmp(method, "lowerWindow") == 0) {
    if (self->main_window != nullptr) {
      GdkWindow* window = gtk_widget_get_window(GTK_WIDGET(self->main_window));
      if (window != nullptr) gdk_window_lower(window);
    }
    fl_method_call_respond_success(method_call, nullptr, nullptr);
  } else {
    fl_method_call_respond_not_implemented(method_call, nullptr);
  }
}

static void send_first_weekday_event(MyApplication* self) {
  if (!self->first_weekday_listening ||
      self->first_weekday_event_channel == nullptr) {
    return;
  }
  g_autoptr(FlValue) event = fl_value_new_null();
  g_autoptr(GError) error = nullptr;
  if (!fl_event_channel_send(self->first_weekday_event_channel, event, nullptr,
                             &error)) {
    const gchar* message = error != nullptr ? error->message : "unknown error";
    g_warning("Failed to send first-weekday event: %s", message);
  }
}

static FlMethodErrorResponse* first_weekday_listen_cb(
    FlEventChannel*, FlValue*, gpointer user_data) {
  MyApplication* self = MY_APPLICATION(user_data);
  self->first_weekday_listening = TRUE;
  self->first_weekday_preference->StartWatching(
      [self]() { send_first_weekday_event(self); });
  return nullptr;
}

static FlMethodErrorResponse* first_weekday_cancel_cb(
    FlEventChannel*, FlValue*, gpointer user_data) {
  MyApplication* self = MY_APPLICATION(user_data);
  self->first_weekday_listening = FALSE;
  self->first_weekday_preference->StopWatching();
  return nullptr;
}

static void disconnect_gtk_font_settings_signal(MyApplication* self) {
  if (self->gtk_font_settings_signal_id == 0) {
    return;
  }
  GtkSettings* settings = gtk_settings_get_default();
  if (settings != nullptr) {
    g_signal_handler_disconnect(settings, self->gtk_font_settings_signal_id);
  }
  self->gtk_font_settings_signal_id = 0;
}

static void send_gtk_font_settings_event(MyApplication* self) {
  if (!self->gtk_font_settings_listening ||
      self->gtk_font_settings_event_channel == nullptr) {
    return;
  }
  g_autoptr(FlValue) result = get_gtk_font_settings();
  g_autoptr(GError) error = nullptr;
  if (!fl_event_channel_send(self->gtk_font_settings_event_channel, result,
                             nullptr, &error)) {
    const gchar* message = error != nullptr ? error->message : "unknown error";
    g_warning("Failed to send GTK font settings event: %s", message);
  }
}

static void gtk_font_name_notify_cb(GObject* object,
                                    GParamSpec* pspec,
                                    gpointer user_data) {
  MyApplication* self = MY_APPLICATION(user_data);
  send_gtk_font_settings_event(self);
}

static FlMethodErrorResponse* gtk_font_settings_listen_cb(
    FlEventChannel* channel,
    FlValue* args,
    gpointer user_data) {
  MyApplication* self = MY_APPLICATION(user_data);
  self->gtk_font_settings_listening = TRUE;

  GtkSettings* settings = gtk_settings_get_default();
  if (settings != nullptr && self->gtk_font_settings_signal_id == 0) {
    self->gtk_font_settings_signal_id =
        g_signal_connect(settings, "notify::gtk-font-name",
                         G_CALLBACK(gtk_font_name_notify_cb), self);
  }

  send_gtk_font_settings_event(self);
  return nullptr;
}

static FlMethodErrorResponse* gtk_font_settings_cancel_cb(
    FlEventChannel* channel,
    FlValue* args,
    gpointer user_data) {
  MyApplication* self = MY_APPLICATION(user_data);
  self->gtk_font_settings_listening = FALSE;
  disconnect_gtk_font_settings_signal(self);
  return nullptr;
}

static void disconnect_gtk_theme_colors_signals(MyApplication* self) {
  GtkSettings* settings = gtk_settings_get_default();
  if (settings != nullptr && self->gtk_theme_name_signal_id != 0) {
    g_signal_handler_disconnect(settings, self->gtk_theme_name_signal_id);
  }
  if (settings != nullptr && self->gtk_theme_dark_signal_id != 0) {
    g_signal_handler_disconnect(settings, self->gtk_theme_dark_signal_id);
  }
  self->gtk_theme_name_signal_id = 0;
  self->gtk_theme_dark_signal_id = 0;
}

static void send_gtk_theme_colors_event(MyApplication* self) {
  if (!self->gtk_theme_colors_listening ||
      self->gtk_theme_colors_event_channel == nullptr) {
    return;
  }
  g_autoptr(FlValue) result = get_gtk_theme_colors();
  g_autoptr(GError) error = nullptr;
  if (!fl_event_channel_send(self->gtk_theme_colors_event_channel, result,
                             nullptr, &error)) {
    const gchar* message = error != nullptr ? error->message : "unknown error";
    g_warning("Failed to send GTK theme colors event: %s", message);
  }
}

static void gtk_theme_colors_notify_cb(GObject*,
                                       GParamSpec*,
                                       gpointer user_data) {
  MyApplication* self = MY_APPLICATION(user_data);
  if (!self->native_surface_theme_received) {
    apply_gtk_theme_to_native_surfaces(self);
    set_main_flutter_view_background(self);
  }
  refresh_native_surface_css(self);
  send_gtk_theme_colors_event(self);
}

static void connect_gtk_theme_colors_signals(MyApplication* self) {
  GtkSettings* settings = gtk_settings_get_default();
  if (settings != nullptr && self->gtk_theme_name_signal_id == 0) {
    self->gtk_theme_name_signal_id =
        g_signal_connect(settings, "notify::gtk-theme-name",
                         G_CALLBACK(gtk_theme_colors_notify_cb), self);
  }
  if (settings != nullptr && self->gtk_theme_dark_signal_id == 0) {
    self->gtk_theme_dark_signal_id = g_signal_connect(
        settings, "notify::gtk-application-prefer-dark-theme",
        G_CALLBACK(gtk_theme_colors_notify_cb), self);
  }
}

static FlMethodErrorResponse* gtk_theme_colors_listen_cb(
    FlEventChannel* channel,
    FlValue* args,
    gpointer user_data) {
  MyApplication* self = MY_APPLICATION(user_data);
  self->gtk_theme_colors_listening = TRUE;

  connect_gtk_theme_colors_signals(self);
  send_gtk_theme_colors_event(self);
  return nullptr;
}

static FlMethodErrorResponse* gtk_theme_colors_cancel_cb(
    FlEventChannel* channel,
    FlValue* args,
    gpointer user_data) {
  MyApplication* self = MY_APPLICATION(user_data);
  self->gtk_theme_colors_listening = FALSE;
  return nullptr;
}

static void disconnect_gtk_animation_settings_signal(MyApplication* self) {
  if (self->gtk_animation_settings_signal_id == 0) {
    return;
  }
  GtkSettings* settings = gtk_settings_get_default();
  if (settings != nullptr) {
    g_signal_handler_disconnect(settings,
                                self->gtk_animation_settings_signal_id);
  }
  self->gtk_animation_settings_signal_id = 0;
}

static void send_gtk_animation_settings_event(MyApplication* self) {
  if (!self->gtk_animation_settings_listening ||
      self->gtk_animation_settings_event_channel == nullptr) {
    return;
  }
  g_autoptr(FlValue) value =
      fl_value_new_bool(get_gtk_animations_enabled());
  g_autoptr(GError) error = nullptr;
  if (!fl_event_channel_send(self->gtk_animation_settings_event_channel,
                             value, nullptr, &error)) {
    const gchar* message = error != nullptr ? error->message : "unknown error";
    g_warning("Failed to send GTK animation settings event: %s", message);
  }
}

static void gtk_animation_settings_notify_cb(GObject*, GParamSpec*,
                                             gpointer user_data) {
  MyApplication* self = MY_APPLICATION(user_data);
  send_gtk_animation_settings_event(self);
}

static FlMethodErrorResponse* gtk_animation_settings_listen_cb(
    FlEventChannel*, FlValue*, gpointer user_data) {
  MyApplication* self = MY_APPLICATION(user_data);
  self->gtk_animation_settings_listening = TRUE;
  GtkSettings* settings = gtk_settings_get_default();
  if (settings != nullptr && self->gtk_animation_settings_signal_id == 0) {
    self->gtk_animation_settings_signal_id = g_signal_connect(
        settings, "notify::gtk-enable-animations",
        G_CALLBACK(gtk_animation_settings_notify_cb), self);
  }
  send_gtk_animation_settings_event(self);
  return nullptr;
}

static FlMethodErrorResponse* gtk_animation_settings_cancel_cb(
    FlEventChannel*, FlValue*, gpointer user_data) {
  MyApplication* self = MY_APPLICATION(user_data);
  self->gtk_animation_settings_listening = FALSE;
  disconnect_gtk_animation_settings_signal(self);
  return nullptr;
}

static void send_gtk_window_preferences_event(
    MyApplication* self,
    const BusyMaxGtkWindowPreferences& preferences) {
  if (!self->gtk_window_preferences_listening ||
      self->gtk_window_preferences_event_channel == nullptr) {
    return;
  }
  g_autoptr(FlValue) value =
      gtk_window_preferences_to_fl_value(preferences);
  g_autoptr(GError) error = nullptr;
  if (!fl_event_channel_send(self->gtk_window_preferences_event_channel,
                             value, nullptr, &error)) {
    const gchar* message = error != nullptr ? error->message : "unknown error";
    g_warning("Failed to send GTK window preferences event: %s", message);
  }
}

static FlMethodErrorResponse* gtk_window_preferences_listen_cb(
    FlEventChannel*, FlValue*, gpointer user_data) {
  MyApplication* self = MY_APPLICATION(user_data);
  self->gtk_window_preferences_listening = TRUE;
  self->gtk_window_preferences->Start(
      [self](const BusyMaxGtkWindowPreferences& preferences) {
        send_gtk_window_preferences_event(self, preferences);
      });
  send_gtk_window_preferences_event(
      self, self->gtk_window_preferences->Read());
  return nullptr;
}

static FlMethodErrorResponse* gtk_window_preferences_cancel_cb(
    FlEventChannel*, FlValue*, gpointer user_data) {
  MyApplication* self = MY_APPLICATION(user_data);
  self->gtk_window_preferences_listening = FALSE;
  if (self->gtk_window_preferences != nullptr) {
    self->gtk_window_preferences->Stop();
  }
  return nullptr;
}

static void send_gtk_header_icons_changed_event(MyApplication* self) {
  if (!self->gtk_header_icons_listening ||
      self->gtk_header_icons_changed_event_channel == nullptr ||
      self->gtk_header_icons == nullptr) {
    return;
  }
  g_autoptr(FlValue) event = fl_value_new_map();
  fl_value_set_string_take(
      event, "revision",
      fl_value_new_int(self->gtk_header_icons_revision));
  fl_value_set_string_take(event, "scale",
                           fl_value_new_int(self->gtk_header_icons->scale()));
  g_autoptr(GError) error = nullptr;
  if (!fl_event_channel_send(self->gtk_header_icons_changed_event_channel,
                             event, nullptr, &error)) {
    const gchar* message = error != nullptr ? error->message : "unknown error";
    g_warning("Failed to send GTK header-icon invalidation: %s", message);
  }
}

static FlMethodErrorResponse* gtk_header_icons_listen_cb(
    FlEventChannel*, FlValue*, gpointer user_data) {
  MyApplication* self = MY_APPLICATION(user_data);
  self->gtk_header_icons_listening = TRUE;
  if (self->gtk_header_icons_revision > 0) {
    send_gtk_header_icons_changed_event(self);
  }
  return nullptr;
}

static FlMethodErrorResponse* gtk_header_icons_cancel_cb(
    FlEventChannel*, FlValue*, gpointer user_data) {
  MyApplication* self = MY_APPLICATION(user_data);
  self->gtk_header_icons_listening = FALSE;
  return nullptr;
}

static gboolean parse_gtk_header_icon_request(
    FlValue* request,
    const gchar** key_out,
    std::vector<std::string>* names_out,
    BusyMaxGtkIconDirection* direction_out,
    gboolean* allow_missing_out) {
  if (request == nullptr || fl_value_get_type(request) != FL_VALUE_TYPE_MAP) {
    return FALSE;
  }
  FlValue* key = fl_value_lookup_string(request, "key");
  FlValue* names = fl_value_lookup_string(request, "names");
  FlValue* direction = fl_value_lookup_string(request, "direction");
  FlValue* allow_missing = fl_value_lookup_string(request, "allowMissing");
  if (key == nullptr || fl_value_get_type(key) != FL_VALUE_TYPE_STRING ||
      names == nullptr || fl_value_get_type(names) != FL_VALUE_TYPE_LIST ||
      fl_value_get_length(names) == 0 || direction == nullptr ||
      fl_value_get_type(direction) != FL_VALUE_TYPE_STRING ||
      (allow_missing != nullptr &&
       fl_value_get_type(allow_missing) != FL_VALUE_TYPE_BOOL)) {
    return FALSE;
  }
  names_out->clear();
  for (size_t index = 0; index < fl_value_get_length(names); index++) {
    FlValue* name = fl_value_get_list_value(names, index);
    if (name == nullptr || fl_value_get_type(name) != FL_VALUE_TYPE_STRING) {
      return FALSE;
    }
    names_out->emplace_back(fl_value_get_string(name));
  }
  const gchar* direction_value = fl_value_get_string(direction);
  if (g_strcmp0(direction_value, "ltr") == 0) {
    *direction_out = BusyMaxGtkIconDirection::kLtr;
  } else if (g_strcmp0(direction_value, "rtl") == 0) {
    *direction_out = BusyMaxGtkIconDirection::kRtl;
  } else {
    return FALSE;
  }
  *allow_missing_out =
      allow_missing == nullptr ? FALSE : fl_value_get_bool(allow_missing);
  *key_out = fl_value_get_string(key);
  return TRUE;
}

static FlValue* gtk_header_icon_asset_to_fl_value(
    const BusyMaxGtkHeaderIconAsset& asset) {
  FlValue* value = fl_value_new_map();
  fl_value_set_string_take(
      value, "bytes",
      fl_value_new_uint8_list(asset.png_bytes.data(), asset.png_bytes.size()));
  fl_value_set_string_take(
      value, "resolvedName",
      fl_value_new_string(asset.resolved_name.c_str()));
  fl_value_set_string_take(value, "scale", fl_value_new_int(asset.scale));
  fl_value_set_string_take(value, "pixelWidth",
                           fl_value_new_int(asset.pixel_width));
  fl_value_set_string_take(value, "pixelHeight",
                           fl_value_new_int(asset.pixel_height));
  return value;
}

static void gtk_header_icons_method_call_cb(FlMethodChannel*,
                                            FlMethodCall* method_call,
                                            gpointer user_data) {
  MyApplication* self = MY_APPLICATION(user_data);
  if (g_strcmp0(fl_method_call_get_name(method_call), "loadIcons") != 0) {
    fl_method_call_respond_not_implemented(method_call, nullptr);
    return;
  }
  FlValue* requests = fl_method_call_get_args(method_call);
  if (requests == nullptr ||
      fl_value_get_type(requests) != FL_VALUE_TYPE_LIST) {
    fl_method_call_respond_error(
        method_call, "invalid-arguments",
        "loadIcons requires a list of keyed icon requests.", nullptr,
        nullptr);
    return;
  }

  g_autoptr(FlValue) result = fl_value_new_map();
  for (size_t index = 0; index < fl_value_get_length(requests); index++) {
    const gchar* key = nullptr;
    std::vector<std::string> names;
    BusyMaxGtkIconDirection direction = BusyMaxGtkIconDirection::kLtr;
    gboolean allow_missing = FALSE;
    if (!parse_gtk_header_icon_request(
            fl_value_get_list_value(requests, index), &key, &names,
            &direction, &allow_missing)) {
      fl_method_call_respond_error(
          method_call, "invalid-arguments",
          "Each icon request requires key, non-empty names, ltr/rtl "
          "direction, and an optional boolean allowMissing.",
          nullptr, nullptr);
      return;
    }
    const auto asset = self->gtk_header_icons->Load(
        names, direction, 0, allow_missing);
    if (asset) {
      fl_value_set_string_take(
          result, key, gtk_header_icon_asset_to_fl_value(*asset));
    } else {
      fl_value_set_string_take(result, key, fl_value_new_null());
    }
  }
  fl_method_call_respond_success(method_call, result, nullptr);
}

static void register_gtk_header_icons(MyApplication* self, FlView* view) {
  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  FlBinaryMessenger* messenger =
      fl_engine_get_binary_messenger(fl_view_get_engine(view));
  self->gtk_header_icons_channel = fl_method_channel_new(
      messenger, kGtkHeaderIconsChannel, FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(
      self->gtk_header_icons_channel, gtk_header_icons_method_call_cb, self,
      nullptr);
  self->gtk_header_icons_changed_event_channel = fl_event_channel_new(
      messenger, kGtkHeaderIconsChangedEventChannel, FL_METHOD_CODEC(codec));
  fl_event_channel_set_stream_handlers(
      self->gtk_header_icons_changed_event_channel,
      gtk_header_icons_listen_cb, gtk_header_icons_cancel_cb, self, nullptr);

  self->gtk_header_icons = new BusyMaxGtkHeaderIcons(GTK_WIDGET(view));
  self->gtk_header_icons->Start([self]() {
    self->gtk_header_icons_revision += 1;
    send_gtk_header_icons_changed_event(self);
  });
}

static void register_gtk_settings_channel(MyApplication* self, FlView* view) {
  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  FlBinaryMessenger* messenger =
      fl_engine_get_binary_messenger(fl_view_get_engine(view));
  self->gtk_settings_channel = fl_method_channel_new(
      messenger, kGtkSettingsChannel, FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(
      self->gtk_settings_channel, gtk_settings_method_call_cb, self, nullptr);

  self->first_weekday_preference =
      new BusyMaxLinuxFirstWeekdayPreference();
  self->first_weekday_event_channel = fl_event_channel_new(
      messenger, kFirstWeekdayEventChannel, FL_METHOD_CODEC(codec));
  fl_event_channel_set_stream_handlers(
      self->first_weekday_event_channel, first_weekday_listen_cb,
      first_weekday_cancel_cb, self, nullptr);

  self->gtk_font_settings_event_channel = fl_event_channel_new(
      messenger, kGtkFontSettingsEventChannel, FL_METHOD_CODEC(codec));
  fl_event_channel_set_stream_handlers(
      self->gtk_font_settings_event_channel, gtk_font_settings_listen_cb,
      gtk_font_settings_cancel_cb, self, nullptr);

  self->gtk_theme_colors_event_channel = fl_event_channel_new(
      messenger, kGtkThemeColorsEventChannel, FL_METHOD_CODEC(codec));
  fl_event_channel_set_stream_handlers(
      self->gtk_theme_colors_event_channel, gtk_theme_colors_listen_cb,
      gtk_theme_colors_cancel_cb, self, nullptr);

  self->gtk_animation_settings_event_channel = fl_event_channel_new(
      messenger, kGtkAnimationSettingsEventChannel, FL_METHOD_CODEC(codec));
  fl_event_channel_set_stream_handlers(
      self->gtk_animation_settings_event_channel,
      gtk_animation_settings_listen_cb,
      gtk_animation_settings_cancel_cb, self, nullptr);

  self->gtk_window_preferences_event_channel = fl_event_channel_new(
      messenger, kGtkWindowPreferencesEventChannel, FL_METHOD_CODEC(codec));
  fl_event_channel_set_stream_handlers(
      self->gtk_window_preferences_event_channel,
      gtk_window_preferences_listen_cb,
      gtk_window_preferences_cancel_cb, self, nullptr);
}

static gboolean window_delete_event_cb(GtkWidget* widget,
                                       GdkEvent* event,
                                       gpointer user_data) {
  MyApplication* self = MY_APPLICATION(user_data);
  if (self->hide_on_close) {
    g_debug(
        "BusyMax native hideWindow invocation: source=delete-event "
        "main_window_null=%s",
        self->main_window == nullptr ? "true" : "false");
    gtk_widget_hide(widget);
    return TRUE;
  }
  return FALSE;
}

static void restore_main_window(MyApplication* self) {
  g_debug("BusyMax native showWindow invoked: main_window_null=%s",
          self->main_window == nullptr ? "true" : "false");
  if (self->main_window == nullptr) {
    return;
  }
  gtk_widget_show(GTK_WIDGET(self->main_window));
  gtk_window_deiconify(self->main_window);
  gtk_window_present_with_time(self->main_window, GDK_CURRENT_TIME);
}

static void window_method_call_cb(FlMethodChannel* channel,
                                  FlMethodCall* method_call,
                                  gpointer user_data) {
  MyApplication* self = MY_APPLICATION(user_data);
  const gchar* method = fl_method_call_get_name(method_call);
  FlValue* args = fl_method_call_get_args(method_call);
  if (strcmp(method, "setHideOnClose") == 0) {
    self->hide_on_close =
        args != nullptr && fl_value_get_type(args) == FL_VALUE_TYPE_BOOL
            ? fl_value_get_bool(args)
            : FALSE;
    respond_success(method_call);
  } else if (strcmp(method, "hideWindow") == 0) {
    g_debug("BusyMax native hideWindow invoked: main_window_null=%s",
            self->main_window == nullptr ? "true" : "false");
    if (self->main_window != nullptr) {
      gtk_widget_hide(GTK_WIDGET(self->main_window));
    }
    respond_success(method_call);
  } else if (strcmp(method, "showWindow") == 0) {
    g_debug("BusyMax native showWindow method call received");
    restore_main_window(self);
    respond_success(method_call);
  } else if (strcmp(method, "quitApp") == 0) {
    g_debug("BusyMax native quit invocation: method=quitApp");
    self->hide_on_close = FALSE;
    g_application_quit(G_APPLICATION(self));
    respond_success(method_call);
  } else if (strcmp(method, "isWindowVisible") == 0) {
    respond_bool(
        method_call,
        self->main_window != nullptr &&
            gtk_widget_get_visible(GTK_WIDGET(self->main_window)));
  } else {
    fl_method_call_respond_not_implemented(method_call, nullptr);
  }
}

static void flush_external_calendar_opens(MyApplication* self) {
  if (!self->external_calendar_open_ready ||
      self->external_calendar_open_channel == nullptr ||
      self->pending_external_opens == nullptr) {
    return;
  }
  while (!g_queue_is_empty(self->pending_external_opens)) {
    auto* item = static_cast<PendingExternalOpen*>(
        g_queue_pop_head(self->pending_external_opens));
    g_autoptr(FlValue) args = fl_value_new_map();
    fl_value_set_string_take(args, "kind", fl_value_new_string(item->kind));
    fl_value_set_string_take(args, "value", fl_value_new_string(item->value));
    fl_method_channel_invoke_method(self->external_calendar_open_channel,
                                    "openItem", args, nullptr, nullptr,
                                    nullptr);
    pending_external_open_free(item);
  }
}

static void external_calendar_open_method_call_cb(FlMethodChannel*,
                                                  FlMethodCall* method_call,
                                                  gpointer user_data) {
  auto* self = MY_APPLICATION(user_data);
  const gchar* method = fl_method_call_get_name(method_call);
  if (g_strcmp0(method, "ready") != 0) {
    fl_method_call_respond_not_implemented(method_call, nullptr);
    return;
  }
  self->external_calendar_open_ready = TRUE;
  fl_method_call_respond_success(method_call, nullptr, nullptr);
  flush_external_calendar_opens(self);
}

static void register_external_calendar_open_channel(MyApplication* self,
                                                    FlView* view) {
  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  self->external_calendar_open_channel = fl_method_channel_new(
      fl_engine_get_binary_messenger(fl_view_get_engine(view)),
      kExternalCalendarOpenChannel, FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(
      self->external_calendar_open_channel,
      external_calendar_open_method_call_cb, self, nullptr);
}

static gboolean is_supported_external_uri(const gchar* uri) {
  if (uri == nullptr || uri[0] == '\0') return FALSE;
  g_autofree gchar* scheme = g_uri_parse_scheme(uri);
  if (scheme == nullptr) return FALSE;
  return g_ascii_strcasecmp(scheme, "geo") == 0 ||
         g_ascii_strcasecmp(scheme, "maps") == 0 ||
         g_ascii_strcasecmp(scheme, "http") == 0 ||
         g_ascii_strcasecmp(scheme, "https") == 0;
}

static void external_uri_launch_finished_cb(GObject*, GAsyncResult* result,
                                            gpointer user_data) {
  auto* pending = static_cast<PendingExternalUriLaunch*>(user_data);
  g_autoptr(GError) error = nullptr;
  const gboolean launched =
      g_app_info_launch_default_for_uri_finish(result, &error);
  g_autoptr(FlValue) response = fl_value_new_bool(launched);
  fl_method_call_respond_success(pending->method_call, response, nullptr);
  g_clear_object(&pending->method_call);
  g_free(pending);
}

static void external_uri_launcher_method_call_cb(FlMethodChannel*,
                                                 FlMethodCall* method_call,
                                                 gpointer) {
  const gchar* method = fl_method_call_get_name(method_call);
  if (g_strcmp0(method, "launch") != 0) {
    fl_method_call_respond_not_implemented(method_call, nullptr);
    return;
  }
  FlValue* args = fl_method_call_get_args(method_call);
  if (args == nullptr || fl_value_get_type(args) != FL_VALUE_TYPE_STRING ||
      !is_supported_external_uri(fl_value_get_string(args))) {
    fl_method_call_respond_error(
        method_call, "invalid-arguments",
        "Only generated map URIs and validated HTTP(S) links can be opened.",
        nullptr, nullptr);
    return;
  }

  auto* pending = g_new0(PendingExternalUriLaunch, 1);
  pending->method_call = FL_METHOD_CALL(g_object_ref(method_call));
  g_app_info_launch_default_for_uri_async(
      fl_value_get_string(args), nullptr, nullptr,
      external_uri_launch_finished_cb, pending);
}

static void register_external_uri_launcher_channel(MyApplication* self,
                                                   FlView* view) {
  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  self->external_uri_launcher_channel = fl_method_channel_new(
      fl_engine_get_binary_messenger(fl_view_get_engine(view)),
      kExternalUriLauncherChannel, FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(
      self->external_uri_launcher_channel,
      external_uri_launcher_method_call_cb, self, nullptr);
}

static void queue_external_calendar_open(MyApplication* self,
                                         const gchar* kind,
                                         const gchar* value) {
  if (kind == nullptr || value == nullptr || value[0] == '\0') return;
  auto* item = g_new0(PendingExternalOpen, 1);
  item->kind = g_strdup(kind);
  item->value = g_strdup(value);
  g_queue_push_tail(self->pending_external_opens, item);
  flush_external_calendar_opens(self);
}

static gboolean queue_supported_external_file(MyApplication* self,
                                              GFile* file) {
  g_autofree gchar* uri = g_file_get_uri(file);
  if (uri != nullptr && (g_ascii_strncasecmp(uri, "webcal:", 7) == 0 ||
                         g_ascii_strncasecmp(uri, "webcals:", 8) == 0)) {
    queue_external_calendar_open(self, "webcal", uri);
    return TRUE;
  }
  if (!g_file_is_native(file)) return FALSE;
  g_autofree gchar* path = g_file_get_path(file);
  if (path == nullptr) return FALSE;
  g_autofree gchar* lower = g_ascii_strdown(path, -1);
  if (!g_str_has_suffix(lower, ".ics")) return FALSE;
  queue_external_calendar_open(self, "ics", path);
  return TRUE;
}

static void register_window_channel(MyApplication* self, FlView* view) {
  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  self->window_channel = fl_method_channel_new(
      fl_engine_get_binary_messenger(fl_view_get_engine(view)), kWindowChannel,
      FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(
      self->window_channel, window_method_call_cb, self, nullptr);
}

// Called when first Flutter frame received.
static void first_frame_cb(MyApplication* self, FlView* view) {
  if (!self->start_minimized) {
    gtk_widget_show(gtk_widget_get_toplevel(GTK_WIDGET(view)));
  }
}

// Implements GApplication::activate.
static void my_application_activate(GApplication* application) {
  MyApplication* self = MY_APPLICATION(application);
  if (self->main_window != nullptr) {
    restore_main_window(self);
    return;
  }

  apply_gtk_theme_to_native_surfaces(self);
  refresh_native_surface_css(self);
  GtkWindow* window = GTK_WINDOW(hdy_application_window_new());
  gtk_application_add_window(GTK_APPLICATION(application), window);
  self->main_window = window;
  gtk_widget_set_name(GTK_WIDGET(window), "busymax-window");

  g_autoptr(GdkPixbuf) application_icon = load_application_icon();
  if (application_icon != nullptr) {
    gtk_window_set_default_icon(application_icon);
    gtk_window_set_icon(window, application_icon);
  }
  G_GNUC_BEGIN_IGNORE_DEPRECATIONS
  gtk_window_set_wmclass(window, APPLICATION_ID, APPLICATION_ID);
  G_GNUC_END_IGNORE_DEPRECATIONS
  if (application_icon == nullptr) {
    gtk_window_set_icon_name(window, APPLICATION_ID);
  }
  gtk_window_set_default_size(window, kMainWindowDefaultWidth,
                              kMainWindowDefaultHeight);
  gtk_window_set_title(window, kApplicationDisplayName);
  g_signal_connect(window, "delete-event", G_CALLBACK(window_delete_event_cb),
                   self);

  g_autoptr(FlDartProject) project = fl_dart_project_new();
  fl_dart_project_set_dart_entrypoint_arguments(
      project, self->dart_entrypoint_arguments);

  FlView* view = fl_view_new(project);
  self->flutter_view = GTK_WIDGET(view);
  g_object_add_weak_pointer(
      G_OBJECT(view), reinterpret_cast<gpointer*>(&self->flutter_view));
  set_main_flutter_view_background(self);
  gtk_widget_show(GTK_WIDGET(view));

  gtk_container_add(GTK_CONTAINER(window), GTK_WIDGET(view));

  // Show the window when Flutter renders.
  // Requires the view to be realized so we can start rendering.
  g_signal_connect_swapped(view, "first-frame", G_CALLBACK(first_frame_cb),
                           self);
  gtk_widget_realize(GTK_WIDGET(view));

  fl_register_plugins(FL_PLUGIN_REGISTRY(view));
  self->native_date_time_picker_channel =
      create_native_date_time_picker_channel(view, window);
  self->native_dialog_channel = create_native_dialog_channel(view, window);
  self->native_menu_channel = create_native_menu_channel(view);
  register_external_calendar_open_channel(self, view);
  register_external_uri_launcher_channel(self, view);
  register_window_channel(self, view);
  register_gtk_settings_channel(self, view);
  register_gtk_header_icons(self, view);

  gtk_widget_grab_focus(GTK_WIDGET(view));
}

// Implements GApplication::open.
static void my_application_open(GApplication* application,
                                GFile** files,
                                gint file_count,
                                const gchar*) {
  MyApplication* self = MY_APPLICATION(application);
  gboolean accepted = FALSE;
  for (gint index = 0; index < file_count; index++) {
    accepted = queue_supported_external_file(self, files[index]) || accepted;
  }
  if (!accepted) {
    if (self->main_window == nullptr) {
      g_application_activate(application);
    }
    return;
  }
  self->start_minimized = FALSE;
  if (self->main_window == nullptr) {
    g_application_activate(application);
  } else {
    restore_main_window(self);
  }
}

// Implements GApplication::local_command_line.
static gboolean my_application_local_command_line(GApplication* application,
                                                  gchar*** arguments,
                                                  int* exit_status) {
  MyApplication* self = MY_APPLICATION(application);
  g_clear_pointer(&self->dart_entrypoint_arguments, g_strfreev);
  self->start_minimized = FALSE;
  g_autoptr(GPtrArray) files = g_ptr_array_new_with_free_func(g_object_unref);
  for (gchar** argument = *arguments + 1; *argument != nullptr; argument++) {
    if (g_strcmp0(*argument, "--start-minimized") == 0) {
      self->start_minimized = TRUE;
      continue;
    }
    if ((*argument)[0] == '-') continue;
    g_ptr_array_add(files, g_file_new_for_commandline_arg(*argument));
  }
  self->dart_entrypoint_arguments = g_new0(gchar*, 2);
  if (self->start_minimized) {
    self->dart_entrypoint_arguments[0] = g_strdup("--start-minimized");
  }

  g_autoptr(GError) error = nullptr;
  if (!g_application_register(application, nullptr, &error)) {
    g_warning("Failed to register: %s", error->message);
    *exit_status = 1;
    return TRUE;
  }

  if (files->len > 0) {
    g_application_open(
        application, reinterpret_cast<GFile**>(files->pdata), files->len, "");
  } else {
    g_application_activate(application);
  }
  *exit_status = 0;

  return TRUE;
}

// Implements GApplication::startup.
static void my_application_startup(GApplication* application) {
  G_APPLICATION_CLASS(my_application_parent_class)->startup(application);
  hdy_init();
  connect_gtk_theme_colors_signals(MY_APPLICATION(application));
}

// Implements GApplication::shutdown.
static void my_application_shutdown(GApplication* application) {
  // MyApplication* self = MY_APPLICATION(object);

  // Perform any actions required at application shutdown.

  G_APPLICATION_CLASS(my_application_parent_class)->shutdown(application);
}

// Implements GObject::dispose.
static void my_application_dispose(GObject* object) {
  MyApplication* self = MY_APPLICATION(object);
  disconnect_gtk_theme_colors_signals(self);
  disconnect_gtk_font_settings_signal(self);
  disconnect_gtk_animation_settings_signal(self);
  if (self->gtk_window_preferences != nullptr) {
    self->gtk_window_preferences->Stop();
  }
  if (self->gtk_header_icons != nullptr) {
    self->gtk_header_icons->Stop();
  }
  GdkScreen* screen = gdk_screen_get_default();
  if (screen != nullptr && self->native_surface_css_provider != nullptr) {
    gtk_style_context_remove_provider_for_screen(
        screen, GTK_STYLE_PROVIDER(self->native_surface_css_provider));
  }
  g_clear_object(&self->native_surface_css_provider);
  g_clear_object(&self->native_date_time_picker_channel);
  g_clear_object(&self->native_dialog_channel);
  g_clear_object(&self->native_menu_channel);
  g_clear_object(&self->window_channel);
  g_clear_object(&self->gtk_settings_channel);
  g_clear_object(&self->gtk_header_icons_channel);
  g_clear_object(&self->first_weekday_event_channel);
  g_clear_object(&self->external_calendar_open_channel);
  g_clear_object(&self->external_uri_launcher_channel);
  g_clear_object(&self->gtk_font_settings_event_channel);
  g_clear_object(&self->gtk_theme_colors_event_channel);
  g_clear_object(&self->gtk_animation_settings_event_channel);
  g_clear_object(&self->gtk_window_preferences_event_channel);
  g_clear_object(&self->gtk_header_icons_changed_event_channel);
  self->first_weekday_listening = FALSE;
  delete self->first_weekday_preference;
  self->first_weekday_preference = nullptr;
  delete self->gtk_window_preferences;
  self->gtk_window_preferences = nullptr;
  delete self->gtk_header_icons;
  self->gtk_header_icons = nullptr;
  if (self->flutter_view != nullptr && G_IS_OBJECT(self->flutter_view)) {
    g_object_remove_weak_pointer(
        G_OBJECT(self->flutter_view),
        reinterpret_cast<gpointer*>(&self->flutter_view));
  }
  self->flutter_view = nullptr;
  self->main_window = nullptr;
  g_clear_pointer(&self->native_surface_window_background_color, g_free);
  g_clear_pointer(&self->native_surface_dialog_background_color, g_free);
  g_clear_pointer(&self->native_surface_dialog_outline_color, g_free);
  g_clear_pointer(&self->native_surface_tooltip_background_color, g_free);
  g_clear_pointer(&self->native_surface_tooltip_foreground_color, g_free);
  g_clear_pointer(&self->native_surface_tooltip_border_color, g_free);
  g_clear_pointer(&self->dart_entrypoint_arguments, g_strfreev);
  if (self->pending_external_opens != nullptr) {
    g_queue_free_full(self->pending_external_opens,
                      pending_external_open_free);
    self->pending_external_opens = nullptr;
  }
  G_OBJECT_CLASS(my_application_parent_class)->dispose(object);
}

static void my_application_class_init(MyApplicationClass* klass) {
  G_APPLICATION_CLASS(klass)->activate = my_application_activate;
  G_APPLICATION_CLASS(klass)->open = my_application_open;
  G_APPLICATION_CLASS(klass)->local_command_line =
      my_application_local_command_line;
  G_APPLICATION_CLASS(klass)->startup = my_application_startup;
  G_APPLICATION_CLASS(klass)->shutdown = my_application_shutdown;
  G_OBJECT_CLASS(klass)->dispose = my_application_dispose;
}

static void my_application_init(MyApplication* self) {
  self->start_minimized = FALSE;
  self->native_date_time_picker_channel = nullptr;
  self->native_dialog_channel = nullptr;
  self->native_menu_channel = nullptr;
  self->window_channel = nullptr;
  self->gtk_settings_channel = nullptr;
  self->gtk_header_icons_channel = nullptr;
  self->external_calendar_open_channel = nullptr;
  self->external_uri_launcher_channel = nullptr;
  self->pending_external_opens = g_queue_new();
  self->external_calendar_open_ready = FALSE;
  self->gtk_font_settings_event_channel = nullptr;
  self->gtk_theme_colors_event_channel = nullptr;
  self->gtk_animation_settings_event_channel = nullptr;
  self->gtk_window_preferences_event_channel = nullptr;
  self->gtk_header_icons_changed_event_channel = nullptr;
  self->first_weekday_event_channel = nullptr;
  self->first_weekday_preference = nullptr;
  self->gtk_window_preferences =
      new BusyMaxGtkWindowPreferencesWatcher();
  self->gtk_header_icons = nullptr;
  self->gtk_font_settings_signal_id = 0;
  self->gtk_theme_name_signal_id = 0;
  self->gtk_theme_dark_signal_id = 0;
  self->gtk_animation_settings_signal_id = 0;
  self->gtk_font_settings_listening = FALSE;
  self->gtk_theme_colors_listening = FALSE;
  self->gtk_animation_settings_listening = FALSE;
  self->gtk_window_preferences_listening = FALSE;
  self->gtk_header_icons_listening = FALSE;
  self->gtk_header_icons_revision = 0;
  self->first_weekday_listening = FALSE;
  self->native_surface_css_provider = nullptr;
  self->native_surface_window_background_color =
      g_strdup(kDefaultWindowBackgroundColor);
  self->native_surface_dialog_background_color = nullptr;
  self->native_surface_dialog_outline_color =
      g_strdup(kDefaultDialogOutlineColor);
  self->native_surface_tooltip_background_color = nullptr;
  self->native_surface_tooltip_foreground_color = nullptr;
  self->native_surface_tooltip_border_color = nullptr;
  self->native_surface_tooltip_radius = kDefaultTooltipRadius;
  self->native_surface_tooltip_font_size = kDefaultTooltipFontSize;
  self->native_surface_tooltip_horizontal_padding =
      kDefaultTooltipHorizontalPadding;
  self->native_surface_tooltip_vertical_padding =
      kDefaultTooltipVerticalPadding;
  self->native_surface_tooltip_minimum_height = kDefaultTooltipMinimumHeight;
  self->native_surface_high_contrast = FALSE;
  self->native_surface_theme_received = FALSE;
  self->main_window = nullptr;
  self->flutter_view = nullptr;
  self->hide_on_close = FALSE;
}

MyApplication* my_application_new() {
  g_set_application_name(kApplicationDisplayName);
  g_set_prgname(APPLICATION_ID);

  return MY_APPLICATION(g_object_new(my_application_get_type(),
                                     "application-id", APPLICATION_ID, "flags",
                                     G_APPLICATION_HANDLES_OPEN,
                                     nullptr));
}
