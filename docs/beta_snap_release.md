# Local Snap beta release

Official Linux Snaps are built locally from an exact committed revision with
`tool/release/build_snap_local.sh`. GitHub Actions verifies source, tests and an
unconfigured packaging smoke build. It supplies no production Snap or source
archive and requires no OAuth variables or secrets. Source archives remain
available explicitly through `python3 tool/package_source.py`.

## Local configuration

Keep the downloaded Google **Desktop** OAuth JSON outside the repository.
Select it with `--google-oauth /path/to/download.json`, or select a directory
containing exactly one `.json` file. Multiple candidates require an explicit
filename; the command never guesses. The file must contain `installed.client_id`,
`installed.client_secret` and `installed.project_id`. Web clients, service
accounts, malformed/incomplete files and known synthetic CI values are rejected.

These fields become `BUSYMAX_GOOGLE_OAUTH_CLIENT_ID`,
`BUSYMAX_GOOGLE_OAUTH_CLIENT_SECRET` and `BUSYMAX_GOOGLE_OAUTH_PROJECT_ID`
automatically. No separate project-ID entry is needed. They designate the active
managed registration and enable **Connect with BusyMax**. The retiring
`GOOGLE_OAUTH_*` configuration is not needed for this local release and the new
client is never written into those original-registration fields. Custom Desktop
JSON and Workspace setup remain available in the app.

Put additional public configuration in ignored `config/release.local.json`
(mode `0600`), passed with `--local-config`:

```json
{
  "MICROSOFT_OAUTH_CLIENT_ID": "EXISTING_MICROSOFT_PUBLIC_CLIENT_ID",
  "MICROSOFT_OAUTH_AUTHORITY_TENANT": "common"
}
```

Use the existing Microsoft public client ID and its actual established authority;
there is no Microsoft client secret. `BUSYMAX_MICROSOFT_OAUTH_CLIENT_ID` is optional
and should only be supplied when a real managed registration exists. No new
Microsoft registration is required. Apple/Nextcloud passwords and account tokens
never belong in release configuration. The privacy-policy URL is fixed product
metadata: `https://busystack.org/privacy-busymax`.

Generated Flutter defines are written outside the Snapcraft source with mode
`0600` and removed after compilation/binary inspection, including on failure.
The downloaded JSON is never copied into the workspace or Snap. Installed-app
client configuration can be extracted from the distributed binary; it is not a
server-side credential. See [Google's OAuth overview](https://developers.google.com/identity/protocols/oauth2).

## One supported build command

Use Linux amd64, system Python 3.11+ with PyYAML, Flutter **3.50.1** with
bundled Dart **3.14.0**, Snapcraft **9.3.0**, snapd, VM-capable LXD,
`squashfs-tools`, `dbus-run-session`, Xvfb and the
[Linux build dependencies](development.md). Prepare the official Linux debug
and release engine caches before running the builder. It checks the installed
SDK before use and never attempts repair. The default executable is
`$HOME/flutter-sdk/bin/flutter`. Pass `--flutter` explicitly for an approved
installation elsewhere. The builder puts its bin directory first on PATH.

Start with a clean checkout on `release/vVERSION` or `main` containing the
fetched main commit. Use a new, private workspace on a local disk with room
for the checkout, Pub cache, test kernels, native builds and package inspection.
Avoid a shared memory-backed temporary directory. If building inside the
repository use the ignored `dist/` directory.

```bash
tool/release/build_snap_local.sh \
  --version 0.5.1 \
  --revision "$(git rev-parse HEAD)" \
  --flutter "$HOME/flutter-sdk/bin/flutter" \
  --google-oauth /path/to/google-desktop-download-directory \
  --local-config config/release.local.json \
  --workspace "$PWD/dist/snap-0.5.1-$(git rev-parse --short HEAD)"
```

### Isolation and progress

Each build gets a detached checkout, private home, Pub cache and scratch
directory. `TMPDIR`, `TMP` and `TEMP` point at the workspace scratch directory.
Only the origin fetch and host Snap/LXD clients use the host home. The
builder ignores inherited build defines, SDK mirrors and development overrides.
On a full temporary filesystem Flutter 3.50.1 can lose the pending compilation
request while copying a listener kernel. In a controlled run this left the
runner and compiler idle at 163 tests even after the workers released space.
The builder checks capacity immediately before testing and limits concurrent
copies. The check cannot guarantee space against competing writers.

The builder removes the generated CMake and Ninja command files containing
encoded defines after compilation, including on failure. Protect the entire
retained workspace. Compiler intermediates and binaries may
contain embedded installed-app configuration even after the temporary JSON
has been removed.

Follow `tail -f WORKSPACE/build.log` for redacted command output, expanded
test names, exit codes and elapsed times. Every 30 seconds the log reports
time since child output, available scratch space, process names, CPU time,
memory and wait channels. A wait channel alone cannot diagnose a deadlock.
Check the last completed test, available space and process activity together.
A compiler waiting with no test workers may be waiting for another request.

| Option | Default | Purpose |
| --- | ---: | --- |
| `--test-jobs` | 4 | Limit concurrent Flutter suites and their per-suite kernel copies on many-core hosts. All suites still run. |
| `--idle-timeout` | 600 s | Allow quiet compilation and VM provisioning well beyond the observed multi-minute generation step. Heartbeats never reset this timer. |
| `--step-timeout` | 3600 s | Bound each command even when a stuck tool keeps printing. This allows a full suite or cold LXD build on a slow host. |
| `--grace` | 5 s | Allow orderly shutdown, final output and short-lived helpers to finish before escalation. Also bound a blocked output pipe. |
| `--min-test-space-mib` | 192 × (jobs + 2) MiB | Reserve capacity for one kernel per suite plus compiler output and test cache. The largest observed kernel was 157 MiB rounded up. |

All five accept positive integers. Increase time budgets explicitly on slower
machines. A timeout fails the run. SIGINT, SIGHUP or SIGTERM triggers cleanup
of the current command and its descendants, including detached processes
adopted by the Linux supervisor. On failure, preserve the workspace and check
its log. Use a fresh path to retry. An uncatchable kill or power loss can leave
temporary data or a tagged VM behind. Verify ownership before manual cleanup.

If Snapcraft reports an incompatible base with incomplete setup, inspect
the named core24 base in the Snapcraft execution log. Its LXD status can say
`FINISHED` even when `/etc/craft-instance.conf` says `setup: false`. Preserve
the failed build log. Have the host operator check for other users and move
only the confirmed incomplete, stopped cache aside so Snapcraft can provision
a fresh one. Never edit the setup flag or prune unrelated instances.

### Qualification and evidence

The builder checks the five version files in the isolated revision and compares
the Android code against main (0.5.1 uses 13). It rejects tracked credential
files, the downloaded secret in tracked content, and shared path overrides.
`flutter pub get --enforce-lockfile` uses pub.dev and performs localization
generation for this project's `generate: true`. It checks package roots,
hosted archive identities and the shared Git origins, version tags, commits
and clean trees. It verifies reviewed upstream package files and the pinned
SDK and engine binaries before qualification and again after compilation.

Drift generation, clean generated sources and locks, formatting, analysis,
platform boundaries, the complete Flutter regression suite, Python tool and
integrity tests, Linux native checks, GTK integration and registration-reader
CTest must pass. Live provider tests require separate credentials and remain
part of [provider qualification](development.md#live-provider-tests).

The configured Linux release bundle must be fresh and contain the intended
registration values in `libapp.so`. Snapcraft packs the canonical recipe in
LXD from a separate project with only its bundle and required packaging inputs.
The output must be exactly one amd64 Snap. The builder unpacks it and checks
version, core24, devel grade, strict confinement, launcher, autostart, desktop
assets, AppStream and the bundled application. It compares the digest before
inspection, inside a fresh Ubuntu 24.04 VM and after runtime verification.
The VM checks ELF dependencies, X11 startup and restart, native Wayland surface
submission and confined network access. Cleanup verifies a unique ownership
tag and must succeed before runtime evidence is issued.

Only a fully successful run writes `artifacts/manifest.json` and prints the
exact Snap path last. The manifest includes the revision, lockfile hash,
shared revisions, package SHA-256 and runtime evidence. It remains a
`candidate` with `release_ready: false` pending interactive acceptance. A
Snap left by a failed build is unqualified. The builder never installs on the
owner's desktop or uploads anything.

## Inspect, verify and test upgrade

Use the exact printed path throughout. In its artifacts directory:

```bash
sha256sum --check busymax_v0.5.1_amd64.snap.sha256
unsquashfs -cat busymax_v0.5.1_amd64.snap meta/snap.yaml
```

Confirm `v0.5.1`, `core24`, `devel`, `strict`, the BusyMax launcher, its autostart
entry, desktop file, icon and AppStream history. Investigate library warnings
using [the library investigation record](snap_runtime_libraries.md); do not add
broad linter suppression. The VM evidence must show no unresolved runtime ELF
dependencies. Headless startup does not prove interactive native integration.

On a separate test machine/user session, first install the previous v0.3.0
package and prepare test accounts, cached tasks/events, disabled collection
preferences, contacts settings, conflicts and pending offline work. Back up
that test state. Quit BusyMax and upgrade using the exact candidate:

```bash
sudo snap install --dangerous /absolute/path/busymax_v0.5.1_amd64.snap
snap connections busymax
snap run busymax
```

Do not purge data. Verify that the previous account remains visible and its
local content can be inspected. Its Google failure must offer **Reconnect
Google account**, select that account, and authorize through the current client.
Verify same-subject replacement, wrong-account rejection, cancellation, offline
failure and callback failure. An unverifiable legacy identity retains its local
account and offers a separate connection; pending operations must stay with the
original account. Confirm no duplicate account after successful verified
replacement, sync resumes, and restart uses the new issuing registration.

Test real Calendar/Tasks changes, read-only Contacts, Microsoft Calendar/To Do,
Nextcloud and iCloud, GTK windows and file pickers, browser loopback callbacks,
tray, Secret portal storage and notifications on X11 and Wayland sessions.
Record version/revision/checksum and results without tokens or personal content.
Review the [Google production prerequisites](desktop_oauth_release_checklist.md).

For the 0.5.1 package, also upgrade an isolated 0.4.3 profile. Exercise journal
creation, local edits while offline, restart and conditional replay against both
providers, using native pickers to import and export an entry and attachment.
Record each supported provider workflow separately from strict Nextcloud
storage admission. [Journal qualification](journal_qualification.md)

## Owner-performed upload

After interactive acceptance and provider prerequisite review, the owner uploads
only the verified checksum. The build command never publishes:

```bash
snapcraft login
snapcraft whoami
snapcraft upload --release=beta /absolute/path/busymax_v0.5.1_amd64.snap
snapcraft revisions busymax --arch amd64
snapcraft status busymax --arch amd64
```

Record the immutable numeric Store revision. The `busymax-dbus` slot may require
manual Store review; wait or contact reviewers rather than repeatedly uploading.
`grade: devel` supports beta/edge only. If review completes without release, the
owner may release that exact reviewed revision with
`snapcraft release busymax STORE_REVISION beta`. Verify the Store-delivered
revision on a separate test machine. These instructions authorize no automatic
upload, release or merge.

## Development scaffold helper

`tool/build_install_snap_local.sh` remains development-only: it repacks an
installed/supplied scaffold and installs it on the local machine. It is not the
production packager and its output must not be published. `--no-run` still
installs that development package. Use the dedicated release command above for
official artifacts.
