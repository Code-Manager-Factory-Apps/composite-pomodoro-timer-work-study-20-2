# Native Builds & Downloadable Packages

Release engineering documentation, package manifest, signing prerequisites, verification tooling, and build evidence for **Composite Pomodoro Timer** (`composite_pomodoro_timer`, version `0.1.0+1`).

## Contents

- [SIGNING_AND_PREREQUISITES.md](SIGNING_AND_PREREQUISITES.md) — Android release signing inputs (without credentials), platform SDK/toolchain prerequisites, and CI secret names.
- [PACKAGE_MANIFEST.md](PACKAGE_MANIFEST.md) — Target artifact filenames, versions, supported architectures, installation prerequisites, and smoke-test checklists.
- [BUILD_EVIDENCE.md](BUILD_EVIDENCE.md) — Exact local verification results, observed repository state, and runner limitations for the five-platform validation workflow.
- [verify_packages.sh](verify_packages.sh) — Verification script for checksums, APK signatures (when `apksigner` is available), and credential hygiene.

## Target Application Metadata

- **Package name**: `composite_pomodoro_timer`
- **Version**: `0.1.0+1` (from `app/pubspec.yaml`)
- **Android Application ID**: `com.ahmed.pomodoro.composite_pomodoro_timer`
- **Android Min SDK**: `24` (Android 7.0)
- **Flutter / Dart**: `3.50.x` / `3.14.x`

## Security & Hygiene

- No keystores (`.jks`, `.keystore`), `key.properties`, passwords, or signing tokens are stored in this directory or committed to git.
- All release artifacts are verified with SHA-256 checksums before publishing to the hosted download page.
