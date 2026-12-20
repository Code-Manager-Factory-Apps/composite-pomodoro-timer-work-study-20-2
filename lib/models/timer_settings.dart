import 'dart:convert';

import 'timer_kind.dart';

/// User-adjustable timer lengths and daily goals.
class TimerSettings {
  const TimerSettings({
    this.focusDuration = const Duration(minutes: 25),
    this.shortBreakDuration = const Duration(minutes: 5),
    this.longBreakDuration = const Duration(minutes: 15),
    this.pomodorosPerLongBreak = 4,
    this.workDailyTarget = 6,
    this.studyDailyTarget = 6,
    this.screenBreakDuration = const Duration(minutes: 20),
  });

  final Duration focusDuration;
  final Duration shortBreakDuration;
  final Duration longBreakDuration;
  final int pomodorosPerLongBreak;
  final int workDailyTarget;
  final int studyDailyTarget;
  final Duration screenBreakDuration;

  int? dailyTargetFor(TimerKind kind) => switch (kind) {
    TimerKind.work => workDailyTarget,
    TimerKind.study => studyDailyTarget,
    TimerKind.screenBreak => null,
  };

  Map<String, Object> toJson() => {
    'focusDurationMs': focusDuration.inMilliseconds,
    'shortBreakDurationMs': shortBreakDuration.inMilliseconds,
    'longBreakDurationMs': longBreakDuration.inMilliseconds,
    'pomodorosPerLongBreak': pomodorosPerLongBreak,
    'workDailyTarget': workDailyTarget,
    'studyDailyTarget': studyDailyTarget,
    'screenBreakDurationMs': screenBreakDuration.inMilliseconds,
  };

  factory TimerSettings.fromJson(Object? json) {
    final map = _objectMap(json, 'settings');
    int integer(String key, {required int min, required int max}) {
      final value = map[key];
      if (value is! int || value < min || value > max) {
        throw FormatException('Invalid $key');
      }
      return value;
    }

    return TimerSettings(
      focusDuration: Duration(
        milliseconds: integer('focusDurationMs', min: 1000, max: 86400000),
      ),
      shortBreakDuration: Duration(
        milliseconds: integer('shortBreakDurationMs', min: 1000, max: 86400000),
      ),
      longBreakDuration: Duration(
        milliseconds: integer('longBreakDurationMs', min: 1000, max: 86400000),
      ),
      pomodorosPerLongBreak: integer('pomodorosPerLongBreak', min: 1, max: 100),
      workDailyTarget: integer('workDailyTarget', min: 0, max: 1000),
      studyDailyTarget: integer('studyDailyTarget', min: 0, max: 1000),
      screenBreakDuration: Duration(
        milliseconds: integer(
          'screenBreakDurationMs',
          min: 1000,
          max: 86400000,
        ),
      ),
    );
  }

  static Map<String, dynamic> _objectMap(Object? value, String name) {
    if (value is! Map) throw FormatException('Invalid $name object');
    return Map<String, dynamic>.from(value);
  }

  static TimerSettings decode(String source) =>
      TimerSettings.fromJson(jsonDecode(source));

  @override
  bool operator ==(Object other) =>
      other is TimerSettings &&
      focusDuration == other.focusDuration &&
      shortBreakDuration == other.shortBreakDuration &&
      longBreakDuration == other.longBreakDuration &&
      pomodorosPerLongBreak == other.pomodorosPerLongBreak &&
      workDailyTarget == other.workDailyTarget &&
      studyDailyTarget == other.studyDailyTarget &&
      screenBreakDuration == other.screenBreakDuration;

  @override
  int get hashCode => Object.hash(
    focusDuration,
    shortBreakDuration,
    longBreakDuration,
    pomodorosPerLongBreak,
    workDailyTarget,
    studyDailyTarget,
    screenBreakDuration,
  );
}
