import '../models/session_record.dart';
import '../models/timer_settings.dart';
import '../models/timer_state.dart';
import 'storage_adapter.dart';

/// Tier 2 extension point for a future local P2P CRDT adapter.
class Tier2P2pCrdtStorage implements StorageAdapter {
  const Tier2P2pCrdtStorage();
  Never _unconfigured() =>
      throw UnsupportedError('Tier 2 P2P storage is not configured');
  @override
  Future<TimerSettings> loadSettings() async => _unconfigured();
  @override
  Future<void> saveSettings(TimerSettings settings) async => _unconfigured();
  @override
  Future<List<TimerSlotState>> loadTimerSlots() async => _unconfigured();
  @override
  Future<void> saveTimerSlot(TimerSlotState state) async => _unconfigured();
  @override
  Future<List<SessionRecord>> loadSessions() async => _unconfigured();
  @override
  Future<bool> recordSession(SessionRecord record) async => _unconfigured();
  @override
  Future<String> exportJson() async => _unconfigured();
  @override
  Future<void> importJson(String source) async => _unconfigured();
}

/// Tier 3 extension point for a future owner-scoped PocketBase adapter.
class Tier3PocketBaseStorage implements StorageAdapter {
  const Tier3PocketBaseStorage();
  Never _unconfigured() =>
      throw UnsupportedError('Tier 3 PocketBase storage is not configured');
  @override
  Future<TimerSettings> loadSettings() async => _unconfigured();
  @override
  Future<void> saveSettings(TimerSettings settings) async => _unconfigured();
  @override
  Future<List<TimerSlotState>> loadTimerSlots() async => _unconfigured();
  @override
  Future<void> saveTimerSlot(TimerSlotState state) async => _unconfigured();
  @override
  Future<List<SessionRecord>> loadSessions() async => _unconfigured();
  @override
  Future<bool> recordSession(SessionRecord record) async => _unconfigured();
  @override
  Future<String> exportJson() async => _unconfigured();
  @override
  Future<void> importJson(String source) async => _unconfigured();
}

/// Tier 4 extension point for a future managed cloud adapter with explicit owner auth.
class Tier4CloudStorage implements StorageAdapter {
  const Tier4CloudStorage();
  Never _unconfigured() =>
      throw UnsupportedError('Tier 4 cloud storage is not configured');
  @override
  Future<TimerSettings> loadSettings() async => _unconfigured();
  @override
  Future<void> saveSettings(TimerSettings settings) async => _unconfigured();
  @override
  Future<List<TimerSlotState>> loadTimerSlots() async => _unconfigured();
  @override
  Future<void> saveTimerSlot(TimerSlotState state) async => _unconfigured();
  @override
  Future<List<SessionRecord>> loadSessions() async => _unconfigured();
  @override
  Future<bool> recordSession(SessionRecord record) async => _unconfigured();
  @override
  Future<String> exportJson() async => _unconfigured();
  @override
  Future<void> importJson(String source) async => _unconfigured();
}
