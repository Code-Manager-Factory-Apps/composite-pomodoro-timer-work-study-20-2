# Composite Pomodoro Timer

Flutter 3.50 / Dart 3.14 app for Work, Study, and screen-break timers.

## Run

```sh
flutter pub get
flutter run -d chrome
```

The app shell exposes Timer, History, and Settings destinations. `AppDependencies`
is the composition boundary: provide a `StorageAdapter` and `TimerPort` in tests
or when platform implementations are registered. `InMemoryStorageAdapter` and
`IdleTimerPort` are lightweight bootstrap defaults; they keep the shell runnable
while the local persistence and platform timer adapters are integrated.

## Toolchain

The package constraint pins Flutter to 3.50.x and Dart to 3.14.x. No account,
network service, analytics package, or secret is required by the app shell.
