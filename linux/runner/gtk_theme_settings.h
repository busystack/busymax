#ifndef RUNNER_GTK_THEME_SETTINGS_H_
#define RUNNER_GTK_THEME_SETTINGS_H_

#include <flutter_linux/flutter_linux.h>

FlValue* get_gtk_font_settings();
gboolean get_gtk_animations_enabled();
FlValue* get_gtk_theme_colors();

#endif  // RUNNER_GTK_THEME_SETTINGS_H_
