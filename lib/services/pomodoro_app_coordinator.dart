import 'dart:async';

import 'package:composite_pomodoro/models/session_record.dart' as model;
import 'package:composite_pomodoro/models/timer_kind.dart' as model;
import 'package:composite_pomodoro/models/timer_settings.dart' as model;
import 'package:composite_pomodoro/models/timer_state.dart' as model;
import 'package:composite_pomodoro/platform/android_alarm_bridge.dart';
import 'package:composite_pomodoro/platform/desktop_web_alarm_bridge.dart';
import 'package:composite_pomodoro/platform/platform_alarm_bridge.dart';
import 'package:composite_pomodoro/screens/history_screen.dart';
import 'package:composite_pomodoro/screens/settings_screen.dart';
import 'package:composite_pomodoro/screens/timers_screen.dart';
import 'package:composite_pomodoro/services/timer_controller.dart';
import 'package:composite_pomodoro/storage/pomodoro_repository.dart';
import 'package:composite_pomodoro/storage/tier1_local_storage.dart';
import 'package:composite_pomodoro/widgets/timer_lane_card.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

/// Coordinates [TimerController], [PomodoroRepository], platform alarm bridge,
/// and the live UI bindings for Timers, History, and Settings.
class PomodoroAppCoordinator extends ChangeNotifier implements TimerPersistence {
  PomodoroAppCoordinator({
    PomodoroRepository? repository,
    PlatformAlarmBridge? bridge,
    Clock clock = const SystemClock(),
  }) : _repository = repository ?? PomodoroRepository(Tier1LocalStorage()),
       _bridge = bridge ?? _defaultBridge() {
    _controller = TimerController(
      bridge: _bridge,
      clock: clock,
      persistence: this,
    );
    _controller.addListener(_onControllerChanged);
  }

  static PlatformAlarmBridge _defaultBridge() {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return AndroidAlarmBridge();
    }
    return DesktopWebAlarmBridge();
  }

  final PomodoroRepository _repository;
  final PlatformAlarmBridge _bridge;
  late final TimerController _controller;

  Timer? _uiTicker;
  ThemeMode _themeMode = ThemeMode.system;
  List<model.SessionRecord> _sessions = const [];

  TimerController get controller => _controller;
  ThemeMode get themeMode => _themeMode;

  Future<void> initialize() async {
    final storedSettings = await _repository.getSettings();
    await _controller.updateSettings(_toControllerSettings(storedSettings));
    _sessions = await _repository.getSessions();
    await _controller.initialize();
    _syncTicker();
    notifyListeners();
  }

  Future<void> onAppResumed() async {
    await _controller.onAppResumed();
    _syncTicker();
  }

  TimersScreenBinding get timersBinding => TimersScreenBinding(
    listenable: this,
    readLanes: _readLanes,
    onStart: (laneId) {
      final kind = _kindFromLaneId(laneId);
      if (kind != null) unawaited(_controller.start(kind));
    },
    onPause: (laneId) {
      final kind = _kindFromLaneId(laneId);
      if (kind != null) unawaited(_controller.pause(kind));
    },
    onResume: (laneId) {
      final kind = _kindFromLaneId(laneId);
      if (kind != null) unawaited(_controller.resume(kind));
    },
    onReset: (laneId) {
      final kind = _kindFromLaneId(laneId);
      if (kind != null) unawaited(_controller.stop(kind));
    },
    onSkip: (laneId) {
      final kind = _kindFromLaneId(laneId);
      if (kind == null) return;
      final state = _controller.stateFor(kind);
      if (kind != TimerKind.screenBreak &&
          state.phase == TimerPhase.focus) {
        unawaited(_controller.startBreak(kind));
      } else {
        unawaited(_controller.startNextFocus(kind));
      }
    },
    onDismissAlarm: (laneId) {
      final kind = _kindFromLaneId(laneId);
      if (kind != null) unawaited(_controller.dismiss(kind));
    },
    onStartBreak: (laneId) {
      final kind = _kindFromLaneId(laneId);
      if (kind != null) unawaited(_controller.startBreak(kind));
    },
    onStartNextFocus: (laneId) {
      final kind = _kindFromLaneId(laneId);
      if (kind != null) unawaited(_controller.startNextFocus(kind));
    },
  );

  HistoryScreenBinding get historyBinding => HistoryScreenBinding(
    listenable: this,
    readSessions: _readHistorySessions,
    workTarget: _controller.settings.workDailyTarget,
    studyTarget: _controller.settings.studyDailyTarget,
  );

  SettingsScreenBinding get settingsBinding => SettingsScreenBinding(
    listenable: this,
    readSettings: _readSettingsValue,
    saveSettings: _saveSettingsValue,
    exportBackup: _repository.exportJson,
    importBackup: _importBackup,
  );

  void _onControllerChanged() {
    _syncTicker();
    notifyListeners();
  }

  void _syncTicker() {
    final anyRunning = TimerKind.values.any(
      (k) => _controller.stateFor(k).status == TimerStatus.running,
    );
    if (anyRunning && _uiTicker == null) {
      _uiTicker = Timer.periodic(
        const Duration(seconds: 1),
        (_) {
          unawaited(_controller.tick());
          notifyListeners();
        },
      );
    } else if (!anyRunning && _uiTicker != null) {
      _uiTicker?.cancel();
      _uiTicker = null;
    }
  }

  List<TimerLaneViewModel> _readLanes() {
    final now = DateTime.now();
    int todayCount(model.TimerKind kind) {
      final start = DateTime(now.year, now.month, now.day).millisecondsSinceEpoch;
      final end = DateTime(now.year, now.month, now.day + 1).millisecondsSinceEpoch;
      return _sessions
          .where(
            (s) =>
                s.kind == kind &&
                s.completedAtEpochMs >= start &&
                s.completedAtEpochMs < end,
          )
          .length;
    }

    final settings = _controller.settings;

    TimerLaneViewModel buildLane({
      required TimerKind kind,
      required String id,
      required String title,
      required String subtitle,
      required int? dailyTarget,
      bool isScreenBreak = false,
    }) {
      final slot = _controller.stateFor(kind);
      final total = settings.durationFor(slot.phase);
      final remainingMs = slot.status == TimerStatus.idle
          ? total.inMilliseconds
          : _controller.remainingMs(kind);
      return TimerLaneViewModel(
        id: id,
        title: title,
        subtitle: subtitle,
        phaseLabel: _phaseLabel(slot.phase),
        status: _laneStatus(slot.status),
        remaining: Duration(milliseconds: remainingMs),
        total: total,
        completedToday: todayCount(_toModelKind(kind)),
        dailyTarget: dailyTarget,
        isScreenBreak: isScreenBreak,
        breakCtaLabel: _controller.completionCtaLabelFor(kind),
      );
    }

    return [
      buildLane(
        kind: TimerKind.work,
        id: 'work',
        title: 'Work Pomodoro',
        subtitle:
            '${settings.focusDuration.inMinutes} min focus · ${settings.shortBreakDuration.inMinutes} min break',
        dailyTarget: settings.workDailyTarget,
      ),
      buildLane(
        kind: TimerKind.study,
        id: 'study',
        title: 'Study Pomodoro',
        subtitle:
            '${settings.focusDuration.inMinutes} min focus · ${settings.shortBreakDuration.inMinutes} min break',
        dailyTarget: settings.studyDailyTarget,
      ),
      buildLane(
        kind: TimerKind.screenBreak,
        id: 'screenBreak',
        title: 'Screen-break 20-20-20',
        subtitle:
            '${settings.screenBreakDuration.inMinutes} min screen time · Eye-care reminder',
        dailyTarget: null,
        isScreenBreak: true,
      ),
    ];
  }

  List<HistorySession> _readHistorySessions() {
    return _sessions
        .map(
          (s) => HistorySession(
            category: switch (s.kind) {
              model.TimerKind.work => HistoryCategory.work,
              model.TimerKind.study => HistoryCategory.study,
              model.TimerKind.screenBreak => HistoryCategory.screenBreak,
            },
            completedAt: DateTime.fromMillisecondsSinceEpoch(s.completedAtEpochMs),
          ),
        )
        .toList(growable: false);
  }

  PomodoroSettingsValue _readSettingsValue() {
    final s = _controller.settings;
    return PomodoroSettingsValue(
      focusMinutes: s.focusDuration.inMinutes,
      shortBreakMinutes: s.shortBreakDuration.inMinutes,
      longBreakMinutes: s.longBreakDuration.inMinutes,
      pomodorosBeforeLongBreak: s.longBreakEvery,
      workDailyTarget: s.workDailyTarget,
      studyDailyTarget: s.studyDailyTarget,
      screenBreakMinutes: s.screenBreakDuration.inMinutes,
      themeMode: switch (_themeMode) {
        ThemeMode.system => PomodoroThemeMode.system,
        ThemeMode.light => PomodoroThemeMode.light,
        ThemeMode.dark => PomodoroThemeMode.dark,
      },
    );
  }

  Future<void> _saveSettingsValue(PomodoroSettingsValue value) async {
    _themeMode = switch (value.themeMode) {
      PomodoroThemeMode.system => ThemeMode.system,
      PomodoroThemeMode.light => ThemeMode.light,
      PomodoroThemeMode.dark => ThemeMode.dark,
    };
    final modelSettings = model.TimerSettings(
      focusDuration: Duration(minutes: value.focusMinutes),
      shortBreakDuration: Duration(minutes: value.shortBreakMinutes),
      longBreakDuration: Duration(minutes: value.longBreakMinutes),
      pomodorosPerLongBreak: value.pomodorosBeforeLongBreak,
      workDailyTarget: value.workDailyTarget,
      studyDailyTarget: value.studyDailyTarget,
      screenBreakDuration: Duration(minutes: value.screenBreakMinutes),
    );
    await _repository.saveSettings(modelSettings);
    await _controller.updateSettings(_toControllerSettings(modelSettings));
    notifyListeners();
  }

  Future<void> _importBackup(String rawJson) async {
    await _repository.importJson(rawJson);
    final storedSettings = await _repository.getSettings();
    _sessions = await _repository.getSessions();
    await _controller.updateSettings(_toControllerSettings(storedSettings));
    notifyListeners();
  }

  // ---- TimerPersistence implementation ----

  @override
  Future<Map<TimerKind, TimerSlotState>> loadSlots() async {
    final stored = await _repository.getTimerSlots();
    final map = <TimerKind, TimerSlotState>{};
    for (final s in stored) {
      final kind = _toControllerKind(s.kind);
      map[kind] = TimerSlotState(
        status: switch (s.status) {
          model.TimerStatus.idle => TimerStatus.idle,
          model.TimerStatus.running => TimerStatus.running,
          model.TimerStatus.paused => TimerStatus.paused,
          model.TimerStatus.ringing => TimerStatus.ringing,
        },
        phase: _toControllerPhase(kind, s.phase),
        endAtEpochMs: s.endAtEpochMs,
        remainingMsWhenPaused: s.remainingMsWhenPaused,
        activeSessionId: s.activeSessionId,
        completedFocusInCycle: s.cycleCount,
      );
    }
    return map;
  }

  @override
  Future<void> saveSlot(TimerKind kind, TimerSlotState state) async {
    await _repository.saveTimerSlot(
      model.TimerSlotState(
        kind: _toModelKind(kind),
        status: switch (state.status) {
          TimerStatus.idle => model.TimerStatus.idle,
          TimerStatus.running => model.TimerStatus.running,
          TimerStatus.paused => model.TimerStatus.paused,
          TimerStatus.ringing => model.TimerStatus.ringing,
        },
        phase: _toModelPhase(state.phase),
        endAtEpochMs: state.endAtEpochMs,
        remainingMsWhenPaused: state.remainingMsWhenPaused,
        activeSessionId: state.activeSessionId,
        cycleCount: state.completedFocusInCycle,
      ),
    );
  }

  @override
  Future<void> logSession(SessionRecord record) async {
    final duration = _controller.settings.durationFor(record.phase);
    final saved = await _repository.recordCompletedSession(
      model.SessionRecord(
        id: record.id,
        kind: _toModelKind(record.kind),
        completedAtEpochMs: record.completedAtEpochMs,
        durationSeconds: duration.inSeconds,
      ),
    );
    if (saved) {
      _sessions = await _repository.getSessions();
      notifyListeners();
    }
  }

  @override
  Future<Set<String>> loadLoggedSessionIds() async {
    _sessions = await _repository.getSessions();
    return _sessions.map((s) => s.id).toSet();
  }

  // ---- Mapping helpers ----

  TimerKind? _kindFromLaneId(String laneId) => switch (laneId) {
    'work' => TimerKind.work,
    'study' => TimerKind.study,
    'screenBreak' => TimerKind.screenBreak,
    _ => null,
  };

  model.TimerKind _toModelKind(TimerKind kind) => switch (kind) {
    TimerKind.work => model.TimerKind.work,
    TimerKind.study => model.TimerKind.study,
    TimerKind.screenBreak => model.TimerKind.screenBreak,
  };

  TimerKind _toControllerKind(model.TimerKind kind) => switch (kind) {
    model.TimerKind.work => TimerKind.work,
    model.TimerKind.study => TimerKind.study,
    model.TimerKind.screenBreak => TimerKind.screenBreak,
  };

  TimerSettings _toControllerSettings(model.TimerSettings s) => TimerSettings(
    focusDuration: s.focusDuration,
    shortBreakDuration: s.shortBreakDuration,
    longBreakDuration: s.longBreakDuration,
    screenBreakDuration: s.screenBreakDuration,
    longBreakEvery: s.pomodorosPerLongBreak,
    workDailyTarget: s.workDailyTarget,
    studyDailyTarget: s.studyDailyTarget,
  );

  String _phaseLabel(TimerPhase phase) => switch (phase) {
    TimerPhase.focus => 'Focus',
    TimerPhase.shortBreak => 'Short Break',
    TimerPhase.longBreak => 'Long Break',
    TimerPhase.screenTime => 'Screen Time',
    TimerPhase.eyeRest => 'Eye Rest',
  };

  TimerPhase _toControllerPhase(TimerKind kind, model.PomodoroPhase phase) {
    if (kind == TimerKind.screenBreak) {
      return switch (phase) {
        model.PomodoroPhase.shortBreak => TimerPhase.eyeRest,
        _ => TimerPhase.screenTime,
      };
    }
    return switch (phase) {
      model.PomodoroPhase.focus => TimerPhase.focus,
      model.PomodoroPhase.shortBreak => TimerPhase.shortBreak,
      model.PomodoroPhase.longBreak => TimerPhase.longBreak,
    };
  }

  model.PomodoroPhase _toModelPhase(TimerPhase phase) => switch (phase) {
    TimerPhase.focus || TimerPhase.screenTime => model.PomodoroPhase.focus,
    TimerPhase.shortBreak || TimerPhase.eyeRest => model.PomodoroPhase.shortBreak,
    TimerPhase.longBreak => model.PomodoroPhase.longBreak,
  };

  TimerLaneStatus _laneStatus(TimerStatus status) => switch (status) {
    TimerStatus.idle => TimerLaneStatus.idle,
    TimerStatus.running => TimerLaneStatus.running,
    TimerStatus.paused => TimerLaneStatus.paused,
    TimerStatus.ringing => TimerLaneStatus.ringing,
  };

  @override
  void dispose() {
    _uiTicker?.cancel();
    _controller.removeListener(_onControllerChanged);
    _controller.dispose();
    super.dispose();
  }
}
