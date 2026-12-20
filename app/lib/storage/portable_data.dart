import 'dart:convert';

import '../bootstrap/contracts.dart';
import 'storage_models.dart';

/// Encodes settings and completed sessions into a versioned JSON backup string.
String encodePortableExportJson({
  required TimerSettings settings,
  required List<SessionRecord> sessions,
  DateTime? exportedAtUtc,
  bool pretty = true,
}) {
  final doc = PortableExportDocument(
    exportedAtUtc: (exportedAtUtc ?? DateTime.now()).toUtc(),
    settings: settings,
    sessions: sessions,
  );
  final encoder = pretty
      ? const JsonEncoder.withIndent('  ')
      : const JsonEncoder();
  return encoder.convert(doc.toJson());
}

/// Generates a deterministic filename for an exported JSON backup.
String buildExportFilename([DateTime? timestamp]) {
  final day = formatCreditedDay((timestamp ?? DateTime.now()).toLocal());
  return 'pomodoro-backup-$day.json';
}

/// Validates [rawJson] completely before any database write occurs.
///
/// Computes [ImportPreview] with duplicate counts against [existingSessionIds].
ImportValidationResult validatePortableImportJson(
  String rawJson, {
  required Set<String> existingSessionIds,
}) {
  if (rawJson.trim().isEmpty) {
    return const ImportValidationResult.invalid(
      errorCode: 'empty_input',
      errorMessage: 'Import file is empty.',
    );
  }

  final Object? decoded;
  try {
    decoded = jsonDecode(rawJson);
  } on FormatException catch (e) {
    return ImportValidationResult.invalid(
      errorCode: 'invalid_json',
      errorMessage: 'Invalid JSON syntax: ${e.message}',
    );
  }

  if (decoded is! Map<String, dynamic>) {
    return const ImportValidationResult.invalid(
      errorCode: 'invalid_root',
      errorMessage: 'Backup root must be a JSON object.',
    );
  }

  final app = decoded['app'];
  if (app != null && app != PortableExportDocument.appIdentifier) {
    return const ImportValidationResult.invalid(
      errorCode: 'unknown_app',
      errorMessage: 'Backup file belongs to a different application.',
    );
  }

  final schemaVersion = decoded['schemaVersion'];
  if (schemaVersion is! int ||
      schemaVersion < 1 ||
      schemaVersion > PortableExportDocument.currentSchemaVersion) {
    return ImportValidationResult.invalid(
      errorCode: 'unsupported_schema_version',
      errorMessage: 'Unsupported schemaVersion: $schemaVersion.',
    );
  }

  final exportedAtRaw = decoded['exportedAtUtc'];
  if (exportedAtRaw is! String) {
    return const ImportValidationResult.invalid(
      errorCode: 'invalid_exported_at',
      errorMessage: 'Missing or invalid exportedAtUtc timestamp.',
    );
  }
  final DateTime exportedAtUtc;
  try {
    exportedAtUtc = DateTime.parse(exportedAtRaw).toUtc();
  } on FormatException {
    return const ImportValidationResult.invalid(
      errorCode: 'invalid_exported_at',
      errorMessage: 'Invalid exportedAtUtc ISO-8601 timestamp.',
    );
  }

  final settingsRaw = decoded['settings'];
  if (settingsRaw is! Map<String, dynamic>) {
    return const ImportValidationResult.invalid(
      errorCode: 'invalid_settings',
      errorMessage: 'Missing or invalid settings object.',
    );
  }

  final settings = _parseSettings(settingsRaw);
  if (settings == null) {
    return const ImportValidationResult.invalid(
      errorCode: 'invalid_settings_values',
      errorMessage: 'Settings values must be positive integers within bounds.',
    );
  }

  final sessionsRaw = decoded['sessions'];
  if (sessionsRaw is! List<dynamic>) {
    return const ImportValidationResult.invalid(
      errorCode: 'invalid_sessions',
      errorMessage: 'Missing or invalid sessions list.',
    );
  }

  final parsedSessions = <SessionRecord>[];
  final seenInFile = <String>{};
  var newCount = 0;
  var duplicateCount = 0;

  for (var i = 0; i < sessionsRaw.length; i++) {
    final item = sessionsRaw[i];
    if (item is! Map<String, dynamic>) {
      return ImportValidationResult.invalid(
        errorCode: 'invalid_session_item',
        errorMessage: 'Session at index $i is not a JSON object.',
      );
    }

    final record = _parseSession(item);
    if (record == null) {
      return ImportValidationResult.invalid(
        errorCode: 'invalid_session_fields',
        errorMessage: 'Session at index $i has missing or invalid fields.',
      );
    }

    if (!seenInFile.add(record.id)) {
      duplicateCount++;
      continue;
    }

    parsedSessions.add(record);
    if (existingSessionIds.contains(record.id)) {
      duplicateCount++;
    } else {
      newCount++;
    }
  }

  return ImportValidationResult.valid(
    ImportPreview(
      schemaVersion: schemaVersion,
      exportedAtUtc: exportedAtUtc,
      settings: settings,
      sessions: List.unmodifiable(parsedSessions),
      newSessionsCount: newCount,
      duplicateSessionsCount: duplicateCount,
      totalSessionsInFile: sessionsRaw.length,
    ),
  );
}

TimerSettings? _parseSettings(Map<String, dynamic> map) {
  final focus = _readBoundedInt(map['focusMinutes'], min: 1, max: 240);
  final shortBreak = _readBoundedInt(
    map['shortBreakMinutes'],
    min: 1,
    max: 120,
  );
  final longBreak = _readBoundedInt(map['longBreakMinutes'], min: 1, max: 180);
  final workTarget = _readBoundedInt(map['workTarget'], min: 1, max: 100);
  final studyTarget = _readBoundedInt(map['studyTarget'], min: 1, max: 100);

  if (focus == null ||
      shortBreak == null ||
      longBreak == null ||
      workTarget == null ||
      studyTarget == null) {
    return null;
  }

  return TimerSettings(
    focusMinutes: focus,
    shortBreakMinutes: shortBreak,
    longBreakMinutes: longBreak,
    workTarget: workTarget,
    studyTarget: studyTarget,
  );
}

int? _readBoundedInt(Object? value, {required int min, required int max}) {
  if (value is! int) return null;
  if (value < min || value > max) return null;
  return value;
}

SessionRecord? _parseSession(Map<String, dynamic> map) {
  final id = map['id'];
  if (id is! String || id.trim().isEmpty || id.length > 256) {
    return null;
  }

  final categoryRaw = map['category'];
  if (categoryRaw is! String) return null;
  final TimerCategory category;
  switch (categoryRaw) {
    case 'work':
      category = TimerCategory.work;
    case 'study':
      category = TimerCategory.study;
    case 'screenBreak':
      category = TimerCategory.screenBreak;
    default:
      return null;
  }

  final completedRaw = map['completedAtUtc'];
  if (completedRaw is! String) return null;
  final DateTime completedAtUtc;
  try {
    completedAtUtc = DateTime.parse(completedRaw).toUtc();
  } on FormatException {
    return null;
  }

  final creditedDayRaw = map['creditedDay'];
  if (creditedDayRaw is! String) return null;
  final DateTime creditedDay;
  try {
    creditedDay = parseCreditedDay(creditedDayRaw);
  } on FormatException {
    return null;
  }

  return SessionRecord(
    id: id,
    category: category,
    completedAtUtc: completedAtUtc,
    creditedDay: creditedDay,
  );
}

/// Platform boundary for sharing/downloading exported JSON backups and picking
/// JSON files for import.
abstract interface class PortableFilePort {
  Future<PortableExportResult> shareOrDownloadJson({
    required String filename,
    required String jsonContent,
  });

  Future<String?> pickJsonFile();
}

/// In-memory [PortableFilePort] for deterministic tests and previews.
class MemoryPortableFilePort implements PortableFilePort {
  MemoryPortableFilePort({this.pendingImportJson});

  String? pendingImportJson;
  final List<({String filename, String content})> exportedFiles = [];

  @override
  Future<PortableExportResult> shareOrDownloadJson({
    required String filename,
    required String jsonContent,
  }) async {
    exportedFiles.add((filename: filename, content: jsonContent));
    return PortableExportResult(
      filename: filename,
      byteCount: utf8.encode(jsonContent).length,
      sharedOrDownloaded: true,
    );
  }

  @override
  Future<String?> pickJsonFile() async => pendingImportJson;
}
