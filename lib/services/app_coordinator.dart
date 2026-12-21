import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models/session_record.dart' as model;
import '../models/timer_kind.dart' as model;
import '../models/timer_settings.dart' as model;
import '../platform/android_alarm_bridge.dart';
import '../platform/desktop_web_alarm_bridge.dart';
import '../platform/ios_alarm_bridge.dart';
import '../platform/platform_alarm_bridge.dart';
import '../screens/history_screen.dart';
import '../screens/settings_screen.dart';
import '../screens/timers_screen.dart';
import '../storage/pomodoro_repository.dart';
import '../storage/tier1_local_storage.dart';
import '../widgets/timer_lane_card.dart';
import 'repository_timer_persistence.dart';
import 'timer_controller.dart';

/// Coordinates [TimerController], [PomodoroRepository], platform alarm bridges,
/// and screen bindings for the live application.
class AppCoordinator extends ChangeNotifier {
  AppCoordinator({
    PomodoroRepository? repository,
    PlatformAlarmBridge? bridge,
    this._clock = const SystemClock(),
  }) : _repository = repository ?? PomodoroRepository(Tier1LocalStorage()),
       _bridge = bridge ?? _createDefaultBridge() {
    _controller = TimerController(
      bridge: _bridge,
      clock: _clock,
      persistence: RepositoryTimerPersistence(
        _repository,
        durationResolver: (kind, phase) =>
            _controller.settings.durationFor(phase).inMilliseconds,
      ),
    );
    _controller.addListener(_onControllerChanged);
  }

  final PomodoroRepository _repository;
  final PlatformAlarmBridge _bridge;
  final Clock _clock;
  late final TimerController _controller;

  PomodoroSettingsValue _settingsValue = const PomodoroSettingsValue();
  List<model.SessionRecord> _sessions = const [];
  Timer? _ticker;
  bool _initialized = false;
  bool _disposed = false;

  TimerController get controller => _controller;
  PomodoroRepository get repository => _repository;
  bool get initialized => _initialized;

  ThemeMode get themeMode => switch (_settingsValue.themeMode) {
    PomodoroThemeMode.system => ThemeMode.system,
    PomodoroThemeMode.light => ThemeMode.light,
    PomodoroThemeMode.dark => ThemeMode.dark,
  };

  static PlatformAlarmBridge _createDefaultBridge() {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return AndroidAlarmBridge();
    }
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
      return IosAlarmBridge();
    }
    return DesktopWebAlarmBridge();
  }

  Future<void> initialize() async {
    if (_initialized) return;
    final repoSettings = await _repository.getSettings();
    _settingsValue = _toSettingsValue(repoSettings, _settingsValue.themeMode);
    await _controller.updateSettings(_toControllerSettings(_settingsValue));
    await _controller.initialize();
    await _refreshSessions();
    _syncTicker();
    _initialized = true;
    if (!_disposed) notifyListeners();
  }

  Future<void> onAppResumed() async {
    await _controller.onAppResumed();
    await _refreshSessions();
    _syncTicker();
    if (!_disposed) notifyListeners();
  }

  void _onControllerChanged() {
    _syncTicker();
    unawaited(_refreshSessions());
    if (!_disposed) notifyListeners();
  }

  Future<void> _refreshSessions() async {
    final loaded = await _repository.getSessions();
    if (_disposed) return;
    _sessions = loaded;
    notifyListeners();
  }

  void _syncTicker() {
    final anyRunning = _controller.slots.values.any(
      (slot) => slot.status == TimerStatus.running,
    );
    if (anyRunning && _ticker == null) {
      _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
        unawaited(_onTick());
      });
    } else if (!anyRunning && _ticker != null) {
      _ticker?.cancel();
      _ticker = null;
    }
  }

  Future<void> _onTick() async {
    await _controller.tick();
    if (!_disposed) notifyListeners();
  }

  TimersScreenBinding get timersBinding => TimersScreenBinding(
    listenable: this,
    readLanes: _buildLanes,
    onStart: (id) {
      final kind = _kindFromLaneId(id);
      if (kind != null) unawaited(_controller.start(kind));
    },
    onPause: (id) {
      final kind = _kindFromLaneId(id);
      if (kind != null) unawaited(_controller.pause(kind));
    },
    onResume: (id) {
      final kind = _kindFromLaneId(id);
      if (kind != null) unawaited(_controller.resume(kind));
    },
    onReset: (id) {
      final kind = _kindFromLaneId(id);
      if (kind != null) unawaited(_controller.stop(kind));
    },
    onSkip: (id) {
      final kind = _kindFromLaneId(id);
      if (kind != null) unawaited(_controller.skip(kind));
    },
    onDismissAlarm: (id) {
      final kind = _kindFromLaneId(id);
      if (kind != null) unawaited(_controller.dismiss(kind));
    },
    onStartBreak: (id) {
      final kind = _kindFromLaneId(id);
      if (kind != null) unawaited(_controller.skip(kind));
    },
  );

  HistoryScreenBinding get historyBinding => HistoryScreenBinding(
    listenable: this,
    readSessions: _buildHistorySessions,
    workTarget: _settingsValue.workDailyTarget,
    studyTarget: _settingsValue.studyDailyTarget,
  );

  SettingsScreenBinding get settingsBinding => SettingsScreenBinding(
    listenable: this,
    readSettings: () => _settingsValue,
    saveSettings: _saveSettings,
    exportBackup: _repository.exportJson,
    importBackup: _importBackup,
    testBell: _testBell,
    requestAlarmPermissions: _requestPermissions,
  );

  Future<void> _saveSettings(PomodoroSettingsValue value) async {
    _settingsValue = value;
    await _repository.saveSettings(_toRepoSettings(value));
    await _controller.updateSettings(_toControllerSettings(value));
    if (!_disposed) notifyListeners();
  }

  Future<void> _importBackup(String source) async {
    await _repository.importJson(source);
    final repoSettings = await _repository.getSettings();
    _settingsValue = _toSettingsValue(repoSettings, _settingsValue.themeMode);
    await _controller.updateSettings(_toControllerSettings(_settingsValue));
    await _refreshSessions();
    if (!_disposed) notifyListeners();
  }

  Future<void> _testBell() async {
    final bridge = _bridge;
    if (bridge is AndroidAlarmBridge) {
      await bridge.testBell();
    } else if (bridge is DesktopWebAlarmBridge) {
      await bridge.testBell();
    } else {
      try {
        await SystemSound.play(SystemSoundType.alert);
      } catch (_) {}
    }
  }

  Future<void> _requestPermissions() async {
    final bridge = _bridge;
    if (bridge is AndroidAlarmBridge) {
      await bridge.requestPermissions();
    } else if (bridge is IosAlarmBridge) {
      await bridge.requestPermissions();
    }
  }

  List<TimerLaneViewModel> _buildLanes() {
    final now = DateTime.fromMillisecondsSinceEpoch(_clock.nowEpochMs());
    int todayCount(model.TimerKind kind) => _sessions.where((s) {
      if (s.kind != kind) return false;
      final dt = DateTime.fromMillisecondsSinceEpoch(s.completedAtEpochMs);
      return dt.year == now.year && dt.month == now.month && dt.day == now.day;
    }).length;

    return [
      _laneFor(
        kind: TimerKind.work,
        id: 'work',
        title: 'Work Pomodoro',
        subtitle:
            '${_settingsValue.focusMinutes} min focus · ${_settingsValue.shortBreakMinutes} min break',
        completedToday: todayCount(model.TimerKind.work),
        dailyTarget: _settingsValue.workDailyTarget,
        isScreenBreak: false,
      ),
      _laneFor(
        kind: TimerKind.study,
        id: 'study',
        title: 'Study Pomodoro',
        subtitle:
            '${_settingsValue.focusMinutes} min focus · ${_settingsValue.shortBreakMinutes} min break',
        completedToday: todayCount(model.TimerKind.study),
        dailyTarget: _settingsValue.studyDailyTarget,
        isScreenBreak: false,
      ),
      _laneFor(
        kind: TimerKind.screenBreak,
        id: 'screenBreak',
        title: 'Screen-break 20-20-20',
        subtitle: '${_settingsValue.screenBreakMinutes} min screen time · Eye-care reminder',
        completedToday: todayCount(model.TimerKind.screenBreak),
        dailyTarget: null,
        isScreenBreak: true,
      ),
    ];
  }

  TimerLaneViewModel _laneFor({
    required TimerKind kind,
    required String id,
    required String title,
    required String subtitle,
    required int completedToday,
    required int? dailyTarget,
    required bool isScreenBreak,
  }) {
    final slot = _controller.stateFor(kind);
    final total = _controller.settings.durationFor(slot.phase);
    final remaining = slot.status == TimerStatus.idle
        ? total
        : Duration(milliseconds: _controller.remainingMs(kind));
    final phaseLabel = switch (slot.phase) {
      TimerPhase.focus => 'Focus',
      TimerPhase.shortBreak => 'Short Break',
      TimerPhase.longBreak => 'Long Break',
      TimerPhase.screenTime => 'Screen Time',
      TimerPhase.eyeRest => '20s Eye Rest',
    };
    final status = switch (slot.status) {
      TimerStatus.idle => TimerLaneStatus.idle,
      TimerStatus.running => TimerLaneStatus.running,
      TimerStatus.paused => TimerLaneStatus.paused,
      TimerStatus.ringing => TimerLaneStatus.ringing,
    };
    final breakCta = isScreenBreak
        ? null
        : 'Start ${_settingsValue.shortBreakMinutes}m Short Break';

    return TimerLaneViewModel(
      id: id,
      title: title,
      subtitle: subtitle,
      phaseLabel: phaseLabel,
      status: status,
      remaining: remaining,
      total: total,
      completedToday: completedToday,
      dailyTarget: dailyTarget,
      isScreenBreak: isScreenBreak,
      breakCtaLabel: breakCta,
    );
  }

  List<HistorySession> _buildHistorySessions() {
    return _sessions
        .map(
          (s) => HistorySession(
            category: switch (s.kind) {
              model.TimerKind.work => HistoryCategory.work,
              model.TimerKind.study => HistoryCategory.study,
              model.TimerKind.screenBreak => HistoryCategory.screenBreak,
            },
            completedAt: DateTime.fromMillisecondsSinceEpoch(
              s.completedAtEpochMs,
            ),
          ),
        )
        .toList(growable: false);
  }

  static TimerKind? _kindFromLaneId(String id) => switch (id) {
    'work' => TimerKind.work,
    'study' => TimerKind.study,
    'screenBreak' => TimerKind.screenBreak,
    _ => null,
  };

  static PomodoroSettingsValue _toSettingsValue(
    model.TimerSettings s,
    PomodoroThemeMode themeMode,
  ) => PomodoroSettingsValue(
    focusMinutes: s.focusDuration.inMinutes.clamp(1, 180),
    shortBreakMinutes: s.shortBreakDuration.inMinutes.clamp(1, 60),
    longBreakMinutes: s.longBreakDuration.inMinutes.clamp(1, 90),
    pomodorosBeforeLongBreak: s.pomodorosPerLongBreak.clamp(1, 12),
    workDailyTarget: s.workDailyTarget.clamp(1, 30),
    studyDailyTarget: s.studyDailyTarget.clamp(1, 30),
    screenBreakMinutes: s.screenBreakDuration.inMinutes.clamp(1, 180),
    themeMode: themeMode,
  );

  static model.TimerSettings _toRepoSettings(PomodoroSettingsValue s) =>
      model.TimerSettings(
        focusDuration: Duration(minutes: s.focusMinutes),
        shortBreakDuration: Duration(minutes: s.shortBreakMinutes),
        longBreakDuration: Duration(minutes: s.longBreakMinutes),
        pomodorosPerLongBreak: s.pomodorosBeforeLongBreak,
        workDailyTarget: s.workDailyTarget,
        studyDailyTarget: s.studyDailyTarget,
        screenBreakDuration: Duration(minutes: s.screenBreakMinutes),
      );

  static TimerSettings _toControllerSettings(PomodoroSettingsValue s) =>
      TimerSettings(
        focusDuration: Duration(minutes: s.focusMinutes),
        shortBreakDuration: Duration(minutes: s.shortBreakMinutes),
        longBreakDuration: Duration(minutes: s.longBreakMinutes),
        longBreakEvery: s.pomodorosBeforeLongBreak,
        workDailyTarget: s.workDailyTarget,
        studyDailyTarget: s.studyDailyTarget,
        screenBreakDuration: Duration(minutes: s.screenBreakMinutes),
      );

  @override
  void dispose() {
    _disposed = true;
    _ticker?.cancel();
    _controller.removeListener(_onControllerChanged);
    _controller.dispose();
    if (_bridge case final DesktopWebAlarmBridge desktopBridge) {
      unawaited(desktopBridge.dispose());
    }
    super.dispose();
  }
}
