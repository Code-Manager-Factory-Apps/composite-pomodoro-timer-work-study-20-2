# Composite Pomodoro Timer

Flutter application source for Work, Study, and 20-20-20 screen-break timers.

## Build and validate locally

Install Flutter 3.50.3 with Dart 3.14.3. To build Android, also install a JDK 17 runtime and Android SDK/command-line tools, then set `JAVA_HOME` and `ANDROID_SDK_ROOT` (or `ANDROID_HOME`). Accept the Android SDK licenses and ensure the Android platform and build tools required by the installed Flutter version are available.

From this directory:

```sh
flutter pub get
flutter analyze
flutter test
flutter build web --release
flutter build apk --release
```

Run the end-to-end validation and packaging helper with:

```sh
./tool/verify_and_package.sh
```

The helper runs analysis, tests, a source and Android-manifest security check, and the Web release build. When Android prerequisites are available, it also builds a release APK and stages it at `web/downloads/composite-pomodoro-timer-android.apk` and `build/web/downloads/composite-pomodoro-timer-android.apk`. The release build currently uses the Android Gradle debug signing key in `android/app/build.gradle.kts`; this is suitable for local installation/testing, not a Play Store release. Keep private signing material outside source control before public store distribution.

## Install the Android APK

Copy `web/downloads/composite-pomodoro-timer-android.apk` to the phone or download it from the hosted Web app. On Android, open the APK and allow installation from that source if prompted, then install and launch **Composite Pomodoro**. The first run may request notification and exact-alarm access; grant them for background timer reminders. Android settings can change these permissions later.

## Architecture and data

- `lib/models/` contains timer kinds, settings, timer state, and completed session records.
- `lib/storage/storage_adapter.dart` defines the persistence boundary. `tier1_local_storage.dart` stores settings, timer slots, and session history locally; `pomodoro_repository.dart` provides daily and weekly aggregation and idempotent completion logging. `tier_stubs.dart` documents future storage tiers without enabling network access.
- `lib/screens/` and `lib/widgets/` contain timer screen and presentation components. `assets/audio/loud_bell.wav` is the bundled reminder sound.
- `android/app/src/main/` contains the Android method-channel entry point, persistent timer store, foreground notification service, alarm and action receivers, reboot recovery receiver, and alarm sound/vibration service. The manifest keeps internal services and receivers non-exported and declares only timer-related notification, alarm, wake-lock, vibration, and boot permissions.
- `web/` is the Flutter Web shell; Flutter writes its release bundle to `build/web/`. Downloads are copied into that bundle after build so a static host can serve the APK directly.

All timer and session data is intended to remain local. The app does not require accounts, server storage, analytics, ads, or network access for its timer/storage features.

## Current integration status

The timer models, repository, screen components, Android timer services, and focused tests are present. However, the current `lib/main.dart` still starts Flutter's starter counter screen instead of wiring the timer screen and platform timer bridge into the shipped app. As a result, passing tests and successful release builds do not yet demonstrate the user-facing timer flow or end-to-end Android background behavior. That integration needs to be completed before treating this artifact as a functional timer release.
