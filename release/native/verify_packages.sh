#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"

echo "==> Checking credential hygiene (no keystores or key.properties tracked)"
FORBIDDEN=$(find "$REPO_ROOT" -maxdepth 5 \
  \( -name '*.jks' -o -name '*.keystore' -o -name '*.p12' -o -name 'key.properties' \) \
  -not -path '*/.git/*' || true)
if [ -n "$FORBIDDEN" ]; then
  echo "ERROR: Found forbidden credential files in repository:"
  echo "$FORBIDDEN"
  exit 1
fi
echo "OK: No credential files found in repository."

if [ -f "$SCRIPT_DIR/SHA256SUMS.txt" ]; then
  echo "==> Verifying SHA256SUMS.txt"
  (cd "$SCRIPT_DIR" && sha256sum -c SHA256SUMS.txt)
else
  echo "INFO: SHA256SUMS.txt not present yet (packages not built in this lane)."
fi

APK_PATH="$SCRIPT_DIR/composite-pomodoro-timer-0.1.0+1-android-universal.apk"
if [ -f "$APK_PATH" ]; then
  if command -v apksigner >/dev/null 2>&1; then
    echo "==> Verifying Android APK signature"
    apksigner verify --verbose "$APK_PATH"
  else
    echo "INFO: apksigner not installed; skipping APK signature verification."
  fi
else
  echo "INFO: APK not present at $APK_PATH (requires Android SDK runner)."
fi

echo "==> Verification complete."
