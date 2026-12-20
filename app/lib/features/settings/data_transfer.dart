import 'package:flutter/foundation.dart';

import '../../bootstrap/contracts.dart';
import 'portable_data.dart';

sealed class ExportResult {
  const ExportResult();
}

@immutable
class ExportSuccess extends ExportResult {
  const ExportSuccess({required this.sessionCount, required this.json});

  final int sessionCount;
  final String json;
}

@immutable
class ExportCancelled extends ExportResult {
  const ExportCancelled();
}

@immutable
class ExportFailure extends ExportResult {
  const ExportFailure(this.message);

  final String message;
}

sealed class ImportPickResult {
  const ImportPickResult();
}

@immutable
class ImportPickReady extends ImportPickResult {
  const ImportPickReady(this.preview);

  final ImportPreview preview;
}

@immutable
class ImportPickCancelled extends ImportPickResult {
  const ImportPickCancelled();
}

@immutable
class ImportPickError extends ImportPickResult {
  const ImportPickError(this.message);

  final String message;
}

sealed class ImportCommitResult {
  const ImportCommitResult();
}

@immutable
class ImportCommitSuccess extends ImportCommitResult {
  const ImportCommitSuccess({required this.importedSessionsCount});

  final int importedSessionsCount;
}

@immutable
class ImportCommitFailure extends ImportCommitResult {
  const ImportCommitFailure(this.message);

  final String message;
}

/// Boundary for portable JSON export/import (OS Share Sheet, file picker, or browser download).
abstract interface class DataTransferPort {
  Future<ExportResult> exportData();
  Future<ImportPickResult> pickImportData();
  Future<ImportCommitResult> commitImport(ImportPreview preview);
}

/// Default [DataTransferPort] backed by [StorageAdapter] and optional platform callbacks.
class StorageBackedDataTransfer implements DataTransferPort {
  StorageBackedDataTransfer({
    required this.storage,
    this.onExportJson,
    this.onPickImportJson,
    this.onMergeSessions,
    this.clock,
  });

  final StorageAdapter storage;
  final Future<void> Function(String json)? onExportJson;
  final Future<String?> Function()? onPickImportJson;
  final Future<void> Function(List<SessionRecord> sessions)? onMergeSessions;
  final DateTime Function()? clock;

  @override
  Future<ExportResult> exportData() async {
    try {
      final settings = await storage.readSettings();
      final sessions = await storage.readSessions();
      final nowUtc = (clock ?? DateTime.now)().toUtc();
      final json = PortableDataCodec.encode(
        settings,
        sessions,
        exportedAtUtc: nowUtc,
      );
      if (onExportJson != null) {
        await onExportJson!(json);
      }
      return ExportSuccess(sessionCount: sessions.length, json: json);
    } catch (error) {
      return ExportFailure('Could not export data: $error');
    }
  }

  @override
  Future<ImportPickResult> pickImportData() async {
    if (onPickImportJson == null) {
      return const ImportPickError(
        'File import is not configured on this platform yet.',
      );
    }
    try {
      final rawJson = await onPickImportJson!();
      if (rawJson == null) {
        return const ImportPickCancelled();
      }
      final existingSessions = await storage.readSessions();
      return switch (PortableDataCodec.decodeAndValidate(
        rawJson,
        existingSessions: existingSessions,
      )) {
        ImportValidationSuccess(:final preview) => ImportPickReady(preview),
        ImportValidationFailure(:final message) => ImportPickError(message),
      };
    } catch (error) {
      return ImportPickError('Could not read import file: $error');
    }
  }

  @override
  Future<ImportCommitResult> commitImport(ImportPreview preview) async {
    try {
      await storage.writeSettings(preview.settings);
      if (onMergeSessions != null) {
        await onMergeSessions!(preview.sessions);
      }
      return ImportCommitSuccess(
        importedSessionsCount: preview.newSessionsCount,
      );
    } catch (error) {
      return ImportCommitFailure('Could not save imported data: $error');
    }
  }
}
