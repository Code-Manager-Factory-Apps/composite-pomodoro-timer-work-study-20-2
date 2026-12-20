# Signing Inputs & Platform Prerequisites

This document specifies the signing inputs, toolchain prerequisites, and packaging steps for all five target platforms without storing any credentials or secret material in the repository.

## 1. Android Release Signing (APK)

### Current Repository State
`app/android/app/build.gradle.kts` currently configures `buildTypes.release` with `signingConfigs.getByName("debug")` and `minSdk = maxOf(flutter.minSdkVersion, 24)`. Before distributing the public APK, release signing must be wired to an external keystore via `key.properties` or CI environment variables.

### Required Signing Inputs (Out-of-Band / CI Secrets)
Never commit `.jks`, `.keystore`, or `key.properties` to git. Provide these inputs via local environment / untracked `app/android/key.properties` or GitHub Actions secrets:

| Secret / Property | Purpose | Notes |
| --- | --- | --- |
| `ANDROID_KEYSTORE_BASE64` | Base64-encoded PKCS12 upload/release keystore | Decoded at build time to a temporary path outside git |
| `ANDROID_STORE_PASSWORD` | Keystore password | Masked in CI logs |
| `ANDROID_KEY_ALIAS` | Key alias inside the keystore | e.g., `composite-pomodoro-release` |
| `ANDROID_KEY_PASSWORD` | Private key password | Masked in CI logs |

### Generating a Local Release Keystore (One-Time, Outside Repo)
```sh
keytool -genkeypair -v \
  -keystore "$HOME/.android-keys/composite-pomodoro-release.p12" \
  -storetype PKCS12 \
  -keyalg RSA -keysize 2048 \
  -validity 10000 \
  -alias composite-pomodoro-release
```

### Building & Verifying the Signed APK
```sh
cd app
flutter build apk --release --target-platform android-arm64,android-arm,android-x64
apksigner verify --verbose --print-certs build/app/outputs/flutter-apk/app-release.apk
```

### Physical Device Smoke Test Checklist
1. Install via `adb install -r build/app/outputs/flutter-apk/app-release.apk`.
2. Grant notification and exact-alarm permissions when prompted.
3. Start a Work Pomodoro, lock the screen, and swipe the app from Recents.
4. Verify the persistent notification updates and the loud bell + vibration fire on completion.
5. Repeat for Study Pomodoro and 20-20-20 Screen-break (confirming the eye-break message).

---

## 2. Platform Toolchain Prerequisites

| Platform | Required Runner | Required Tools / SDKs | Runner Directory |
| --- | --- | --- | --- |
| **Android** | Linux / macOS / Windows | Android SDK (API 34+), Java 17, Gradle (AGP `9.3.1`, Kotlin `2.4.20`), `adb` | `app/android/` (present) |
| **Linux** | Ubuntu x64 | `clang`, `cmake`, `ninja`, `pkg-config`, `libgtk-3-dev`, `libblkid-dev`, `liblzma-dev` | `app/linux/` (pending generation) |
| **Windows** | Windows x64 | Visual Studio 2022 (Desktop development with C++), Windows 10/11 SDK | `app/windows/` (pending generation) |
| **macOS** | macOS arm64/x64 | Xcode (Command Line Tools), CocoaPods | `app/macos/` (pending generation) |
| **iOS** | macOS arm64 | Xcode, CocoaPods, Apple Developer / `--no-codesign` for CI validation | `app/ios/` (pending generation) |

### Generating Missing Desktop / iOS Runner Scaffolds
When platform owners enable desktop and iOS targets in `app/`, run:
```sh
cd app
flutter create --platforms=linux,windows,macos,ios .
```

### Desktop & iOS Build Commands (CI / Capable Runners)
- **Linux**:
  ```sh
  cd app && flutter build linux --release
  tar -czf ../release/native/composite-pomodoro-timer-0.1.0+1-linux-x64.tar.gz \
    -C build/linux/x64/release/bundle .
  ```
- **Windows**:
  ```powershell
  cd app; flutter build windows --release
  Compress-Archive -Path build\windows\x64\runner\Release\* `
    -DestinationPath ..\release\native\composite-pomodoro-timer-0.1.0+1-windows-x64.zip -Force
  ```
- **macOS**:
  ```sh
  cd app && flutter build macos --release
  ditto -c -k --sequesterRsrc --keepParent \
    "build/macos/Build/Products/Release/composite_pomodoro_timer.app" \
    "../release/native/composite-pomodoro-timer-0.1.0+1-macos-universal.zip"
  ```
- **iOS (CI Validation)**:
  ```sh
  cd app && flutter build ios --release --no-codesign
  ```
