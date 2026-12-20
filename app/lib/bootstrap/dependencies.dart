import 'package:flutter/foundation.dart';

import 'contracts.dart';

class AppDependencies {
  const AppDependencies({required this.storage, required this.timer});

  final StorageAdapter storage;
  final TimerPort timer;

  factory AppDependencies.defaults() => AppDependencies(
    storage: InMemoryStorageAdapter(),
    timer: IdleTimerPort(),
  );
}

/// A replaceable bootstrap store used for previews and tests.
class InMemoryStorageAdapter implements StorageAdapter {
  InMemoryStorageAdapter({
    TimerSettings? settings,
    List<SessionRecord>? sessions,
  }) : _settings = settings ?? const TimerSettings(),
       _sessions = List.of(sessions ?? const []);

  TimerSettings _settings;
  final List<SessionRecord> _sessions;

  @override
  Future<TimerSettings> readSettings() async => _settings;

  @override
  Future<void> writeSettings(TimerSettings settings) async =>
      _settings = settings;

  @override
  Future<List<SessionRecord>> readSessions() async =>
      List.unmodifiable(_sessions);
}

/// Inert default until the timer engine/platform adapter is registered.
class IdleTimerPort implements TimerPort {
  final ValueNotifier<TimerSnapshot> _snapshot = ValueNotifier(
    const TimerSnapshot(
      category: TimerCategory.work,
      phase: TimerPhase.focus,
      status: TimerStatus.idle,
    ),
  );

  @override
  ValueListenable<TimerSnapshot> get snapshot => _snapshot;

  @override
  Future<void> start(TimerCategory category, TimerSettings settings) async {
    final minutes = category == TimerCategory.screenBreak
        ? 20
        : settings.focusMinutes;
    _snapshot.value = TimerSnapshot(
      category: category,
      phase: category == TimerCategory.screenBreak
          ? TimerPhase.screenTime
          : TimerPhase.focus,
      status: TimerStatus.running,
      remaining: Duration(minutes: minutes),
      deadlineUtc: DateTime.now().toUtc().add(Duration(minutes: minutes)),
    );
  }

  @override
  Future<void> pause() async => _snapshot.value = TimerSnapshot(
    category: _snapshot.value.category,
    phase: _snapshot.value.phase,
    status: TimerStatus.paused,
    remaining: _snapshot.value.remaining,
  );

  @override
  Future<void> resume() async {}

  @override
  Future<void> stop() async => _snapshot.value = TimerSnapshot(
    category: _snapshot.value.category,
    phase: _snapshot.value.phase,
    status: TimerStatus.idle,
  );

  @override
  Future<void> reconcile() async {}
}
