import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/session_record.dart';
import '../models/timer_settings.dart';
import '../models/timer_state.dart';
import 'storage_adapter.dart';

/// Tier 1: offline, on-device SharedPreferences JSON storage.
class Tier1LocalStorage implements StorageAdapter {
  Tier1LocalStorage();

  static const String _settingsKey = 'pomodoro.settings.v1';
  static const String _slotsKey = 'pomodoro.slots.v1';
  static const String _sessionsKey = 'pomodoro.sessions.v1';
  static const int _backupVersion = 1;

  SharedPreferences? _preferences;
  Future<SharedPreferences> get _prefs async =>
      _preferences ??= await SharedPreferences.getInstance();

  @override
  Future<TimerSettings> loadSettings() async {
    final value = (await _prefs).getString(_settingsKey);
    if (value == null) return const TimerSettings();
    try {
      return TimerSettings.fromJson(jsonDecode(value));
    } on Object {
      // Corrupt local settings should not prevent the app from opening.
      return const TimerSettings();
    }
  }

  @override
  Future<void> saveSettings(TimerSettings settings) async {
    await (await _prefs).setString(_settingsKey, jsonEncode(settings.toJson()));
  }

  @override
  Future<List<TimerSlotState>> loadTimerSlots() async {
    final value = (await _prefs).getString(_slotsKey);
    if (value == null) return const [];
    try {
      return _parseSlots(jsonDecode(value));
    } on Object {
      return const [];
    }
  }

  @override
  Future<void> saveTimerSlot(TimerSlotState state) async {
    final slots = await loadTimerSlots();
    final updated = <TimerSlotState>[
      for (final slot in slots)
        if (slot.kind != state.kind) slot,
      state,
    ];
    await (await _prefs).setString(
      _slotsKey,
      jsonEncode(updated.map((slot) => slot.toJson()).toList()),
    );
  }

  @override
  Future<List<SessionRecord>> loadSessions() async {
    final value = (await _prefs).getString(_sessionsKey);
    if (value == null) return const [];
    try {
      return _parseSessions(jsonDecode(value));
    } on Object {
      return const [];
    }
  }

  @override
  Future<bool> recordSession(SessionRecord record) async {
    final prefs = await _prefs;
    final sessions = List<SessionRecord>.of(await loadSessions());
    if (sessions.any((session) => session.id == record.id)) return false;
    sessions.add(record);
    await prefs.setString(
      _sessionsKey,
      jsonEncode(sessions.map((session) => session.toJson()).toList()),
    );
    return true;
  }

  @override
  Future<String> exportJson() async {
    final slots = await loadTimerSlots();
    final sessions = await loadSessions();
    return jsonEncode({
      'schemaVersion': _backupVersion,
      'settings': (await loadSettings()).toJson(),
      'timerSlots': slots.map((slot) => slot.toJson()).toList(),
      'sessions': sessions.map((session) => session.toJson()).toList(),
    });
  }

  @override
  Future<void> importJson(String source) async {
    // Parse and validate everything before touching preferences.
    final Object? decoded;
    try {
      decoded = jsonDecode(source);
    } on FormatException {
      throw const FormatException('Backup is not valid JSON');
    }
    if (decoded is! Map) {
      throw const FormatException('Backup root must be an object');
    }
    final map = Map<String, dynamic>.from(decoded);
    if (map['schemaVersion'] != _backupVersion) {
      throw const FormatException('Unsupported backup version');
    }
    final settings = TimerSettings.fromJson(map['settings']);
    final slots = _parseSlots(map['timerSlots']);
    final sessions = _parseSessions(map['sessions']);

    final prefs = await _prefs;
    await prefs.setString(_settingsKey, jsonEncode(settings.toJson()));
    await prefs.setString(
      _slotsKey,
      jsonEncode(slots.map((slot) => slot.toJson()).toList()),
    );
    await prefs.setString(
      _sessionsKey,
      jsonEncode(sessions.map((session) => session.toJson()).toList()),
    );
  }

  static List<TimerSlotState> _parseSlots(Object? value) {
    if (value is! List) {
      throw const FormatException('timerSlots must be a list');
    }
    final result = value.map(TimerSlotState.fromJson).toList();
    if (result.map((slot) => slot.kind).toSet().length != result.length) {
      throw const FormatException('Duplicate timer slot kind');
    }
    return result;
  }

  static List<SessionRecord> _parseSessions(Object? value) {
    if (value is! List) throw const FormatException('sessions must be a list');
    if (value.length > 100000) throw const FormatException('Too many sessions');
    final result = value.map(SessionRecord.fromJson).toList();
    if (result.map((session) => session.id).toSet().length != result.length) {
      throw const FormatException('Duplicate session id');
    }
    return result;
  }
}
