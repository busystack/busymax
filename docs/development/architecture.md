# Shared architecture

The Linux, Windows, and Android clients share storage, synchronization, and
most editor workflows. The platform views choose controls, navigation, file
pickers, and where to display errors.

## Where to change behavior

| Responsibility | Owner under `lib/src` | Invariant |
| --- | --- | --- |
| Application wiring | `app/providers/` | Modules import their dependencies directly. `app/app_bootstrap.dart` re-exports the same provider instances for app roots and overrides. |
| Account task lists | `app/providers/schedule_providers.dart` | The sidebar, task editors, settings, and combined schedule share a Drift stream per account. The query tracks list rows and DAV selection. |
| Schedule projection | `schedule/schedule_projection.dart` | Filtering, grouping, and hierarchy do not depend on Flutter UI. Labels and colors belong to `ui/common/schedule/schedule_item_style.dart`. |
| Agenda pages | `schedule/schedule_task_queries.dart` | Select eligible Google and Microsoft roots before applying page limits. Load children under their parents and retain orphans and cycles. Merge date-only rows and Microsoft instants in local display order. Use provider conversion for named zones and native DAV dates. |
| Schedule task writes | `schedule/schedule_task_mutations.dart` | Android, Linux, and Windows use the same completion and deletion commands. Each schedule has its own pending writes and animation state. |
| Event moves | `features/calendar/application/event_edit_move.dart` | Resolve both calendars by account and source ID before applying the shared move policy. Each platform presents its own confirmation. |
| Windows task fields | `ui/windows/windows_task_editor_fields.dart` | Creation and details share date and time controls, alarm labels, reminder validation, and discard confirmation. |
| Guest availability | `features/calendar/application/guest_availability_provider.dart` | Query identity includes the account, draft, provider, collection, and time zone. A refresh detaches the previous response. |
| Event attachments | `features/schedule/presentation/event_attachment_dialog_state.dart` | A dialog serializes actions and displays current links. Its upload coordinator outlives the dialog. Platform adapters own prompts and file access. |
| Journal editing | `journal/journal_edit.dart` and `journal/journal_editor_transactions.dart` | Compare the expected draft, mutate the resource, and remove the draft in a single transaction. Patches preserve untouched properties. |
| Linux settings | `features/settings/presentation/` | The screen owns navigation, scroll position, and focus. The connection controller owns sign-in, reconnect, and shared calendar consent. |

When an Android worker writes through a separate database connection,
`android/android_app.dart` notifies the foreground connection of affected
tables. A new stream that must reflect background work needs corresponding
table notifications.

## Calendar replay

Within `features/sync/`, `CalendarPendingOpsReplayer` selects due operations,
respects dependencies and cooldowns, and handles the outcome of each attempt.
Task and calendar replay share the retry calculation in
`pending_replay_retry.dart`. A server delay is a lower bound.

* `CalendarCollectionReplay` checks permissions and updates calendar identities.
  A successful creation replaces temporary references and acknowledges the
  creation in the same transaction.
* `CalendarEventReplay` performs provider calls and checks for conflicting
  edits. `calendar_event_replay_codec.dart` maps requests and compares
  provider fields. Persisted replay metadata is excluded from conflict checks.
* `CalendarSeriesReplay` computes recurrence changes without I/O.
  `CalendarExceptionReplay` snapshots exceptions and resumes their restoration.
* `CalendarEventReplayStore` writes progress, identities, and dependent edits.
  Provider calls stay outside local database transactions.

Keep existing queued payloads readable when changing the codec. Exercise both
Google and Microsoft replay tests, including interrupted writes, before
changing any persisted key.

## Editor and account lifetimes

* **Linux schedule.** `ScheduleTaskRouteController` owns the task subscription
  and coordinates route changes with unsaved edits. The workspace provides
  the prompt, navigation, and animation. A route change invalidates pending
  lookups immediately. Reopening an editor invalidates its pending dismissal.
  Only the route subscription handles a missing deep-linked task. Its return
  can reverse an automatic dismissal while an explicit close still wins.
* **Schedule feedback.** `ScheduleTaskMutations` identifies pending completions
  by account, list, and task. The occurrence key travels with the write.
  An animation callback or a failed write can clear only its own generation
  of feedback.
* **Android draft recovery.** Each event or task route owns one
  `AndroidDraftRecovery`. The controller decides when to apply a decoded
  form, take a snapshot, or remove a record. `AndroidDraftEditorState`
  presents the prompts, blocks input during cleanup, and handles Close,
  Back, and disposal. Editors supply the storage key, pending edits check,
  and form conversion. Keep timers and storage operations in the controller.
  * A failed read offers retry. A preview stays untouched until the user
    explicitly discards it. Only accepted or written drafts belong to the
    session. Undo removes those drafts after earlier writes finish.
  * `AndroidDraftStore` serializes operations across routes by storage key.
    Cleanup compares the stored value with the version that the editor
    restored or successfully wrote. A move writes the destination before
    releasing the source. An independent child editor can save while a
    parent write is pending.
  * Recovery waits for the editor route to become current. If another page
    opens during a save or discard, only the editor route completes.
  * Failed discard keeps the editor available for retry. After a successful
    local mutation, failed cleanup cannot make the mutation repeatable.
    Disposal captures outstanding edits before releasing the text controls.
* **Android events.** `AndroidEventForm` supplies the values for provider
  changes, recovery, and submission. `readAndroidEventRecovery` decodes a
  complete form before the editor updates its controls. A missing or
  read-only calendar or a changed original event leaves the stored draft
  available for preview. A creation receipt prevents a second submission
  after a successful save interrupted during cleanup.
* **Android tasks.** `readAndroidTaskRecovery` merges recovered fields with
  the latest task while retaining the baseline for conflict detection.
  `android_task_editor_navigation.dart` tracks lookups and
  open editors for each navigator. It matches previous task IDs and checks
  for unsaved edits before returning to an ancestor. `AndroidTaskHierarchy`
  runs checklist writes under the editor's save lock. Microsoft resources
  follow the current task identity. The upload coordinator retains pending
  uploads when an editor closes.
* **Journal.** `JournalImportPane` resumes a saved review before asking for
  another file. `JournalDraftFields` decodes the complete form before the
  editor replaces its controls. One `JournalDraftWriter` per editor serializes
  writes and compares each write with the last stored version. It flushes on
  backgrounding and close, and captures pending edits before disposal.
* **Account connections.** `LinuxAccountConnectionController` cancels pending
  authorization when the user leaves the account or closes Settings. Only
  the current attempt may update connection state. After a successful
  connection, reconciliation and sync report their own failures.
  `DavAccountOnboardingService` routes reconnects through the existing
  account's identity and credential checks.

## Linux native services

Under `linux/runner`, `my_application.cc` owns the application window and the
method channels. `gtk_native_dialogs.cc` handles picker and dialog requests,
`gtk_native_menus.cc` handles popup menus, and `gtk_theme_settings.cc` reads
GTK fonts, animation preferences, and colors. Shared channel value checks
live in `native_channel_values.h`. Run `bash tool/release/check_linux_native.sh`
for native control and theme tests and build the Linux app to verify channel
registration and linkage.

## Verification

Run the [offline validation checks](../development.md#validation).
`tool/check_platform_boundaries.dart` inspects Dart imports, exports,
conditional branches, and parts. It checks for library cycles and traces
database upgrades to prevent dependencies on live DAV storage and editors.
The UI and provider import rules check direct dependencies. The behavioral
tests exercise the actual providers, queued operations, and widget routes.

## Google registration and Android Calendar Provider

Desktop Google onboarding uses one staged installed-app JSON import. Domain
choices determine the Calendar and Tasks scopes. Reconnect uses the stored
issuer, and replacement requires the same verified subject under the existing
generation and recovery journal. Older shared or unknown issuers are ineligible
for ordinary requests. No fallback client is compiled. Microsoft retains its
existing public-client and MSAL paths.

The Android runtime performs authorization recovery before retiring direct
Google accounts. The same runtime backs foreground and WorkManager work.
Retirement retains account IDs, cached projections and pending operations.
Neither the Google token broker nor the REST transport is available for replay.
The user can export a legacy cache independently of choosing system calendars.

The device_calendars provider uses the account gate and synchronized source
records. Android account type and name identify the account. Local calendar ID,
owner and internal name qualify each selection. The native plugin reads
[Instances](https://developer.android.com/reference/android/provider/CalendarContract.Instances)
for the bounded occurrence window and joins
[Events](https://developer.android.com/reference/android/provider/CalendarContract.Events),
attendees and reminders by local ID. A master and original instance time identify
an occurrence even if an exception moved. The exception insertion URI uses
a duration. Android derives the exception end time. Require a linked master
and reject a second exception for the same occurrence in the write transaction.
The [AOSP instance expansion code](https://android.googlesource.com/platform/packages/providers/CalendarProvider/+/master/src/com/android/providers/calendar/CalendarInstancesHelper.java)
can drop sibling instances for unlinked exceptions. Only the adapter assigns
sync identifiers. Inaccessible sources become read-only.
A complete provider response replaces the bounded projection transactionally.
Refresh runs after local writes, on debounced content changes, on resume and
through coordinated account refresh. System adapters own server delivery.
A successful local write goes directly through ContentResolver.applyBatch and
does not enqueue REST or DAV work. The app never uses sync-adapter privileges.

## Accounts, resource visibility, and Search

Accounts and Subscriptions opens a provider picker for new account connections.
The existing connection controllers own authorization, cancellation, and
follow-up synchronization. Contact enrollment uses its own provider picker
and independent contacts controller. On Linux, the overview and resource
inventories reuse grouped navigation rows. Resource subpages keep local
visibility separate from provider properties and their save state.

`ScheduleSourceVisibility` reads the persisted calendar selection, the
account-qualified task list preference, and the DAV journal selection.
The same snapshot supplies calendar views and Search with live source IDs.
Ordinary reads use `ScheduleQuery`. Search adds text to the shared
`ScheduleSearchCriteria` and supplies the same repository predicates with
its own query scope. Entering Search keeps the source pane, preferences,
and ordering. Narrow Linux and Windows windows present the same sidebar
in a dialog. The compact Linux layout gives the space to the resource
hierarchy and filters. The saved disclosure settings cover Filters,
each account, and Subscribed Calendars. Older profiles open
with Filters collapsed and account groups expanded. Account visibility
remains a group switch. Subscriptions store visibility with their
calendar sources.

The sidebar shows mixed DAV content as one collection. Its first available
calendar, task, or journal projection provides the existing order position.
The stored per-content selections remain readable. A deliberate collection
visibility change applies to its supported content together. The content-type
filter can still select which entries from the collection are displayed.

The default Search scope is locally downloaded data, without a user-selected
date interval. A bounded Search uses an end-exclusive civil-date interval and
requests coverage for visible calendars. Task dates in Search refer to due
dates. Ordinary schedule views intersect a date filter with the navigation
interval and use task scheduling dates for placement. Task status and due
state only constrain tasks. Clearing filters retains source visibility, the
displayed date, and any Search text.

The Accounts and Subscribed Calendars menus issue refresh requests for their own
sources. The global refresh remains in the schedule interface and refreshes
every eligible source. Visibility changes affect query eligibility, while
background synchronization follows the provider's synchronization policy.

## Subscriptions and external calendar opens

`WebCalSubscriptionService` validates the HTTPS response body before preview
and stores the feed only after confirmation. Confirmation uses the same
prepared response as preview. Normalized endpoints, including private query
parameters, stay in the secret store. `webcal:` and `webcals:` both use HTTPS.
Native associations cover the two WebCal schemes and iCalendar files. Linux
uses the existing GTK single-instance bridge, Windows uses its existing
MSIX/Win32 activation bridge, and Android reads the granted `content:` URI
or opens the WebCal confirmation. HTTP and HTTPS browser associations stay
with their existing handlers.

Calendar-level RFC 7986 names and descriptions are selected using the
requested locale, with the compatibility X-WR properties as fallbacks. A
fallback display name combines the hostname and a short feed identifier so
same-host feeds can be distinguished without exposing their path or query.
CSS named colors supply suggestions. Publisher `SOURCE` is informational
and the sanitized snapshot omits the complete publisher URI. Publisher
refresh guidance is bounded by the service's polling limits.

New and renamed subscriptions store override provenance alongside their
calendar source. On a successful refresh, automatic names and colors may
follow the feed. Older subscriptions lack provenance, so their stored name
and color are preserved. This includes ambiguous legacy names that happen to
match the old default. No database schema or credential changes are needed.

The schedule menus open the one-time ICS import workflow. Resource entry points
can restrict the chooser to a writable calendar or DAV collection. The
shared importer retains Event, Task, and Journal components when the native
DAV destination accepts their writes. Subscription export saves the
sanitized downloaded calendar as an ICS document. The original DAV resource
and journal recovery tools keep their existing export formats.

### Design references

- GNOME grouped rows use a trailing navigation indicator. Local preferences
  use switch rows, and operation menus are kept at their relevant scope.
  [GNOME boxed lists](https://developer.gnome.org/hig/patterns/containers/boxed-lists.html)
  [GNOME menus](https://developer.gnome.org/hig/patterns/controls/menus.html)
- Each platform retains its existing source pane and control toolkit. The
  filter and activation semantics are shared. Linux uses one checkable
  menu for the content types to keep the resource list closer to Filters.
  [GNOME utility panes](https://developer.gnome.org/hig/patterns/containers/utility-panes.html)
  [Fluent menus](https://fluent2.microsoft.design/components/web/react/core/menu/usage)
  [Flutter architecture recommendations](https://docs.flutter.dev/app-architecture/recommendations)
- Resource color changes use swatches. Microsoft calendars use provider
  palette values. Local subscription colors and supported DAV properties
  can use the GTK chooser or Fluent color picker on desktop.
  [GTK color chooser](https://docs.gtk.org/gtk4/class.ColorDialog.html)
  [Fluent color picker](https://learn.microsoft.com/en-us/windows/apps/design/controls/color-picker)
- Calendar associations and body validation follow the platform and format
  contracts. Browser links and document launches enter confirmation flows.
  [FreeDesktop Exec field codes](https://specifications.freedesktop.org/desktop-entry/latest/exec-variables.html)
  [Windows application activation](https://learn.microsoft.com/en-us/windows/apps/develop/launch/activate-an-app)
  [Android intents and intent filters](https://developer.android.com/guide/components/intents-filters)
  [RFC 5545](https://www.rfc-editor.org/rfc/rfc5545)
  [RFC 7986](https://www.rfc-editor.org/rfc/rfc7986)

### Resource capabilities

Provider profiles describe account services. Resource permissions and granted
scopes determine which actions an individual row can offer.

| Source | Supported resource management |
| --- | --- |
| Google on desktop | Calendars and task lists. Google calendar-list visibility is a remote property. Local display selection is a separate preference. |
| Microsoft | Calendars and To Do lists. Ownership and Graph permissions govern editing, sharing, removal, and provider palette choices. |
| Nextcloud | DAV collections can contain events, tasks, and journals. Collection properties, sharing, availability, and scheduling depend on server capabilities and permissions. |
| CalDAV | The server advertises supported calendar components and permissions. A collection can contain more than one component type. |
| Apple iCloud Calendar | App-specific-password calendar access. Account creation commands and item operations use the existing iCloud restrictions. |
| Android Calendar Provider | Device calendars delivered through Android permissions. Per-calendar Android access determines available operations. |
| WebCal | A separate read-only event calendar with local name, color, visibility, and refresh preferences. |
| Contacts | Read-only suggestions through linked provider accounts or independent Nextcloud and CardDAV accounts. |

DAV item write privileges and collection-property privileges are independent.
Read-only contents can therefore coexist with editable collection metadata.
