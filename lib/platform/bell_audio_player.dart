import 'bell_audio_player_stub.dart'
    if (dart.library.js_interop) 'bell_audio_player_web.dart'
    if (dart.library.io) 'bell_audio_player_io.dart'
    as impl;

/// Cross-platform playback abstraction for the bundled `loud_bell.wav` asset.
///
/// Uses native OS/browser audio primitives so desktop Linux builds do not
/// require GStreamer development headers at compile time.
abstract class BellAudioPlayer {
  factory BellAudioPlayer({String assetPath = 'assets/audio/loud_bell.wav'}) =>
      impl.createBellAudioPlayer(assetPath: assetPath);

  /// Plays the completion bell a single time.
  Future<void> playOnce();

  /// Starts playing the completion bell in a loop until [stop] is called.
  Future<void> startLoop();

  /// Stops any currently playing or looping bell audio.
  Future<void> stop();

  /// Releases resources and cleans up any temporary files.
  Future<void> dispose();
}
