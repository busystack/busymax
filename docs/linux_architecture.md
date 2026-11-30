# Linux window and rendering ownership

BusyMax uses one Flutter engine and one `FlView` in its main Linux window. The
native runner creates and owns the `HdyApplicationWindow`, while Flutter owns
the visible main application chrome: the header, sidebar, calendar/task
workspace, settings header, and startup header.

The runner defaults `GDK_BACKEND` to `x11,wayland` before GTK initializes, so
GNOME Wayland sessions normally use XWayland. When X11 is first in the list,
the runner checks reachability using GTK's `--display` option or `DISPLAY`.
If the connection succeeds, it defaults `GDK_RENDERING` to `image` to avoid
black frames and missing rounded corners during focus changes. Wayland-first
launches and fallback after an unsuccessful X11 connection use GTK's normal
rendering selection. The runner honors explicit `GDK_BACKEND` and
`GDK_RENDERING` values.

The Snap launcher clears `GDK_BACKEND` after the GNOME command chain so the
runner can apply its default. `GDK_RENDERING` passes through to the runner.
To choose a backend for a confined diagnostic launch, set the override inside
the Snap shell and invoke the runner directly.

```sh
snap run --shell busymax -c 'GDK_BACKEND=wayland exec "$SNAP/busymax"'
```

`LinuxWindowHost` is the Linux-only boundary around the existing router. It
tracks native window state and GTK titlebar preferences and presents only the
configured system-window controls above route dialog barriers. It does not
own page widgets or sidebar geometry. `LinuxPageFrame` is the reusable route
frame. Its leading child is one clipped, full-height allocation containing
both the sidebar header and body; one controller changes that allocation, and
the remaining column receives the actual remaining width.

The GTK runner retains platform responsibilities that do not belong in the
Flutter layout: application identity and lifecycle, close-versus-quit policy,
deferred first-frame presentation, plugin registration, native menus and
pickers, retained native dialogs, external file/URI activation, GTK desktop
settings, and native-surface styling. Native surface styling is independent
of main-header existence. GTK window-decoration layout and titlebar-action
preferences are exposed as settings events, not as per-frame geometry
synchronization.

Windows and Android keep their existing platform-specific application roots
and window-management compositions. Linux-only imports and Yaru window
initialization remain in the Linux entrypoint and Linux application root.
