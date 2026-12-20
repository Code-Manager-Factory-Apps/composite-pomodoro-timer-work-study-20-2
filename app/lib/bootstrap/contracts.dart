import 'package:flutter/foundation.dart';

enum TimerCategory { work, study, screenBreak }

enum TimerPhase { focus, shortBreak, longBreak, screenTime }

enum TimerStatus { idle, running, paused, finished }

@immutable
class TimerSnapshot {
  const TimerSnapshot({
    required this.category,
    required this.phase,
    required this.status,
    this.remaining = Duration.zero,
    this.deadlineUtc,
  });

  final TimerCategory category;
  final TimerPhase phase;
  final TimerStatus status;
  final Duration remaining;
  final DateTime? deadlineUtc;
}

@immutable
class SessionRecord {
  const SessionRecord({
    required this.id,
    required this.category,
    required this.completedAtUtc,
    required this.creditedDay,
  });

  final String id;
  final TimerCategory category;
  final DateTime completedAtUtc;
  final DateTime creditedDay;
}

@immutable
class TimerSettings {
  const TimerSettings({
    this.focusMinutes = 25,
    this.shortBreakMinutes = 5,
    this.longBreakMinutes = 15,
    this.workTarget = 6,
    this.studyTarget = 6,
  });

  final int focusMinutes;
  final int shortBreakMinutes;
  final int longBreakMinutes;
  final int workTarget;
  final int studyTarget;
}

/// Local data boundary. Implementations must keep all data on this device.
abstract interface class StorageAdapter {
  Future<TimerSettings> readSettings();
  Future<void> writeSettings(TimerSettings settings);
  Future<List<SessionRecord>> readSessions();
}

/// Timer engine boundary. The UI observes snapshots and requests state changes;
/// clock and background behavior belong to the selected platform implementation.
abstract interface class TimerPort {
  ValueListenable<TimerSnapshot> get snapshot;
  Future<void> start(TimerCategory category, TimerSettings settings);
  Future<void> pause();
  Future<void> resume();
  Future<void> stop();
  Future<void> reconcile();
}
