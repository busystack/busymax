#include "gtk_theme_settings.h"

#include <pango/pango.h>

#include <cmath>
#include <cstdio>
#include <cstring>

#include "gtk_search_entry_theme.h"

static FlValue* parse_gtk_font_name(const gchar* font_name) {
  if (font_name == nullptr) {
    return fl_value_new_null();
  }

  PangoFontDescription* desc = pango_font_description_from_string(font_name);
  if (desc == nullptr) {
    return fl_value_new_null();
  }

  const gchar* family = pango_font_description_get_family(desc);
  const gint size = pango_font_description_get_size(desc);
  const double point_size =
      size > 0 ? static_cast<double>(size) / PANGO_SCALE : 0.0;

  FlValue* result = fl_value_new_map();
  fl_value_set_string_take(
      result, "family",
      fl_value_new_string(family != nullptr ? family : ""));
  fl_value_set_string_take(result, "size", fl_value_new_float(point_size));

  pango_font_description_free(desc);
  return result;
}

FlValue* get_gtk_font_settings() {
  GtkSettings* settings = gtk_settings_get_default();
  if (settings == nullptr) {
    return fl_value_new_null();
  }

  gchar* font_name = nullptr;
  g_object_get(settings, "gtk-font-name", &font_name, nullptr);
  FlValue* result = parse_gtk_font_name(font_name);
  g_free(font_name);
  return result;
}

gboolean get_gtk_animations_enabled() {
  GtkSettings* settings = gtk_settings_get_default();
  gboolean enabled = TRUE;
  if (settings != nullptr) {
    g_object_get(settings, "gtk-enable-animations", &enabled, nullptr);
  }
  return enabled;
}

static guint color_channel(double value) {
  if (value <= 0) {
    return 0;
  }
  if (value >= 1) {
    return 255;
  }
  return static_cast<guint>(value * 255.0 + 0.5);
}

static gboolean color_is_visible(const GdkRGBA* color) {
  return color != nullptr && color->alpha > 0.01;
}

static gchar* rgba_to_hex(const GdkRGBA* color) {
  const guint red = color_channel(color->red);
  const guint green = color_channel(color->green);
  const guint blue = color_channel(color->blue);
  const guint alpha = color_channel(color->alpha);
  if (alpha < 255) {
    return g_strdup_printf("#%02X%02X%02X%02X", alpha, red, green, blue);
  }
  return g_strdup_printf("#%02X%02X%02X", red, green, blue);
}

static void set_theme_color(FlValue* result,
                            const gchar* key,
                            const GdkRGBA* color) {
  if (!color_is_visible(color)) {
    return;
  }
  g_autofree gchar* hex = rgba_to_hex(color);
  fl_value_set_string_take(result, key, fl_value_new_string(hex));
}

static void set_search_entry_color(FlValue* result,
                                   const gchar* key,
                                   const GdkRGBA* color) {
  g_autofree gchar* hex = rgba_to_hex(color);
  fl_value_set_string_take(result, key, fl_value_new_string(hex));
}

static FlValue* gtk_search_entry_state_to_fl_value(
    const BusyMaxGtkSearchEntryState& state) {
  FlValue* result = fl_value_new_map();
  set_search_entry_color(result, "background", &state.background);
  set_search_entry_color(result, "foreground", &state.foreground);
  set_search_entry_color(result, "borderColor", &state.border_color);
  set_search_entry_color(result, "primaryIconForeground",
                         &state.primary_icon_foreground);
  set_search_entry_color(result, "primaryIconForegroundRtl",
                         &state.primary_icon_foreground_rtl);
  set_search_entry_color(result, "secondaryIconForeground",
                         &state.secondary_icon_foreground);
  set_search_entry_color(result, "secondaryIconForegroundRtl",
                         &state.secondary_icon_foreground_rtl);
  fl_value_set_string_take(result, "borderTop",
                           fl_value_new_int(state.border_width.top));
  fl_value_set_string_take(result, "borderRight",
                           fl_value_new_int(state.border_width.right));
  fl_value_set_string_take(result, "borderBottom",
                           fl_value_new_int(state.border_width.bottom));
  fl_value_set_string_take(result, "borderLeft",
                           fl_value_new_int(state.border_width.left));
  fl_value_set_string_take(result, "radius",
                           fl_value_new_int(state.border_radius));
  fl_value_set_string_take(result, "hasInnerFocus",
                           fl_value_new_bool(state.has_inner_focus));
  set_search_entry_color(result, "innerFocusColor",
                         &state.inner_focus_color);
  fl_value_set_string_take(result, "innerFocusWidth",
                           fl_value_new_int(state.inner_focus_width));
  return result;
}

static FlValue* gtk_search_entry_theme_to_fl_value(
    const BusyMaxGtkSearchEntryTheme& theme) {
  FlValue* result = fl_value_new_map();
  fl_value_set_string_take(
      result, "normal", gtk_search_entry_state_to_fl_value(theme.normal));
  fl_value_set_string_take(
      result, "focused", gtk_search_entry_state_to_fl_value(theme.focused));
  fl_value_set_string_take(
      result, "backdrop", gtk_search_entry_state_to_fl_value(theme.backdrop));
  fl_value_set_string_take(
      result, "backdropFocused",
      gtk_search_entry_state_to_fl_value(theme.backdrop_focused));
  return result;
}

static gboolean lookup_context_color(GtkStyleContext* context,
                                     const gchar* name,
                                     GdkRGBA* color) {
  if (context == nullptr || name == nullptr || color == nullptr) {
    return FALSE;
  }
  if (!gtk_style_context_lookup_color(context, name, color)) {
    return FALSE;
  }
  return color_is_visible(color);
}

static gboolean sample_widget_background(GtkWidget* widget,
                                         const gchar* style_class,
                                         GtkStateFlags state,
                                         GdkRGBA* color) {
  if (widget == nullptr || color == nullptr) {
    return FALSE;
  }
  GtkStyleContext* context = gtk_widget_get_style_context(widget);
  if (context == nullptr) {
    return FALSE;
  }
  if (style_class != nullptr) {
    gtk_style_context_add_class(context, style_class);
  }
  gtk_style_context_set_state(context, state);
  GValue value = G_VALUE_INIT;
  gtk_style_context_get_property(context, "background-color", state, &value);
  const GdkRGBA* background =
      static_cast<const GdkRGBA*>(g_value_get_boxed(&value));
  if (background != nullptr) {
    *color = *background;
  }
  g_value_unset(&value);
  return color_is_visible(color);
}

static gboolean sample_widget_color(GtkWidget* widget,
                                    const gchar* style_class,
                                    GtkStateFlags state,
                                    GdkRGBA* color) {
  if (widget == nullptr || color == nullptr) {
    return FALSE;
  }
  GtkStyleContext* context = gtk_widget_get_style_context(widget);
  if (context == nullptr) {
    return FALSE;
  }
  if (style_class != nullptr) {
    gtk_style_context_add_class(context, style_class);
  }
  gtk_style_context_set_state(context, state);
  gtk_style_context_get_color(context, state, color);
  return color_is_visible(color);
}

static gboolean sample_widget_color_with_opacity(
    GtkWidget* widget,
    const gchar* style_class,
    GtkStateFlags state,
    GdkRGBA* color) {
  if (!sample_widget_color(widget, style_class, state, color)) {
    return FALSE;
  }
  GtkStyleContext* context = gtk_widget_get_style_context(widget);
  gdouble opacity = 1.0;
  gtk_style_context_get(context, state, "opacity", &opacity, nullptr);
  if (!std::isfinite(opacity)) {
    opacity = 1.0;
  }
  color->alpha *= CLAMP(opacity, 0.0, 1.0);
  return color_is_visible(color);
}

static const gchar* brightness_for_color(const GdkRGBA* color) {
  if (color == nullptr) {
    return "light";
  }
  const double luminance =
      (0.2126 * color->red) + (0.7152 * color->green) +
      (0.0722 * color->blue);
  return luminance < 0.5 ? "dark" : "light";
}

FlValue* get_gtk_theme_colors() {
  GtkWidget* window = gtk_window_new(GTK_WINDOW_TOPLEVEL);
  GtkWidget* control = gtk_button_new();
  GtkWidget* separator = gtk_separator_new(GTK_ORIENTATION_HORIZONTAL);
  GtkWidget* dim_label = gtk_label_new(nullptr);

  GdkRGBA window_color = {0, 0, 0, 0};
  GdkRGBA view_color = {0, 0, 0, 0};
  GdkRGBA sidebar_color = {0, 0, 0, 0};
  GdkRGBA secondary_sidebar_color = {0, 0, 0, 0};
  GdkRGBA header_color = {0, 0, 0, 0};
  GdkRGBA card_color = {0, 0, 0, 0};
  GdkRGBA dialog_color = {0, 0, 0, 0};
  GdkRGBA popover_color = {0, 0, 0, 0};
  GdkRGBA control_color = {0, 0, 0, 0};
  GdkRGBA control_hover_color = {0, 0, 0, 0};
  GdkRGBA control_active_color = {0, 0, 0, 0};
  GdkRGBA accent_color = {0, 0, 0, 0};
  GdkRGBA accent_foreground_color = {0, 0, 0, 0};
  GdkRGBA foreground_color = {0, 0, 0, 0};
  GdkRGBA muted_foreground_color = {0, 0, 0, 0};
  GdkRGBA border_color = {0, 0, 0, 0};
  GdkRGBA divider_color = {0, 0, 0, 0};
  GdkRGBA card_shade_color = {0, 0, 0, 0};
  GdkRGBA floating_border_color = {0, 0, 0, 0};
  GdkRGBA sidebar_border_color = {0, 0, 0, 0};
  GdkRGBA shade_color = {0, 0, 0, 0};

  GtkStyleContext* window_context = gtk_widget_get_style_context(window);
  gtk_style_context_add_class(window_context, GTK_STYLE_CLASS_BACKGROUND);
  lookup_context_color(window_context, "window_bg_color", &window_color) ||
      lookup_context_color(window_context, "theme_bg_color", &window_color) ||
      sample_widget_background(window, GTK_STYLE_CLASS_BACKGROUND,
                               GTK_STATE_FLAG_NORMAL, &window_color);
  // Publish only the explicit modern view role. GTK 3's theme_base_color and
  // computed .view background describe editable/list content (normally pure
  // white), not the application workspace. When the named role is absent,
  // Dart keeps its semantic view fallback; application workspaces choose the
  // native window role explicitly.
  lookup_context_color(window_context, "view_bg_color", &view_color);
  lookup_context_color(window_context, "window_fg_color", &foreground_color) ||
      lookup_context_color(window_context, "theme_fg_color",
                           &foreground_color) ||
      sample_widget_color(window, GTK_STYLE_CLASS_BACKGROUND,
                          GTK_STATE_FLAG_NORMAL, &foreground_color);
  sample_widget_color_with_opacity(
      dim_label, GTK_STYLE_CLASS_DIM_LABEL, GTK_STATE_FLAG_NORMAL,
      &muted_foreground_color);
  lookup_context_color(window_context, "borders", &border_color);
  lookup_context_color(window_context, "sidebar_border_color",
                       &sidebar_border_color);
  // `shade_color` is the semantic modal/floating shade. `wm_shadow` is a
  // substantially stronger window-decoration shadow in GTK 3 Yaru and must
  // not be exported under this role. If the theme does not publish the modern
  // name, Dart supplies the matching brightness-aware semantic fallback.
  lookup_context_color(window_context, "shade_color", &shade_color);
  lookup_context_color(window_context, "accent_bg_color", &accent_color) ||
      lookup_context_color(window_context, "theme_selected_bg_color",
                           &accent_color);
  lookup_context_color(window_context, "accent_fg_color",
                       &accent_foreground_color) ||
      lookup_context_color(window_context, "theme_selected_fg_color",
                           &accent_foreground_color);

  // Optional modern surface roles must remain semantic. A classic GTK 3
  // widget-class sample is valid for that widget, but it is not equivalent to
  // Yaru/libadwaita's modern sidebar, card, dialog, or popover role. Omit a
  // role when the theme does not publish its named color so Dart can use the
  // matching modern fallback instead of mislabelling a legacy sample.
  lookup_context_color(window_context, "sidebar_bg_color", &sidebar_color);
  lookup_context_color(window_context, "secondary_sidebar_bg_color",
                       &secondary_sidebar_color);
  if (!color_is_visible(&secondary_sidebar_color) &&
      color_is_visible(&sidebar_color)) {
    secondary_sidebar_color = sidebar_color;
  }
  lookup_context_color(window_context, "headerbar_bg_color", &header_color);
  lookup_context_color(window_context, "card_bg_color", &card_color);
  lookup_context_color(window_context, "card_shade_color", &card_shade_color);
  lookup_context_color(window_context, "dialog_bg_color", &dialog_color);
  lookup_context_color(window_context, "popover_bg_color", &popover_color);
  // Only publish a named floating-surface role. Sampling GTK 3's computed
  // popover border here imports its legacy light rim into the Flutter GTK 4
  // palette, where modern Yaru uses a recessed edge instead.
  lookup_context_color(window_context, "popover_border_color",
                       &floating_border_color) ||
      lookup_context_color(window_context, "floating_border_color",
                           &floating_border_color);
  sample_widget_background(separator, GTK_STYLE_CLASS_SEPARATOR,
                           GTK_STATE_FLAG_NORMAL, &divider_color);

  sample_widget_background(control, nullptr, GTK_STATE_FLAG_NORMAL,
                           &control_color);
  sample_widget_background(control, nullptr, GTK_STATE_FLAG_PRELIGHT,
                           &control_hover_color);
  sample_widget_background(control, nullptr, GTK_STATE_FLAG_ACTIVE,
                           &control_active_color);

  FlValue* result = fl_value_new_map();
  fl_value_set_string_take(
      result, "brightness",
      fl_value_new_string(brightness_for_color(&window_color)));
  set_theme_color(result, "window", &window_color);
  set_theme_color(result, "view", &view_color);
  set_theme_color(result, "sidebar", &sidebar_color);
  set_theme_color(result, "secondarySidebar", &secondary_sidebar_color);
  set_theme_color(result, "headerbar", &header_color);
  set_theme_color(result, "card", &card_color);
  set_theme_color(result, "dialog", &dialog_color);
  set_theme_color(result, "popover", &popover_color);
  set_theme_color(result, "control", &control_color);
  set_theme_color(result, "controlHover", &control_hover_color);
  set_theme_color(result, "controlActive", &control_active_color);
  set_theme_color(result, "accent", &accent_color);
  set_theme_color(result, "accentForeground", &accent_foreground_color);
  set_theme_color(result, "activeToggle", &control_active_color);
  set_theme_color(result, "foreground", &foreground_color);
  set_theme_color(result, "mutedForeground", &muted_foreground_color);
  set_theme_color(result, "border", &border_color);
  set_theme_color(result, "divider", &divider_color);
  set_theme_color(result, "cardShade", &card_shade_color);
  set_theme_color(result, "floatingBorder", &floating_border_color);
  set_theme_color(result, "sidebarBorder", &sidebar_border_color);
  set_theme_color(result, "shade", &shade_color);
  BusyMaxGtkSearchEntryTheme search_entry_theme = {};
  if (busymax_sample_gtk_search_entry_theme(&search_entry_theme)) {
    fl_value_set_string_take(
        result, "searchEntry",
        gtk_search_entry_theme_to_fl_value(search_entry_theme));
  }

  gtk_widget_destroy(dim_label);
  gtk_widget_destroy(separator);
  gtk_widget_destroy(control);
  gtk_widget_destroy(window);
  return result;
}
