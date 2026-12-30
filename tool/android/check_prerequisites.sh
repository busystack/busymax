#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
require_provider=false
require_signing=false
for argument in "$@"; do
  case "$argument" in
    --require-provider-config) require_provider=true ;;
    --require-signing) require_signing=true ;;
    *) echo "Unknown option: $argument" >&2; exit 64 ;;
  esac
done

flutter_bin="${BUSYMAX_FLUTTER_EXECUTABLE:-$(command -v flutter || true)}"
if [[ -z "$flutter_bin" || ! -x "$flutter_bin" ]]; then
  echo 'Flutter is missing. Install Flutter 3.50.4 and put it on PATH.' >&2
  exit 1
fi
flutter_bin="$(readlink -f "$flutter_bin")"
dart_bin="$(dirname "$flutter_bin")/cache/dart-sdk/bin/dart"
if [[ ! -x "$dart_bin" ]]; then
  echo 'The bundled Dart executable could not be found beside Flutter.' >&2
  exit 1
fi
"$dart_bin" "$repo_root/tool/verify_flutter_sdk.dart" \
  --flutter "$flutter_bin" \
  --dart "$dart_bin" \
  --expected-flutter 3.50.4 \
  --expected-dart 3.14.4

# The Wrapper prefers JAVA_HOME. Flutter can independently select Studio's JDK.
check_jdk() {
  local java_bin="$1" version
  if [[ -x "$java_bin" && -x "$(dirname "$java_bin")/javac" ]]; then
    version="$("$java_bin" -version 2>&1 | sed -n 's/.*version "\([^"]*\)".*/\1/p')"
    if [[ "${version%%.*}" == 17 ]]; then return 0; fi
  fi
  echo "$2 requires JDK 17. Found ${version:-no JDK} at ${java_bin:-unknown path}." >&2
  echo 'Set JAVA_HOME to JDK 17 and run flutter config --jdk-dir="$JAVA_HOME".' >&2
  exit 1
}
java_bin="$(command -v java || true)"
if [[ -n "${JAVA_HOME:-}" ]]; then java_bin="$JAVA_HOME/bin/java"; fi
check_jdk "$java_bin" 'Gradle'
flutter_java="$("$flutter_bin" doctor -v | sed -n 's/^.*Java binary at: //p')"
check_jdk "$flutter_java" 'Flutter'

# Gradle 9.9.4, https://gradle.org/release-checksums/
wrapper_jar="$repo_root/android/gradle/wrapper/gradle-wrapper.jar"
wrapper_properties="$repo_root/android/gradle/wrapper/gradle-wrapper.properties"
if [[ ! -x "$repo_root/android/gradlew" ]] ||
    ! grep -Fxq 'distributionUrl=https\://services.gradle.org/distributions/gradle-9.9.4-all.zip' "$wrapper_properties" ||
    ! grep -Fxq 'distributionSha256Sum=69da9326e9172e435e986b750a438985ebd0b5ba2b908150f4e04b3be18f15d1' "$wrapper_properties" ||
    ! echo "621008afc4f5d59357fcf06ffa644dd5aade5e091bdc363742710445f73cdaf8  $wrapper_jar" | sha256sum --check; then
  echo 'Restore the Gradle 9.9.4 Wrapper from the repository.' >&2
  exit 1
fi

sdk_root="${ANDROID_SDK_ROOT:-${ANDROID_HOME:-}}"
if [[ -z "$sdk_root" && -f "$repo_root/android/local.properties" ]]; then
  sdk_root="$(sed -n 's/^sdk\.dir=//p' "$repo_root/android/local.properties" | head -n 1)"
fi
if [[ -z "$sdk_root" || ! -d "$sdk_root" ]]; then
  echo 'Set ANDROID_SDK_ROOT or android/local.properties to an Android SDK.' >&2
  exit 1
fi
if [[ ! -d "$sdk_root/platforms/android-37" && ! -d "$sdk_root/platforms/android-37.0" ]]; then
  echo 'Android SDK platform API 37 is required.' >&2
  exit 1
fi
if [[ ! -d "$sdk_root/build-tools/37.0.0" ]]; then
  echo 'Android SDK Build Tools 37.0.0 are required.' >&2
  exit 1
fi

config="$repo_root/android/busymax.android.properties"
if $require_provider; then
  if [[ ! -f "$config" ]]; then
    echo 'Copy android/busymax.android.properties.example to android/busymax.android.properties and configure the public provider registrations.' >&2
    exit 1
  fi
  for key in microsoft.signatureHash; do
    if ! grep -Eq "^${key//./\\.}=.+" "$config"; then
      echo "Android public configuration is missing $key." >&2
      exit 1
    fi
  done
fi

if $require_signing; then
  signing="$repo_root/android/key.properties"
  if [[ ! -f "$signing" ]]; then
    echo 'Production signing requires an untracked android/key.properties file.' >&2
    exit 1
  fi
  for key in storeFile storePassword keyAlias keyPassword; do
    if ! grep -Eq "^${key}=.+" "$signing"; then
      echo "Android signing configuration is missing $key." >&2
      exit 1
    fi
  done
fi

echo 'PASSED: Flutter 3.50.4, bundled Dart 3.14.4, JDK 17, Gradle 9.9.4 Wrapper, Android API 37, and Build Tools 37.0.0 are available.'
echo "Flutter: $flutter_bin"
echo "Android SDK: $sdk_root"
