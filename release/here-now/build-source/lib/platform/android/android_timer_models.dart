import 'package:flutter/foundation.dart';

import '../../bootstrap/contracts.dart';

@immutable
class AndroidPermissionStatus {
  const AndroidPermissionStatus({
    required this.notificationsGranted,
    required this.exactAlarmsGranted,
  });

  factory AndroidPermissionStatus.fromMap(Map<Object?, Object?> map) {
    return AndroidPermissionStatus(
      notificationsGranted: map['notificationsGranted'] as bool? ?? false,
      exactAlarmsGranted: map['exactAlarmsGranted'] as bool? ?? false,
    );
  }

  static const unknown = AndroidPermissionStatus(
    notificationsGranted: false,
    exactAlarmsGranted: false,
  );

  final bool notificationsGranted;
  final bool exactAlarmsGranted;

  bool get isClockGradeReady => notificationsGranted && exactAlarmsGranted;

  List<String> get missingPermissions => [
    if (!notificationsGranted) 'notifications',
    if (!exactAlarmsGranted) 'exactAlarms',
  ];

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AndroidPermissionStatus &&
          other.notificationsGranted == notificationsGranted &&
          other.exactAlarmsGranted == exactAlarmsGranted;

  @override
  int get hashCode => Object.hash(notificationsGranted, exactAlarmsGranted);
}

@immutable
class AndroidCompletionReceipt {
  const AndroidCompletionReceipt({
    required this.receiptId,
    required this.timerId,
    required this.generation,
    required this.category,
    required this.phase,
    required this.completedAtUtc,
    required this.creditedDay,
  });

  factory AndroidCompletionReceipt.fromMap(Map<Object?, Object?> map) {
    final completedMs = (map['completedAtUtcMs'] as num?)?.toInt() ?? 0;
    final dayString = map['creditedDay'] as String? ?? '1970-01-01';
    return AndroidCompletionReceipt(
      receiptId: map['receiptId'] as String? ?? '',
      timerId: map['timerId'] as String? ?? '',
      generation: (map['generation'] as num?)?.toInt() ?? 0,
      category: _parseCategory(map['category'] as String?),
      phase: _parsePhase(map['phase'] as String?),
      completedAtUtc: DateTime.fromMillisecondsSinceEpoch(
        completedMs,
        isUtc: true,
      ),
      creditedDay: _parseLocalDay(dayString),
    );
  }

  final String receiptId;
  final String timerId;
  final int generation;
  final TimerCategory category;
  final TimerPhase phase;
  final DateTime completedAtUtc;
  final DateTime creditedDay;

  SessionRecord toSessionRecord() => SessionRecord(
    id: receiptId,
    category: category,
    completedAtUtc: completedAtUtc,
    creditedDay: creditedDay,
  );
}

@immutable
class AndroidNativeSnapshot {
  const AndroidNativeSnapshot({
    required this.timerId,
    required this.generation,
    required this.category,
    required this.phase,
    required this.status,
    required this.remaining,
    this.deadlineUtc,
  });

  factory AndroidNativeSnapshot.fromMap(Map<Object?, Object?> map) {
    final deadlineMs = (map['deadlineUtcMs'] as num?)?.toInt();
    return AndroidNativeSnapshot(
      timerId: map['timerId'] as String? ?? '',
      generation: (map['generation'] as num?)?.toInt() ?? 0,
      category: _parseCategory(map['category'] as String?),
      phase: _parsePhase(map['phase'] as String?),
      status: _parseStatus(map['status'] as String?),
      remaining: Duration(
        milliseconds: (map['remainingMs'] as num?)?.toInt() ?? 0,
      ),
      deadlineUtc: deadlineMs == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(deadlineMs, isUtc: true),
    );
  }

  static const idle = AndroidNativeSnapshot(
    timerId: '',
    generation: 0,
    category: TimerCategory.work,
    phase: TimerPhase.focus,
    status: TimerStatus.idle,
    remaining: Duration.zero,
  );

  final String timerId;
  final int generation;
  final TimerCategory category;
  final TimerPhase phase;
  final TimerStatus status;
  final Duration remaining;
  final DateTime? deadlineUtc;

  TimerSnapshot toTimerSnapshot() => TimerSnapshot(
    category: category,
    phase: phase,
    status: status,
    remaining: remaining,
    deadlineUtc: deadlineUtc,
  );
}

@immutable
class AndroidReconcileResult {
  const AndroidReconcileResult({
    required this.snapshot,
    required this.receipts,
  });

  factory AndroidReconcileResult.fromMap(Map<Object?, Object?> map) {
    final rawSnapshot = map['snapshot'] as Map<Object?, Object?>? ?? const {};
    final rawReceipts = map['receipts'] as List<Object?>? ?? const [];
    return AndroidReconcileResult(
      snapshot: AndroidNativeSnapshot.fromMap(rawSnapshot),
      receipts: [
        for (final item in rawReceipts)
          if (item is Map<Object?, Object?>)
            AndroidCompletionReceipt.fromMap(item),
      ],
    );
  }

  final AndroidNativeSnapshot snapshot;
  final List<AndroidCompletionReceipt> receipts;
}

@immutable
class AndroidCompletionCopy {
  const AndroidCompletionCopy({required this.title, required this.body});

  static const String eyeBreakBody =
      'Look 20 feet (about 6 metres) away for 20 seconds.';

  final String title;
  final String body;

  factory AndroidCompletionCopy.forCompletion(
    TimerCategory category,
    TimerPhase phase,
  ) {
    if (category == TimerCategory.screenBreak ||
        phase == TimerPhase.screenTime) {
      return const AndroidCompletionCopy(
        title: 'Screen-break complete',
        body: eyeBreakBody,
      );
    }
    switch (phase) {
      case TimerPhase.shortBreak:
      case TimerPhase.longBreak:
        return const AndroidCompletionCopy(
          title: 'Break complete',
          body: 'Ready for your next focus session.',
        );
      case TimerPhase.focus:
      case TimerPhase.screenTime:
        final label = category == TimerCategory.study ? 'Study' : 'Work';
        return AndroidCompletionCopy(
          title: '$label session complete',
          body: 'Focus session finished. Time for a break.',
        );
    }
  }
}

TimerCategory _parseCategory(String? raw) {
  return switch (raw) {
    'study' => TimerCategory.study,
    'screenBreak' => TimerCategory.screenBreak,
    _ => TimerCategory.work,
  };
}

TimerPhase _parsePhase(String? raw) {
  return switch (raw) {
    'shortBreak' => TimerPhase.shortBreak,
    'longBreak' => TimerPhase.longBreak,
    'screenTime' => TimerPhase.screenTime,
    _ => TimerPhase.focus,
  };
}

TimerStatus _parseStatus(String? raw) {
  return switch (raw) {
    'running' => TimerStatus.running,
    'paused' => TimerStatus.paused,
    'finished' => TimerStatus.finished,
    _ => TimerStatus.idle,
  };
}

DateTime _parseLocalDay(String raw) {
  final parts = raw.split('-');
  if (parts.length != 3) {
    return DateTime(1970, 1, 1);
  }
  final year = int.tryParse(parts[0]) ?? 1970;
  final month = int.tryParse(parts[1]) ?? 1;
  final day = int.tryParse(parts[2]) ?? 1;
  return DateTime(year, month, day);
}
