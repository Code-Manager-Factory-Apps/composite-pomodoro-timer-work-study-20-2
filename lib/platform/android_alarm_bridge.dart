import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'platform_alarm_bridge.dart';

class AndroidAlarmBridge implements PlatformAlarmBridge {
  AndroidAlarmBridge({MethodChannel? channel})
    : _channel =
          channel ?? const MethodChannel('com.ahmed.composite_pomodoro/timer') {
    _channel.setMethodCallHandler(_handleNativeCall);
  }
  final MethodChannel _channel;
  final StreamController<NativeTimerEvent> _events =
      StreamController<NativeTimerEvent>.broadcast();
  @override
  Stream<NativeTimerEvent> get events => _events.stream;

  Future<dynamic> _handleNativeCall(MethodCall call) async {
    if (call.method != 'onNativeTimerEvent' || call.arguments is! Map) {
      return null;
    }
    final map = Map<Object?, Object?>.from(call.arguments as Map);
    final id = map['id'];
    if (id is! String || id.isEmpty) return null;
    _events.add(
      NativeTimerEvent(
        id: id,
        action: _parseAction(map['action']),
        remainingMs: _int(map['remainingMs']),
        endAtEpochMs: _int(map['endAtEpochMs']),
        completedAtEpochMs: _int(map['completedAtEpochMs']),
      ),
    );
    return null;
  }

  AlarmAction _parseAction(Object? v) => switch (v) {
    'pause' => AlarmAction.pause,
    'resume' => AlarmAction.resume,
    'stop' => AlarmAction.stop,
    'dismiss' => AlarmAction.dismiss,
    _ => AlarmAction.completed,
  };
  int? _int(Object? v) => v is num ? v.toInt() : null;
  bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  @override
  Future<void> startTimer({
    required String id,
    required String title,
    required String body,
    required int endAtEpochMs,
    required bool isScreenBreak,
    String? completionTitle,
    String? completionBody,
  }) async {
    if (_isAndroid) {
      await _channel.invokeMethod<void>('startTimer', <String, Object>{
        'id': id,
        'title': title,
        'body': body,
        'endAtEpochMs': endAtEpochMs,
        'isScreenBreak': isScreenBreak,
        'completionTitle': ?completionTitle,
        'completionBody': ?completionBody,
      });
    }
  }

  @override
  Future<void> pauseTimer({
    required String id,
    required int remainingMs,
  }) async {
    if (_isAndroid) {
      await _channel.invokeMethod<void>('pauseTimer', <String, Object>{
        'id': id,
        'remainingMs': remainingMs,
      });
    }
  }

  @override
  Future<void> stopTimer({required String id}) async {
    if (_isAndroid) {
      await _channel.invokeMethod<void>('stopTimer', <String, Object>{
        'id': id,
      });
    }
  }

  @override
  Future<void> dismissAlarm({required String id}) async {
    if (_isAndroid) {
      await _channel.invokeMethod<void>('dismissAlarm', <String, Object>{
        'id': id,
      });
    }
  }

  @override
  Future<Map<String, Object?>> syncNativeState() async {
    if (!_isAndroid) return <String, Object?>{};
    return await _channel.invokeMapMethod<String, Object?>('syncNativeState') ??
        <String, Object?>{};
  }

  Future<bool> testBell() async {
    if (!_isAndroid) return false;
    return await _channel.invokeMethod<bool>('testBell') ?? false;
  }

  Future<Map<String, bool>> getPermissionStatus() async {
    if (!_isAndroid) {
      return const {'notifications': true, 'exactAlarms': true};
    }
    final raw = await _channel.invokeMapMethod<String, Object?>(
      'getPermissionStatus',
    );
    return {
      'notifications': raw?['notifications'] == true,
      'exactAlarms': raw?['exactAlarms'] == true,
    };
  }

  Future<Map<String, bool>> requestPermissions() async {
    if (!_isAndroid) {
      return const {'notifications': true, 'exactAlarms': true};
    }
    final raw = await _channel.invokeMapMethod<String, Object?>(
      'requestPermissions',
    );
    return {
      'notifications': raw?['notifications'] == true,
      'exactAlarms': raw?['exactAlarms'] == true,
    };
  }
}
