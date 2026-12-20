import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'platform_alarm_bridge.dart';

class AndroidAlarmBridge implements PlatformAlarmBridge {
  AndroidAlarmBridge({MethodChannel? channel}) : _channel = channel ?? const MethodChannel('com.ahmed.composite_pomodoro/timer') {
    _channel.setMethodCallHandler(_handleNativeCall);
  }

  final MethodChannel _channel;
  final StreamController<NativeTimerEvent> _events =
      StreamController<NativeTimerEvent>.broadcast();

  @override
  Stream<NativeTimerEvent> get events => _events.stream;

  Future<dynamic> _handleNativeCall(MethodCall call) async {
    if (call.method != 'onNativeTimerEvent' || call.arguments is! Map) return null;
    final map = Map<Object?, Object?>.from(call.arguments as Map);
    final id = map['id'];
    if (id is! String || id.isEmpty) return null;
    _events.add(NativeTimerEvent(
      id: id,
      action: _parseAction(map['action']),
      remainingMs: _int(map['remainingMs']),
      endAtEpochMs: _int(map['endAtEpochMs']),
      completedAtEpochMs: _int(map['completedAtEpochMs']),
    ));
    return null;
  }

  AlarmAction _parseAction(Object? value) => switch (value) {
        'pause' => AlarmAction.pause,
        'resume' => AlarmAction.resume,
        'stop' => AlarmAction.stop,
        'dismiss' => AlarmAction.dismiss,
        'completed' => AlarmAction.completed,
        _ => AlarmAction.completed,
      };

  int? _int(Object? value) => value is num ? value.toInt() : null;

  @override
  Future<void> startTimer({required String id, required String title, required String body, required int endAtEpochMs, required bool isScreenBreak}) async {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      await _channel.invokeMethod<void>('startTimer', <String, Object>{
        'id': id, 'title': title, 'body': body,
        'endAtEpochMs': endAtEpochMs, 'isScreenBreak': isScreenBreak,
      });
    }
  }

  @override
  Future<void> pauseTimer({required String id, required int remainingMs}) async {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      await _channel.invokeMethod<void>('pauseTimer', <String, Object>{'id': id, 'remainingMs': remainingMs});
    }
  }

  @override
  Future<void> stopTimer({required String id}) async {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      await _channel.invokeMethod<void>('stopTimer', <String, Object>{'id': id});
    }
  }

  @override
  Future<void> dismissAlarm({required String id}) async {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      await _channel.invokeMethod<void>('dismissAlarm', <String, Object>{'id': id});
    }
  }

  @override
  Future<Map<String, Object?>> syncNativeState() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return <String, Object?>{};
    final result = await _channel.invokeMapMethod<String, Object?>('syncNativeState');
    return result ?? <String, Object?>{};
  }
}
