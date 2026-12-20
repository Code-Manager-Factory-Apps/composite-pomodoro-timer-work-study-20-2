import '../models/session_record.dart' as model;
import '../models/timer_kind.dart' as model;
import '../models/timer_state.dart' as model;
import '../platform/platform_alarm_bridge.dart';
import '../storage/pomodoro_repository.dart';
import 'timer_controller.dart';

/// Adapts [PomodoroRepository] to [TimerPersistence] so [TimerController]
/// persists wall-clock deadlines, paused remaining times, and completed
/// sessions in on-device storage.
class RepositoryTimerPersistence implements TimerPersistence {
  RepositoryTimerPersistence(this._repository, {this.durationResolver});

  final PomodoroRepository _repository;
  final int Function(TimerKind kind, TimerPhase phase)? durationResolver;

  @override
  Future<Map<TimerKind, TimerSlotState>> loadSlots() async {
    final stored = await _repository.getTimerSlots();
    final result = <TimerKind, TimerSlotState>{};
    for (final slot in stored) {
      final kind = _toBridgeKind(slot.kind);
      result[kind] = TimerSlotState(
        status: _toControllerStatus(slot.status),
        phase: _toControllerPhase(kind, slot.phase),
        endAtEpochMs: slot.endAtEpochMs,
        remainingMsWhenPaused: slot.remainingMsWhenPaused,
        activeSessionId: slot.activeSessionId,
        completedFocusInCycle: slot.cycleCount,
      );
    }
    return result;
  }

  @override
  Future<void> saveSlot(TimerKind kind, TimerSlotState state) async {
    await _repository.saveTimerSlot(
      model.TimerSlotState(
        kind: _toModelKind(kind),
        phase: _toModelPhase(state.phase),
        endAtEpochMs: state.endAtEpochMs,
        remainingMsWhenPaused: state.remainingMsWhenPaused,
        status: _toModelStatus(state.status),
        activeSessionId: state.activeSessionId,
        cycleCount: state.completedFocusInCycle,
      ),
    );
  }

  @override
  Future<void> logSession(SessionRecord record) async {
    final durationMs = durationResolver?.call(record.kind, record.phase) ?? 0;
    await _repository.recordCompletedSession(
      model.SessionRecord(
        id: record.id,
        kind: _toModelKind(record.kind),
        completedAtEpochMs: record.completedAtEpochMs,
        durationSeconds: (durationMs / 1000).round().clamp(0, 86400),
      ),
    );
  }

  @override
  Future<Set<String>> loadLoggedSessionIds() async {
    final sessions = await _repository.getSessions();
    return sessions.map((s) => s.id).toSet();
  }

  static TimerKind _toBridgeKind(model.TimerKind kind) => switch (kind) {
    model.TimerKind.work => TimerKind.work,
    model.TimerKind.study => TimerKind.study,
    model.TimerKind.screenBreak => TimerKind.screenBreak,
  };

  static model.TimerKind _toModelKind(TimerKind kind) => switch (kind) {
    TimerKind.work => model.TimerKind.work,
    TimerKind.study => model.TimerKind.study,
    TimerKind.screenBreak => model.TimerKind.screenBreak,
  };

  static TimerStatus _toControllerStatus(model.TimerStatus status) =>
      switch (status) {
        model.TimerStatus.idle => TimerStatus.idle,
        model.TimerStatus.running => TimerStatus.running,
        model.TimerStatus.paused => TimerStatus.paused,
        model.TimerStatus.ringing => TimerStatus.ringing,
      };

  static model.TimerStatus _toModelStatus(TimerStatus status) =>
      switch (status) {
        TimerStatus.idle => model.TimerStatus.idle,
        TimerStatus.running => model.TimerStatus.running,
        TimerStatus.paused => model.TimerStatus.paused,
        TimerStatus.ringing => model.TimerStatus.ringing,
      };

  static TimerPhase _toControllerPhase(
    TimerKind kind,
    model.PomodoroPhase phase,
  ) {
    if (kind == TimerKind.screenBreak) {
      return switch (phase) {
        model.PomodoroPhase.focus => TimerPhase.screenTime,
        model.PomodoroPhase.shortBreak ||
        model.PomodoroPhase.longBreak => TimerPhase.eyeRest,
      };
    }
    return switch (phase) {
      model.PomodoroPhase.focus => TimerPhase.focus,
      model.PomodoroPhase.shortBreak => TimerPhase.shortBreak,
      model.PomodoroPhase.longBreak => TimerPhase.longBreak,
    };
  }

  static model.PomodoroPhase _toModelPhase(TimerPhase phase) => switch (phase) {
    TimerPhase.focus || TimerPhase.screenTime => model.PomodoroPhase.focus,
    TimerPhase.shortBreak ||
    TimerPhase.eyeRest => model.PomodoroPhase.shortBreak,
    TimerPhase.longBreak => model.PomodoroPhase.longBreak,
  };
}
