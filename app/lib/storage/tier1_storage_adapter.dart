import '../bootstrap/contracts.dart';
import 'storage_models.dart';

/// Extended local-first Tier 1 persistence boundary.
///
/// Extends [StorageAdapter] with indexed per-day / seven-day category queries,
/// idempotent completion receipt recording, Dart-owned timer journaling, and
/// transactional versioned JSON export/import.
abstract interface class Tier1StorageAdapter implements StorageAdapter {
  /// Inserts a completed session idempotently by its unique [SessionRecord.id].
  Future<InsertSessionResult> recordCompletedSession(SessionRecord session);

  /// Queries separate category counts for a single local calendar day.
  Future<DailyCategoryCounts> readDailyCounts(DateTime localDay);

  /// Queries separate category counts for the rolling 7-day window ending on
  /// [endLocalDay] (inclusive), ordered oldest-to-newest.
  Future<List<DailyCategoryCounts>> readSevenDayCounts(DateTime endLocalDay);

  /// Reads all completed sessions credited to [localDay].
  Future<List<SessionRecord>> readSessionsForDay(DateTime localDay);

  /// Reads the active or paused Dart-owned timer journal entry, if any.
  Future<TimerJournalEntry?> readTimerJournal();

  /// Persists [entry] to the timer journal, ignoring stale generations when
  /// [TimerJournalEntry.timerId] matches an existing newer generation.
  Future<void> writeTimerJournal(TimerJournalEntry entry);

  /// Clears the Dart-owned timer journal.
  Future<void> clearTimerJournal();

  /// Atomically records a completion receipt and updates or clears the timer
  /// journal in the same transaction.
  Future<InsertSessionResult> commitCompletionReceipt({
    required SessionRecord session,
    TimerJournalEntry? nextJournalState,
    bool clearJournal = false,
  });

  /// Exports settings and completed history as a versioned JSON document.
  Future<String> exportJson({DateTime? exportedAtUtc, bool pretty = true});

  /// Validates [rawJson] without modifying any stored data and computes a
  /// preview showing new vs duplicate sessions.
  Future<ImportValidationResult> validateImportJson(String rawJson);

  /// Applies a previously validated [ImportPreview] in a single transaction,
  /// merging sessions by unique ID and optionally updating settings.
  Future<ImportApplyResult> applyValidatedImport(
    ImportPreview preview, {
    bool applySettings = true,
  });

  /// Releases underlying database resources.
  Future<void> close();
}
