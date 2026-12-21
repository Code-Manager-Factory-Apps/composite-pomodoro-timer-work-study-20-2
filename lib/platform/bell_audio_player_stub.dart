import 'package:flutter/services.dart';

import 'bell_audio_player.dart';

BellAudioPlayer createBellAudioPlayer({required String assetPath}) =>
    _StubBellAudioPlayer();

class _StubBellAudioPlayer implements BellAudioPlayer {
  @override
  Future<void> playOnce() async {
    try {
      await SystemSound.play(SystemSoundType.alert);
    } catch (_) {}
  }

  @override
  Future<void> startLoop() => playOnce();

  @override
  Future<void> stop() async {}

  @override
  Future<void> dispose() async {}
}
