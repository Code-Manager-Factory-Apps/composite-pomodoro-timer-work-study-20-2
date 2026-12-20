import '../models/session_record.dart';
import '../models/timer_kind.dart';
import '../models/timer_settings.dart';
import '../models/timer_state.dart';
import 'storage_adapter.dart';

/// Application-level access to settings, timer slots, and completed sessions.
class PomodoroRepository {
  const PomodoroRepository(this.storage);
  final StorageAdapter storage;

  Future<TimerSettings> getSettings() => storage.loadSettings();
  Future<void> saveSettings(TimerSettings settings) =>
      storage.saveSettings(settings);
  Future<List<TimerSlotState>> getTimerSlots() => storage.loadTimerSlots();
  Future<void> saveTimerSlot(TimerSlotState state) =>
      storage.saveTimerSlot(state);
  Future<List<SessionRecord>> getSessions() => storage.loadSessions();

  /// Persists a completion once, keyed by its stable session id.
  Future<bool> recordCompletedSession(SessionRecord session) =>
      storage.recordSession(session);

  Future<List<SessionRecord>> sessionsForDay(DateTime day) async {
    final start = DateTime(day.year, day.month, day.day).millisecondsSinceEpoch;
    final end = DateTime(
      day.year,
      day.month,
      day.day + 1,
    ).millisecondsSinceEpoch;
    return (await storage.loadSessions())
        .where(
          (session) =>
              session.completedAtEpochMs >= start &&
              session.completedAtEpochMs < end,
        )
        .toList()
      ..sort((a, b) => a.completedAtEpochMs.compareTo(b.completedAtEpochMs));
  }

  Future<Map<TimerKind, int>> dailyCounts([DateTime? day]) async {
    final selectedDay = day ?? DateTime.now();
    final records = await sessionsForDay(selectedDay);
    return {
      for (final kind in TimerKind.values)
        kind: records.where((session) => session.kind == kind).length,
    };
  }

  Future<int> countForDay(TimerKind kind, DateTime day) async =>
      (await dailyCounts(day))[kind] ?? 0;

  /// Seven local calendar days ending on [today], including zero-count days.
  Future<Map<DateTime, Map<TimerKind, int>>> weeklyAggregation([
    DateTime? today,
  ]) async {
    final endDay = today ?? DateTime.now();
    final first = DateTime(endDay.year, endDay.month, endDay.day - 6);
    final afterLast = DateTime(endDay.year, endDay.month, endDay.day + 1);
    final records = (await storage.loadSessions()).where((session) {
      final timestamp = session.completedAtEpochMs;
      return timestamp >= first.millisecondsSinceEpoch &&
          timestamp < afterLast.millisecondsSinceEpoch;
    });
    final result = <DateTime, Map<TimerKind, int>>{};
    for (var offset = 0; offset < 7; offset++) {
      final day = DateTime(first.year, first.month, first.day + offset);
      result[day] = {for (final kind in TimerKind.values) kind: 0};
    }
    for (final session in records) {
      final local = DateTime.fromMillisecondsSinceEpoch(
        session.completedAtEpochMs,
      );
      final day = DateTime(local.year, local.month, local.day);
      result[day]![session.kind] = result[day]![session.kind]! + 1;
    }
    return result;
  }

  Future<Map<DateTime, Map<TimerKind, int>>> weeklyCounts([DateTime? today]) =>
      weeklyAggregation(today);
  Future<String> exportJson() => storage.exportJson();
  Future<void> importJson(String source) => storage.importJson(source);
}
