# Release verification — Slice 9

Run date: 2026-12-20 (UTC environment date)

## Release status

- here.now: [https://brisk-fable-qv8s.here.now/](https://brisk-fable-qv8s.here.now/) published successfully as an anonymous public site. It is live and link-accessible, but expires at `2026-12-21T12:08:13.035Z` unless claimed. The claim URL is provided in the handoff so the owner can keep it permanently. No `HERENOW_API_KEY` was configured. See [here.now publishing docs](https://here.now/docs).
- The site folder is `release/here-now/`. Its root page links to the web app in `app/` and the Linux x64 archive in `downloads/`.
- Android APK, Windows, and macOS packages: not produced. This host is Linux-only; Java/Android build tools, an Android device, Xcode/macOS, and a Windows build environment are absent.
- Linux x64: Flutter release bundle built in an isolated copy of the app, then archived as `release/here-now/downloads/composite-pomodoro-linux-x64.tar.gz`.

## Build and checks

| Check | Result | Evidence |
| --- | --- | --- |
| `flutter analyze` | PASS, no issues | Flutter 3.50.3 / Dart 3.14.3 |
| `flutter test` | PASS, 39 tests | All tests passed |
| Web release build | PASS | `flutter create . --platforms web`; `flutter build web --release --base-href /app/ --output ../site` in `release/here-now/build-source` |
| Linux x64 release build | PASS | `flutter create . --platforms linux`; `flutter build linux --release` in `release/here-now/build-source` |
| Android APK build/install/run | NOT RUN | No Java/Android build toolchain and no connected Android device |
| Windows package | NOT RUN | Windows toolchain/host unavailable |
| macOS package | NOT RUN | Xcode/macOS host unavailable |
| Physical Android lock/background/Recents/process-death/idle tests | NOT RUN | No physical Android device available |
| Root-owned SAST gate | NOT AVAILABLE | This lane cannot read or execute the root-owned gate and no gate result was supplied |

The first direct web build command failed because `app/` has no Flutter web platform metadata. To keep outside-slice files untouched, web and Linux runner generation and builds were done from an isolated copy under `release/here-now/build-source`.

## Acceptance evidence and gaps

- Web bundle: `/` and `/app/` returned HTTP 200; `/app/flutter_bootstrap.js` and `/app/main.dart.js` returned HTTP 200; the deployed app has base path `/app/`. The computer-use browser host was unavailable, so no visual desktop browser interaction check was possible. **The required working web timer is not accepted:** `AppDependencies.defaults()` wires `IdleTimerPort` and `InMemoryStorageAdapter`; `IdleTimerPort` does not tick, resume, reconcile, or persist data. The live page labels this as a preview.
- Download page and Linux package: public root and package URL returned HTTP 200 without sign-in. Downloaded archive size was 9,559,412 bytes and SHA-256 matched the local archive: `f85da7497895126b15f90cb906d11170cebf62c03ba96c05abe60a9584d450dc`.
- APK/Windows/macOS download checks cannot pass until those artifacts are built and uploaded.
- APK fetched from the page: not applicable; no APK exists here.
- Settings, history, timer, and local-only storage: tests pass for their adapter/engine contracts, but the live default app wiring remains in-memory and inert, so end-to-end runtime, settings/history persistence, and durable local-only behavior are **not accepted**. No manual end-to-end desktop/browser or physical-device checks were available.
- Android notification controls, exact wake-up, screen-off completion, repeated alarm/vibration, and package installation: not verified on hardware.
- Linux archive SHA-256: `f85da7497895126b15f90cb906d11170cebf62c03ba96c05abe60a9584d450dc`.

## Required follow-up for a complete public release

1. Claim the anonymous here.now site using the exact claim URL in the handoff before the expiry time.
2. Open the public site in a desktop browser when a browser session is available.
3. Provide/re-run with the Android, Windows, and macOS build environments, then link and fetch-check the resulting public artifacts.
4. Install and exercise the APK on a physical Android device and record model, Android version, permissions, and timing results.
5. Attach the root-owned SAST gate result.
