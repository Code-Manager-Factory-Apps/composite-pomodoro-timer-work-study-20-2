import 'package:flutter/foundation.dart';

import '../bootstrap/contracts.dart';

/// Formats a local calendar date as `YYYY-MM-DD` for stable, timezone-proof
/// day-credit indexing.
String formatCreditedDay(DateTime day) {
  final year = day.year.toString().padLeft(4, '0');
  final month = day.month.toString().padLeft(2, '0');
  final date = day.day.toString().padLeft(2, '0');
  return '$year-$month-$date';
}

/// Parses a `YYYY-MM-DD` string into a local calendar [DateTime] at midnight.
DateTime parseCreditedDay(String value) {
  final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(value);
  if (match == null) {
    throw FormatException('Invalid creditedDay format: "$value"');
  }
  final year = int.parse(match.group(1)!);
  final month = int.parse(match.group(2)!);
  final day = int.parse(match.group(3)!);
  final parsed = DateTime(year, month, day);
  if (parsed.year != year || parsed.month != month || parsed.day != day) {
    throw FormatException('Out-of-range creditedDay date: "$value"');
  }
  return parsed;
}

/// Normalizes a [DateTime] to local midnight (`YYYY-MM-DD 00:00:00`).
DateTime normalizeLocalDay(DateTime day) =>
    DateTime(day.year, day.month, day.day);

/// Per-category completed session counts for a single local calendar day.
@immutable
class DailyCategoryCounts {
  const DailyCategoryCounts({
    required this.day,
    this.work = 0,
    this.study = 0,
    this.screenBreak = 0,
  });

  final DateTime day;
  final int work;
  final int study;
  final int screenBreak;

  int get total => work + study + screenBreak;

  int countFor(TimerCategory category) => switch (category) {
    TimerCategory.work => work,
    TimerCategory.study => study,
    TimerCategory.screenBreak => screenBreak,
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DailyCategoryCounts &&
          other.day == day &&
          other.work == work &&
          other.study == study &&
          other.screenBreak == screenBreak;

  @override
  int get hashCode => Object.hash(day, work, study, screenBreak);

  @override
  String toString() =>
      'DailyCategoryCounts(day: ${formatCreditedDay(day)}, work: $work, '
      'study: $study, screenBreak: $screenBreak)';
}

/// Durable timer journal record for platforms where Dart owns the timer state.
@immutable
class TimerJournalEntry {
  const TimerJournalEntry({
    required this.timerId,
    required this.generation,
    required this.category,
    required this.phase,
    required this.status,
    required this.remaining,
    required this.updatedAtUtc,
    this.deadlineUtc,
    this.workFocusCount = 0,
    this.studyFocusCount = 0,
  });

  final String timerId;
  final int generation;
  final TimerCategory category;
  final TimerPhase phase;
  final TimerStatus status;
  final Duration remaining;
  final DateTime? deadlineUtc;
  final DateTime updatedAtUtc;
  final int workFocusCount;
  final int studyFocusCount;

  TimerSnapshot toSnapshot() => TimerSnapshot(
    category: category,
    phase: phase,
    status: status,
    remaining: remaining,
    deadlineUtc: deadlineUtc,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TimerJournalEntry &&
          other.timerId == timerId &&
          other.generation == generation &&
          other.category == category &&
          other.phase == phase &&
          other.status == status &&
          other.remaining == remaining &&
          other.deadlineUtc == deadlineUtc &&
          other.updatedAtUtc == updatedAtUtc &&
          other.workFocusCount == workFocusCount &&
          other.studyFocusCount == studyFocusCount;

  @override
  int get hashCode => Object.hash(
    timerId,
    generation,
    category,
    phase,
    status,
    remaining,
    deadlineUtc,
    updatedAtUtc,
    workFocusCount,
    studyFocusCount,
  );
}

/// Result of an idempotent session insertion.
@immutable
class InsertSessionResult {
  const InsertSessionResult({required this.inserted, required this.session});

  final bool inserted;
  final SessionRecord session;
}

/// Versioned portable JSON backup document.
@immutable
class PortableExportDocument {
  const PortableExportDocument({
    this.schemaVersion = currentSchemaVersion,
    required this.exportedAtUtc,
    required this.settings,
    required this.sessions,
  });

  static const int currentSchemaVersion = 1;
  static const String appIdentifier = 'composite_pomodoro_timer';

  final int schemaVersion;
  final DateTime exportedAtUtc;
  final TimerSettings settings;
  final List<SessionRecord> sessions;

  Map<String, Object?> toJson() => {
    'app': appIdentifier,
    'schemaVersion': schemaVersion,
    'exportedAtUtc': exportedAtUtc.toUtc().toIso8601String(),
    'settings': {
      'focusMinutes': settings.focusMinutes,
      'shortBreakMinutes': settings.shortBreakMinutes,
      'longBreakMinutes': settings.longBreakMinutes,
      'workTarget': settings.workTarget,
      'studyTarget': settings.studyTarget,
    },
    'sessions': [
      for (final s in sessions)
        {
          'id': s.id,
          'category': s.category.name,
          'completedAtUtc': s.completedAtUtc.toUtc().toIso8601String(),
          'creditedDay': formatCreditedDay(s.creditedDay),
        },
    ],
  };
}

/// Preview of a validated import file before the user confirms applying it.
@immutable
class ImportPreview {
  const ImportPreview({
    required this.schemaVersion,
    required this.exportedAtUtc,
    required this.settings,
    required this.sessions,
    required this.newSessionsCount,
    required this.duplicateSessionsCount,
    required this.totalSessionsInFile,
  });

  final int schemaVersion;
  final DateTime exportedAtUtc;
  final TimerSettings settings;
  final List<SessionRecord> sessions;
  final int newSessionsCount;
  final int duplicateSessionsCount;
  final int totalSessionsInFile;
}

/// Outcome of validating a candidate import JSON string.
@immutable
class ImportValidationResult {
  const ImportValidationResult._({
    required this.isValid,
    this.preview,
    this.errorCode,
    this.errorMessage,
  });

  const ImportValidationResult.valid(ImportPreview preview)
    : this._(isValid: true, preview: preview);

  const ImportValidationResult.invalid({
    required String errorCode,
    required String errorMessage,
  }) : this._(isValid: false, errorCode: errorCode, errorMessage: errorMessage);

  final bool isValid;
  final ImportPreview? preview;
  final String? errorCode;
  final String? errorMessage;
}

/// Summary of an applied import transaction.
@immutable
class ImportApplyResult {
  const ImportApplyResult({
    required this.insertedSessions,
    required this.skippedDuplicateSessions,
    required this.settingsApplied,
    this.appliedSettings,
  });

  final int insertedSessions;
  final int skippedDuplicateSessions;
  final bool settingsApplied;
  final TimerSettings? appliedSettings;
}

/// Result of exporting a JSON backup to the OS share sheet or browser download.
@immutable
class PortableExportResult {
  const PortableExportResult({
    required this.filename,
    required this.byteCount,
    required this.sharedOrDownloaded,
    this.savedPath,
  });

  final String filename;
  final int byteCount;
  final bool sharedOrDownloaded;
  final String? savedPath;
}
