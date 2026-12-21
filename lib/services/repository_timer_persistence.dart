import '../models/session_record.dart' as stored;
import '../models/timer_kind.dart' as stored;
import '../models/timer_state.dart' as stored;
import '../platform/platform_alarm_bridge.dart' as platform;
import '../storage/pomodoro_repository.dart';
import 'timer_controller.dart' as live;

/// Adapts the app's repository models to the timer controller persistence API.
class RepositoryTimerPersistence implements live.TimerPersistence {
  const RepositoryTimerPersistence(
    this.repository, {
    required this.durationFor,
  });
  final PomodoroRepository repository;
  final Duration Function(live.TimerPhase phase) durationFor;

  stored.TimerKind _kind(platform.TimerKind kind) => switch (kind) {
    platform.TimerKind.work => stored.TimerKind.work,
    platform.TimerKind.study => stored.TimerKind.study,
    platform.TimerKind.screenBreak => stored.TimerKind.screenBreak,
  };

  platform.TimerKind _liveKind(stored.TimerKind kind) => switch (kind) {
    stored.TimerKind.work => platform.TimerKind.work,
    stored.TimerKind.study => platform.TimerKind.study,
    stored.TimerKind.screenBreak => platform.TimerKind.screenBreak,
  };

  @override
  Future<Map<platform.TimerKind, live.TimerSlotState>> loadSlots() async => {
    for (final slot in await repository.getTimerSlots())
      _liveKind(slot.kind): live.TimerSlotState(
        status: live.TimerStatus.values.byName(slot.status.name),
        phase: switch (slot.phase) {
          stored.PomodoroPhase.focus => live.TimerPhase.focus,
          stored.PomodoroPhase.shortBreak => live.TimerPhase.shortBreak,
          stored.PomodoroPhase.longBreak => live.TimerPhase.longBreak,
          stored.PomodoroPhase.screenTime => live.TimerPhase.screenTime,
          stored.PomodoroPhase.eyeRest => live.TimerPhase.eyeRest,
        },
        endAtEpochMs: slot.endAtEpochMs,
        remainingMsWhenPaused: slot.remainingMsWhenPaused,
        activeSessionId: slot.activeSessionId,
        completedFocusInCycle: slot.cycleCount,
        lastCompletedSessionId: slot.lastCompletedSessionId,
      ),
  };

  @override
  Future<void> saveSlot(platform.TimerKind kind, live.TimerSlotState state) =>
      repository.saveTimerSlot(
        stored.TimerSlotState(
          kind: _kind(kind),
          phase: switch (state.phase) {
            live.TimerPhase.focus => stored.PomodoroPhase.focus,
            live.TimerPhase.shortBreak => stored.PomodoroPhase.shortBreak,
            live.TimerPhase.longBreak => stored.PomodoroPhase.longBreak,
            live.TimerPhase.screenTime => stored.PomodoroPhase.screenTime,
            live.TimerPhase.eyeRest => stored.PomodoroPhase.eyeRest,
          },
          endAtEpochMs: state.endAtEpochMs,
          remainingMsWhenPaused: state.remainingMsWhenPaused,
          status: stored.TimerStatus.values.byName(state.status.name),
          activeSessionId: state.activeSessionId,
          cycleCount: state.completedFocusInCycle,
          lastCompletedSessionId: state.lastCompletedSessionId,
        ),
      );

  @override
  Future<void> logSession(live.SessionRecord record) =>
      repository.recordCompletedSession(
        stored.SessionRecord(
          id: record.id,
          kind: _kind(record.kind),
          completedAtEpochMs: record.completedAtEpochMs,
          durationSeconds: durationFor(record.phase).inSeconds,
        ),
      );

  @override
  Future<Set<String>> loadLoggedSessionIds() async =>
      (await repository.getSessions()).map((record) => record.id).toSet();
}
