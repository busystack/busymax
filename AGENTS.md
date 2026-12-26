# Shared package dependencies

- Keep local path overrides for `busystack_contacts`, `busystack_dav`, and
  `busystack_graph` in the ignored `pubspec_overrides.yaml`. Never commit this
  file, local overrides in `pubspec.yaml`, or their resolutions in `pubspec.lock`.
- Production builds must use released versions of all three shared packages.
  Remove temporary overrides and verify resolution against the committed lockfile
  with `flutter pub get --enforce-lockfile`.

See the [shared-package workflow](docs/development.md#shared-package-development-and-releases).
