enum TimerKind {
  work,
  study,
  screenBreak;

  int? get defaultDailyTarget => switch (this) {
    TimerKind.work || TimerKind.study => 6,
    TimerKind.screenBreak => null,
  };

  String get label => switch (this) {
    TimerKind.work => 'Work',
    TimerKind.study => 'Study',
    TimerKind.screenBreak => 'Screen-break',
  };

  static TimerKind fromJson(Object? value) => TimerKind.values.firstWhere(
    (kind) => kind.name == value,
    orElse: () => throw FormatException('Unknown timer kind: $value'),
  );
}

enum PomodoroPhase {
  focus,
  shortBreak,
  longBreak,
  screenTime,
  eyeRest;

  static PomodoroPhase fromJson(Object? value) =>
      PomodoroPhase.values.firstWhere(
        (phase) => phase.name == value,
        orElse: () => throw FormatException('Unknown Pomodoro phase: $value'),
      );
}

enum TimerStatus {
  idle,
  running,
  paused,
  ringing;

  static TimerStatus fromJson(Object? value) => TimerStatus.values.firstWhere(
    (status) => status.name == value,
    orElse: () => throw FormatException('Unknown timer status: $value'),
  );
}
