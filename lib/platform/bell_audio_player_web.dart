import 'dart:convert';
import 'dart:js_interop';

import 'package:flutter/services.dart';
import 'package:web/web.dart' as web;

import 'bell_audio_player.dart';

BellAudioPlayer createBellAudioPlayer({required String assetPath}) =>
    _WebBellAudioPlayer(assetPath: assetPath);

class _WebBellAudioPlayer implements BellAudioPlayer {
  _WebBellAudioPlayer({required this.assetPath});

  final String assetPath;
  web.HTMLAudioElement? _audio;
  String? _cachedDataUri;

  Future<String> _resolveDataUri() async {
    final existing = _cachedDataUri;
    if (existing != null) return existing;
    final bytes = await rootBundle.load(assetPath);
    final b64 = base64Encode(bytes.buffer.asUint8List());
    final uri = 'data:audio/wav;base64,$b64';
    _cachedDataUri = uri;
    return uri;
  }

  Future<void> _play({required bool loop}) async {
    await stop();
    final uri = await _resolveDataUri();
    final audio = web.HTMLAudioElement()
      ..src = uri
      ..loop = loop;
    _audio = audio;
    await audio.play().toDart;
  }

  @override
  Future<void> playOnce() => _play(loop: false);

  @override
  Future<void> startLoop() => _play(loop: true);

  @override
  Future<void> stop() async {
    final audio = _audio;
    if (audio != null) {
      try {
        audio.pause();
        audio.currentTime = 0;
      } catch (_) {}
      _audio = null;
    }
  }

  @override
  Future<void> dispose() => stop();
}
