import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../bootstrap/contracts.dart';
import 'settings_validation.dart';

/// Preview of a validated portable JSON export before writing to local storage.
@immutable
class ImportPreview {
  const ImportPreview({
    required this.settings,
    required this.sessions,
    required this.newSessionsCount,
    required this.duplicateSessionsCount,
  });

  final TimerSettings settings;
  final List<SessionRecord> sessions;
  final int newSessionsCount;
  final int duplicateSessionsCount;

  int get totalSessionsCount => sessions.length;
}

sealed class ImportValidationResult {
  const ImportValidationResult();
}

@immutable
class ImportValidationSuccess extends ImportValidationResult {
  const ImportValidationSuccess(this.preview);

  final ImportPreview preview;
}

@immutable
class ImportValidationFailure extends ImportValidationResult {
  const ImportValidationFailure(this.message);

  final String message;
}

/// Versioned JSON codec and validator for portable settings and session history.
abstract final class PortableDataCodec {
  static const int currentSchemaVersion = 1;

  static String encode(
    TimerSettings settings,
    List<SessionRecord> sessions, {
    DateTime? exportedAtUtc,
  }) {
    final payload = <String, Object?>{
      'schemaVersion': currentSchemaVersion,
      'exportedAtUtc': (exportedAtUtc ?? DateTime.now().toUtc())
          .toUtc()
          .toIso8601String(),
      'settings': <String, Object?>{
        'focusMinutes': settings.focusMinutes,
        'shortBreakMinutes': settings.shortBreakMinutes,
        'longBreakMinutes': settings.longBreakMinutes,
        'workTarget': settings.workTarget,
        'studyTarget': settings.studyTarget,
      },
      'sessions': sessions
          .map(
            (record) => <String, Object?>{
              'id': record.id,
              'category': record.category.name,
              'completedAtUtc': record.completedAtUtc.toUtc().toIso8601String(),
              'creditedDay': _formatIsoDay(record.creditedDay),
            },
          )
          .toList(),
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  /// Validates the full JSON document before any write occurs.
  static ImportValidationResult decodeAndValidate(
    String rawJson, {
    List<SessionRecord> existingSessions = const [],
  }) {
    if (rawJson.trim().isEmpty) {
      return const ImportValidationFailure('Import file is empty.');
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(rawJson);
    } on FormatException {
      return const ImportValidationFailure(
        'Import file is not valid JSON.',
      );
    }

    if (decoded is! Map<String, dynamic>) {
      return const ImportValidationFailure(
        'Import file must contain a JSON object.',
      );
    }

    final version = decoded['schemaVersion'];
    if (version is! int || version != currentSchemaVersion) {
      return const ImportValidationFailure(
        'Unsupported or missing backup schema version.',
      );
    }

    final rawSettings = decoded['settings'];
    if (rawSettings is! Map<String, dynamic>) {
      return const ImportValidationFailure('Missing or invalid settings block.');
    }

    final settingsResult = _parseSettings(rawSettings);
    if (settingsResult == null) {
      return const ImportValidationFailure(
        'Settings values must be whole numbers from '
        '${SettingsValidator.minValue} to ${SettingsValidator.maxValue}.',
      );
    }

    final rawSessions = decoded['sessions'];
    if (rawSessions is! List<Object?>) {
      return const ImportValidationFailure('Missing or invalid sessions list.');
    }

    final existingIds = existingSessions.map((s) => s.id).toSet();
    final seenInFile = <String>{};
    final parsedSessions = <SessionRecord>[];
    var duplicateCount = 0;

    for (var i = 0; i < rawSessions.length; i++) {
      final item = rawSessions[i];
      if (item is! Map<String, dynamic>) {
        return ImportValidationFailure(
          'Session entry #${i + 1} is not a valid object.',
        );
      }
      final record = _parseSession(item);
      if (record == null) {
        return ImportValidationFailure(
          'Session entry #${i + 1} has missing or invalid fields.',
        );
      }
      if (!seenInFile.add(record.id)) {
        duplicateCount++;
        continue;
      }
      parsedSessions.add(record);
      if (existingIds.contains(record.id)) {
        duplicateCount++;
      }
    }

    final newCount = parsedSessions
        .where((s) => !existingIds.contains(s.id))
        .length;

    return ImportValidationSuccess(
      ImportPreview(
        settings: settingsResult,
        sessions: List.unmodifiable(parsedSessions),
        newSessionsCount: newCount,
        duplicateSessionsCount: duplicateCount,
      ),
    );
  }

  static TimerSettings? _parseSettings(Map<String, dynamic> map) {
    final focus = _readBoundedInt(map['focusMinutes']);
    final shortBreak = _readBoundedInt(map['shortBreakMinutes']);
    final longBreak = _readBoundedInt(map['longBreakMinutes']);
    final workTarget = _readBoundedInt(map['workTarget']);
    final studyTarget = _readBoundedInt(map['studyTarget']);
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

  static int? _readBoundedInt(Object? value) {
    if (value is! int) return null;
    if (value < SettingsValidator.minValue ||
        value > SettingsValidator.maxValue) {
      return null;
    }
    return value;
  }

  static SessionRecord? _parseSession(Map<String, dynamic> map) {
    final id = map['id'];
    if (id is! String || id.trim().isEmpty) return null;

    final categoryRaw = map['category'];
    if (categoryRaw is! String) return null;
    final category = _parseCategory(categoryRaw);
    if (category == null) return null;

    final completedRaw = map['completedAtUtc'];
    if (completedRaw is! String) return null;
    final completedAtUtc = DateTime.tryParse(completedRaw)?.toUtc();
    if (completedAtUtc == null) return null;

    final dayRaw = map['creditedDay'];
    if (dayRaw is! String) return null;
    final creditedDay = _parseIsoDay(dayRaw);
    if (creditedDay == null) return null;

    return SessionRecord(
      id: id,
      category: category,
      completedAtUtc: completedAtUtc,
      creditedDay: creditedDay,
    );
  }

  static TimerCategory? _parseCategory(String raw) => switch (raw) {
    'work' => TimerCategory.work,
    'study' => TimerCategory.study,
    'screenBreak' => TimerCategory.screenBreak,
    _ => null,
  };

  static DateTime? _parseIsoDay(String raw) {
    final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(raw);
    if (match == null) return null;
    final year = int.parse(match.group(1)!);
    final month = int.parse(match.group(2)!);
    final day = int.parse(match.group(3)!);
    final parsed = DateTime(year, month, day);
    if (parsed.year != year || parsed.month != month || parsed.day != day) {
      return null;
    }
    return parsed;
  }

  static String _formatIsoDay(DateTime day) =>
      '${day.year.toString().padLeft(4, '0')}-'
      '${day.month.toString().padLeft(2, '0')}-'
      '${day.day.toString().padLeft(2, '0')}';
}
