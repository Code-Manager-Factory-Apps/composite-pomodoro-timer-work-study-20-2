import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

import 'portable_data.dart';
import 'storage_models.dart';

const MethodChannel _portableFileChannel = MethodChannel(
  'composite_pomodoro/portable_file',
);

PortableFilePort createPlatformPortableFilePort() => NativePortableFilePort();

/// Native implementation of [PortableFilePort] using local file I/O and the
/// platform share/file-picker method channel.
class NativePortableFilePort implements PortableFilePort {
  NativePortableFilePort({
    this._exportDirectory,
    MethodChannel? channel,
  }) : _channel = channel ?? _portableFileChannel;

  final Directory? _exportDirectory;
  final MethodChannel _channel;

  static String _sanitizeFilename(String raw) {
    final base = raw.split(RegExp(r'[/\\]')).last.trim();
    final safe = base.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    return safe.isEmpty ? 'pomodoro-backup.json' : safe;
  }

  @override
  Future<PortableExportResult> shareOrDownloadJson({
    required String filename,
    required String jsonContent,
  }) async {
    final safeName = _sanitizeFilename(filename);
    final dir = _exportDirectory ?? Directory.systemTemp;
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    final targetFile = File('${dir.path}${Platform.pathSeparator}$safeName');
    final bytes = utf8.encode(jsonContent);
    await targetFile.writeAsBytes(bytes, flush: true);

    var shared = false;
    try {
      final result = await _channel.invokeMethod<bool>('shareFile', {
        'path': targetFile.path,
        'mimeType': 'application/json',
        'filename': safeName,
      });
      shared = result ?? true;
    } on MissingPluginException {
      // Headless/desktop fallback when no native share-sheet plugin is wired:
      // the file is still written to disk at targetFile.path.
      shared = false;
    } on PlatformException {
      shared = false;
    }

    return PortableExportResult(
      filename: safeName,
      byteCount: bytes.length,
      sharedOrDownloaded: shared,
      savedPath: targetFile.path,
    );
  }

  @override
  Future<String?> pickJsonFile() async {
    try {
      final result = await _channel.invokeMethod<String>('pickJsonFile');
      if (result != null) {
        final file = File(result);
        if (await file.exists()) {
          return await file.readAsString();
        }
        return result;
      }
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
    return null;
  }
}
