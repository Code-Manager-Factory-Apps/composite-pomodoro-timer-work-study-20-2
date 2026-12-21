import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

import 'platform_alarm_bridge.dart';
import 'web_notifier_stub.dart'
    if (dart.library.js_interop) 'web_notifier_web.dart'
    as web_notifier;
import 'desktop_notifier_stub.dart'
    if (dart.library.io) 'desktop_notifier_io.dart'
    as desktop_notifier;

class DesktopWebAlarmBridge implements PlatformAlarmBridge {
  DesktopWebAlarmBridge({AudioPlayer? player})
    : _player = player ?? AudioPlayer();
  final AudioPlayer _player;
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
  }) async {}
  @override
  Future<void> pauseTimer({
    required String id,
    required int remainingMs,
  }) async {}
  @override
  Future<void> stopTimer({required String id}) => dismissAlarm(id: id);
  @override
  Future<void> dismissAlarm({required String id}) async {
    try {
      await _player.stop();
    } catch (_) {}
  }

  Future<void> notifyCompletion({
    required String title,
    required String body,
  }) async {
    try {
      await _player.setReleaseMode(ReleaseMode.loop);
      await _player.play(AssetSource('audio/loud_bell.wav'));
    } catch (_) {}
    if (kIsWeb) {
      await web_notifier.showWebNotification(title, body);
    } else {
      await desktop_notifier.showDesktopNotification(title, body);
    }
  }

  Future<void> dispose() => _player.dispose();

  @override
  Future<Map<String, Object?>> syncNativeState() async => <String, Object?>{};
}
