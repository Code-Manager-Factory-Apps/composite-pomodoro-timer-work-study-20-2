import '../bootstrap/contracts.dart';
import 'portable_data.dart';
import 'storage_models.dart';
import 'tier1_storage_adapter.dart';

/// In-memory [Tier1StorageAdapter] with identical transactional, idempotent,
/// and query semantics for tests and previews.
class MemoryTier1StorageAdapter implements Tier1StorageAdapter {
  MemoryTier1StorageAdapter({
    TimerSettings? settings,
    List<SessionRecord>? sessions,
    this._journal,
  }) : _settings = settings ?? const TimerSettings() {
    if (sessions != null) {
      for (final s in sessions) {
        _sessionsById.putIfAbsent(s.id, () => s);
      }
    }
  }

  TimerSettings _settings;
  final Map<String, SessionRecord> _sessionsById = {};
  TimerJournalEntry? _journal;

  @override
  Future<TimerSettings> readSettings() async => _settings;

  @override
  Future<void> writeSettings(TimerSettings settings) async {
    _settings = settings;
  }

  @override
  Future<List<SessionRecord>> readSessions() async {
    final list = _sessionsById.values.toList()
      ..sort((a, b) {
        final cmp = b.completedAtUtc.compareTo(a.completedAtUtc);
        return cmp != 0 ? cmp : a.id.compareTo(b.id);
      });
    return List.unmodifiable(list);
  }

  @override
  Future<List<SessionRecord>> readSessionsForDay(DateTime localDay) async {
    final key = formatCreditedDay(localDay);
    final list =
        _sessionsById.values
            .where((s) => formatCreditedDay(s.creditedDay) == key)
            .toList()
          ..sort((a, b) {
            final cmp = b.completedAtUtc.compareTo(a.completedAtUtc);
            return cmp != 0 ? cmp : a.id.compareTo(b.id);
          });
    return List.unmodifiable(list);
  }

  @override
  Future<DailyCategoryCounts> readDailyCounts(DateTime localDay) async {
    final normalized = normalizeLocalDay(localDay);
    final key = formatCreditedDay(normalized);
    var work = 0;
    var study = 0;
    var screenBreak = 0;
    for (final s in _sessionsById.values) {
      if (formatCreditedDay(s.creditedDay) != key) continue;
      switch (s.category) {
        case TimerCategory.work:
          work++;
        case TimerCategory.study:
          study++;
        case TimerCategory.screenBreak:
          screenBreak++;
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
    final results = <DailyCategoryCounts>[];
    for (var i = 0; i < 7; i++) {
      final day = DateTime(start.year, start.month, start.day + i);
      results.add(await readDailyCounts(day));
    }
    return List.unmodifiable(results);
  }

  @override
  Future<InsertSessionResult> recordCompletedSession(
    SessionRecord session,
  ) async {
    final existed = _sessionsById.containsKey(session.id);
    _sessionsById.putIfAbsent(session.id, () => session);
    return InsertSessionResult(inserted: !existed, session: session);
  }

  @override
  Future<TimerJournalEntry?> readTimerJournal() async => _journal;

  @override
  Future<void> writeTimerJournal(TimerJournalEntry entry) async {
    final current = _journal;
    if (current != null &&
        current.timerId == entry.timerId &&
        current.generation > entry.generation) {
      return;
    }
    _journal = entry;
  }

  @override
  Future<void> clearTimerJournal() async {
    _journal = null;
  }

  @override
  Future<InsertSessionResult> commitCompletionReceipt({
    required SessionRecord session,
    TimerJournalEntry? nextJournalState,
    bool clearJournal = false,
  }) async {
    final result = await recordCompletedSession(session);
    if (clearJournal) {
      _journal = null;
    } else if (nextJournalState != null) {
      await writeTimerJournal(nextJournalState);
    }
    return result;
  }

  @override
  Future<String> exportJson({DateTime? exportedAtUtc, bool pretty = true}) async {
    final sessions = await readSessions();
    return encodePortableExportJson(
      settings: _settings,
      sessions: sessions,
      exportedAtUtc: exportedAtUtc,
      pretty: pretty,
    );
  }

  @override
  Future<ImportValidationResult> validateImportJson(String rawJson) async {
    return validatePortableImportJson(
      rawJson,
      existingSessionIds: _sessionsById.keys.toSet(),
    );
  }

  @override
  Future<ImportApplyResult> applyValidatedImport(
    ImportPreview preview, {
    bool applySettings = true,
  }) async {
    var inserted = 0;
    var skipped = 0;
    for (final session in preview.sessions) {
      if (_sessionsById.containsKey(session.id)) {
        skipped++;
      } else {
        _sessionsById[session.id] = session;
        inserted++;
      }
    }
    if (applySettings) {
      _settings = preview.settings;
    }
    return ImportApplyResult(
      insertedSessions: inserted,
      skippedDuplicateSessions: skipped,
      settingsApplied: applySettings,
      appliedSettings: applySettings ? preview.settings : null,
    );
  }

  @override
  Future<void> close() async {}
}
