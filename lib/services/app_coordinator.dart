import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'dart:convert';

import '../models/session_record.dart' as stored;
import '../models/timer_kind.dart' as stored;
import '../models/timer_settings.dart' as stored;
import '../platform/android_alarm_bridge.dart';
import '../platform/desktop_web_alarm_bridge.dart';
import '../platform/platform_alarm_bridge.dart' as platform;
import '../screens/history_screen.dart';
import '../screens/settings_screen.dart';
import '../screens/timers_screen.dart';
import '../widgets/timer_lane_card.dart';
import '../storage/pomodoro_repository.dart';
import '../storage/storage_adapter.dart';
import '../storage/tier1_local_storage.dart';
import 'repository_timer_persistence.dart';
import 'timer_controller.dart' as live;

/// Owns the production timer, persistence, history and settings bindings.
class AppCoordinator extends ChangeNotifier {
  AppCoordinator({
    StorageAdapter? storage,
    platform.PlatformAlarmBridge? bridge,
  }) : repository = PomodoroRepository(storage ?? Tier1LocalStorage()),
       _bridge = bridge ?? _defaultBridge();

  final PomodoroRepository repository;
  final platform.PlatformAlarmBridge _bridge;
  late live.TimerController controller;
  stored.TimerSettings _settings = const stored.TimerSettings();
  PomodoroThemeMode _themeMode = PomodoroThemeMode.system;
  bool _initialized = false;
  bool _persistenceListenerAttached = false;
  bool get initialized => _initialized;
  bool get persistenceListenerAttached => _persistenceListenerAttached;
  live.TimerController get timerController => controller;
  ThemeMode get themeMode => switch (_themeMode) {
    PomodoroThemeMode.system => ThemeMode.system,
    PomodoroThemeMode.light => ThemeMode.light,
    PomodoroThemeMode.dark => ThemeMode.dark,
  };

  static platform.PlatformAlarmBridge _defaultBridge() {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return AndroidAlarmBridge();
    }
    return DesktopWebAlarmBridge();
  }

  Future<void> initialize() async {
    if (_initialized) return;
    _settings = await repository.getSettings();
    final themeName = (await SharedPreferences.getInstance()).getString(
      'pomodoro.themeMode.v1',
    );
    _themeMode =
        PomodoroThemeMode.values
            .where((mode) => mode.name == themeName)
            .firstOrNull ??
        PomodoroThemeMode.system;
    controller = live.TimerController(
      bridge: _bridge,
      persistence: RepositoryTimerPersistence(
        repository,
        durationFor: (phase) => controller.settings.durationFor(phase),
      ),
      settings: _toLiveSettings(_settings),
    );
    controller.addListener(_changed);
    _persistenceListenerAttached = true;
    await controller.initialize();
    await _refreshSessions();
    _initialized = true;
    notifyListeners();
  }

  void _changed() {
    unawaited(_refreshAndNotify());
  }

  Future<void> _refreshAndNotify() async {
    await _refreshSessions();
    notifyListeners();
  }

  void onResume() => unawaited(controller.onAppResumed());

  platform.TimerKind _kind(String id) => switch (id) {
    'work' => platform.TimerKind.work,
    'study' => platform.TimerKind.study,
    _ => platform.TimerKind.screenBreak,
  };

  TimerLaneViewModel _lane(platform.TimerKind kind) {
    final state = controller.stateFor(kind);
    final id = switch (kind) {
      platform.TimerKind.work => 'work',
      platform.TimerKind.study => 'study',
      platform.TimerKind.screenBreak => 'screenBreak',
    };
    final phase = state.phase;
    final duration = controller.settings.durationFor(phase);
    // The screen reads this synchronously; cached counts are refreshed with storage changes.
    final count = _todaySessions
        .where(
          (session) =>
              session.kind.name == id &&
              DateUtils.isSameDay(
                DateTime.fromMillisecondsSinceEpoch(session.completedAtEpochMs),
                DateTime.now(),
              ),
        )
        .length;
    return TimerLaneViewModel(
      id: id,
      title: kind == platform.TimerKind.work
          ? 'Work Pomodoro'
          : kind == platform.TimerKind.study
          ? 'Study Pomodoro'
          : 'Screen-break 20-20-20',
      subtitle: kind == platform.TimerKind.screenBreak
          ? '20 min screen time · Eye-care reminder'
          : '${controller.settings.focusDuration.inMinutes} min focus · ${controller.settings.shortBreakDuration.inMinutes} min break',
      phaseLabel: switch (phase) {
        live.TimerPhase.focus => 'Focus',
        live.TimerPhase.shortBreak => 'Short Break',
        live.TimerPhase.longBreak => 'Long Break',
        live.TimerPhase.screenTime => 'Screen Time',
        live.TimerPhase.eyeRest => 'Eye Rest',
      },
      status: TimerLaneStatus.values.byName(state.status.name),
      remaining: Duration(milliseconds: controller.remainingMs(kind)),
      total: duration,
      completedToday: count,
      dailyTarget: kind == platform.TimerKind.work
          ? controller.settings.workDailyTarget
          : kind == platform.TimerKind.study
          ? controller.settings.studyDailyTarget
          : null,
      isScreenBreak: kind == platform.TimerKind.screenBreak,
      breakCtaLabel:
          state.status == live.TimerStatus.ringing &&
              state.lastCompletedSessionId == null
          ? 'Start next focus'
          : phase == live.TimerPhase.longBreak
          ? 'Start ${controller.settings.longBreakDuration.inMinutes}m Long Break'
          : 'Start ${controller.settings.shortBreakDuration.inMinutes}m Short Break',
    );
  }

  List<stored.SessionRecord> _todaySessions = const [];
  Future<void> _refreshSessions() async {
    _todaySessions = await repository.getSessions();
  }

  TimersScreenBinding get timersBinding => TimersScreenBinding(
    listenable: this,
    readLanes: () =>
        platform.TimerKind.values.map(_lane).toList(growable: false),
    onStart: (id) => unawaited(controller.start(_kind(id))),
    onPause: (id) => unawaited(controller.pause(_kind(id))),
    onResume: (id) => unawaited(controller.resume(_kind(id))),
    onReset: (id) => unawaited(controller.stop(_kind(id))),
    onSkip: (id) => unawaited(controller.stop(_kind(id))),
    onDismissAlarm: (id) => unawaited(controller.dismiss(_kind(id))),
    onStartBreak: (id) => unawaited(controller.startBreak(_kind(id))),
  );

  HistoryScreenBinding get historyBinding => HistoryScreenBinding(
    listenable: this,
    workTarget: _settings.workDailyTarget,
    studyTarget: _settings.studyDailyTarget,
    readSessions: () => _todaySessions
        .map(
          (session) => HistorySession(
            category: switch (session.kind) {
              stored.TimerKind.work => HistoryCategory.work,
              stored.TimerKind.study => HistoryCategory.study,
              stored.TimerKind.screenBreak => HistoryCategory.screenBreak,
            },
            completedAt: DateTime.fromMillisecondsSinceEpoch(
              session.completedAtEpochMs,
            ),
          ),
        )
        .toList(growable: false),
  );

  SettingsScreenBinding get settingsBinding => SettingsScreenBinding(
    listenable: this,
    readSettings: () => PomodoroSettingsValue(
      focusMinutes: _settings.focusDuration.inMinutes,
      shortBreakMinutes: _settings.shortBreakDuration.inMinutes,
      longBreakMinutes: _settings.longBreakDuration.inMinutes,
      pomodorosBeforeLongBreak: _settings.pomodorosPerLongBreak,
      workDailyTarget: _settings.workDailyTarget,
      studyDailyTarget: _settings.studyDailyTarget,
      screenBreakMinutes: _settings.screenBreakDuration.inMinutes,
      themeMode: _themeMode,
    ),
    saveSettings: _saveSettings,
    exportBackup: _exportBackup,
    importBackup: _importBackup,
  );

  Future<void> _saveSettings(PomodoroSettingsValue value) async {
    _themeMode = value.themeMode;
    await (await SharedPreferences.getInstance()).setString(
      'pomodoro.themeMode.v1',
      _themeMode.name,
    );
    _settings = stored.TimerSettings(
      focusDuration: Duration(minutes: value.focusMinutes),
      shortBreakDuration: Duration(minutes: value.shortBreakMinutes),
      longBreakDuration: Duration(minutes: value.longBreakMinutes),
      pomodorosPerLongBreak: value.pomodorosBeforeLongBreak,
      workDailyTarget: value.workDailyTarget,
      studyDailyTarget: value.studyDailyTarget,
      screenBreakDuration: Duration(minutes: value.screenBreakMinutes),
    );
    await repository.saveSettings(_settings);
    await controller.updateSettings(_toLiveSettings(_settings));
    notifyListeners();
  }

  Future<void> _importBackup(String source) async {
    await repository.storage.importJson(source);
    final decoded = jsonDecode(source);
    if (decoded is Map && decoded['themeMode'] is String) {
      _themeMode =
          PomodoroThemeMode.values
              .where((mode) => mode.name == decoded['themeMode'])
              .firstOrNull ??
          PomodoroThemeMode.system;
      await (await SharedPreferences.getInstance()).setString(
        'pomodoro.themeMode.v1',
        _themeMode.name,
      );
    }
    _settings = await repository.getSettings();
    await controller.reloadFromPersistence(
      settings: _toLiveSettings(_settings),
    );
    await _refreshSessions();
    notifyListeners();
  }

  Future<String> _exportBackup() async {
    final source = jsonDecode(await repository.exportJson());
    return const JsonEncoder.withIndent('  ').convert({
      ...Map<String, dynamic>.from(source as Map),
      'themeMode': _themeMode.name,
    });
  }

  live.TimerSettings _toLiveSettings(stored.TimerSettings settings) =>
      live.TimerSettings(
        focusDuration: settings.focusDuration,
        shortBreakDuration: settings.shortBreakDuration,
        longBreakDuration: settings.longBreakDuration,
        screenBreakDuration: settings.screenBreakDuration,
        longBreakEvery: settings.pomodorosPerLongBreak,
        workDailyTarget: settings.workDailyTarget,
        studyDailyTarget: settings.studyDailyTarget,
      );

  @override
  void dispose() {
    if (_initialized || _persistenceListenerAttached) controller.dispose();
    super.dispose();
  }
}
