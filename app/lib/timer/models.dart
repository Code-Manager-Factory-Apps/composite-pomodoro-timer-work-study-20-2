import 'package:flutter/foundation.dart';

enum TimerCategory { work, study, screenBreak }

enum TimerPhase { focus, shortBreak, longBreak, screenTime }

enum TimerStatus { idle, running, paused, finished, stopped }

@immutable
class TimerSettings {
  const TimerSettings({
    this.focusDuration = const Duration(minutes: 25),
    this.shortBreakDuration = const Duration(minutes: 5),
    this.longBreakDuration = const Duration(minutes: 15),
    this.workTarget = 6,
    this.studyTarget = 6,
  });

  final Duration focusDuration;
  final Duration shortBreakDuration;
  final Duration longBreakDuration;
  final int workTarget;
  final int studyTarget;

  void validate() {
    if (focusDuration <= Duration.zero ||
        shortBreakDuration <= Duration.zero ||
        longBreakDuration <= Duration.zero ||
        workTarget < 0 ||
        studyTarget < 0) {
      throw ArgumentError('Timer durations and targets must be positive.');
    }
  }
}

@immutable
class TimerSnapshot {
  const TimerSnapshot({
    required this.timerId,
    required this.generation,
    required this.category,
    required this.phase,
    required this.status,
    required this.remaining,
    this.deadlineUtc,
    this.completionReceipt,
  });

  final String? timerId;
  final int generation;
  final TimerCategory? category;
  final TimerPhase? phase;
  final TimerStatus status;

  /// Stored while paused; while running derive the display from deadlineUtc.
  final Duration remaining;
  final DateTime? deadlineUtc;
  final CompletionReceipt? completionReceipt;

  static const idle = TimerSnapshot(
    timerId: null,
    generation: 0,
    category: null,
    phase: null,
    status: TimerStatus.idle,
    remaining: Duration.zero,
  );

  Duration remainingAt(DateTime nowUtc) {
    if (status == TimerStatus.running && deadlineUtc != null) {
      final value = deadlineUtc!.difference(nowUtc.toUtc());
      return value.isNegative ? Duration.zero : value;
    }
    return remaining;
  }
}

/// A durable, idempotent handoff from the runtime to local history storage.
@immutable
class CompletionReceipt {
  const CompletionReceipt({
    required this.id,
    required this.timerId,
    required this.generation,
    required this.category,
    required this.phase,
    required this.completedAtUtc,
    required this.creditedDay,
  });

  final String id;
  final String timerId;
  final int generation;
  final TimerCategory category;
  final TimerPhase phase;
  final DateTime completedAtUtc;

  /// UTC midnight whose year/month/day are the local calendar deadline date.
  final DateTime creditedDay;

  bool get creditsProgress =>
      phase == TimerPhase.focus || phase == TimerPhase.screenTime;
}

@immutable
class BreakOffer {
  const BreakOffer({required this.category, required this.phase});

  final TimerCategory category;
  final TimerPhase phase;
}

@immutable
class TimerProgress {
  const TimerProgress({required this.work, required this.study});

  final int work;
  final int study;

  int forCategory(TimerCategory category) => switch (category) {
    TimerCategory.work => work,
    TimerCategory.study => study,
    TimerCategory.screenBreak => 0,
  };
}
