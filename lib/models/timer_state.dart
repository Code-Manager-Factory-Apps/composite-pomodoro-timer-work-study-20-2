import 'timer_kind.dart';

/// Persisted state for one independently-running timer slot.
class TimerSlotState {
  const TimerSlotState({
    required this.kind,
    this.phase = PomodoroPhase.focus,
    this.endAtEpochMs,
    this.remainingMsWhenPaused = 0,
    this.status = TimerStatus.idle,
    this.activeSessionId,
    this.cycleCount = 0,
    this.lastCompletedSessionId,
  }) : assert(remainingMsWhenPaused >= 0),
       assert(cycleCount >= 0);

  final TimerKind kind;
  final PomodoroPhase phase;
  final int? endAtEpochMs;
  final int remainingMsWhenPaused;
  final TimerStatus status;
  final String? activeSessionId;

  /// Number of completed focus sessions in this Pomodoro cycle.
  final int cycleCount;
  final String? lastCompletedSessionId;

  Map<String, Object?> toJson() => {
    'kind': kind.name,
    'phase': phase.name,
    'endAtEpochMs': endAtEpochMs,
    'remainingMsWhenPaused': remainingMsWhenPaused,
    'status': status.name,
    'activeSessionId': activeSessionId,
    'cycleCount': cycleCount,
    'lastCompletedSessionId': lastCompletedSessionId,
  };

  factory TimerSlotState.fromJson(Object? value) {
    if (value is! Map) {
      throw const FormatException('Invalid timer slot object');
    }
    final map = Map<String, dynamic>.from(value);
    final end = map['endAtEpochMs'];
    final remaining = map['remainingMsWhenPaused'];
    final cycle = map['cycleCount'];
    final sessionId = map['activeSessionId'];
    final lastCompletedId = map['lastCompletedSessionId'];
    if (end != null && end is! int) {
      throw const FormatException('Invalid endAtEpochMs');
    }
    if (remaining is! int || remaining < 0 || remaining > 86400000 * 365) {
      throw const FormatException('Invalid remainingMsWhenPaused');
    }
    if (cycle is! int || cycle < 0 || cycle > 1000000) {
      throw const FormatException('Invalid cycleCount');
    }
    if (sessionId != null &&
        (sessionId is! String || sessionId.isEmpty || sessionId.length > 200)) {
      throw const FormatException('Invalid activeSessionId');
    }
    if (lastCompletedId != null &&
        (lastCompletedId is! String ||
            lastCompletedId.isEmpty ||
            lastCompletedId.length > 200)) {
      throw const FormatException('Invalid lastCompletedSessionId');
    }
    return TimerSlotState(
      kind: TimerKind.fromJson(map['kind']),
      phase: PomodoroPhase.fromJson(map['phase']),
      endAtEpochMs: end as int?,
      remainingMsWhenPaused: remaining,
      status: TimerStatus.fromJson(map['status']),
      activeSessionId: sessionId as String?,
      cycleCount: cycle,
      lastCompletedSessionId: lastCompletedId as String?,
    );
  }

  TimerSlotState copyWith({
    PomodoroPhase? phase,
    int? endAtEpochMs,
    bool clearEndAtEpochMs = false,
    int? remainingMsWhenPaused,
    TimerStatus? status,
    String? activeSessionId,
    bool clearActiveSessionId = false,
    int? cycleCount,
    String? lastCompletedSessionId,
    bool clearLastCompletedSessionId = false,
  }) => TimerSlotState(
    kind: kind,
    phase: phase ?? this.phase,
    endAtEpochMs: clearEndAtEpochMs ? null : endAtEpochMs ?? this.endAtEpochMs,
    remainingMsWhenPaused: remainingMsWhenPaused ?? this.remainingMsWhenPaused,
    status: status ?? this.status,
    activeSessionId: clearActiveSessionId
        ? null
        : activeSessionId ?? this.activeSessionId,
    cycleCount: cycleCount ?? this.cycleCount,
    lastCompletedSessionId: clearLastCompletedSessionId
        ? null
        : lastCompletedSessionId ?? this.lastCompletedSessionId,
  );

  @override
  bool operator ==(Object other) =>
      other is TimerSlotState &&
      kind == other.kind &&
      phase == other.phase &&
      endAtEpochMs == other.endAtEpochMs &&
      remainingMsWhenPaused == other.remainingMsWhenPaused &&
      status == other.status &&
      activeSessionId == other.activeSessionId &&
      cycleCount == other.cycleCount &&
      lastCompletedSessionId == other.lastCompletedSessionId;

  @override
  int get hashCode => Object.hash(
    kind,
    phase,
    endAtEpochMs,
    remainingMsWhenPaused,
    status,
    activeSessionId,
    cycleCount,
    lastCompletedSessionId,
  );
}
