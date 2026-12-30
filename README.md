# BusyMax

[![Install BusyMax from the Snap Store](https://snapcraft.io/busymax/badge.svg)](https://snapcraft.io/busymax)

An open-source calendar and task manager for Linux, Windows, and Android.

The project is in beta. Linux releases are available through
the [Snap Store](https://snapcraft.io/busymax). Windows and Android can be built from source.

<p align="center">
  <img src="docs/screenshots/main_window_month.png"
       alt="BusyMax month view on Linux"
       width="900">
</p>

## Providers

BusyMax supports the following calendar and task services:

- **Nextcloud Calendar and Tasks** — Dedicated integration with browser-based
  authentication. [Setup](docs/nextcloud_setup.md).
- **CalDAV** — Standards-based integration with compatible calendar and task servers, tested with
  Radicale and
  Baïkal. [Setup](docs/caldav_setup.md) · [Interoperability qualification](docs/caldav_qualification.md).
- **Google Calendar and Google Tasks** on Linux and Windows with imported Desktop OAuth credentials.
- **Device calendars** on Android for selected system calendars, including those supplied by Google, Exchange, DAV and local providers. Android has no Google Tasks sync.
- **Microsoft Outlook Calendar and Microsoft To Do**.
- **Apple iCloud Calendar** — Apple Reminders is not supported. [Setup](docs/apple_icloud_setup.md).
- **WebCal** — Read-only calendar subscriptions.

Nextcloud and generic CalDAV are separate integrations. Available operations, task fields, and
editing permissions depend on the provider and collection capabilities.

See the [provider support matrix](docs/provider_support_matrix.md) for supported operations and
limitations.

Follow [Google setup](docs/google_setup.md) for Personal, Internal or eligible
External projects. [Android setup](docs/android_setup.md#device-calendars) describes
calendar permissions and recovery of retired accounts. Microsoft retains its
[existing registration options](docs/microsoft_setup.md).

## Features

- **Calendars:** Multiple calendars, day, week, month, year and agenda views, search and filtering.
- **Events:** Recurrence, exceptions, time zones, all-day events, alarms, attendees and availability checking.
- **Tasks:** Task lists, subtasks, priorities, start and due dates, recurring tasks, completion status and progress tracking.
- **Reminders:** System notifications, snooze, dismiss, quiet hours and optional daily task summaries.
- **Synchronization:** Local caching, offline access, queued changes and conflict handling.
- **Management:** Calendar and task-list administration, sharing, and iCalendar import/export.

Capabilities and editing permissions vary by provider. See the [provider support matrix](docs/provider_support_matrix.md).

<table>
  <tr>
    <td><img src="docs/screenshots/main_window_new_task.png" alt="BusyMax task editor on Linux"><br><sub>Task editor</sub></td>
    <td><img src="docs/screenshots/main_window_edit_event.png" alt="BusyMax event editor on Linux"><br><sub>Event editor</sub></td>
  </tr>
</table>

## Views

BusyMax provides day, week, month, year, and agenda views with calendar events and tasks.

Open **Journals** from the Linux or Android workspace menu or from the
Windows navigation pane. Choose a discovered source, or create a journal
collection on a connected CalDAV account. Search includes every description
block. The date filter can show dated entries, undated entries, or both.

A journal can use a calendar date, floating wall time, UTC, a named time
zone, or no date. Edit its title, status and description blocks separately.
Each block can carry its own language and alternate representation URI.
You can attach web links or files, save inline attachments and export an
entry as an iCalendar file. The workspace previews each journal import and
keeps failed entries available for review. Local saves remain visible while
uploads are pending. Use **Journal details** for recurring dates, properties
and nested components. The workspace opens journal links when BusyMax can
identify the target in its local sources.

Close an editor to resume its draft later. If the saved entry changes while
you are editing, you can inspect the draft or export it as JSON alongside the
saved iCalendar entry. The provider and native qualification record lists
the scenarios exercised and the five representations that stock Nextcloud
35.0.3 rejects.
[Journal qualification](test/interop/caldav/README.md#journal-candidate-qualification)

<table>
  <tr>
    <td><img src="docs/screenshots/main_window_week.png" alt="BusyMax week view on Linux"><br><sub>Week view</sub></td>
    <td><img src="docs/screenshots/main_window_day.png" alt="BusyMax day view on Linux"><br><sub>Day view</sub></td>
  </tr>
  <tr>
    <td><img src="docs/screenshots/main_window_agenda.png" alt="BusyMax agenda view on Linux"><br><sub>Agenda view</sub></td>
    <td><img src="docs/screenshots/main_window_year.png" alt="BusyMax year view on Linux"><br><sub>Year view</sub></td>
  </tr>
</table>

## Build from source

BusyMax requires Flutter **3.50.4** and its bundled Dart **3.14.4** SDK.
On Windows, complete the [Windows development setup](docs/development.md#windows-development)
before running `flutter pub get`.

The project also depends on three separately maintained repositories:

- [busystack_contacts](https://github.com/busystack/busystack_contacts)
- [busystack_dav](https://github.com/busystack/busystack_dav)
- [busystack_graph](https://github.com/busystack/busystack_graph)

Pub resolves their versioned Git releases using the exact commits in `pubspec.lock`.
See the [shared-package development and release workflow](docs/development.md#shared-package-development-and-releases)
for working on these packages alongside BusyMax and updating them for a release.

From the repository root:

```sh
flutter pub get --enforce-lockfile
flutter gen-l10n
dart run build_runner build --force-jit
```

### Linux

Install the native build dependencies listed in the [development guide](docs/development.md), then
run:

```sh
flutter config --enable-linux-desktop
flutter run -d linux -t lib/main_linux.dart
```

### Windows

Windows development requires Windows 11 24H2 or newer, Visual Studio 2022 with the Desktop
development with C++ workload, and Windows SDK 10.0.26100.0 or newer.

From PowerShell:

```sh
flutter config --enable-windows-desktop
.\tool\windows\check_prerequisites.ps1
flutter run -d windows -t lib/main_windows.dart
```

Provider authentication may require additional build configuration. Native notification testing
requires package identity.

See [Windows packaging guide](docs/windows_packaging.md)
and [Windows development guide](docs/development.md).

### Android

Android requires JDK 17, SDK platform 37 and Build Tools 37.0.0. The minimum
API level is 24. The repository's Gradle 9.5.0 Wrapper runs Android Gradle
Plugin 9.3.1 with the modern DSL and built-in Kotlin. Follow
[Android setup](docs/android_setup.md) to select JDK 17 for Flutter and Android Studio.

```sh
tool/android/check_prerequisites.sh
cp android/busymax.android.properties.example android/busymax.android.properties
tool/android/run.sh --device DEVICE_ID
```

Configure the required provider registrations in android/busymax.android.properties before testing
their authentication flows.

See [Android setup](docs/android_setup.md) and [Android release](docs/android_release.md).

## Documentation

**Usage and configuration**

- [Provider support matrix](docs/provider_support_matrix.md)
- [Privacy and data handling](docs/privacy_data_map.md)
- [Notifications and recovery](docs/notifications.md)

**Development and maintenance**

- [Development and testing](docs/development.md)
- [iCalendar and DAV data model](docs/icalendar_data_model.md)
- [Linux architecture](docs/linux_architecture.md)
- [Windows architecture](docs/windows_architecture.md)
- [Build and maintenance tools](tool/README.md)
- [Third-party dependencies](third_party/README.md)

Additional platform, provider, and release documentation is available in [`docs/`](docs/).

## Support and feedback

Report bugs and request features
through [GitHub Issues](https://github.com/busystack/busymax/issues).

The application also provides an in-app feedback option.
See [Privacy and data handling](docs/privacy_data_map.md) for information about submitted
diagnostics.

## License

BusyMax is licensed under the [Apache License 2.0](LICENSE). See [NOTICE](NOTICE) for attribution
and trademark information.
