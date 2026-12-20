import '../models/session_record.dart';
import '../models/timer_kind.dart';
import '../models/timer_settings.dart';
import '../models/timer_state.dart';

/// Persistence boundary for local and future synchronized storage tiers.
abstract interface class StorageAdapter {
  Future<TimerSettings> loadSettings();
  Future<void> saveSettings(TimerSettings settings);
  Future<List<TimerSlotState>> loadTimerSlots();
  Future<void> saveTimerSlot(TimerSlotState state);
  Future<List<SessionRecord>> loadSessions();

  /// Returns false when [record.id] already exists (idempotent completion).
  Future<bool> recordSession(SessionRecord record);
  Future<String> exportJson();

  /// Validates all imported data before replacing persisted data.
  Future<void> importJson(String source);
}

/// A convenience extension for callers that want a known slot's idle default.
extension StorageAdapterSlotLookup on StorageAdapter {
  Future<TimerSlotState> loadTimerSlot(TimerKind kind) async {
    for (final state in await loadTimerSlots()) {
      if (state.kind == kind) return state;
    }
    return TimerSlotState(kind: kind);
  }
}
