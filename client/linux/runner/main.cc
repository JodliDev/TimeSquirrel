#include "my_application.h"

#include <gtk/gtk.h>

int main(int argc, char** argv) {
  // TODO: Use native Wayland again once it lets apps position windows and keep
  // them on top, and GTK and Flutter support it (see the protocols
  // xdg-session-management, xx-zones and xx-pip).
  // Until then, XWayland is preferred for the floating window. The downside is
  // that the app can be blurry with fractional scaling. Falls back to Wayland if
  // XWayland is not available. Has to be called before GTK is initialized.
  gdk_set_allowed_backends("x11,wayland");

  g_autoptr(MyApplication) app = my_application_new();
  return g_application_run(G_APPLICATION(app), argc, argv);
}
