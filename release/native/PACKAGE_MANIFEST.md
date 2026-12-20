# Package Manifest

Target downloadable packages for **Composite Pomodoro Timer** (`0.1.0+1`).

| Platform | Artifact Filename | Version | Supported Architectures | Package Format | Installation Prerequisites |
| --- | --- | --- | --- | --- | --- |
| **Android** | `composite-pomodoro-timer-0.1.0+1-android-universal.apk` | `0.1.0+1` | `arm64-v8a`, `armeabi-v7a`, `x86_64` | Signed APK | Android 7.0+ (API 24+); allow install from unknown sources if sideloading; grant Notification + Exact Alarm permissions |
| **Linux** | `composite-pomodoro-timer-0.1.0+1-linux-x64.tar.gz` | `0.1.0+1` | `x86_64` (`linux-x64`) | Compressed bundle (`.tar.gz`) | 64-bit Linux with GTK 3 (`libgtk-3-0`), GLib, and X11 or Wayland display server; extract and run `./composite_pomodoro_timer` |
| **Windows** | `composite-pomodoro-timer-0.1.0+1-windows-x64.zip` | `0.1.0+1` | `x86_64` (`windows-x64`) | Portable ZIP archive | Windows 10/11 (64-bit); Microsoft Visual C++ Redistributable 2015–2022 (x64); extract and run `composite_pomodoro_timer.exe` |
| **macOS** | `composite-pomodoro-timer-0.1.0+1-macos-universal.zip` | `0.1.0+1` | `arm64` + `x86_64` (Universal) | Zipped `.app` bundle | macOS 12+; extract `composite_pomodoro_timer.app` to `/Applications`; if unsigned/ad-hoc, right-click -> Open to clear Gatekeeper |
| **iOS** | `Runner.app` (CI validation artifact, `--no-codesign`) | `0.1.0+1` | `arm64` | Unsigned `.app` bundle | Validated via `flutter build ios --release --no-codesign` on macOS runner; device installation requires Apple Developer signing & provisioning |

## Verification Commands

After building packages on their respective runners, generate and verify `SHA256SUMS.txt`:
```sh
cd release/native
sha256sum composite-pomodoro-timer-0.1.0+1-* > SHA256SUMS.txt
./verify_packages.sh
```
