#!/usr/bin/env bash
set -euo pipefail

app_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source_dir="$app_dir/lib"
android_dir="$app_dir/android"
web_downloads="$app_dir/web/downloads"
web_bundle_downloads="$app_dir/build/web/downloads"

export FLUTTER_SUPPRESS_ANALYTICS=true
export DART_SUPPRESS_ANALYTICS=true

cd "$app_dir"

echo '== Flutter static analysis =='
flutter analyze

echo '== Flutter test suite =='
flutter test

echo '== OWASP / Discipline-16 source and manifest checks =='
if rg -n -i --pcre2 "\b(api[_-]?key|secret|access[_-]?token|password)\b\s*[:=]\s*['\"][^'\"]{8,}" "$source_dir" "$android_dir/app/src/main"; then
  echo 'Security check failed: possible hardcoded credential.' >&2
  exit 1
fi
if rg -n --pcre2 'eval\s*\(|new\s+Function\s*\(|innerHTML|dangerouslySetInnerHTML' "$source_dir" "$android_dir/app/src/main"; then
  echo 'Security check failed: dynamic code execution or raw HTML injection API found.' >&2
  exit 1
fi
if rg -n -i --pcre2 '\b(SELECT|INSERT|UPDATE|DELETE)\b.*\$\{?[A-Za-z_]' "$source_dir" "$android_dir/app/src/main"; then
  echo 'Security check failed: possible SQL interpolation.' >&2
  exit 1
fi
if rg -n -i 'firebase_analytics|firebaseanalytics|mixpanel|amplitude|posthog|segment\.analytics|sentry|crashlytics|analytics.*logevent' "$source_dir" "$android_dir/app/src/main"; then
  echo 'Security check failed: analytics or telemetry integration found.' >&2
  exit 1
fi

python3 - "$android_dir/app/src/main/AndroidManifest.xml" <<'PY'
import sys
import xml.etree.ElementTree as ET

android = "{http://schemas.android.com/apk/res/android}"
manifest = ET.parse(sys.argv[1]).getroot()
allowed = {
    "android.permission.FOREGROUND_SERVICE",
    "android.permission.FOREGROUND_SERVICE_SPECIAL_USE",
    "android.permission.FOREGROUND_SERVICE_MEDIA_PLAYBACK",
    "android.permission.POST_NOTIFICATIONS",
    "android.permission.SCHEDULE_EXACT_ALARM",
    "android.permission.WAKE_LOCK",
    "android.permission.VIBRATE",
    "android.permission.RECEIVE_BOOT_COMPLETED",
}
declared = {item.attrib.get(android + "name", "") for item in manifest.findall("uses-permission")}
unexpected = sorted(declared - allowed)
if unexpected:
    raise SystemExit("Security check failed: unexpected Android permission(s): " + ", ".join(unexpected))
application = manifest.find("application")
if application is None:
    raise SystemExit("Security check failed: Android application element is missing.")
for component in list(application):
    if component.tag.rsplit("}", 1)[-1] in {"service", "receiver"}:
        name = component.attrib.get(android + "name", "(unnamed)")
        if component.attrib.get(android + "exported") != "false":
            raise SystemExit(f"Security check failed: internal component {name} must be non-exported.")
print("Security checks passed: no matched secret, injection, SQL interpolation, telemetry, or unexpected/exported Android component.")
PY

echo '== Flutter Web release =='
flutter build web --release

mkdir -p "$web_downloads" "$web_bundle_downloads"
apk="$app_dir/build/app/outputs/flutter-apk/app-release.apk"
if [[ -n "${ANDROID_SDK_ROOT:-${ANDROID_HOME:-}}" ]] && command -v java >/dev/null 2>&1 && [[ -x "$android_dir/gradlew" ]] && [[ -f "$android_dir/gradle/wrapper/gradle-wrapper.jar" ]]; then
  echo '== Android release APK =='
  flutter build apk --release
  if [[ ! -s "$apk" ]]; then
    echo "Android build reported success but APK is missing: $apk" >&2
    exit 1
  fi
  cp "$apk" "$web_downloads/composite-pomodoro-timer-android.apk"
  cp "$apk" "$web_bundle_downloads/composite-pomodoro-timer-android.apk"
  echo 'APK staged in app/web/downloads and app/build/web/downloads.'
else
  echo 'Android APK build skipped: this host is missing one or more prerequisites (JDK, ANDROID_SDK_ROOT/ANDROID_HOME, android/gradlew, android/gradle/wrapper/gradle-wrapper.jar).'
  echo 'Install/configure the Android toolchain and restore the Gradle wrapper, then rerun this script.'
  echo 'Flutter Android project files and app-level Gradle configuration were found; APK build readiness is not verified on this host.'
fi

echo '== Release outputs =='
echo "Web bundle: $app_dir/build/web"
if [[ -s "$web_downloads/composite-pomodoro-timer-android.apk" ]]; then
  ls -lh "$web_downloads/composite-pomodoro-timer-android.apk" "$web_bundle_downloads/composite-pomodoro-timer-android.apk"
else
  echo 'APK: not produced (Android toolchain unavailable).'
fi
