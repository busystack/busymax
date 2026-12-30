#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
apk="${1:-$repo_root/build/app/outputs/flutter-apk/app-release.apk}"
aab="${2:-$repo_root/build/app/outputs/bundle/release/app-release.aab}"
report="$repo_root/build/android/android-artifact-inspection.txt"
mkdir -p "$(dirname "$report")"
: > "$report"
log() { printf '%s\n' "$*" | tee -a "$report"; }
for artifact in "$apk" "$aab"; do
  if [[ ! -f "$artifact" ]]; then
    log "FAILED: missing artifact $artifact"
    exit 1
  fi
  log "ARTIFACT: $artifact"
  log "SHA-256: $(sha256sum "$artifact" | cut -d' ' -f1)"
  python3 - "$artifact" <<'PYTHON'
import re
import sys
import zipfile
with zipfile.ZipFile(sys.argv[1]) as archive:
    dex = b''.join(archive.read(n) for n in archive.namelist() if n.endswith('.dex'))
    apps = [archive.read(n) for n in archive.namelist() if n.endswith('/libapp.so')]
    forbidden = [b'authorizeGoogleInteractive', b'authorizeGoogleSilent',
                 b'clearRejectedGoogleToken', b'googleAuthorizationAvailable',
                 b'com/google/android/gms/auth/api/identity/AuthorizationClient']
    required = [b'deviceOccurrences', b'mutateDeviceEvent', b'authorizeMicrosoftSilent', b'authorizeMicrosoftInteractive']
    if not apps or any(key not in dex for key in required):
        sys.exit('Missing Android calendar or MSAL implementation.')
    for payload in [dex, *apps]:
        if any(key in payload for key in forbidden) or re.search(rb'[A-Za-z0-9_-]{8,}\.apps\.googleusercontent\.com', payload):
            sys.exit('Unexpected native Google authorization or Google registration.')
PYTHON
  log 'PASSED: Device calendars and Microsoft channels present. No Google client ID or native Google authorization channel found.'
  log 'Native libraries:'
  unzip -Z1 "$artifact" '*.so' 2>/dev/null | tee -a "$report" || true
done

readelf_bin="$(command -v llvm-readelf || command -v readelf || true)"
if [[ -z "$readelf_bin" ]]; then
  log 'BLOCKED: neither llvm-readelf nor readelf is available for ELF segment inspection.'
  exit 1
fi
temporary="$(mktemp -d)"
trap 'rm -rf "$temporary"' EXIT
for artifact in "$apk" "$aab"; do
  while IFS= read -r entry; do
    extracted="$temporary/$(basename "$entry")"
    unzip -p "$artifact" "$entry" > "$extracted"
    while IFS= read -r alignment; do
      if (( alignment < 0x4000 )); then
        log "FAILED: $entry has ELF LOAD alignment $alignment below 0x4000."
        exit 1
      fi
    done < <("$readelf_bin" -lW "$extracted" | awk '$1 == "LOAD" {print $NF}')
  done < <(unzip -Z1 "$artifact" '*.so' 2>/dev/null || true)
  log "PASSED: native ELF LOAD segments in $(basename "$artifact") are 16 KB compatible."
done

sdk_root="${ANDROID_SDK_ROOT:-${ANDROID_HOME:-}}"
if [[ -z "$sdk_root" && -f "$repo_root/android/local.properties" ]]; then
  sdk_root="$(sed -n 's/^sdk\.dir=//p' "$repo_root/android/local.properties" | head -n 1)"
fi
build_tools="$sdk_root/build-tools/37.0.0"
"$build_tools/apksigner" verify --verbose --print-certs "$apk" > "$temporary/apk-signature.txt"
tee -a "$report" < "$temporary/apk-signature.txt"
apk_sha1="$(sed -n 's/^.* certificate SHA-1 digest: //p' "$temporary/apk-signature.txt" | sort -u)"
if [[ ! "$apk_sha1" =~ ^[[:xdigit:]]{40}$ ]]; then
  log 'FAILED: could not read a single verified APK signing certificate.'
  exit 1
fi
signature_path() {
  python3 - "$1" <<'PYTHON'
import base64
import sys
print('/' + base64.b64encode(bytes.fromhex(sys.argv[1])).decode('ascii'))
PYTHON
}
apk_signer_path="$(signature_path "$apk_sha1")"
"$build_tools/aapt2" dump permissions "$apk" > "$temporary/permissions"
for permission in READ_CALENDAR WRITE_CALENDAR; do
  grep -Fq "android.permission.$permission" "$temporary/permissions" || { log "FAILED: missing $permission"; exit 1; }
done
"$build_tools/aapt2" dump resources "$apk" > "$temporary/apk-resources.txt"
# A library manifest can accidentally resolve a placeholder before the app
# contributes its actual signer. Verify the merged intent filter as packaged.
msal_path="$(awk '/string\/busymax_msal_signature_hash$/ {getline; split($0, fields, "\""); print "/" fields[2]}' "$temporary/apk-resources.txt")"
"$build_tools/aapt2" dump xmltree "$apk" --file AndroidManifest.xml > "$temporary/apk-manifest.txt"
if [[ "$msal_path" != "$apk_signer_path" ]] ||
    ! grep -F 'android:path(' "$temporary/apk-manifest.txt" | grep -Fq "=\"$msal_path\""; then
  log 'FAILED: APK MSAL redirect does not match the verified APK signing certificate.'
  exit 1
fi
log 'PASSED: APK MSAL redirect path matches the verified APK signing certificate.'
if ! grep -Fq 'drawable/ic_notification' "$temporary/apk-resources.txt"; then
  log 'FAILED: the startup notification drawable was removed from the release APK.'
  exit 1
fi
unzip -Z1 "$aab" > "$temporary/aab-entries.txt"
if ! grep -Eq '^base/res/drawable[^/]*/ic_notification\.xml$' "$temporary/aab-entries.txt"; then
  log 'FAILED: the startup notification drawable is missing from the release AAB.'
  exit 1
fi
log 'PASSED: the drawable loaded by the notification plugin is retained in APK and AAB.'
"$build_tools/zipalign" -c -P 16 4 "$apk" | tee -a "$report"
jarsigner -J-Duser.language=en -J-Duser.country=US -verify "$aab" > "$temporary/aab-signature.txt"
if ! grep -Fxq 'jar verified.' "$temporary/aab-signature.txt" ||
    grep -Fq 'unsigned entries which have not been integrity-checked' "$temporary/aab-signature.txt"; then
  log 'FAILED: AAB does not have a verified upload signature.'
  exit 1
fi
tee -a "$report" < "$temporary/aab-signature.txt"
keytool -printcert -jarfile "$aab" | tee -a "$report"
apkanalyzer_bin="$(command -v apkanalyzer || true)"
if [[ -z "$apkanalyzer_bin" && -x "$sdk_root/cmdline-tools/latest/bin/apkanalyzer" ]]; then
  apkanalyzer_bin="$sdk_root/cmdline-tools/latest/bin/apkanalyzer"
fi
if [[ -n "$apkanalyzer_bin" ]]; then
  "$apkanalyzer_bin" manifest application-id "$apk" | tee -a "$report"
  "$apkanalyzer_bin" manifest version-name "$apk" | tee -a "$report"
  "$apkanalyzer_bin" manifest version-code "$apk" | tee -a "$report"
  "$apkanalyzer_bin" manifest min-sdk "$apk" | tee -a "$report"
  "$apkanalyzer_bin" manifest target-sdk "$apk" | tee -a "$report"
  "$apkanalyzer_bin" manifest permissions "$apk" | tee -a "$report"
fi
if [[ -n "${BUNDLETOOL_JAR:-}" && -f "$BUNDLETOOL_JAR" ]]; then
  installed_aab_sha1="${BUSYMAX_PLAY_APP_SIGNING_SHA1:-$apk_sha1}"
  installed_aab_sha1="${installed_aab_sha1//:/}"
  if [[ ! "$installed_aab_sha1" =~ ^[[:xdigit:]]{40}$ ]]; then
    log 'FAILED: expected a 40-digit SHA-1 app-signing certificate fingerprint.'
    exit 1
  fi
  installed_aab_path="$(signature_path "$installed_aab_sha1")"
  java -jar "$BUNDLETOOL_JAR" dump config --bundle="$aab" > "$temporary/aab-config.json"
  tee -a "$report" < "$temporary/aab-config.json"
  java -jar "$BUNDLETOOL_JAR" dump manifest --bundle="$aab" --module=base > "$temporary/base.xml"
  python3 - "$temporary/base.xml" "$installed_aab_path" "$temporary/aab-config.json" <<'PYTHON'
import json
import sys
import xml.etree.ElementTree as ET
with open(sys.argv[3]) as config:
    libraries = json.load(config).get('optimizations', {}).get('uncompressNativeLibraries', {})
if not libraries.get('enabled') or libraries.get('alignment') != 'PAGE_ALIGNMENT_16K':
    sys.exit('AAB does not configure 16 KB alignment for uncompressed native libraries.')
root = ET.parse(sys.argv[1]).getroot()
android = '{http://schemas.android.com/apk/res/android}'
permissions = {node.get(android + 'name') for node in root.findall('uses-permission')}
if not {'android.permission.READ_CALENDAR', 'android.permission.WRITE_CALENDAR'} <= permissions:
    sys.exit('AAB is missing Calendar Provider permissions.')
if not any(node.get(android + 'scheme') == 'msauth' and
           node.get(android + 'host') == root.get('package') and
           node.get(android + 'path') == sys.argv[2]
           for node in root.findall('.//intent-filter/data')):
    sys.exit('AAB is missing the Microsoft redirect for the installed app-signing certificate.')
PYTHON
  log 'PASSED: AAB 16 KB alignment, calendar permissions, and Microsoft redirect host and path.'
else
  log 'BLOCKED: set BUNDLETOOL_JAR to a local bundletool jar to verify the AAB.'
  exit 1
fi
log "Inspection report: $report"
