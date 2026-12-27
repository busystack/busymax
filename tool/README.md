# Maintenance tools

Run these entry points from the repository root. Most detailed procedures live
in the linked development or release guides.

## Shared checks

- `verify_flutter_sdk.dart` verifies an explicitly supplied Flutter executable,
  its bundled Dart executable, and exact expected versions. It invokes only
  version commands and writes a JSON summary to standard output. CI
  workflows call it; see [Development](../docs/development.md).
- `check_platform_boundaries.dart` scans `lib/` and generated plugin
  registrations for forbidden Linux/Windows dependency crossings. It is
  read-only and is part of normal validation.

`check_generated_sources.dart snapshot|verify <file>` compares regeneration
against the reviewed source tree, including intentional uncommitted changes.
Android and Windows local verification use this check; CI also requires checked-in
generated sources. Windows `-Ci -Unconfigured -Stage WindowsCompile` validates
setup with the recommended method unavailable. Official local Linux packaging requires the intended managed Google client from
an external Desktop JSON; original Google credentials and managed Microsoft are optional.
See [desktop OAuth release prerequisites](../docs/desktop_oauth_release_checklist.md).
Android's redirect/signing identity remains required even without the original
Microsoft client. The pinned Gradle 9.4.1 supports JDK 17–26; use an installed
supported runtime without downgrading it.

## Linux and Snap

- `release/build_snap_local.sh --version VERSION --revision SHA --google-oauth FILE_OR_DIRECTORY --local-config config/release.local.json --workspace NEW_DIRECTORY`
  is the supported official local production command. It uses `$HOME/flutter-sdk/bin/flutter`
  by default or an explicit approved `--flutter` path. It isolates the checkout,
  home, temporary files and Pub cache, validates SDK, revisions and configuration,
  runs regression/native checks, builds a fresh bundle, packages with Snapcraft LXD,
  checks a fresh strict installation and writes a candidate manifest/checksum.
  It never installs on the owner's desktop or uploads. The downloaded
  credential file stays outside Git and the Snap. Treat the retained workspace
  and compiled client configuration as private. See [local release](../docs/beta_snap_release.md).
- `release/check_linux_native.sh` shares the existing Linux native checks between
  CI and the local release command.
- `release/verify_snap_runtime.sh SNAP EVIDENCE_JSON` checks a new tagged Ubuntu
  24.04 LXD VM with X11 and Wayland. It retains no OAuth account data and never
  reuses or deletes an unrelated instance.
- `check_desktop_oauth_config.dart [--config FILE]` validates production managed
  Google and any supplied optional Microsoft/original settings without printing values.
- `package_source.py` remains available for explicit deterministic source archive
  production. GitHub Actions no longer uploads source archives or Snap artifacts.

- `install_linux_dev_desktop.sh` installs or removes a BusyMax desktop entry
  and icon in the current user's XDG data directory, then refreshes the desktop
  database when available. The files can take precedence over an installed
  Snap; follow the registration and removal instructions in
  [Development](../docs/development.md).
- `build_install_snap_local.sh` analyzes/tests by default, builds the Linux
  bundle, copies it into an installed or supplied Snap scaffold, creates a
  local package, installs it, and normally launches it. It replaces only its
  marked temporary root and does not purge user data. `--no-run` still
  installs the package. This is a scaffold helper, not the canonical release
  build; see [Snap beta release](../docs/beta_snap_release.md).

### Visual comparison fixtures

The native GTK 3 and GTK 4/libadwaita fixtures require their installed runtimes;
GTK 3 compilation needs development headers, and the libadwaita fixture needs
GJS introspection bindings. Run them alongside the production Flutter button
and header fixtures, keeping generated captures in ignored `build/`:

```bash
mkdir -p build/linux/visual-review
g++ tool/linux/native_button_reference.cc \
  -o build/linux/visual-review/native_button_reference \
  $(pkg-config --cflags --libs gtk+-3.0)
build/linux/visual-review/native_button_reference build/linux/visual-review/gtk-buttons.png
gjs tool/linux/native_libadwaita_button_reference.js build/linux/visual-review/libadwaita-buttons.png
flutter run -d linux -t tool/linux_button_comparison.dart \
  --dart-define=BUSYMAX_BUTTON_SCREENSHOT=build/linux/visual-review/flutter-buttons.png
flutter run -d linux -t tool/linux_header_comparison.dart \
  --dart-define=BUSYMAX_HEADER_SCREENSHOT=build/linux/visual-review/flutter-header.png
flutter test test/app/busymax_button_visual_test.dart
```

Compare theme, font, accent, scale, hover/pressed states, and keyboard-focus
outlines before deliberately updating
[`test/app/goldens/linux_buttons_reviewed.png`](../test/app/goldens/linux_buttons_reviewed.png).
The [button fixture](linux_button_comparison.dart) is also imported by the
[visual regression test](../test/app/busymax_button_visual_test.dart).

## Generated assets and API references

- `generate_windows_assets.dart` rewrites the committed Windows runner icon,
  tray icons, and four unqualified MSIX PNGs from
  `assets/branding/busymax-logo.png`. Review every generated image before
  committing it; see [Windows packaging](../docs/windows_packaging.md).
- `google_tasks_discovery/fetch_tasks_discovery.dart` makes a network request
  to Google's Tasks v1 discovery endpoint, rewrites the cached discovery JSON,
  and rewrites the checked-in discovery revision constant. It warns when the
  fetched revision differs from the locked revision. Run it only as a
  deliberate API-surface maintenance task, not as a build prerequisite.

## Windows build, signing, and validation

- `windows/check_prerequisites.ps1` verifies the pinned Flutter/bundled Dart
  pair, Visual Studio x64 C++ tools, Windows SDK, and optional Windows 11/WACK
  requirements. It returns structured environment information.
- `windows/build_release.ps1` is the main source-validation, Windows build,
  native-test, staging, MakeAppx packaging, and exact-artifact inspection
  workflow. It creates or replaces managed output under `build\windows`; see
  [Windows packaging](../docs/windows_packaging.md).
- `windows/create_test_certificate.ps1` creates an ignored local certificate
  and PFX/CER files. `windows/install_test_package.ps1` imports and trusts the
  certificate for the current user, signs a copy of the MSIX, and installs it.
  Both print cleanup commands and are only for installed-package testing.
- `windows/run_wack.ps1` resets and runs the Windows App Certification Kit for
  an exact package, then writes the XML report and parsed JSON summary. Warning
  dispositions are mandatory when WACK reports warnings.

The full Windows procedure and evidence requirements are in
[Windows packaging](../docs/windows_packaging.md) and the
[Windows release checklist](../docs/windows_release_checklist.md). Supporting
PowerShell modules and validators under `tool/windows/` are implementation
details of these entry points.

Repository checks: `python3 tool/check_repository_hygiene.py` checks tracked
artifacts, private key material and workstation paths in all tracked UTF-8 text
files. NUL-containing and non-UTF-8 binary resources are not decoded. Exact
synthetic path exceptions are documented in the checker. CI also runs the official
Gitleaks image pinned by digest against reachable history; `.gitleaks.toml` retains upstream
rules with narrow checksum, public-curve and synthetic-ID exceptions. Locally,
run `gitleaks git --log-opts=--all --redact --config .gitleaks.toml` and scan a
tracked-source export with `gitleaks dir` before release. Removing source values
does not remove published history. Review and rotate any exposed credential
before considering a separately approved history rewrite.
