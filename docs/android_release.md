# Android release and signing

Production key material is never tracked. Copy
`android/key.properties.example` to ignored `android/key.properties`, point
`storeFile` at the owner-controlled keystore, and fill its passwords and alias
outside logs and shell history. Do not replace an established upload identity.

Use the [Android setup](android_setup.md) toolchain and the checked-in
Gradle 9.9.4 Wrapper with AGP 9.3.3 and JDK 17. Remove any local
`pubspec_overrides.yaml` and verify the released shared packages with
`flutter pub get --enforce-lockfile` before building.

Explicit test signing selects the Android debug identity even when
`android/key.properties` is present. The isolated QA package flags require
explicit test signing. From a clean checkout without a signing file, run
`bash tool/android/check_test_signing.sh` after locked dependency resolution.
It uses a temporary competing key, checks both QA configurations and verifies
the actual APK and AAB signers against the debug certificate.

The v0.6.0 candidate uses version code `14` in `android/app/build.gradle.kts`.
The universal APK and AAB use 14. Flutter's `--split-per-abi` APK codes are
1014 for armeabi-v7a, 2014 for arm64-v8a and 4014 for x86_64.
Before choosing a subsequent code, check the distribution ledger and ensure it
exceeds every previously distributed code, including ABI offsets from split
APKs. Keep the public version in `pubspec.yaml` consistent with the release.

With real public provider configuration and owner signing present, build both
formats with:

```sh
tool/android/build_release.sh --all
BUNDLETOOL_JAR=/path/to/bundletool-all.jar tool/android/inspect_artifacts.sh
```

The individual release branches are `tool/android/build_release.sh --apk` and
`tool/android/build_release.sh --aab`. Use these separately when the direct
APK signing certificate and Play app-signing certificate differ. Configure the
APK redirect from its direct-distribution certificate. Set the AAB redirect
from the Play app-signing certificate and sign the bundle with the upload key.
Retain the two artifacts and the expected public certificate fingerprints.
To install the already-built APK without
starting a debug session, use the Android SDK platform tool explicitly:

```sh
adb -s DEVICE_ID install -r build/app/outputs/flutter-apk/app-release.apk
```

To launch/install from source with the explicit Android entrypoint, use
`tool/android/run.sh --device DEVICE_ID`. Certificate identity can be inspected
directly with the Build Tools 37 `apksigner verify --verbose --print-certs`
command, or as part of `tool/android/inspect_artifacts.sh`.

Outputs are:

- `build/app/outputs/flutter-apk/app-release.apk`
- `build/app/outputs/bundle/release/app-release.aab`
- `build/android/android-artifact-inspection.txt`

The script selects `lib/main_android.dart`, enables R8/resource shrinking, and
fails if Microsoft public registration or production signing is absent. It
restores hosted packages from pub.dev into a fresh temporary cache with the
lockfile enforced. If compilation or post-build integrity verification fails,
it removes the selected release outputs, including Gradle's APK copy. Restore
the normal development package configuration with `flutter pub get --enforce-lockfile`
before returning to development.

For CI or development only, `--test-signing --allow-unconfigured-providers` produces
an explicitly labeled debug-identity release-mode artifact. That artifact is
not a finished distribution build and its unavailable provider flows are
expected to remain disabled.

`inspect_artifacts.sh` records SHA-256 values, APK certificate identity,
manifest metadata when `apkanalyzer` is available, ABIs, APK 16 KB zip
alignment, and ELF LOAD alignment in both APK and AAB. Set `BUNDLETOOL_JAR` to
an existing official bundletool jar to verify AAB 16 KB alignment metadata,
calendar permissions and the MSAL redirect. The inspector compares the APK
redirect with its verified signing certificate and verifies the AAB upload
signature. Set `BUSYMAX_PLAY_APP_SIGNING_SHA1` to the public Play app-signing
certificate fingerprint for a Play-bound AAB with a different installed
signer. If unset, the inspector expects the same installed identity as the APK.
Set `BUNDLETOOL_JAR` for `tool/android/test_registration_modes.sh` and
`tool/android/verify.sh --build-test-signed` as well. Both run the inspector.
Hosted CI verifies the bundletool download before any of these checks.

Three identities must be tracked separately:

1. Debug/test-signed builds use the Android debug certificate.
2. A locally distributed release APK uses the certificate from
   `android/key.properties`.
3. A Play-installed APK normally uses the Play app-signing certificate; the
   AAB upload certificate may be different.

Register Microsoft MSAL for the certificate that signs the installed
APK. Before release, test a fresh install and upgrade on physical hardware,
then verify cold notification activation and a real calendar/task round trip.
Publishing, Play enrollment, store disclosures, and production key use require
the owner's authorization.

## v0.4.0 local-network acceptance

Keep target API 37 and versionCode 8. Run the
[API 37 permission scenarios](android_setup.md#other-providers-and-android-permissions)
on an isolated installation of the candidate, including independent contacts
and retained-account background requests. Inspect ACCESS_LOCAL_NETWORK and
ACCESS_NETWORK_STATE in the actual APK/AAB, and retain signing identity and
source/hash evidence. Test signing qualifies only that QA identity; it does not
establish production signing or OAuth configuration. Record software/hardware
emulator startup failures separately from test results. An API 35 pass or a
loopback-only workflow cannot close the API 37 local-network gate.

## Calendar Provider acceptance

Inspect both artifacts for READ_CALENDAR, WRITE_CALENDAR, the production package
identity, the correct MSAL redirect and the absence of Google Identity
authorization classes, channels and client IDs. Use one application ID and one
distribution architecture. Repeat on Android without Play services and on
hardware with a disposable synchronized calendar. Record those results separately
from fixtures and distinguish test signing from distribution signing.

Upgrade a seeded profile offline. Verify Google is retired, notifications and
headless work issue no Google requests, and export includes unsent tasks and
events before local removal. Grant read, deny write, reset permissions, resume,
and test permanent denial and recovery. Select a read-only calendar, a writable
calendar and two identically named sources. Verify explicit selection and no
duplicate projections. Exercise timed and all-day creation across a DST change,
series edits, one moved or cancelled occurrence, attendees, an alert, deletion,
offline restart, external edits, disabled sync, account removal and changed IDs.
Compare local results with another calendar app. Reconnect the test adapter
and verify remote delivery separately using a second client. Record outstanding
adapter limitations. No Google Tasks or direct Google OAuth test belongs in
the Android release procedure.

### Run the opt-in Android integration tests

Follow the [isolated QA signing and installation checks](development.md#isolated-android-native-qa).
Use a disposable profile. Verify that the existing test-only package
`io.busystack.busymax.caldavqa` is unused before installation. These flags reuse
the repository's isolated debug test identity. Keep them out of release builds.
Start with no calendar permissions. The worker test requires an empty QA
database and a connection that satisfies WorkManager's network constraint.
It seeds a synthetic Google account with a contact grant and pending event
and task operations. It checks the worker result before opening the foreground
runtime and checking its client guards and notification reconciliation.

```sh
export ORG_GRADLE_PROJECT_busymaxCalDavQa=true
export ORG_GRADLE_PROJECT_busymaxTestSigning=true
target=integration_test/android_device_calendars_test.dart
flutter test "$target" --no-uninstall -d DEVICE_ID --dart-define=BUSYMAX_QA_RETIRED_WORKER=true --dart-define=BUSYMAX_QA_CALENDAR_DENIED=true
```

Use `BUSYMAX_QA_ANDROID_RETIREMENT=true` instead of the worker flag for the
in-memory variant. Grant read access to the isolated QA app for inventory.
Match the full opaque ID to the disposable calendar by its device account
and provider row. A missing ID skips writes. Never choose a calendar by list
position or display name. Grant write access only for the mutation tests.

```sh
flutter test "$target" --no-uninstall -d DEVICE_ID --dart-define=BUSYMAX_QA_LIST_DEVICE_CALENDARS=true
flutter test "$target" --no-uninstall -d DEVICE_ID --dart-define=BUSYMAX_QA_DEVICE_CALENDAR=FULL_BUSYMAX_ID --dart-define=BUSYMAX_QA_DEVICE_SERIES=true
```

For a manual run, use `flutter build apk --debug --no-pub -t "$target"` with the
same defines. Verify the test APK identity before installation. Start the
isolated package's `io.busystack.busymax.MainActivity` and collect only that
process's test output. A process launch alone does not establish test success.

The timed test creates, edits and deletes a uniquely labelled event. Optionally
set `BUSYMAX_QA_CALENDAR_HOLD_SECONDS=240` to allow observation of the edit in
a separate client before cleanup. Check deletion there too. Local writes and
adapter identifiers alone cannot verify server delivery. If interrupted,
inspect the test calendar and remove only the exact test records.

The series flag also exercises UTC all-day dates, weekly New York daylight
saving, and protection of unlinked series. For a linked series, it moves one
occurrence, rejects a second edit from a stale view, cancels another and
checks the remaining instances. Set `BUSYMAX_QA_WAIT_FOR_ADAPTER=true` to
require a linked series within 40 seconds. On an emulator only, an external
fixture may supply the test identifier. Record this as synthetic. Require
the moved and cancelled exceptions marker to count those checks as passed.

For the offline lifecycle test, use a fresh QA database and an isolated AOSP
emulator with two LOCAL calendars under `qa@example.invalid`. Give them the
same display name, internal names `qaSource` and `qaReadOnly`, and owner and
read access respectively. Select the full ID of the first. Build with
`BUSYMAX_QA_DEVICE_LIFECYCLE=true` and the full ID define. Keep this APK and
its storage across three launches.

1. With read and write granted, run offline. Check content observation, repeated
   selection, a single cached event and an empty REST queue.
2. Revoke both permissions. Relaunch and verify the read-only cached event.
3. Stop the test app, append ` external` to the synthetic event title in the
   system provider, restore only read access and relaunch. Verify the external
   change and local account removal. Confirm the system event still exists,
   then clean up the disposable fixture and isolated QA installation.

For the interruption case, repeat the lifecycle test with a fresh fixture
and `BUSYMAX_QA_INTERRUPT_CREATE=true`. At the
`BusyMax QA provider inserted, interrupt now` marker, force-stop only
`io.busystack.busymax.caldavqa` on the selected emulator within 60 seconds.
Relaunch the same APK without clearing storage. Verify the recovered insert
message, a confirmed receipt and exactly one provider event. Continue with
the permission revocation and external edit steps above.

Unset both Gradle environment variables when finished.
