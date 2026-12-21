import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'platform_alarm_bridge.dart';

/// iOS implementation of [PlatformAlarmBridge] backed by `UNUserNotificationCenter`
/// on the `com.ahmed.composite_pomodoro/ios_notifications` channel.
class IosAlarmBridge implements PlatformAlarmBridge {
  IosAlarmBridge({MethodChannel? channel})
    : _channel =
          channel ??
          const MethodChannel('com.ahmed.composite_pomodoro/ios_notifications') {
    _channel.setMethodCallHandler(_handleNativeCall);
  }

  final MethodChannel _channel;
  final StreamController<NativeTimerEvent> _events =
      StreamController<NativeTimerEvent>.broadcast();

  @override
  Stream<NativeTimerEvent> get events => _events.stream;

  bool get _isIos => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  Future<dynamic> _handleNativeCall(MethodCall call) async {
    if (call.method != 'onNativeTimerEvent' || call.arguments is! Map) {
      return null;
    }
    final map = Map<Object?, Object?>.from(call.arguments as Map);
    final id = map['id'];
    if (id is! String || id.isEmpty) return null;
    final action = switch (map['action']) {
      'stop' => AlarmAction.stop,
      'dismiss' => AlarmAction.dismiss,
      'pause' => AlarmAction.pause,
      'resume' => AlarmAction.resume,
      _ => AlarmAction.completed,
    };
    _events.add(
      NativeTimerEvent(
        id: id,
        action: action,
        completedAtEpochMs: (map['completedAtEpochMs'] as num?)?.toInt(),
      ),
    );
    return null;
  }

  Future<bool> requestPermissions() async {
    if (!_isIos) return true;
    try {
      return await _channel.invokeMethod<bool>('requestPermissions') ?? false;
    } catch (_) {
      return false;
    }
  }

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
    if (!_isIos) return;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final delaySeconds = ((endAtEpochMs - nowMs) / 1000.0).clamp(
      1.0,
      86400.0 * 365,
    );
    await _channel.invokeMethod<void>('scheduleNotification', <String, Object>{
      'id': id,
      'title': completionTitle ?? title,
      'body': completionBody ?? body,
      'delaySeconds': delaySeconds,
      'isScreenBreak': isScreenBreak,
    });
  }

  @override
  Future<void> pauseTimer({required String id, required int remainingMs}) async {
    if (!_isIos) return;
    await _channel.invokeMethod<void>('cancelNotification', <String, Object>{
      'id': id,
    });
  }

  @override
  Future<void> stopTimer({required String id}) async {
    if (!_isIos) return;
    await _channel.invokeMethod<void>('cancelNotification', <String, Object>{
      'id': id,
    });
  }

  @override
  Future<void> dismissAlarm({required String id}) async {
    if (!_isIos) return;
    await _channel.invokeMethod<void>('cancelNotification', <String, Object>{
      'id': id,
    });
  }

  @override
  Future<Map<String, Object?>> syncNativeState() async => <String, Object?>{};
}
