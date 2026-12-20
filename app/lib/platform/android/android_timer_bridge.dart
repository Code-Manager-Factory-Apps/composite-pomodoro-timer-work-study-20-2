import 'package:flutter/services.dart';

import '../../bootstrap/contracts.dart';
import 'android_timer_models.dart';

/// Platform boundary for the native Android timer runtime.
abstract interface class AndroidTimerBridge {
  Future<AndroidNativeSnapshot> start({
    required String timerId,
    required TimerCategory category,
    required TimerPhase phase,
    required Duration duration,
  });

  Future<AndroidNativeSnapshot> pause();
  Future<AndroidNativeSnapshot> resume();
  Future<AndroidNativeSnapshot> stop();
  Future<AndroidNativeSnapshot> dismissAlarm();
  Future<AndroidReconcileResult> reconcile();
  Future<void> acknowledgeReceipts(List<String> receiptIds);

  Future<AndroidPermissionStatus> checkPermissions();
  Future<AndroidPermissionStatus> requestPermissions();
  Future<void> openExactAlarmSettings();
  Future<void> openNotificationSettings();

  Stream<AndroidNativeSnapshot> get snapshotUpdates;
}

class MethodChannelAndroidTimerBridge implements AndroidTimerBridge {
  MethodChannelAndroidTimerBridge({
    MethodChannel? methodChannel,
    EventChannel? eventChannel,
  }) : _methodChannel = methodChannel ?? const MethodChannel(methodChannelName),
       _eventChannel = eventChannel ?? const EventChannel(eventChannelName);

  static const String methodChannelName = 'com.ahmed.pomodoro/timer';
  static const String eventChannelName = 'com.ahmed.pomodoro/timer_events';

  final MethodChannel _methodChannel;
  final EventChannel _eventChannel;
  Stream<AndroidNativeSnapshot>? _cachedStream;

  @override
  Future<AndroidNativeSnapshot> start({
    required String timerId,
    required TimerCategory category,
    required TimerPhase phase,
    required Duration duration,
  }) async {
    final result = await _methodChannel.invokeMapMethod<Object?, Object?>(
      'start',
      {
        'timerId': timerId,
        'category': category.name,
        'phase': phase.name,
        'durationMs': duration.inMilliseconds,
      },
    );
    return AndroidNativeSnapshot.fromMap(result ?? const {});
  }

  @override
  Future<AndroidNativeSnapshot> pause() async {
    final result = await _methodChannel.invokeMapMethod<Object?, Object?>(
      'pause',
    );
    return AndroidNativeSnapshot.fromMap(result ?? const {});
  }

  @override
  Future<AndroidNativeSnapshot> resume() async {
    final result = await _methodChannel.invokeMapMethod<Object?, Object?>(
      'resume',
    );
    return AndroidNativeSnapshot.fromMap(result ?? const {});
  }

  @override
  Future<AndroidNativeSnapshot> stop() async {
    final result = await _methodChannel.invokeMapMethod<Object?, Object?>(
      'stop',
    );
    return AndroidNativeSnapshot.fromMap(result ?? const {});
  }

  @override
  Future<AndroidNativeSnapshot> dismissAlarm() async {
    final result = await _methodChannel.invokeMapMethod<Object?, Object?>(
      'dismissAlarm',
    );
    return AndroidNativeSnapshot.fromMap(result ?? const {});
  }

  @override
  Future<AndroidReconcileResult> reconcile() async {
    final result = await _methodChannel.invokeMapMethod<Object?, Object?>(
      'reconcile',
    );
    return AndroidReconcileResult.fromMap(result ?? const {});
  }

  @override
  Future<void> acknowledgeReceipts(List<String> receiptIds) async {
    if (receiptIds.isEmpty) return;
    await _methodChannel.invokeMethod<void>('acknowledgeReceipts', {
      'receiptIds': receiptIds,
    });
  }

  @override
  Future<AndroidPermissionStatus> checkPermissions() async {
    final result = await _methodChannel.invokeMapMethod<Object?, Object?>(
      'checkPermissions',
    );
    return AndroidPermissionStatus.fromMap(result ?? const {});
  }

  @override
  Future<AndroidPermissionStatus> requestPermissions() async {
    final result = await _methodChannel.invokeMapMethod<Object?, Object?>(
      'requestPermissions',
    );
    return AndroidPermissionStatus.fromMap(result ?? const {});
  }

  @override
  Future<void> openExactAlarmSettings() async {
    await _methodChannel.invokeMethod<void>('openExactAlarmSettings');
  }

  @override
  Future<void> openNotificationSettings() async {
    await _methodChannel.invokeMethod<void>('openNotificationSettings');
  }

  @override
  Stream<AndroidNativeSnapshot> get snapshotUpdates {
    return _cachedStream ??= _eventChannel
        .receiveBroadcastStream()
        .where((event) => event is Map<Object?, Object?>)
        .map(
          (event) =>
              AndroidNativeSnapshot.fromMap(event as Map<Object?, Object?>),
        );
  }
}
