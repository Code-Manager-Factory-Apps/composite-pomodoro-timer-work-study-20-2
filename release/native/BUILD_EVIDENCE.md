# Native Build & Validation Evidence

Recorded in the Slice 8 isolated worktree (`slice/08-native-builds-and-downloadab`).

## 1. Local Environment & Toolchain Check

- **Host OS**: Ubuntu 26.04.1 LTS (`linux-x64`, kernel `7.0.0-48-generic`)
- **Flutter SDK**: `3.50.3` (channel `stable`, `/opt/flutter`)
- **Dart SDK**: `3.14.3`
- **Linux Desktop Toolchain**:
  - `clang`: Ubuntu clang `21.1.8`
  - `cmake`: `4.2.3`
  - `ninja`: `1.13.2`
  - `pkg-config`: `2.5.1`
- **Android Toolchain**: Not installed in this container (`flutter doctor -v` reported `Unable to locate Android SDK`; `adb`, `keytool`, and `java` are not present).
- **Windows / macOS / iOS Toolchains**: Not available on this Linux host.

## 2. Verified Checks (Local)

| Check | Command | Result | Notes |
| --- | --- | --- | --- |
| Static analysis | `cd app && flutter analyze` | **PASS** (`No issues found!`) | Ran in 8.9s |
| Unit & widget tests | `cd app && flutter test` | **PASS** (`+36: All tests passed!`) | Covers storage, portable file port, and app bootstrap tests |
| Credential & artifact hygiene | `release/native/verify_packages.sh` | **PASS** | Verifies no keystores or `key.properties` are committed |

## 3. Observed Repository State

- `app/pubspec.yaml`: `composite_pomodoro_timer` version `0.1.0+1`, Dart `>=3.14.0 <4.0.0`, Flutter `>=3.50.0 <3.51.0`.
- `app/android/app/build.gradle.kts`: `applicationId = "com.ahmed.pomodoro.composite_pomodoro_timer"`, `minSdk = maxOf(flutter.minSdkVersion, 24)`, `buildTypes.release` currently uses `signingConfigs.getByName("debug")`.
- `app/android/app/src/main/AndroidManifest.xml`: Declares `POST_NOTIFICATIONS`, `SCHEDULE_EXACT_ALARM`, `WAKE_LOCK`, `VIBRATE`, `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_MEDIA_PLAYBACK`, `RECEIVE_BOOT_COMPLETED`, `USE_FULL_SCREEN_INTENT`, `TimerAlarmReceiver`, `BootReceiver`, and `CompletionAlarmService`.
- Missing platform runner scaffolds in current worktree: `app/linux/`, `app/windows/`, `app/macos/`, and `app/ios/` are not yet generated in `app/`.

## 4. Runner Limitations & Pending Five-Platform CI Steps

1. **Android Signed APK & Physical Device Smoke Test**:
   - **Limitation**: No Android SDK, Java/keytool, `adb`, or physical Android device is attached to this headless Linux container.
   - **Next Step**: Run on an Android-capable CI runner with `ANDROID_KEYSTORE_BASE64`, `ANDROID_STORE_PASSWORD`, `ANDROID_KEY_ALIAS`, and `ANDROID_KEY_PASSWORD` secrets, then smoke-test the signed APK on a physical Android device per `SIGNING_AND_PREREQUISITES.md`.
2. **Linux Desktop Package**:
   - **Limitation**: Local `clang`/`cmake`/`ninja` toolchain is healthy, but `app/linux/` runner files are not present in this worktree (and `app/` is outside Slice 8's file ownership).
   - **Next Step**: Once `app/linux/` is merged, run `flutter build linux --release`, archive the bundle, extract, and launch on Linux x64.
3. **Windows Desktop Package**:
   - **Limitation**: Requires a Windows runner with Visual Studio 2022 C++ Desktop workload and `app/windows/`.
   - **Next Step**: Build via the five-platform GitHub Actions workflow, extract the ZIP, and launch `composite_pomodoro_timer.exe`.
4. **macOS Desktop Package & iOS Build Validation**:
   - **Limitation**: Requires a macOS runner with Xcode and CocoaPods, plus `app/macos/` and `app/ios/`.
   - **Next Step**: Build macOS `.app` ZIP and run `flutter build ios --release --no-codesign` on the macOS CI runner.
