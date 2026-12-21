import 'dart:async';

enum TimerKind { work, study, screenBreak }

enum AlarmAction { pause, resume, stop, dismiss, completed }

class NativeTimerEvent {
  const NativeTimerEvent({
    required this.id,
    required this.action,
    this.remainingMs,
    this.endAtEpochMs,
    this.completedAtEpochMs,
  });
  final String id;
  final AlarmAction action;
  final int? remainingMs;
  final int? endAtEpochMs;
  final int? completedAtEpochMs;
}

abstract interface class PlatformAlarmBridge {
  Stream<NativeTimerEvent> get events;
  Future<void> startTimer({
    required String id,
    required String title,
    required String body,
    required int endAtEpochMs,
    required bool isScreenBreak,
    String? completionTitle,
    String? completionBody,
  });
  Future<void> pauseTimer({required String id, required int remainingMs});
  Future<void> stopTimer({required String id});
  Future<void> dismissAlarm({required String id});
  Future<Map<String, Object?>> syncNativeState();
}

class NoopAlarmBridge implements PlatformAlarmBridge {
  final StreamController<NativeTimerEvent> _events =
      StreamController<NativeTimerEvent>.broadcast();
  @override
  Stream<NativeTimerEvent> get events => _events.stream;
  @override
  Future<void> startTimer({
    required String id,
    required String title,
    required String body,
    required int endAtEpochMs,
    required bool isScreenBreak,
    String? completionTitle,
    String? completionBody,
  }) async {}
  @override
  Future<void> pauseTimer({
    required String id,
    required int remainingMs,
  }) async {}
  @override
  Future<void> stopTimer({required String id}) async {}
  @override
  Future<void> dismissAlarm({required String id}) async {}
  @override
  Future<Map<String, Object?>> syncNativeState() async => <String, Object?>{};
}
