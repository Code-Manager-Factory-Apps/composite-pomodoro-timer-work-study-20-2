import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import '../bootstrap/contracts.dart';
import 'portable_data.dart';
import 'storage_models.dart';
import 'tier1_storage_adapter.dart';

/// Browser IndexedDB implementation of [Tier1StorageAdapter].
class IndexedDbStorageAdapter implements Tier1StorageAdapter {
  IndexedDbStorageAdapter._(this._db);

  static const int currentSchemaVersion = 1;
  static const String _settingsStore = 'settings';
  static const String _sessionsStore = 'sessions';
  static const String _journalStore = 'timer_journal';
  static const String _creditedDayIndex = 'by_credited_day';

  final JSObject _db;

  /// Opens (or creates/migrates) an IndexedDB database named [databaseName].
  static Future<IndexedDbStorageAdapter> open({
    String databaseName = 'composite_pomodoro_db',
  }) async {
    final idb = globalContext.getProperty<JSObject?>('indexedDB'.toJS);
    if (idb == null) {
      throw UnsupportedError('IndexedDB is not available in this browser.');
    }

    final openRequest = idb.callMethod<JSObject>(
      'open'.toJS,
      databaseName.toJS,
      currentSchemaVersion.toJS,
    );

    final completer = Completer<JSObject>();

    void onUpgradeNeeded(JSObject event) {
      final db = openRequest.getProperty<JSObject>('result'.toJS);
      _runMigrations(db);
    }

    void onSuccess(JSObject event) {
      if (!completer.isCompleted) {
        completer.complete(openRequest.getProperty<JSObject>('result'.toJS));
      }
    }

    void onError(JSObject event) {
      if (!completer.isCompleted) {
        completer.completeError(
          StateError('Failed to open IndexedDB "$databaseName".'),
        );
      }
    }

    openRequest.setProperty('onupgradeneeded'.toJS, onUpgradeNeeded.toJS);
    openRequest.setProperty('onsuccess'.toJS, onSuccess.toJS);
    openRequest.setProperty('onerror'.toJS, onError.toJS);

    final db = await completer.future;
    return IndexedDbStorageAdapter._(db);
  }

  static void _runMigrations(JSObject db) {
    final names = db.getProperty<JSObject>('objectStoreNames'.toJS);
    bool hasStore(String name) =>
        names.callMethod<JSBoolean>('contains'.toJS, name.toJS).toDart;

    if (!hasStore(_settingsStore)) {
      final opts = JSObject()..setProperty('keyPath'.toJS, 'id'.toJS);
      db.callMethod<JSObject>('createObjectStore'.toJS, _settingsStore.toJS, opts);
    }

    if (!hasStore(_sessionsStore)) {
      final opts = JSObject()..setProperty('keyPath'.toJS, 'id'.toJS);
      final store = db.callMethod<JSObject>(
        'createObjectStore'.toJS,
        _sessionsStore.toJS,
        opts,
      );
      final indexOpts = JSObject()..setProperty('unique'.toJS, false.toJS);
      store.callMethod<JSObject>(
        'createIndex'.toJS,
        _creditedDayIndex.toJS,
        'credited_day'.toJS,
        indexOpts,
      );
    }

    if (!hasStore(_journalStore)) {
      final opts = JSObject()..setProperty('keyPath'.toJS, 'id'.toJS);
      db.callMethod<JSObject>('createObjectStore'.toJS, _journalStore.toJS, opts);
    }
  }

  @override
  Future<TimerSettings> readSettings() async {
    final tx = _transaction([_settingsStore], 'readonly');
    final store = tx.callMethod<JSObject>('objectStore'.toJS, _settingsStore.toJS);
    final result = await _awaitRequest(
      store.callMethod<JSObject>('get'.toJS, 1.toJS),
    );
    await _awaitTransaction(tx);
    if (result == null || result.isUndefinedOrNull) {
      return const TimerSettings();
    }
    final obj = result as JSObject;
    return TimerSettings(
      focusMinutes: obj.getProperty<JSNumber>('focus_minutes'.toJS).toDartInt,
      shortBreakMinutes: obj
          .getProperty<JSNumber>('short_break_minutes'.toJS)
          .toDartInt,
      longBreakMinutes: obj
          .getProperty<JSNumber>('long_break_minutes'.toJS)
          .toDartInt,
      workTarget: obj.getProperty<JSNumber>('work_target'.toJS).toDartInt,
      studyTarget: obj.getProperty<JSNumber>('study_target'.toJS).toDartInt,
    );
  }

  @override
  Future<void> writeSettings(TimerSettings settings) async {
    final tx = _transaction([_settingsStore], 'readwrite');
    final store = tx.callMethod<JSObject>('objectStore'.toJS, _settingsStore.toJS);
    store.callMethod<JSObject>('put'.toJS, _settingsToJs(settings));
    await _awaitTransaction(tx);
  }

  @override
  Future<List<SessionRecord>> readSessions() async {
    final tx = _transaction([_sessionsStore], 'readonly');
    final store = tx.callMethod<JSObject>('objectStore'.toJS, _sessionsStore.toJS);
    final result = await _awaitRequest(
      store.callMethod<JSObject>('getAll'.toJS),
    );
    await _awaitTransaction(tx);
    final sessions = _jsArrayToSessions(result);
    sessions.sort((a, b) {
      final cmp = b.completedAtUtc.compareTo(a.completedAtUtc);
      return cmp != 0 ? cmp : a.id.compareTo(b.id);
    });
    return List.unmodifiable(sessions);
  }

  @override
  Future<List<SessionRecord>> readSessionsForDay(DateTime localDay) async {
    final dayKey = formatCreditedDay(localDay);
    final tx = _transaction([_sessionsStore], 'readonly');
    final store = tx.callMethod<JSObject>('objectStore'.toJS, _sessionsStore.toJS);
    final index = store.callMethod<JSObject>(
      'index'.toJS,
      _creditedDayIndex.toJS,
    );
    final keyRangeCtor = globalContext.getProperty<JSObject>('IDBKeyRange'.toJS);
    final range = keyRangeCtor.callMethod<JSObject>('only'.toJS, dayKey.toJS);
    final result = await _awaitRequest(
      index.callMethod<JSObject>('getAll'.toJS, range),
    );
    await _awaitTransaction(tx);
    final sessions = _jsArrayToSessions(result);
    sessions.sort((a, b) {
      final cmp = b.completedAtUtc.compareTo(a.completedAtUtc);
      return cmp != 0 ? cmp : a.id.compareTo(b.id);
    });
    return List.unmodifiable(sessions);
  }

  @override
  Future<DailyCategoryCounts> readDailyCounts(DateTime localDay) async {
    final normalized = normalizeLocalDay(localDay);
    final sessions = await readSessionsForDay(normalized);
    var work = 0;
    var study = 0;
    var screenBreak = 0;
    for (final s in sessions) {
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
    final startKey = formatCreditedDay(start);
    final endKey = formatCreditedDay(end);

    final tx = _transaction([_sessionsStore], 'readonly');
    final store = tx.callMethod<JSObject>('objectStore'.toJS, _sessionsStore.toJS);
    final index = store.callMethod<JSObject>(
      'index'.toJS,
      _creditedDayIndex.toJS,
    );
    final keyRangeCtor = globalContext.getProperty<JSObject>('IDBKeyRange'.toJS);
    final range = keyRangeCtor.callMethod<JSObject>(
      'bound'.toJS,
      startKey.toJS,
      endKey.toJS,
    );
    final result = await _awaitRequest(
      index.callMethod<JSObject>('getAll'.toJS, range),
    );
    await _awaitTransaction(tx);

    final sessions = _jsArrayToSessions(result);
    final byDay = <String, ({int work, int study, int screenBreak})>{};
    for (final s in sessions) {
      final key = formatCreditedDay(s.creditedDay);
      final prev = byDay[key] ?? (work: 0, study: 0, screenBreak: 0);
      switch (s.category) {
        case TimerCategory.work:
          byDay[key] = (
            work: prev.work + 1,
            study: prev.study,
            screenBreak: prev.screenBreak,
          );
        case TimerCategory.study:
          byDay[key] = (
            work: prev.work,
            study: prev.study + 1,
            screenBreak: prev.screenBreak,
          );
        case TimerCategory.screenBreak:
          byDay[key] = (
            work: prev.work,
            study: prev.study,
            screenBreak: prev.screenBreak + 1,
          );
      }
    }

    return List<DailyCategoryCounts>.generate(7, (offset) {
      final day = DateTime(start.year, start.month, start.day + offset);
      final counts = byDay[formatCreditedDay(day)];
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
    final tx = _transaction([_sessionsStore], 'readwrite');
    final store = tx.callMethod<JSObject>('objectStore'.toJS, _sessionsStore.toJS);
    final existing = await _awaitRequest(
      store.callMethod<JSObject>('get'.toJS, session.id.toJS),
    );
    final inserted = existing == null || existing.isUndefinedOrNull;
    if (inserted) {
      store.callMethod<JSObject>('add'.toJS, _sessionToJs(session));
    }
    await _awaitTransaction(tx);
    return InsertSessionResult(inserted: inserted, session: session);
  }

  @override
  Future<TimerJournalEntry?> readTimerJournal() async {
    final tx = _transaction([_journalStore], 'readonly');
    final store = tx.callMethod<JSObject>('objectStore'.toJS, _journalStore.toJS);
    final result = await _awaitRequest(
      store.callMethod<JSObject>('get'.toJS, 1.toJS),
    );
    await _awaitTransaction(tx);
    if (result == null || result.isUndefinedOrNull) return null;
    final obj = result as JSObject;
    final deadlineProp = obj.getProperty<JSAny?>('deadline_utc_ms'.toJS);
    return TimerJournalEntry(
      timerId: obj.getProperty<JSString>('timer_id'.toJS).toDart,
      generation: obj.getProperty<JSNumber>('generation'.toJS).toDartInt,
      category: _parseCategory(obj.getProperty<JSString>('category'.toJS).toDart),
      phase: _parsePhase(obj.getProperty<JSString>('phase'.toJS).toDart),
      status: _parseStatus(obj.getProperty<JSString>('status'.toJS).toDart),
      remaining: Duration(
        milliseconds: obj.getProperty<JSNumber>('remaining_ms'.toJS).toDartInt,
      ),
      deadlineUtc: deadlineProp == null || deadlineProp.isUndefinedOrNull
          ? null
          : DateTime.fromMillisecondsSinceEpoch(
              (deadlineProp as JSNumber).toDartInt,
              isUtc: true,
            ),
      updatedAtUtc: DateTime.fromMillisecondsSinceEpoch(
        obj.getProperty<JSNumber>('updated_at_utc_ms'.toJS).toDartInt,
        isUtc: true,
      ),
      workFocusCount: obj
          .getProperty<JSNumber>('work_focus_count'.toJS)
          .toDartInt,
      studyFocusCount: obj
          .getProperty<JSNumber>('study_focus_count'.toJS)
          .toDartInt,
    );
  }

  @override
  Future<void> writeTimerJournal(TimerJournalEntry entry) async {
    final tx = _transaction([_journalStore], 'readwrite');
    final store = tx.callMethod<JSObject>('objectStore'.toJS, _journalStore.toJS);
    final existing = await _awaitRequest(
      store.callMethod<JSObject>('get'.toJS, 1.toJS),
    );
    if (existing != null && !existing.isUndefinedOrNull) {
      final obj = existing as JSObject;
      final existingId = obj.getProperty<JSString>('timer_id'.toJS).toDart;
      final existingGen = obj.getProperty<JSNumber>('generation'.toJS).toDartInt;
      if (existingId == entry.timerId && existingGen > entry.generation) {
        await _awaitTransaction(tx);
        return;
      }
    }
    store.callMethod<JSObject>('put'.toJS, _journalToJs(entry));
    await _awaitTransaction(tx);
  }

  @override
  Future<void> clearTimerJournal() async {
    final tx = _transaction([_journalStore], 'readwrite');
    final store = tx.callMethod<JSObject>('objectStore'.toJS, _journalStore.toJS);
    store.callMethod<JSObject>('delete'.toJS, 1.toJS);
    await _awaitTransaction(tx);
  }

  @override
  Future<InsertSessionResult> commitCompletionReceipt({
    required SessionRecord session,
    TimerJournalEntry? nextJournalState,
    bool clearJournal = false,
  }) async {
    final tx = _transaction([_sessionsStore, _journalStore], 'readwrite');
    final sessionsStore = tx.callMethod<JSObject>(
      'objectStore'.toJS,
      _sessionsStore.toJS,
    );
    final journalStore = tx.callMethod<JSObject>(
      'objectStore'.toJS,
      _journalStore.toJS,
    );

    final existing = await _awaitRequest(
      sessionsStore.callMethod<JSObject>('get'.toJS, session.id.toJS),
    );
    final inserted = existing == null || existing.isUndefinedOrNull;
    if (inserted) {
      sessionsStore.callMethod<JSObject>('add'.toJS, _sessionToJs(session));
    }

    if (clearJournal) {
      journalStore.callMethod<JSObject>('delete'.toJS, 1.toJS);
    } else if (nextJournalState != null) {
      journalStore.callMethod<JSObject>(
        'put'.toJS,
        _journalToJs(nextJournalState),
      );
    }

    await _awaitTransaction(tx);
    return InsertSessionResult(inserted: inserted, session: session);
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
    final sessions = await readSessions();
    return validatePortableImportJson(
      rawJson,
      existingSessionIds: sessions.map((s) => s.id).toSet(),
    );
  }

  @override
  Future<ImportApplyResult> applyValidatedImport(
    ImportPreview preview, {
    bool applySettings = true,
  }) async {
    final stores = applySettings
        ? [_sessionsStore, _settingsStore]
        : [_sessionsStore];
    final tx = _transaction(stores, 'readwrite');
    final sessionsStore = tx.callMethod<JSObject>(
      'objectStore'.toJS,
      _sessionsStore.toJS,
    );

    var inserted = 0;
    var skipped = 0;
    for (final session in preview.sessions) {
      final existing = await _awaitRequest(
        sessionsStore.callMethod<JSObject>('get'.toJS, session.id.toJS),
      );
      if (existing == null || existing.isUndefinedOrNull) {
        sessionsStore.callMethod<JSObject>('add'.toJS, _sessionToJs(session));
        inserted++;
      } else {
        skipped++;
      }
    }

    if (applySettings) {
      final settingsStore = tx.callMethod<JSObject>(
        'objectStore'.toJS,
        _settingsStore.toJS,
      );
      settingsStore.callMethod<JSObject>(
        'put'.toJS,
        _settingsToJs(preview.settings),
      );
    }

    await _awaitTransaction(tx);
    return ImportApplyResult(
      insertedSessions: inserted,
      skippedDuplicateSessions: skipped,
      settingsApplied: applySettings,
      appliedSettings: applySettings ? preview.settings : null,
    );
  }

  @override
  Future<void> close() async {
    _db.callMethod<JSAny?>('close'.toJS);
  }

  JSObject _transaction(List<String> storeNames, String mode) {
    final jsStores = storeNames.map((s) => s.toJS).toList().toJS;
    return _db.callMethod<JSObject>('transaction'.toJS, jsStores, mode.toJS);
  }

  Future<JSAny?> _awaitRequest(JSObject request) {
    final completer = Completer<JSAny?>();
    void onSuccess(JSObject _) {
      if (!completer.isCompleted) {
        completer.complete(request.getProperty<JSAny?>('result'.toJS));
      }
    }

    void onError(JSObject _) {
      if (!completer.isCompleted) {
        completer.completeError(StateError('IndexedDB request failed'));
      }
    }

    request.setProperty('onsuccess'.toJS, onSuccess.toJS);
    request.setProperty('onerror'.toJS, onError.toJS);
    return completer.future;
  }

  Future<void> _awaitTransaction(JSObject tx) {
    final completer = Completer<void>();
    void onComplete(JSObject _) {
      if (!completer.isCompleted) completer.complete();
    }

    void onError(JSObject _) {
      if (!completer.isCompleted) {
        completer.completeError(StateError('IndexedDB transaction failed'));
      }
    }

    tx.setProperty('oncomplete'.toJS, onComplete.toJS);
    tx.setProperty('onerror'.toJS, onError.toJS);
    tx.setProperty('onabort'.toJS, onError.toJS);
    return completer.future;
  }

  JSObject _settingsToJs(TimerSettings settings) => JSObject()
    ..setProperty('id'.toJS, 1.toJS)
    ..setProperty('focus_minutes'.toJS, settings.focusMinutes.toJS)
    ..setProperty('short_break_minutes'.toJS, settings.shortBreakMinutes.toJS)
    ..setProperty('long_break_minutes'.toJS, settings.longBreakMinutes.toJS)
    ..setProperty('work_target'.toJS, settings.workTarget.toJS)
    ..setProperty('study_target'.toJS, settings.studyTarget.toJS)
    ..setProperty(
      'updated_at_utc'.toJS,
      DateTime.now().toUtc().millisecondsSinceEpoch.toJS,
    );

  JSObject _sessionToJs(SessionRecord session) => JSObject()
    ..setProperty('id'.toJS, session.id.toJS)
    ..setProperty('category'.toJS, session.category.name.toJS)
    ..setProperty(
      'completed_at_utc'.toJS,
      session.completedAtUtc.toUtc().millisecondsSinceEpoch.toJS,
    )
    ..setProperty(
      'credited_day'.toJS,
      formatCreditedDay(session.creditedDay).toJS,
    );

  JSObject _journalToJs(TimerJournalEntry entry) {
    final obj = JSObject()
      ..setProperty('id'.toJS, 1.toJS)
      ..setProperty('timer_id'.toJS, entry.timerId.toJS)
      ..setProperty('generation'.toJS, entry.generation.toJS)
      ..setProperty('category'.toJS, entry.category.name.toJS)
      ..setProperty('phase'.toJS, entry.phase.name.toJS)
      ..setProperty('status'.toJS, entry.status.name.toJS)
      ..setProperty('remaining_ms'.toJS, entry.remaining.inMilliseconds.toJS)
      ..setProperty(
        'updated_at_utc_ms'.toJS,
        entry.updatedAtUtc.toUtc().millisecondsSinceEpoch.toJS,
      )
      ..setProperty('work_focus_count'.toJS, entry.workFocusCount.toJS)
      ..setProperty('study_focus_count'.toJS, entry.studyFocusCount.toJS);
    if (entry.deadlineUtc != null) {
      obj.setProperty(
        'deadline_utc_ms'.toJS,
        entry.deadlineUtc!.toUtc().millisecondsSinceEpoch.toJS,
      );
    } else {
      obj.setProperty('deadline_utc_ms'.toJS, null);
    }
    return obj;
  }

  List<SessionRecord> _jsArrayToSessions(JSAny? arrayAny) {
    if (arrayAny == null || arrayAny.isUndefinedOrNull) return [];
    final jsList = (arrayAny as JSArray<JSObject>).toDart;
    return [
      for (final obj in jsList)
        SessionRecord(
          id: obj.getProperty<JSString>('id'.toJS).toDart,
          category: _parseCategory(
            obj.getProperty<JSString>('category'.toJS).toDart,
          ),
          completedAtUtc: DateTime.fromMillisecondsSinceEpoch(
            obj.getProperty<JSNumber>('completed_at_utc'.toJS).toDartInt,
            isUtc: true,
          ),
          creditedDay: parseCreditedDay(
            obj.getProperty<JSString>('credited_day'.toJS).toDart,
          ),
        ),
    ];
  }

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
