# Privacy and data map

This is the canonical repository description of data BusyMax stores locally,
sends to account providers, or hands to external applications. BusyMax does not
add telemetry or analytics.

## Local storage and provider traffic

| Data | Local handling | Network or external destination |
|---|---|---|
| Google/Microsoft OAuth tokens, Apple app-specific password, Nextcloud app password, generic CalDAV username/password, WebCal subscription secret | Operating-system credential storage on Android, unpackaged Linux, and Windows; the strict Snap uses an encrypted Secret portal file. Android MSAL caches are app-private. Google OAuth runs only on desktop. | Used only with the selected provider, configured DAV origin, or WebCal endpoint |
| OAuth authorization code, PKCE verifier, and state | Short-lived in memory during browser sign-in; callbacks are restricted to loopback and secrets are redacted from logs | Selected provider's authorization/token endpoints |
| Account, calendar, task-list, event, task, attendee, reminder, recurrence, DAV resource, synchronization, pending-operation, and conflict data | Cached and projected in the Drift database under the platform application-support directory | Selected provider during discovery, synchronization, or a user-requested mutation |
| Local settings | Platform application-support/settings storage | No provider destination |
| iCalendar imports and exports | Read or written only after file activation or explicit user selection; imports require review | No network destination unless confirmed imported content is later synchronized |
| WebCal data | Confirmed URL stored as a credential; downloaded calendar content is cached read-only | Confirmed subscription endpoint |
| Notification schedule and identifier mapping | Stored locally to deliver and deduplicate reminders | Platform notification service as described below |
| Feedback submission | Prepared only after the user selects **Send feedback** | Configured BusyStack feedback HTTPS endpoint |

Credential protection applies to credential records, not to every local database
row. Cached calendar/task content and synchronization metadata in
`busymax.sqlite` are not described as encrypted by BusyMax.

On unpackaged Linux, BusyMax uses the system keyring through its secure-storage
backend. Windows uses the operating-system credential-storage backend. The
strict Snap retrieves key material through the XDG Secret portal and stores an
AES-GCM encrypted credential envelope under its writable data directory. That
directory is restricted to mode `0700` and the file to `0600`; the `posix`
dependency applies and repairs those Linux file permissions. Account removal
deletes the applicable local credential and account data. Remote revocation is
provider-specific and can require a separate user action.

Generic CalDAV has its own provider-bound credential record. Basic credentials
are sent only over normally validated HTTPS to the explicitly configured
origin. Nondefault ports and installation paths remain part of the validated
account authority. A redirect does not authorize another origin, and HTTP
downgrades are rejected. Generic accounts do not inherit Nextcloud private-CA
or certificate-pin policies. Password replacement uses the existing durable
credential journal and authorization-generation lease; interrupted writes must
recover before use. Diagnostics redact secrets. Removing a generic account does
not revoke the server password or invoke Nextcloud credential revocation.

## Locations and external applications

Ordinary location text is event or task content. Normal synchronization sends
it to the selected account provider when that provider and object support the
field. Provider-native Microsoft structured coordinates and iCalendar `GEO`
values remain part of provider data.

When an imported or copied point cannot be represented by a Google Calendar
event, BusyMax can retain a supplemental local `location_resolutions` record.
The record belongs to the exact item or to a scoped Google account, calendar,
provider-series identity, and matching location snapshot. An occurrence-specific
record takes precedence. A series split copies supplemental ownership only when
the new series keeps the location snapshot; the earlier series keeps its own
record. These supplemental coordinates are not uploaded through Google
Calendar and do not appear automatically on another BusyMax installation.
Records are invalidated when the owning location, item, series, calendar, or
account no longer matches.

BusyMax does not geocode, autocomplete, request device location, display an
embedded map, or contact a map service merely because a location is typed,
viewed, saved, or synchronized.

External opening occurs only after the user chooses **Show on map** or
**Open link**. BusyMax hands the saved address or coordinates to a registered
`geo:`/maps handler on Android or Linux, with a browser fallback, or to the
default browser on Windows. A complete saved HTTP(S) value opens its own host.
The receiving application or website can receive the destination and normal
network metadata. BusyMax does not retain a separate opening history or mutate
the event/task during this handoff.

## Windows notifications

Windows notification display and activation are separate data flows:

- BusyMax passes the notification title and body to the Windows notification
  API so Windows can display them.
- The toast payload and action arguments contain bounded BusyMax identifiers
  such as the notification schedule, item kind, account, source, and item IDs,
  together with the stable ID and selected action. They do not contain the
  notification title/body, account email, credential, authorization code, or
  token.

Click, Open, Snooze, and Dismiss activation data returns through the packaged
Windows activation bridge. Linux notifications use the desktop notification
service to display reminder content and route actions.

## Android platform data and permissions

Android calendar/task content and coordination metadata are stored in the
app-private database; credentials use Android-backed secure storage or the
app-private MSAL cache. Android backup
and device-transfer rules exclude BusyMax preferences, secure-storage files,
and databases so provider credentials and cached private content are not copied
by the platform backup service. Cached calendar/task rows are not encrypted by
BusyMax and remain protected by the Android application sandbox.

BusyMax requests internet and network-state access for provider sync. Android
13+ notification permission is requested only when a notification feature is
enabled. Exact-alarm access is optional: if unavailable, BusyMax clearly uses
inexact Android scheduling. Android 17 local-network permission is requested
contextually when the user enters a local Nextcloud or CalDAV host; denial is kept
distinct from an authentication failure. No broad media or storage permission,
contacts permission, device-calendar permission, location permission,
advertising ID, analytics, Firebase, microphone, or camera access is used.

ICS input and output use the Storage Access Framework. BusyMax consumes bounded
`content:` URI data selected or shared by the user and does not turn a content
URI into a filesystem path. Collection export writes only to the document tree
the user selected. Notification payloads contain bounded local identifiers and
generation data, not event bodies, account addresses, tokens, or credentials.
The notification body can be made private in Settings.

WorkManager may start a headless Flutter engine to synchronize configured
accounts and refill notification schedules. Microsoft access tokens are
acquired silently for the exact stored native account binding. Short-lived
access tokens are not persisted by BusyMax. Periodic work and alarms remain
subject to Android battery, permission, idle, and explicit force-stop policy.

## Feedback

Every explicit feedback submission contains:

- a random submission ID;
- application ID `busymax`, application version, and build number;
- runtime platform;
- category, subject, and message; and
- the optional reply email, or `null` when omitted.

The optional technical-details checkbox is off by default. When selected, it
adds only the operating-system version and application locale. Feedback does
not silently attach logs, account/provider content, calendar/task content,
filenames, screenshots, environment variables, stable device IDs, tokens,
secrets, or activation payloads.

Developers can override the endpoint through `BUSYSTACK_FEEDBACK_ENDPOINT` as
described in [Development](development.md).

## Windows package disclosures

The Windows package declares internet client and full-trust desktop execution
for the Flutter Win32 application. It does not request location, microphone,
webcam, contacts, broad-filesystem, or private-network capability. Import and
export use user-selected files or the declared `.ics` association; startup
uses the user-controlled packaged StartupTask.

Privacy-policy and support URLs are production build inputs. Before release,
review the disclosures actually published for the artifact against this data
map. Client code does not establish provider, website, or feedback-service
retention policies, does not prove that an external privacy page is published,
and does not establish operating-system cleanup after uninstall. Record those
as external policy or installed-package verification rather than inferring
them from the source.

## Google and Android calendar disclosures

On Linux and Windows the user supplies the Desktop app registration. The selected
Google APIs receive the necessary identity, authorization and synchronization data
directly. Optional People access reads contacts for suggestions. Imported
registration details and tokens belong in the credential store. A local SHA-256
fingerprint of an identified retired client ID survives account replacement and
removal so the application can reject a later reimport. Never put a JSON
download in a build, telemetry, feedback or support attachment.

On Android, READ_CALENDAR allows discovery of system calendars, account names,
account types and local identifiers. Only selected calendars are projected into
BusyMax's private database, including event titles, times, recurrence, locations,
descriptions, reminders, organizers, guests and adapter-provided event and
series identifiers. These identifiers are used locally to guard edits to recurring
events. WRITE_CALENDAR enables user
changes through the system provider. Installed adapters may transmit those
changes to their own services. BusyMax has no direct Google OAuth, Calendar,
Tasks or People transport on Android. Android and its calendar applications own
alerts. Revoking access stops new reads and writes. Cached data survives permission
loss and disabling sync until removed locally. An old Google account remains a
local archive. Its optional JSON export includes private cached content and queued
changes. The user chooses the destination, which may itself sync to a cloud
service. Removing an account from BusyMax does not erase a separate export.

For each Play release, review [Data safety](https://support.google.com/googleplay/android-developer/answer/10787469?hl=en)
against the signed APK, dependencies and enabled features. Document the optional
permission request, local use and retention in the privacy policy. Distinguish
on-device processing from off-device collection. Evaluate Calendar events,
Contacts and identifiers for actual transfers, including the remaining network
providers, feedback, user-directed exports and sharing. Check purpose, user
choice, recipients, applicable exceptions, encryption in transit and deletion
claims. Removing Google sign-in alone does not establish the app's disclosure
answers. The publisher must verify the final form and all distributed versions.
