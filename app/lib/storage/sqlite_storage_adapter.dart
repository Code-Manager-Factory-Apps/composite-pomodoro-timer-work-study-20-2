import 'dart:io';

import '../bootstrap/contracts.dart';
import 'portable_data.dart';
import 'sqlite_ffi.dart';
import 'storage_models.dart';
import 'tier1_storage_adapter.dart';

/// Native SQLite implementation of [Tier1StorageAdapter].
class SqliteStorageAdapter implements Tier1StorageAdapter {
  SqliteStorageAdapter._(this._db);

  static const int currentSchemaVersion = 1;

  final SqliteDatabase _db;

  /// Opens (or creates) a SQLite-backed storage adapter at [databasePath].
  ///
  /// Creates parent directories when [databasePath] is a file path (not
  /// `:memory:`).
  static Future<SqliteStorageAdapter> open({
    required String databasePath,
  }) async {
    if (databasePath != ':memory:') {
      final parent = File(databasePath).parent;
      if (!await parent.exists()) {
        await parent.create(recursive: true);
      }
    }
    final db = SqliteDatabase.open(databasePath);
    final adapter = SqliteStorageAdapter._(db);
    adapter._migrate();
    return adapter;
  }

  /// Synchronous opener useful for tests or isolate setup.
  factory SqliteStorageAdapter.openSync({required String databasePath}) {
    if (databasePath != ':memory:') {
      final parent = File(databasePath).parent;
      if (!parent.existsSync()) {
        parent.createSync(recursive: true);
      }
    }
    final db = SqliteDatabase.open(databasePath);
    final adapter = SqliteStorageAdapter._(db);
    adapter._migrate();
    return adapter;
  }

  /// Exposes the underlying [SqliteDatabase] for query-plan / migration tests.
  SqliteDatabase get database => _db;

  int get schemaVersion {
    final rows = _db.query('PRAGMA user_version;');
    if (rows.isEmpty) return 0;
    return (rows.first['user_version'] as int?) ?? 0;
  }

  void _migrate() {
    final current = schemaVersion;
    if (current >= currentSchemaVersion) return;

    _db.inTransaction(() {
      if (current < 1) {
        _db.execute('''
          CREATE TABLE IF NOT EXISTS settings (
            id INTEGER PRIMARY KEY CHECK (id = 1),
            focus_minutes INTEGER NOT NULL,
            short_break_minutes INTEGER NOT NULL,
            long_break_minutes INTEGER NOT NULL,
            work_target INTEGER NOT NULL,
            study_target INTEGER NOT NULL,
            updated_at_utc INTEGER NOT NULL
          );
        ''');

        _db.execute('''
          CREATE TABLE IF NOT EXISTS sessions (
            id TEXT PRIMARY KEY,
            category TEXT NOT NULL CHECK (category IN ('work', 'study', 'screenBreak')),
            completed_at_utc INTEGER NOT NULL,
            credited_day TEXT NOT NULL
          );
        ''');

        _db.execute('''
          CREATE INDEX IF NOT EXISTS idx_sessions_credited_day_category
          ON sessions (credited_day, category);
        ''');

        _db.execute('''
          CREATE INDEX IF NOT EXISTS idx_sessions_completed_at
          ON sessions (completed_at_utc DESC);
        ''');

        _db.execute('''
          CREATE TABLE IF NOT EXISTS timer_journal (
            id INTEGER PRIMARY KEY CHECK (id = 1),
            timer_id TEXT NOT NULL,
            generation INTEGER NOT NULL,
            category TEXT NOT NULL CHECK (category IN ('work', 'study', 'screenBreak')),
            phase TEXT NOT NULL CHECK (phase IN ('focus', 'shortBreak', 'longBreak', 'screenTime')),
            status TEXT NOT NULL CHECK (status IN ('idle', 'running', 'paused', 'finished')),
            remaining_ms INTEGER NOT NULL,
            deadline_utc_ms INTEGER,
            updated_at_utc_ms INTEGER NOT NULL,
            work_focus_count INTEGER NOT NULL DEFAULT 0,
            study_focus_count INTEGER NOT NULL DEFAULT 0
          );
        ''');

        _db.execute('PRAGMA user_version = 1;');
      }
    });
  }

  @override
  Future<TimerSettings> readSettings() async {
    final rows = _db.query(
      'SELECT focus_minutes, short_break_minutes, long_break_minutes, '
      'work_target, study_target FROM settings WHERE id = 1;',
    );
    if (rows.isEmpty) {
      return const TimerSettings();
    }
    final row = rows.first;
    return TimerSettings(
      focusMinutes: row['focus_minutes'] as int,
      shortBreakMinutes: row['short_break_minutes'] as int,
      longBreakMinutes: row['long_break_minutes'] as int,
      workTarget: row['work_target'] as int,
      studyTarget: row['study_target'] as int,
    );
  }

  @override
  Future<void> writeSettings(TimerSettings settings) async {
    _db.inTransaction(() {
      _upsertSettingsSync(settings);
    });
  }

  void _upsertSettingsSync(TimerSettings settings) {
    _db.query(
      'INSERT INTO settings (id, focus_minutes, short_break_minutes, '
      'long_break_minutes, work_target, study_target, updated_at_utc) '
      'VALUES (1, ?, ?, ?, ?, ?, ?) '
      'ON CONFLICT(id) DO UPDATE SET '
      'focus_minutes = excluded.focus_minutes, '
      'short_break_minutes = excluded.short_break_minutes, '
      'long_break_minutes = excluded.long_break_minutes, '
      'work_target = excluded.work_target, '
      'study_target = excluded.study_target, '
      'updated_at_utc = excluded.updated_at_utc;',
      [
        settings.focusMinutes,
        settings.shortBreakMinutes,
        settings.longBreakMinutes,
        settings.workTarget,
        settings.studyTarget,
        DateTime.now().toUtc().millisecondsSinceEpoch,
      ],
    );
  }

  @override
  Future<List<SessionRecord>> readSessions() async {
    final rows = _db.query(
      'SELECT id, category, completed_at_utc, credited_day '
      'FROM sessions ORDER BY completed_at_utc DESC, id ASC;',
    );
    return rows.map(_rowToSession).toList(growable: false);
  }

  @override
  Future<List<SessionRecord>> readSessionsForDay(DateTime localDay) async {
    final dayKey = formatCreditedDay(localDay);
    final rows = _db.query(
      'SELECT id, category, completed_at_utc, credited_day '
      'FROM sessions WHERE credited_day = ? '
      'ORDER BY completed_at_utc DESC, id ASC;',
      [dayKey],
    );
    return rows.map(_rowToSession).toList(growable: false);
  }

  @override
  Future<DailyCategoryCounts> readDailyCounts(DateTime localDay) async {
    final normalized = normalizeLocalDay(localDay);
    final dayKey = formatCreditedDay(normalized);
    final rows = _db.query(
      'SELECT category, COUNT(*) AS cnt FROM sessions '
      'WHERE credited_day = ? GROUP BY category;',
      [dayKey],
    );
    var work = 0;
    var study = 0;
    var screenBreak = 0;
    for (final row in rows) {
      final count = (row['cnt'] as int?) ?? 0;
      switch (row['category']) {
        case 'work':
          work = count;
        case 'study':
          study = count;
        case 'screenBreak':
          screenBreak = count;
      }
    }
    return DailyCategoryCounts(
      day: normalized,
      work: work,
      study: study,
      screenBreak: screenBreak,
    );
  }

  @override
  Future<List<DailyCategoryCounts>> readSevenDayCounts(
    DateTime endLocalDay,
  ) async {
    final end = normalizeLocalDay(endLocalDay);
    final start = DateTime(end.year, end.month, end.day - 6);
    final startKey = formatCreditedDay(start);
    final endKey = formatCreditedDay(end);

    final rows = _db.query(
      'SELECT credited_day, category, COUNT(*) AS cnt FROM sessions '
      'WHERE credited_day >= ? AND credited_day <= ? '
      'GROUP BY credited_day, category;',
      [startKey, endKey],
    );

    final byDay = <String, ({int work, int study, int screenBreak})>{};
    for (final row in rows) {
      final dayKey = row['credited_day'] as String;
      final count = (row['cnt'] as int?) ?? 0;
      final prev = byDay[dayKey] ?? (work: 0, study: 0, screenBreak: 0);
      switch (row['category']) {
        case 'work':
          byDay[dayKey] = (
            work: count,
            study: prev.study,
            screenBreak: prev.screenBreak,
          );
        case 'study':
          byDay[dayKey] = (
            work: prev.work,
            study: count,
            screenBreak: prev.screenBreak,
          );
        case 'screenBreak':
          byDay[dayKey] = (
            work: prev.work,
            study: prev.study,
            screenBreak: count,
          );
      }
    }

    return List<DailyCategoryCounts>.generate(7, (offset) {
      final day = DateTime(start.year, start.month, start.day + offset);
      final key = formatCreditedDay(day);
      final counts = byDay[key];
      return DailyCategoryCounts(
        day: day,
        work: counts?.work ?? 0,
        study: counts?.study ?? 0,
        screenBreak: counts?.screenBreak ?? 0,
      );
    }, growable: false);
  }

  @override
  Future<InsertSessionResult> recordCompletedSession(
    SessionRecord session,
  ) async {
    return _db.inTransaction(() {
      final inserted = _insertSessionIdempotentSync(session);
      return InsertSessionResult(inserted: inserted, session: session);
    });
  }

  bool _insertSessionIdempotentSync(SessionRecord session) {
    _db.query(
      'INSERT OR IGNORE INTO sessions '
      '(id, category, completed_at_utc, credited_day) '
      'VALUES (?, ?, ?, ?);',
      [
        session.id,
        session.category.name,
        session.completedAtUtc.toUtc().millisecondsSinceEpoch,
        formatCreditedDay(session.creditedDay),
      ],
    );
    return _db.changes > 0;
  }

  @override
  Future<TimerJournalEntry?> readTimerJournal() async {
    final rows = _db.query(
      'SELECT timer_id, generation, category, phase, status, remaining_ms, '
      'deadline_utc_ms, updated_at_utc_ms, work_focus_count, study_focus_count '
      'FROM timer_journal WHERE id = 1;',
    );
    if (rows.isEmpty) return null;
    final row = rows.first;
    final deadlineMs = row['deadline_utc_ms'] as int?;
    return TimerJournalEntry(
      timerId: row['timer_id'] as String,
      generation: row['generation'] as int,
      category: _parseCategory(row['category'] as String),
      phase: _parsePhase(row['phase'] as String),
      status: _parseStatus(row['status'] as String),
      remaining: Duration(milliseconds: row['remaining_ms'] as int),
      deadlineUtc: deadlineMs == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(deadlineMs, isUtc: true),
      updatedAtUtc: DateTime.fromMillisecondsSinceEpoch(
        row['updated_at_utc_ms'] as int,
        isUtc: true,
      ),
      workFocusCount: row['work_focus_count'] as int,
      studyFocusCount: row['study_focus_count'] as int,
    );
  }

  @override
  Future<void> writeTimerJournal(TimerJournalEntry entry) async {
    _db.inTransaction(() {
      _upsertTimerJournalSync(entry);
    });
  }

  void _upsertTimerJournalSync(TimerJournalEntry entry) {
    final existing = _db.query(
      'SELECT timer_id, generation FROM timer_journal WHERE id = 1;',
    );
    if (existing.isNotEmpty) {
      final existingId = existing.first['timer_id'] as String;
      final existingGen = existing.first['generation'] as int;
      if (existingId == entry.timerId && existingGen > entry.generation) {
        // Ignore stale generation for the same timer session.
        return;
      }
    }

    _db.query(
      'INSERT INTO timer_journal '
      '(id, timer_id, generation, category, phase, status, remaining_ms, '
      'deadline_utc_ms, updated_at_utc_ms, work_focus_count, study_focus_count) '
      'VALUES (1, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?) '
      'ON CONFLICT(id) DO UPDATE SET '
      'timer_id = excluded.timer_id, '
      'generation = excluded.generation, '
      'category = excluded.category, '
      'phase = excluded.phase, '
      'status = excluded.status, '
      'remaining_ms = excluded.remaining_ms, '
      'deadline_utc_ms = excluded.deadline_utc_ms, '
      'updated_at_utc_ms = excluded.updated_at_utc_ms, '
      'work_focus_count = excluded.work_focus_count, '
      'study_focus_count = excluded.study_focus_count;',
      [
        entry.timerId,
        entry.generation,
        entry.category.name,
        entry.phase.name,
        entry.status.name,
        entry.remaining.inMilliseconds,
        entry.deadlineUtc?.toUtc().millisecondsSinceEpoch,
        entry.updatedAtUtc.toUtc().millisecondsSinceEpoch,
        entry.workFocusCount,
        entry.studyFocusCount,
      ],
    );
  }

  @override
  Future<void> clearTimerJournal() async {
    _db.inTransaction(() {
      _db.query('DELETE FROM timer_journal WHERE id = 1;');
    });
  }

  @override
  Future<InsertSessionResult> commitCompletionReceipt({
    required SessionRecord session,
    TimerJournalEntry? nextJournalState,
    bool clearJournal = false,
  }) async {
    return _db.inTransaction(() {
      final inserted = _insertSessionIdempotentSync(session);
      if (clearJournal) {
        _db.query('DELETE FROM timer_journal WHERE id = 1;');
      } else if (nextJournalState != null) {
        _upsertTimerJournalSync(nextJournalState);
      }
      return InsertSessionResult(inserted: inserted, session: session);
    });
  }

  @override
  Future<String> exportJson({DateTime? exportedAtUtc, bool pretty = true}) async {
    final settings = await readSettings();
    final sessions = await readSessions();
    return encodePortableExportJson(
      settings: settings,
      sessions: sessions,
      exportedAtUtc: exportedAtUtc,
      pretty: pretty,
    );
  }

  @override
  Future<ImportValidationResult> validateImportJson(String rawJson) async {
    final rows = _db.query('SELECT id FROM sessions;');
    final existingIds = {for (final r in rows) r['id'] as String};
    return validatePortableImportJson(rawJson, existingSessionIds: existingIds);
  }

  @override
  Future<ImportApplyResult> applyValidatedImport(
    ImportPreview preview, {
    bool applySettings = true,
  }) async {
    return _db.inTransaction(() {
      var inserted = 0;
      var skipped = 0;
      for (final session in preview.sessions) {
        if (_insertSessionIdempotentSync(session)) {
          inserted++;
        } else {
          skipped++;
        }
      }
      if (applySettings) {
        _upsertSettingsSync(preview.settings);
      }
      return ImportApplyResult(
        insertedSessions: inserted,
        skippedDuplicateSessions: skipped,
        settingsApplied: applySettings,
        appliedSettings: applySettings ? preview.settings : null,
      );
    });
  }

  @override
  Future<void> close() async {
    _db.close();
  }

  static SessionRecord _rowToSession(Map<String, Object?> row) => SessionRecord(
    id: row['id'] as String,
    category: _parseCategory(row['category'] as String),
    completedAtUtc: DateTime.fromMillisecondsSinceEpoch(
      row['completed_at_utc'] as int,
      isUtc: true,
    ),
    creditedDay: parseCreditedDay(row['credited_day'] as String),
  );

  static TimerCategory _parseCategory(String raw) => switch (raw) {
    'work' => TimerCategory.work,
    'study' => TimerCategory.study,
    'screenBreak' => TimerCategory.screenBreak,
    _ => throw FormatException('Unknown TimerCategory: $raw'),
  };

  static TimerPhase _parsePhase(String raw) => switch (raw) {
    'focus' => TimerPhase.focus,
    'shortBreak' => TimerPhase.shortBreak,
    'longBreak' => TimerPhase.longBreak,
    'screenTime' => TimerPhase.screenTime,
    _ => throw FormatException('Unknown TimerPhase: $raw'),
  };

  static TimerStatus _parseStatus(String raw) => switch (raw) {
    'idle' => TimerStatus.idle,
    'running' => TimerStatus.running,
    'paused' => TimerStatus.paused,
    'finished' => TimerStatus.finished,
    _ => throw FormatException('Unknown TimerStatus: $raw'),
  };
}
