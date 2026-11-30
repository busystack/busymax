#include "my_application.h"

#include <xcb/xcb.h>

namespace {

void ConfigureGtkStartup(char** argv) {
  // Prefer X11 or XWayland before GTK initializes, honoring an explicit override.
  g_setenv("GDK_BACKEND", "x11,wayland", FALSE);

  const char* backends = g_getenv("GDK_BACKEND");
  const bool x11_first =
      backends != nullptr &&
      (g_str_equal(backends, "x11") || g_str_has_prefix(backends, "x11,"));
  if (!x11_first || g_getenv("GDK_RENDERING") != nullptr) {
    return;
  }

  // GTK reads GDK_RENDERING before opening the display. Parse GTK's display
  // option on a copy so its explicit display can override DISPLAY here too.
  g_autofree char* display = nullptr;
  const GOptionEntry entries[] = {
      {"display", 0, G_OPTION_FLAG_IN_MAIN, G_OPTION_ARG_STRING, &display,
       nullptr, nullptr},
      {},
  };
  g_autoptr(GOptionContext) options = g_option_context_new(nullptr);
  g_option_context_set_help_enabled(options, FALSE);
  g_option_context_set_ignore_unknown_options(options, TRUE);
  GOptionGroup* gtk_options = g_option_group_new("gtk", "", "", nullptr, nullptr);
  g_option_group_add_entries(gtk_options, entries);
  g_option_context_add_group(options, gtk_options);
  g_auto(GStrv) arguments = g_strdupv(argv);
  if (!g_option_context_parse_strv(options, &arguments, nullptr)) {
    return;
  }

  xcb_connection_t* connection = xcb_connect(display, nullptr);
  const bool x11_available = xcb_connection_has_error(connection) == 0;
  xcb_disconnect(connection);
  if (x11_available) {
    g_setenv("GDK_RENDERING", "image", FALSE);
  }
}

}  // namespace

int main(int argc, char** argv) {
  ConfigureGtkStartup(argv);
  g_autoptr(MyApplication) app = my_application_new();
  return g_application_run(G_APPLICATION(app), argc, argv);
}
