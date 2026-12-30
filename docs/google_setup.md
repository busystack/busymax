# Google Calendar, Tasks and optional Contacts

Linux and Windows use an OAuth Desktop app that you or your organization control.
Android offers [Device calendars](android_setup.md#device-calendars) for events.
Android has no direct Google connection, Google Tasks or Google People sync.

## Configure one project

In the [Google Cloud console](https://console.cloud.google.com/), select a project
you control or one your administrator has authorized for this use. Check **Google
Auth Platform → Audience** before creating a client. All three cases use the same
BusyMax import and browser sign-in.

- **Personal** is for genuinely single-user projects. Only the Google account
  that created the project can authorize it. The choice is permanent. A Personal
  project cannot later become Internal or External. Check availability and
  restrictions in [Google Auth Platform setup](https://support.google.com/cloud/answer/15544987?hl=en).
- **Internal** requires a project in your Google Workspace or Cloud Identity
  organization. Ask the project administrator to configure the Internal audience,
  grant access to the intended organization members, enable the APIs, and have
  the Workspace administrator review API controls, trust and scope restrictions.
  Use the organization's approved Desktop app and your organization account.
- **Existing eligible External projects** require the project's branding, support
  contact and audience configuration. In Testing add the authorizing account
  as a test user. For Calendar or Tasks the authorization and refresh token
  normally expire after seven days. Reauthorization is then necessary. For
  production use, follow Google's publishing, domain, privacy policy and applicable
  sensitive or restricted scope verification requirements. Publishing does not
  itself verify an app. See [Manage App Audience](https://support.google.com/cloud/answer/15549945?hl=en)
  and [OAuth policies](https://developers.google.com/identity/protocols/oauth2/policies).

Enable **Google Calendar API** for calendars and **Tasks API** for tasks in the
[API Library](https://console.cloud.google.com/apis/library). Under **Data Access**
configure identity (openid, email, profile) and only the services you intend to use.
Calendar uses `https://www.googleapis.com/auth/calendar` and Tasks uses
`https://www.googleapis.com/auth/tasks`. For optional read-only contacts, also
enable People API and allow `https://www.googleapis.com/auth/contacts.readonly`.
Enroll contacts separately after connecting the account.

Under **Clients**, create or select **Desktop app** and download the JSON.
Keep this file private, outside your source checkout, logs and support reports.
BusyMax accepts installed-app JSON. Web, service account and Android credentials
are unsuitable. JSON cannot establish project ownership, audience, billing,
verification or administrator approval.

## Connect or replace

Open **Settings → Accounts → Add Google account → Import Google OAuth credentials**.
Select the JSON, choose Calendar, Tasks or both, and authorize in your browser.
Check the account and selected permissions before continuing. Allow the browser
to return to the local loopback listener. BusyMax uses
[PKCE and a loopback redirect](https://developers.google.com/identity/protocols/oauth2/native-app)
and stores the accepted registration and tokens together in secure storage.
Repeat for each eligible Google identity.

For an existing account, open its account settings and choose **Reconnect this
account**. Select Calendar, Tasks or both, then authorize the same Google
identity. Registration replacement also starts with the current selection.
BusyMax updates the enabled services and credentials after successful
authorization. Cached content and pending changes stay with the account.

Existing imported registrations remain bound to their accounts. For an older
shared registration, use registration replacement on the existing account,
import the eligible JSON and sign in with the same Google identity. Cancellation
or a different identity leaves the account, cache and queued changes intact.
Unverified legacy identities cannot be safely rebound. Keep their data and
connect separately. Never delete the old account as a troubleshooting step.

The project owner is responsible for [usage tiers and billing](https://developers.google.com/workspace/guides/quota-usage-tiers),
[Calendar quotas](https://developers.google.com/workspace/calendar/api/guides/quotas)
and [Tasks limits](https://developers.google.com/workspace/tasks/limits).
Audience selection grants no quota exemption. BusyMax supplies no Google client
and does not create, rotate or pool projects. Follow the
[Google APIs Terms](https://developers.google.com/terms).
