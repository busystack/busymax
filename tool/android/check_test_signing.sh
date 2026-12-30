#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/../.."
config=android/key.properties
if [[ -e "$config" || -L "$config" ]]; then
  echo 'Run signing verification in a clean checkout without android/key.properties.' >&2
  exit 1
fi

fixture="$(mktemp -d)"
created_config=false
cleanup() {
  if $created_config; then rm -f "$config"; fi
  rm -rf "$fixture"
}
trap cleanup EXIT
keytool -genkeypair -storetype PKCS12 -keyalg RSA -keysize 2048 \
  -dname 'CN=BusyMax Signing Fixture' -validity 7 -alias fixture \
  -keystore "$fixture/fixture.p12" -storepass fixture-password \
  -keypass fixture-password > "$fixture/keytool.log" 2>&1
(
  set -o noclobber
  cat > "$config" <<EOF
storeFile=$fixture/fixture.p12
storePassword=fixture-password
keyPassword=fixture-password
keyAlias=fixture
EOF
)
created_config=true

sha256_from_report() {
  awk '/^SHA-256: / {print tolower($2); exit}' | tr -d ':'
}
fixture_cert="$(keytool -list -v -keystore "$fixture/fixture.p12" \
  -storepass fixture-password -alias fixture | sed -n 's/^[[:space:]]*SHA256: //p' | tr -d ':' | tr '[:upper:]' '[:lower:]')"
# Unit tests and lint do not provision a debug keystore on fresh CI runners.
# Let AGP create its standard key before asking for signing fingerprints.
android/gradlew -p android :app:validateSigningDebug :app:signingReport > "$fixture/production-report"
configured_cert="$(sed -n '/^Variant: release$/,/^---/p' "$fixture/production-report" | sha256_from_report)"
if [[ -z "$fixture_cert" || "$configured_cert" != "$fixture_cert" ]]; then
  echo 'The release configuration did not select the competing fixture key.' >&2
  exit 1
fi

for qa in busymaxNextcloudQa busymaxCalDavQa; do
  if android/gradlew -p android :app:signingReport -P"$qa=true" -PbusymaxTestSigning=false > "$fixture/rejection" 2>&1; then
    echo "QA package accepted a build without explicit test signing." >&2
    exit 1
  fi
  grep -Fq 'DAV QA requires busymaxTestSigning=true' "$fixture/rejection"
  android/gradlew -p android :app:signingReport -P"$qa=true" -PbusymaxTestSigning=true > "$fixture/$qa"
  debug_cert="$(sed -n '/^Variant: debug$/,/^---/p' "$fixture/$qa" | sha256_from_report)"
  release_cert="$(sed -n '/^Variant: release$/,/^---/p' "$fixture/$qa" | sha256_from_report)"
  if [[ -z "$debug_cert" || "$debug_cert" = "$fixture_cert" || "$release_cert" != "$debug_cert" ]]; then
    echo "Failed to verify the debug signing identity for $qa." >&2
    exit 1
  fi
done

tool/android/build_release.sh --all --test-signing --allow-unconfigured-providers
sdk="${ANDROID_SDK_ROOT:-${ANDROID_HOME:?Set the Android SDK location}}"
apk=build/app/outputs/flutter-apk/app-release.apk
aab=build/app/outputs/bundle/release/app-release.aab
apk_cert="$("$sdk/build-tools/37.0.0/apksigner" verify --print-certs "$apk" \
  | sed -n 's/^.* certificate SHA-256 digest: //p')"
jarsigner -verify "$aab" > "$fixture/bundle-verification"
aab_cert="$(keytool -printcert -jarfile "$aab" \
  | sed -n 's/^[[:space:]]*SHA256: //p' | tr -d ':' | tr '[:upper:]' '[:lower:]')"
if [[ "$apk_cert" != "$debug_cert" || "$aab_cert" != "$debug_cert" ]]; then
  echo 'The test-signed APK and AAB must both use the verified debug certificate.' >&2
  exit 1
fi
echo 'Verified both release artifacts and both QA signing configurations use the debug identity.'
