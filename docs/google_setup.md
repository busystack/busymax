# Google Calendar, Tasks and optional Contacts

Linux and Windows use an OAuth Desktop app that you or your organization control.
Android offers [Device calendars](android_setup.md#device-calendars) for events.
Android has no direct Google connection, Google Tasks or Google People sync.

## Personal mode for individual use

Choose Personal mode for individual use. You can connect more than one Google
account to BusyMax. Create a separate Personal project while signed into each
account, then import that project's Desktop OAuth JSON using **Add Google
account**. Authorize each connection with the Google account that created its
project. A Personal project cannot switch to Internal or External later.
[Google Auth Platform setup](https://support.google.com/cloud/answer/15544987?hl=en)

Personal mode is exempt from OAuth verification and the seven-day expiration
for External projects in Testing. External publishing and test-user enrollment
do not apply. If **Data Access** shows a verification warning, check the selected
project and open **Google Auth Platform → Audience**. Confirm the user type is
**Personal**. If the user type is Internal or External, use the corresponding
instructions below. [Google audience and publishing status](https://support.google.com/cloud/answer/15549945?hl=en)

1. Open [Personal mode onboarding](https://console.cloud.google.com/auth/overview/personal)
   with the Google account you plan to use in BusyMax. Choose **Create a new
   project** if the project picker appears. Google automatically names the
   new project `personal-mode-app` by default.

   ![Personal mode onboarding with Create a new project selected](images/google-personal/google-personal-mode-onboarding.webp)

2. Select **Desktop app** under **Application type** and enter an OAuth client
   name, such as `BusyMax Desktop`. Leave **Use this client for an AI-powered
   agent** unchecked. Read and accept the applicable policy shown on the page,
   then select **Continue**.

   ![Desktop app selected with the AI-powered agent option unchecked](images/google-personal/google-desktop-client-form.webp)

3. In **OAuth client created**, select **Download JSON** before closing the
   dialog. Google shows the full client secret only at creation. Keep the
   JSON in private local storage outside source control, logs and support
   reports.

   ![OAuth client created dialog with Download JSON visible and credentials redacted](images/google-personal/google-download-oauth-json.webp)

4. In the [API Library](https://console.cloud.google.com/apis/library), keep
   your Personal project selected. Find the APIs you intend to use and select
   **Enable** on each API page if it is not already enabled.

   | Feature | API | Exact service scope |
   | --- | --- | --- |
   | Calendar | Google Calendar API | `https://www.googleapis.com/auth/calendar` |
   | Tasks | Google Tasks API | `https://www.googleapis.com/auth/tasks` |
   | Optional read-only Contacts | People API | `https://www.googleapis.com/auth/contacts.readonly` |

   ![Google Calendar API product page with Enable](images/google-personal/google-enable-calendar-api.webp)
   ![Google Tasks API product page with Enable](images/google-personal/google-enable-tasks-api.webp)
   ![Google People API product page with Enable for optional Contacts](images/google-personal/google-enable-people-api.webp)

5. Open **Google Auth Platform → Data Access → Add or remove scopes**. Keep the
   identity scopes `openid`, `email` and `profile`. The Cloud console may list
   the latter two as `https://www.googleapis.com/auth/userinfo.email` and
   `https://www.googleapis.com/auth/userinfo.profile`. Add the exact scopes for
   the services in the table. **Filter** matches partial names, so searching for
   Calendar can show many narrower or additional permissions. Compare the full
   scope before selecting any row. Select **Update** and then **Save** on
   the Data Access page.

   ![Data Access with Add or remove scopes](images/google-personal/google-data-access.webp)
   ![Scope picker with Filter and the identity scopes](images/google-personal/google-scope-picker.webp)
   ![Scope picker with multiple Calendar results requiring an exact match](images/google-personal/google-scope-filter-results.webp)
   ![Scope picker with Update at the bottom](images/google-personal/google-update-scopes.webp)
   ![Data Access with selected scopes and Save](images/google-personal/google-save-scopes.webp)

6. In BusyMax, open **Settings → Accounts → Add Google account → Import Google
   OAuth credentials**. Select the downloaded JSON, choose **Calendar**, **Tasks**
   or both, then choose **Connect**. Sign in with the project creator's account
   and approve the selected services. Allow the browser to return to BusyMax.
   To add optional read-only Contacts, enable them separately in the connected
   account's settings and approve the additional request.

## Alternative setups for organization-managed and existing External projects

In the [Google Cloud console](https://console.cloud.google.com/), select a project
you control or one your administrator has authorized for this use. Check **Google
Auth Platform → Audience** before creating a client. These configurations use
the same BusyMax import and browser sign-in.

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
