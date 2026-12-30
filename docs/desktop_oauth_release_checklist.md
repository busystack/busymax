# Desktop OAuth release prerequisites

## Google

Exclude Google client settings and downloaded credentials from every build,
workflow, archive, log and artifact. Run `dart run tool/check_desktop_oauth_config.dart --config <generated-release-defines.json>`
with the release public settings and privacy URL. Inspect the resulting native
binary for embedded Google client IDs. Exercise [runtime import](google_setup.md)
on a clean profile and verify that no other Google connection choice exists.

## Microsoft and other providers

Supply the established `MICROSOFT_OAUTH_CLIENT_ID` in ignored local public settings;
no Microsoft secret or new app is needed. Preserve its existing public-client
redirect and permissions. Managed `BUSYMAX_MICROSOFT_OAUTH_CLIENT_ID` remains
optional until a real application is supplied. An explicitly managed Microsoft
client uses `common`; custom clients retain their own audience/tenant choices.
When no managed replacement is supplied, **Connect with BusyMax** uses the
established `MICROSOFT_OAUTH_CLIENT_ID` and its configured authority. That client
is also accepted in custom setup; it is not retired merely because Google changed.
Verify expired Microsoft grants receive a clear reconnect instruction. Optional
contacts retain `Contacts.Read`. Nextcloud, iCloud and read-only contacts flows
must pass their existing regressions; none use release OAuth secrets.

## Existing accounts and build gates

Upgrade a separate profile containing active user-provided and retired shared
registrations. Verify the former still refresh with their original issuer and the
latter cannot synchronize. Test same-subject replacement, mismatch, cancellation,
lost permissions, expired grants, rate limits and restart with queued edits.
Test Calendar alone, Tasks alone, both, and optional read-only contacts with
approved disposable accounts. Record the platform, artifact hash and outcomes
without credentials. Package checks cannot establish live project eligibility.
See [Snap release](beta_snap_release.md) and [Windows checks](windows_release_checklist.md).
