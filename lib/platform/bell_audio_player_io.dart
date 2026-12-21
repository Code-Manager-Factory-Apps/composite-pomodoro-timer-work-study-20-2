import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

import 'bell_audio_player.dart';

BellAudioPlayer createBellAudioPlayer({required String assetPath}) =>
    _IoBellAudioPlayer(assetPath: assetPath);

class _IoBellAudioPlayer implements BellAudioPlayer {
  _IoBellAudioPlayer({required this.assetPath});

  final String assetPath;
  Directory? _tempDir;
  File? _cachedWavFile;
  Process? _activeProcess;
  bool _looping = false;
  bool _disposed = false;
  int _generation = 0;

  Future<String?> _ensureWavFile() async {
    final existing = _cachedWavFile;
    if (existing != null && existing.existsSync()) {
      return existing.path;
    }
    try {
      final data = await rootBundle.load(assetPath);
      final dir =
          _tempDir ??
          await Directory.systemTemp.createTemp('composite_pomodoro_bell_');
      _tempDir = dir;
      final file = File('${dir.path}${Platform.pathSeparator}loud_bell.wav');
      await file.writeAsBytes(data.buffer.asUint8List(), flush: true);
      _cachedWavFile = file;
      return file.path;
    } catch (_) {
      return null;
    }
  }

  List<(String, List<String>)> _commandsFor(String wavPath) {
    if (Platform.isLinux) {
      return <(String, List<String>)>[
        ('paplay', <String>[wavPath]),
        ('pw-play', <String>[wavPath]),
        ('aplay', <String>['-q', wavPath]),
        ('gst-play-1.0', <String>['--quiet', wavPath]),
        ('ffplay', <String>['-nodisp', '-autoexit', '-loglevel', 'quiet', wavPath]),
      ];
    }
    if (Platform.isMacOS) {
      return <(String, List<String>)>[
        ('/usr/bin/afplay', <String>[wavPath]),
      ];
    }
    if (Platform.isWindows) {
      return <(String, List<String>)>[
        (
          'powershell',
          <String>[
            '-NoProfile',
            '-NonInteractive',
            '-Command',
            r'param([string]$p); $s = New-Object System.Media.SoundPlayer $p; $s.PlaySync()',
            wavPath,
          ],
        ),
      ];
    }
    return const <(String, List<String>)>[];
  }

  Future<Process?> _startPlaybackProcess(String wavPath) async {
    for (final (executable, args) in _commandsFor(wavPath)) {
      try {
        return await Process.start(executable, args);
      } on ProcessException {
        continue;
      }
    }
    return null;
  }

  @override
  Future<void> playOnce() async {
    if (_disposed) return;
    await stop();
    final generation = _generation;
    final wavPath = await _ensureWavFile();
    if (_disposed || generation != _generation) return;
    if (wavPath != null && _commandsFor(wavPath).isNotEmpty) {
      final process = await _startPlaybackProcess(wavPath);
      if (process != null) {
        if (_disposed || generation != _generation) {
          process.kill();
          return;
        }
        _activeProcess = process;
        unawaited(
          process.exitCode.whenComplete(() {
            if (identical(_activeProcess, process)) {
              _activeProcess = null;
            }
          }),
        );
        return;
      }
    }
    try {
      await SystemSound.play(SystemSoundType.alert);
    } catch (_) {}
  }

  @override
  Future<void> startLoop() async {
    if (_disposed) return;
    await stop();
    final generation = _generation;
    final wavPath = await _ensureWavFile();
    if (_disposed || generation != _generation) return;
    if (wavPath == null || _commandsFor(wavPath).isEmpty) {
      try {
        await SystemSound.play(SystemSoundType.alert);
      } catch (_) {}
      return;
    }
    _looping = true;
    unawaited(_runLoop(wavPath, generation));
  }

  Future<void> _runLoop(String wavPath, int generation) async {
    var consecutiveFailures = 0;
    while (_looping && !_disposed && generation == _generation) {
      final process = await _startPlaybackProcess(wavPath);
      if (process == null) {
        _looping = false;
        return;
      }
      if (!_looping || _disposed || generation != _generation) {
        process.kill();
        return;
      }
      _activeProcess = process;
      final exitCode = await process.exitCode;
      if (identical(_activeProcess, process)) {
        _activeProcess = null;
      }
      if (exitCode != 0) {
        consecutiveFailures++;
        if (consecutiveFailures >= 3) {
          _looping = false;
          return;
        }
        if (_looping) {
          await Future<void>.delayed(const Duration(milliseconds: 500));
        }
      } else {
        consecutiveFailures = 0;
      }
    }
  }

  @override
  Future<void> stop() async {
    _generation++;
    _looping = false;
    final process = _activeProcess;
    _activeProcess = null;
    if (process != null) {
      try {
        process.kill();
      } catch (_) {}
    }
  }

  @override
  Future<void> dispose() async {
    _disposed = true;
    await stop();
    final dir = _tempDir;
    _tempDir = null;
    _cachedWavFile = null;
    if (dir != null) {
      try {
        if (dir.existsSync()) {
          await dir.delete(recursive: true);
        }
      } catch (_) {}
    }
  }
}
