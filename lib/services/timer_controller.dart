import 'dart:async';

import 'package:flutter/foundation.dart';

import '../platform/platform_alarm_bridge.dart';
import '../platform/desktop_web_alarm_bridge.dart';

enum TimerPhase { focus, shortBreak, longBreak, screenTime, eyeRest }

enum TimerStatus { idle, running, paused, ringing }

abstract interface class Clock {
  int nowEpochMs();
}

class SystemClock implements Clock {
  const SystemClock();
  @override
  int nowEpochMs() => DateTime.now().millisecondsSinceEpoch;
}

class TimerSettings {
  const TimerSettings({
    this.focusDuration = const Duration(minutes: 25),
    this.shortBreakDuration = const Duration(minutes: 5),
    this.longBreakDuration = const Duration(minutes: 15),
    this.screenBreakDuration = const Duration(minutes: 20),
    this.eyeRestDuration = const Duration(seconds: 20),
    this.longBreakEvery = 4,
    this.workDailyTarget = 6,
    this.studyDailyTarget = 6,
    this.eyeRestEnabled = true,
  });
  final Duration focusDuration,
      shortBreakDuration,
      longBreakDuration,
      screenBreakDuration,
      eyeRestDuration;
  final int longBreakEvery, workDailyTarget, studyDailyTarget;
  final bool eyeRestEnabled;
  TimerSettings copyWith({
    Duration? focusDuration,
    Duration? shortBreakDuration,
    Duration? longBreakDuration,
    Duration? screenBreakDuration,
    Duration? eyeRestDuration,
    int? longBreakEvery,
    int? workDailyTarget,
    int? studyDailyTarget,
    bool? eyeRestEnabled,
  }) => TimerSettings(
    focusDuration: focusDuration ?? this.focusDuration,
    shortBreakDuration: shortBreakDuration ?? this.shortBreakDuration,
    longBreakDuration: longBreakDuration ?? this.longBreakDuration,
    screenBreakDuration: screenBreakDuration ?? this.screenBreakDuration,
    eyeRestDuration: eyeRestDuration ?? this.eyeRestDuration,
    longBreakEvery: longBreakEvery ?? this.longBreakEvery,
    workDailyTarget: workDailyTarget ?? this.workDailyTarget,
    studyDailyTarget: studyDailyTarget ?? this.studyDailyTarget,
    eyeRestEnabled: eyeRestEnabled ?? this.eyeRestEnabled,
  );
  Duration durationFor(TimerPhase phase) => switch (phase) {
    TimerPhase.focus => focusDuration,
    TimerPhase.shortBreak => shortBreakDuration,
    TimerPhase.longBreak => longBreakDuration,
    TimerPhase.screenTime => screenBreakDuration,
    TimerPhase.eyeRest => eyeRestDuration,
  };
}

class TimerSlotState {
  const TimerSlotState({
    this.status = TimerStatus.idle,
    this.phase = TimerPhase.focus,
    this.endAtEpochMs,
    this.remainingMsWhenPaused = 0,
    this.activeSessionId,
    this.completedFocusInCycle = 0,
    this.lastCompletedSessionId,
  });
  final TimerStatus status;
  final TimerPhase phase;
  final int? endAtEpochMs;
  final int remainingMsWhenPaused;
  final String? activeSessionId;
  final int completedFocusInCycle;
  final String? lastCompletedSessionId;
  TimerSlotState copyWith({
    TimerStatus? status,
    TimerPhase? phase,
    int? endAtEpochMs,
    bool clearEnd = false,
    int? remainingMsWhenPaused,
    String? activeSessionId,
    bool clearSessionId = false,
    int? completedFocusInCycle,
    String? lastCompletedSessionId,
  }) => TimerSlotState(
    status: status ?? this.status,
    phase: phase ?? this.phase,
    endAtEpochMs: clearEnd ? null : endAtEpochMs ?? this.endAtEpochMs,
    remainingMsWhenPaused: remainingMsWhenPaused ?? this.remainingMsWhenPaused,
    activeSessionId: clearSessionId
        ? null
        : activeSessionId ?? this.activeSessionId,
    completedFocusInCycle: completedFocusInCycle ?? this.completedFocusInCycle,
    lastCompletedSessionId:
        lastCompletedSessionId ?? this.lastCompletedSessionId,
  );
  int remainingAt(int now) {
    if (status != TimerStatus.running) return remainingMsWhenPaused;
    final remaining = (endAtEpochMs ?? now) - now;
    return remaining > 0 ? remaining : 0;
  }
}

class SessionRecord {
  const SessionRecord({
    required this.id,
    required this.kind,
    required this.phase,
    required this.completedAtEpochMs,
  });
  final String id;
  final TimerKind kind;
  final TimerPhase phase;
  final int completedAtEpochMs;
}

abstract interface class TimerPersistence {
  Future<Map<TimerKind, TimerSlotState>> loadSlots();
  Future<void> saveSlot(TimerKind kind, TimerSlotState state);
  Future<void> logSession(SessionRecord record);
  Future<Set<String>> loadLoggedSessionIds();
}

class MemoryTimerPersistence implements TimerPersistence {
  final Map<TimerKind, TimerSlotState> slots = {};
  final Map<String, SessionRecord> sessions = {};
  @override
  Future<Map<TimerKind, TimerSlotState>> loadSlots() async => Map.of(slots);
  @override
  Future<void> saveSlot(TimerKind kind, TimerSlotState state) async {
    slots[kind] = state;
  }

  @override
  Future<void> logSession(SessionRecord record) async {
    sessions.putIfAbsent(record.id, () => record);
  }

  @override
  Future<Set<String>> loadLoggedSessionIds() async => sessions.keys.toSet();
}

class TimerController extends ChangeNotifier {
  TimerController({
    required this._bridge,
    this._clock = const SystemClock(),
    TimerPersistence? persistence,
    this._settings = const TimerSettings(),
  }) : _persistence = persistence ?? MemoryTimerPersistence() {
    for (final kind in TimerKind.values) {
      _slots[kind] = const TimerSlotState();
    }
    _eventSubscription = _bridge.events.listen(
      (event) => unawaited(handleNativeEvent(event)),
    );
  }
  final PlatformAlarmBridge _bridge;
  final Clock _clock;
  final TimerPersistence _persistence;
  final Map<TimerKind, TimerSlotState> _slots = {};
  final Set<String> _loggedSessionIds = {};
  TimerSettings _settings;
  StreamSubscription<NativeTimerEvent>? _eventSubscription;
  int _idCounter = 0;
  bool _initialized = false;
  TimerSettings get settings => _settings;
  bool get initialized => _initialized;
  Map<TimerKind, TimerSlotState> get slots => Map.unmodifiable(_slots);
  TimerSlotState stateFor(TimerKind kind) =>
      _slots[kind] ?? const TimerSlotState();
  int remainingMs(TimerKind kind) =>
      stateFor(kind).remainingAt(_clock.nowEpochMs());

  Future<void> initialize() async {
    if (_initialized) return;
    _slots.addAll(await _persistence.loadSlots());
    _loggedSessionIds.addAll(await _persistence.loadLoggedSessionIds());
    await reconcileNativeState();
    await tick();
    _initialized = true;
    notifyListeners();
  }

  Future<void> onAppResumed() => reconcileNativeState();
  Future<void> reconcileNativeState() async {
    final native = await _bridge.syncNativeState();
    final hasNativeTimersEnvelope = native['timers'] is Map;
    final timersMap = hasNativeTimersEnvelope
        ? Map<Object?, Object?>.from(native['timers'] as Map)
        : native;
    final now = _clock.nowEpochMs();

    for (final kind in TimerKind.values) {
      final raw = timersMap[_idFor(kind)];
      if (raw is! Map) {
        if (hasNativeTimersEnvelope) {
          final current = stateFor(kind);
          if (current.status == TimerStatus.running &&
              (current.endAtEpochMs ?? now + 1) <= now) {
            await _logIfEligible(kind, current, current.endAtEpochMs ?? now);
            final nextCycle =
                kind != TimerKind.screenBreak &&
                    current.phase == TimerPhase.focus
                ? ((current.completedFocusInCycle + 1) >=
                          _settings.longBreakEvery
                      ? 0
                      : current.completedFocusInCycle + 1)
                : current.completedFocusInCycle;
            await _setSlot(
              kind,
              TimerSlotState(
                phase: kind == TimerKind.screenBreak
                    ? TimerPhase.screenTime
                    : TimerPhase.focus,
                completedFocusInCycle: nextCycle,
                lastCompletedSessionId: current.activeSessionId,
              ),
            );
          } else if (current.status != TimerStatus.idle) {
            await _setSlot(
              kind,
              TimerSlotState(
                phase: kind == TimerKind.screenBreak
                    ? TimerPhase.screenTime
                    : TimerPhase.focus,
                completedFocusInCycle: current.completedFocusInCycle,
                lastCompletedSessionId: current.lastCompletedSessionId,
              ),
            );
          }
        }
        continue;
      }

      final map = Map<Object?, Object?>.from(raw);
      final status = _statusFrom(map['status']);
      if (status == null) continue;
      final end = _int(map['endAtEpochMs']);
      final left = _int(map['remainingMs']);
      final completedAt = _int(map['completedAtEpochMs']);
      final current = stateFor(kind);

      if (status == TimerStatus.ringing) {
        if (current.status == TimerStatus.running) {
          await _complete(
            kind,
            (completedAt != null && completedAt > 0)
                ? completedAt
                : (current.endAtEpochMs ?? now),
            dismissNativeAlarm: false,
          );
        } else {
          await _setSlot(
            kind,
            current.copyWith(
              status: TimerStatus.ringing,
              clearEnd: true,
              remainingMsWhenPaused: 0,
            ),
          );
        }
        continue;
      }

      await _setSlot(
        kind,
        current.copyWith(
          status: status,
          endAtEpochMs: end != null && end > 0 ? end : null,
          clearEnd: end == null || end <= 0,
          remainingMsWhenPaused: left,
        ),
      );
    }
    final events = native['events'];
    if (events is List) {
      for (final raw in events) {
        if (raw is Map) {
          final map = Map<Object?, Object?>.from(raw);
          final id = map['id'];
          if (id is String) {
            await handleNativeEvent(
              NativeTimerEvent(
                id: id,
                action: _actionFrom(map['action']),
                completedAtEpochMs: _int(map['completedAtEpochMs']),
              ),
            );
          }
        }
      }
    }
    await tick();
  }

  Future<void> start(TimerKind kind) async {
    final phase = kind == TimerKind.screenBreak
        ? TimerPhase.screenTime
        : TimerPhase.focus;
    final id = '${_idFor(kind)}-${_clock.nowEpochMs()}-${_idCounter++}';
    await _begin(
      kind,
      phase,
      _settings.durationFor(phase).inMilliseconds,
      sessionId: id,
    );
  }

  Future<void> startWork() => start(TimerKind.work);
  Future<void> startStudy() => start(TimerKind.study);
  Future<void> startScreenBreak() => start(TimerKind.screenBreak);
  Future<void> _begin(
    TimerKind kind,
    TimerPhase phase,
    int ms, {
    String? sessionId,
    int? startAtEpochMs,
  }) async {
    final end = (startAtEpochMs ?? _clock.nowEpochMs()) + ms;
    await _setSlot(
      kind,
      stateFor(kind).copyWith(
        status: TimerStatus.running,
        phase: phase,
        endAtEpochMs: end,
        remainingMsWhenPaused: ms,
        activeSessionId: sessionId,
        clearSessionId: sessionId == null,
      ),
    );
    if (end > _clock.nowEpochMs()) {
      await _bridge.startTimer(
        id: _idFor(kind),
        title: _ongoingTitle(kind, phase),
        body: _ongoingBody(kind, phase),
        endAtEpochMs: end,
        isScreenBreak: kind == TimerKind.screenBreak,
        completionTitle: _completionTitle(kind, phase),
        completionBody: _completionBody(kind, phase),
      );
    }
  }

  Future<void> pause(TimerKind kind) async {
    final s = stateFor(kind);
    if (s.status != TimerStatus.running) return;
    final left = s.remainingAt(_clock.nowEpochMs());
    await _bridge.pauseTimer(id: _idFor(kind), remainingMs: left);
    await _setSlot(
      kind,
      s.copyWith(
        status: TimerStatus.paused,
        remainingMsWhenPaused: left,
        clearEnd: true,
      ),
    );
  }

  Future<void> resume(TimerKind kind) async {
    final s = stateFor(kind);
    if (s.status == TimerStatus.paused) {
      await _begin(
        kind,
        s.phase,
        s.remainingMsWhenPaused,
        sessionId: s.activeSessionId,
      );
    }
  }

  Future<void> stop(TimerKind kind) async {
    await _bridge.stopTimer(id: _idFor(kind));
    await _bridge.dismissAlarm(id: _idFor(kind));
    await _setSlot(
      kind,
      TimerSlotState(
        phase: kind == TimerKind.screenBreak
            ? TimerPhase.screenTime
            : TimerPhase.focus,
        completedFocusInCycle: stateFor(kind).completedFocusInCycle,
      ),
    );
  }

  Future<void> skip(TimerKind kind) async {
    final s = stateFor(kind);
    if (s.status == TimerStatus.idle) return;
    await _bridge.stopTimer(id: _idFor(kind));
    await _bridge.dismissAlarm(id: _idFor(kind));
    if (kind != TimerKind.screenBreak && s.phase == TimerPhase.focus) {
      final count = s.completedFocusInCycle + 1;
      final isLong = count >= _settings.longBreakEvery;
      final phase = isLong ? TimerPhase.longBreak : TimerPhase.shortBreak;
      await _setSlot(
        kind,
        s.copyWith(
          status: TimerStatus.idle,
          phase: phase,
          completedFocusInCycle: isLong ? 0 : count,
          clearEnd: true,
          clearSessionId: true,
        ),
      );
      await _begin(kind, phase, _settings.durationFor(phase).inMilliseconds);
    } else {
      await stop(kind);
    }
  }

  Future<void> dismiss(TimerKind kind) async {
    await _bridge.dismissAlarm(id: _idFor(kind));
    final s = stateFor(kind);
    if (kind == TimerKind.screenBreak &&
        s.phase == TimerPhase.screenTime &&
        _settings.eyeRestEnabled) {
      await _begin(
        kind,
        TimerPhase.eyeRest,
        _settings.eyeRestDuration.inMilliseconds,
      );
    } else {
      await _setSlot(
        kind,
        s.copyWith(
          status: TimerStatus.idle,
          phase: kind == TimerKind.screenBreak
              ? TimerPhase.screenTime
              : TimerPhase.focus,
          clearEnd: true,
          remainingMsWhenPaused: 0,
          clearSessionId: true,
        ),
      );
    }
  }

  Future<void> tick() async {
    final now = _clock.nowEpochMs();
    for (final kind in TimerKind.values) {
      final s = stateFor(kind);
      if (s.status == TimerStatus.running &&
          (s.endAtEpochMs ?? now + 1) <= now) {
        await _complete(kind, s.endAtEpochMs ?? now);
      }
    }
  }

  Future<void> _logIfEligible(
    TimerKind kind,
    TimerSlotState s,
    int at,
  ) async {
    final sid = s.activeSessionId;
    if ((s.phase == TimerPhase.focus || s.phase == TimerPhase.screenTime) &&
        sid != null &&
        _loggedSessionIds.add(sid)) {
      await _persistence.logSession(
        SessionRecord(
          id: sid,
          kind: kind,
          phase: s.phase,
          completedAtEpochMs: at,
        ),
      );
    }
  }

  Future<void> _complete(
    TimerKind kind,
    int at, {
    bool dismissNativeAlarm = true,
  }) async {
    final s = stateFor(kind);
    if (s.status != TimerStatus.running) return;
    final sid = s.activeSessionId;
    await _logIfEligible(kind, s, at);
    if (dismissNativeAlarm) {
      await _bridge.dismissAlarm(id: _idFor(kind));
    }
    await _setSlot(
      kind,
      s.copyWith(
        status: TimerStatus.ringing,
        clearEnd: true,
        remainingMsWhenPaused: 0,
        lastCompletedSessionId: sid,
      ),
    );
    if (_bridge is DesktopWebAlarmBridge) {
      await _bridge.notifyCompletion(
        title: _completionTitle(kind, s.phase),
        body: _completionBody(kind, s.phase),
      );
    }
    if (kind != TimerKind.screenBreak && s.phase == TimerPhase.focus) {
      final count = s.completedFocusInCycle + 1;
      final isLong = count >= _settings.longBreakEvery;
      final phase = isLong ? TimerPhase.longBreak : TimerPhase.shortBreak;
      await _setSlot(
        kind,
        s.copyWith(
          status: TimerStatus.idle,
          phase: phase,
          completedFocusInCycle: isLong ? 0 : count,
          clearEnd: true,
          clearSessionId: true,
        ),
      );
      await _begin(
        kind,
        phase,
        _settings.durationFor(phase).inMilliseconds,
        startAtEpochMs: at,
      );
    }
  }

  Future<void> handleNativeEvent(NativeTimerEvent e) async {
    final kind = _kindFromId(e.id);
    if (kind == null) return;
    final s = stateFor(kind);
    switch (e.action) {
      case AlarmAction.pause:
        await _setSlot(
          kind,
          s.copyWith(
            status: TimerStatus.paused,
            remainingMsWhenPaused:
                e.remainingMs ?? s.remainingAt(_clock.nowEpochMs()),
            clearEnd: true,
          ),
        );
      case AlarmAction.resume:
        await _setSlot(
          kind,
          s.copyWith(
            status: TimerStatus.running,
            endAtEpochMs:
                e.endAtEpochMs ??
                _clock.nowEpochMs() +
                    (e.remainingMs ?? s.remainingMsWhenPaused),
          ),
        );
      case AlarmAction.stop:
        await _setSlot(
          kind,
          TimerSlotState(completedFocusInCycle: s.completedFocusInCycle),
        );
      case AlarmAction.dismiss:
        await dismiss(kind);
      case AlarmAction.completed:
        if (s.status == TimerStatus.running &&
            (e.completedAtEpochMs == null ||
                s.endAtEpochMs == null ||
                e.completedAtEpochMs! >= s.endAtEpochMs!)) {
          await _complete(kind, e.completedAtEpochMs ?? _clock.nowEpochMs());
        }
    }
  }

  Future<void> updateSettings(TimerSettings settings) async {
    _settings = settings;
    for (final k in TimerKind.values) {
      final s = stateFor(k);
      if (s.status == TimerStatus.running) {
        await _begin(
          k,
          s.phase,
          settings.durationFor(s.phase).inMilliseconds,
          sessionId: s.activeSessionId,
        );
      } else if (s.status == TimerStatus.paused) {
        await _setSlot(
          k,
          s.copyWith(
            remainingMsWhenPaused: settings.durationFor(s.phase).inMilliseconds,
          ),
        );
      }
    }
    notifyListeners();
  }

  Future<void> _setSlot(TimerKind k, TimerSlotState s) async {
    _slots[k] = s;
    await _persistence.saveSlot(k, s);
    notifyListeners();
  }

  String _idFor(TimerKind k) => switch (k) {
    TimerKind.work => 'work',
    TimerKind.study => 'study',
    TimerKind.screenBreak => 'screenBreak',
  };
  TimerKind? _kindFromId(String id) => switch (id) {
    'work' => TimerKind.work,
    'study' => TimerKind.study,
    'screenBreak' => TimerKind.screenBreak,
    _ => null,
  };
  String _name(TimerKind k) => switch (k) {
    TimerKind.work => 'Work',
    TimerKind.study => 'Study',
    TimerKind.screenBreak => '20-20-20',
  };
  String _phaseLabel(TimerPhase p) => switch (p) {
    TimerPhase.focus => 'focus',
    TimerPhase.shortBreak => 'short break',
    TimerPhase.longBreak => 'long break',
    TimerPhase.screenTime => 'screen break',
    TimerPhase.eyeRest => 'eye rest',
  };
  String _ongoingTitle(TimerKind k, TimerPhase p) =>
      k == TimerKind.screenBreak && p == TimerPhase.screenTime
      ? '20-20-20 screen break'
      : '${_name(k)} ${_phaseLabel(p)} — running';
  String _ongoingBody(TimerKind k, TimerPhase p) {
    if (k == TimerKind.screenBreak && p == TimerPhase.screenTime) {
      return 'Screen time running';
    }
    return p == TimerPhase.focus
        ? 'Stay focused · timer running'
        : 'Take a break · timer running';
  }
  String _completionTitle(TimerKind k, TimerPhase p) =>
      k == TimerKind.screenBreak && p == TimerPhase.screenTime
      ? '20-20-20 Eye Break!'
      : '${_name(k)} ${_phaseLabel(p)} complete';
  String _completionBody(TimerKind k, TimerPhase p) =>
      k == TimerKind.screenBreak && p == TimerPhase.screenTime
      ? 'Look 20 feet (about 6 metres) away for 20 seconds.'
      : 'Your ${_name(k).toLowerCase()} timer has finished.';
  int? _int(Object? v) => v is num ? v.toInt() : null;
  TimerStatus? _statusFrom(Object? v) => switch (v) {
    'running' => TimerStatus.running,
    'paused' => TimerStatus.paused,
    'ringing' => TimerStatus.ringing,
    'idle' => TimerStatus.idle,
    _ => null,
  };
  AlarmAction _actionFrom(Object? v) => switch (v) {
    'pause' => AlarmAction.pause,
    'resume' => AlarmAction.resume,
    'stop' => AlarmAction.stop,
    'dismiss' => AlarmAction.dismiss,
    _ => AlarmAction.completed,
  };
  @override
  void dispose() {
    unawaited(_eventSubscription?.cancel());
    super.dispose();
  }
}
