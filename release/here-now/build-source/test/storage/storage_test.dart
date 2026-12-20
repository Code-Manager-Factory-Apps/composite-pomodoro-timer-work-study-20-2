import 'dart:convert';
import 'dart:io';

import 'package:composite_pomodoro_timer/bootstrap/contracts.dart';
import 'package:composite_pomodoro_timer/storage/portable_file_port_native.dart';
import 'package:composite_pomodoro_timer/storage/sqlite_storage_adapter.dart';
import 'package:composite_pomodoro_timer/storage/storage.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('pomodoro_storage_test_');
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  String dbPath([String name = 'test.db']) =>
      '${tempDir.path}${Platform.pathSeparator}$name';

  void registerSharedSuite(
    String label,
    Future<Tier1StorageAdapter> Function() createAdapter,
  ) {
    group(label, () {
      test('returns default settings when empty and persists updates', () async {
        final adapter = await createAdapter();
        addTearDown(adapter.close);

        final defaults = await adapter.readSettings();
        expect(defaults.focusMinutes, 25);
        expect(defaults.shortBreakMinutes, 5);
        expect(defaults.longBreakMinutes, 15);
        expect(defaults.workTarget, 6);
        expect(defaults.studyTarget, 6);

        const updated = TimerSettings(
          focusMinutes: 50,
          shortBreakMinutes: 10,
          longBreakMinutes: 20,
          workTarget: 4,
          studyTarget: 8,
        );
        await adapter.writeSettings(updated);
        final readBack = await adapter.readSettings();
        expect(readBack.focusMinutes, 50);
        expect(readBack.shortBreakMinutes, 10);
        expect(readBack.longBreakMinutes, 20);
        expect(readBack.workTarget, 4);
        expect(readBack.studyTarget, 8);
      });

      test(
        'per-day and seven-day queries return separate category counts',
        () async {
          final adapter = await createAdapter();
          addTearDown(adapter.close);

          final today = DateTime(2026, 12, 20);
          final yesterday = DateTime(2026, 12, 19);
          final sixDaysAgo = DateTime(2026, 12, 14);
          final sevenDaysAgo = DateTime(2026, 12, 13);

          final sessions = [
            SessionRecord(
              id: 's1',
              category: TimerCategory.work,
              completedAtUtc: DateTime.utc(2026, 12, 20, 9, 0),
              creditedDay: today,
            ),
            SessionRecord(
              id: 's2',
              category: TimerCategory.work,
              completedAtUtc: DateTime.utc(2026, 12, 20, 10, 0),
              creditedDay: today,
            ),
            SessionRecord(
              id: 's3',
              category: TimerCategory.study,
              completedAtUtc: DateTime.utc(2026, 12, 20, 11, 0),
              creditedDay: today,
            ),
            SessionRecord(
              id: 's4',
              category: TimerCategory.screenBreak,
              completedAtUtc: DateTime.utc(2026, 12, 20, 11, 20),
              creditedDay: today,
            ),
            SessionRecord(
              id: 's5',
              category: TimerCategory.study,
              completedAtUtc: DateTime.utc(2026, 12, 19, 14, 0),
              creditedDay: yesterday,
            ),
            SessionRecord(
              id: 's6',
              category: TimerCategory.screenBreak,
              completedAtUtc: DateTime.utc(2026, 12, 14, 16, 0),
              creditedDay: sixDaysAgo,
            ),
            // Outside rolling 7-day window ending 2026-12-20:
            SessionRecord(
              id: 's7',
              category: TimerCategory.work,
              completedAtUtc: DateTime.utc(2026, 12, 13, 18, 0),
              creditedDay: sevenDaysAgo,
            ),
          ];

          for (final s in sessions) {
            await adapter.recordCompletedSession(s);
          }

          final todayCounts = await adapter.readDailyCounts(today);
          expect(todayCounts.work, 2);
          expect(todayCounts.study, 1);
          expect(todayCounts.screenBreak, 1);
          expect(todayCounts.total, 4);

          final todaySessions = await adapter.readSessionsForDay(today);
          expect(todaySessions.map((s) => s.id).toSet(), {
            's1',
            's2',
            's3',
            's4',
          });

          final sevenDays = await adapter.readSevenDayCounts(today);
          expect(sevenDays.length, 7);
          expect(sevenDays.first.day, sixDaysAgo);
          expect(sevenDays.last.day, today);
          expect(sevenDays[0], DailyCategoryCounts(day: sixDaysAgo, screenBreak: 1));
          expect(sevenDays[1], DailyCategoryCounts(day: DateTime(2026, 12, 15)));
          expect(sevenDays[5], DailyCategoryCounts(day: yesterday, study: 1));
          expect(
            sevenDays[6],
            DailyCategoryCounts(day: today, work: 2, study: 1, screenBreak: 1),
          );
        },
      );

      test(
        'transactional unique IDs prevent duplicate sessions on receipt replay',
        () async {
          final adapter = await createAdapter();
          addTearDown(adapter.close);

          final session = SessionRecord(
            id: 'receipt-001',
            category: TimerCategory.work,
            completedAtUtc: DateTime.utc(2026, 12, 20, 12, 0),
            creditedDay: DateTime(2026, 12, 20),
          );

          final first = await adapter.recordCompletedSession(session);
          final replay = await adapter.recordCompletedSession(session);

          expect(first.inserted, isTrue);
          expect(replay.inserted, isFalse);

          final all = await adapter.readSessions();
          expect(all.length, 1);
          expect(all.first.id, 'receipt-001');
        },
      );

      test(
        'timer journal enforces generation order and atomic receipt commit',
        () async {
          final adapter = await createAdapter();
          addTearDown(adapter.close);

          final t0 = DateTime.utc(2026, 12, 20, 13, 0);
          final gen2 = TimerJournalEntry(
            timerId: 'timer-abc',
            generation: 2,
            category: TimerCategory.study,
            phase: TimerPhase.focus,
            status: TimerStatus.paused,
            remaining: const Duration(minutes: 12),
            updatedAtUtc: t0,
            workFocusCount: 1,
            studyFocusCount: 2,
          );
          final staleGen1 = TimerJournalEntry(
            timerId: 'timer-abc',
            generation: 1,
            category: TimerCategory.study,
            phase: TimerPhase.focus,
            status: TimerStatus.running,
            remaining: const Duration(minutes: 20),
            deadlineUtc: t0.add(const Duration(minutes: 20)),
            updatedAtUtc: t0,
          );

          await adapter.writeTimerJournal(gen2);
          await adapter.writeTimerJournal(staleGen1);

          final readBack = await adapter.readTimerJournal();
          expect(readBack, isNotNull);
          expect(readBack!.generation, 2);
          expect(readBack.status, TimerStatus.paused);
          expect(readBack.studyFocusCount, 2);

          final receipt = SessionRecord(
            id: 'timer-abc-complete',
            category: TimerCategory.study,
            completedAtUtc: t0.add(const Duration(minutes: 25)),
            creditedDay: DateTime(2026, 12, 20),
          );
          final commit1 = await adapter.commitCompletionReceipt(
            session: receipt,
            clearJournal: true,
          );
          final commit2 = await adapter.commitCompletionReceipt(
            session: receipt,
            clearJournal: true,
          );

          expect(commit1.inserted, isTrue);
          expect(commit2.inserted, isFalse);
          expect(await adapter.readTimerJournal(), isNull);
          expect((await adapter.readSessions()).length, 1);
        },
      );

      test(
        'validated export/import round trip merges history and applies settings after confirmation',
        () async {
          final source = await createAdapter();
          addTearDown(source.close);

          await source.writeSettings(
            const TimerSettings(
              focusMinutes: 45,
              shortBreakMinutes: 7,
              longBreakMinutes: 18,
              workTarget: 5,
              studyTarget: 7,
            ),
          );
          await source.recordCompletedSession(
            SessionRecord(
              id: 'shared-1',
              category: TimerCategory.work,
              completedAtUtc: DateTime.utc(2026, 12, 20, 8, 0),
              creditedDay: DateTime(2026, 12, 20),
            ),
          );
          await source.recordCompletedSession(
            SessionRecord(
              id: 'imported-only-2',
              category: TimerCategory.screenBreak,
              completedAtUtc: DateTime.utc(2026, 12, 20, 8, 30),
              creditedDay: DateTime(2026, 12, 20),
            ),
          );

          final exportedJson = await source.exportJson(
            exportedAtUtc: DateTime.utc(2026, 12, 20, 9, 0),
          );

          final target = await createAdapter();
          addTearDown(target.close);
          const initialSettings = TimerSettings(
            focusMinutes: 30,
            shortBreakMinutes: 5,
            longBreakMinutes: 15,
            workTarget: 6,
            studyTarget: 6,
          );
          await target.writeSettings(initialSettings);
          await target.recordCompletedSession(
            SessionRecord(
              id: 'shared-1',
              category: TimerCategory.work,
              completedAtUtc: DateTime.utc(2026, 12, 20, 8, 0),
              creditedDay: DateTime(2026, 12, 20),
            ),
          );
          await target.recordCompletedSession(
            SessionRecord(
              id: 'target-only-3',
              category: TimerCategory.study,
              completedAtUtc: DateTime.utc(2026, 12, 19, 15, 0),
              creditedDay: DateTime(2026, 12, 19),
            ),
          );

          // Phase 1: Validate without mutating target.
          final validation = await target.validateImportJson(exportedJson);
          expect(validation.isValid, isTrue);
          final preview = validation.preview!;
          expect(preview.totalSessionsInFile, 2);
          expect(preview.newSessionsCount, 1);
          expect(preview.duplicateSessionsCount, 1);
          expect(preview.settings.focusMinutes, 45);

          // Target must still be untouched before confirmation.
          expect((await target.readSettings()).focusMinutes, 30);
          expect((await target.readSessions()).length, 2);

          // Phase 2: Apply after confirmation.
          final applied = await target.applyValidatedImport(
            preview,
            applySettings: true,
          );
          expect(applied.insertedSessions, 1);
          expect(applied.skippedDuplicateSessions, 1);
          expect(applied.settingsApplied, isTrue);

          final finalSettings = await target.readSettings();
          expect(finalSettings.focusMinutes, 45);
          expect(finalSettings.workTarget, 5);

          final finalSessions = await target.readSessions();
          expect(finalSessions.map((s) => s.id).toSet(), {
            'shared-1',
            'imported-only-2',
            'target-only-3',
          });
        },
      );

      test('invalid imports leave stored data intact', () async {
        final adapter = await createAdapter();
        addTearDown(adapter.close);

        const initialSettings = TimerSettings(
          focusMinutes: 28,
          workTarget: 7,
        );
        await adapter.writeSettings(initialSettings);
        await adapter.recordCompletedSession(
          SessionRecord(
            id: 'keep-me',
            category: TimerCategory.work,
            completedAtUtc: DateTime.utc(2026, 12, 20, 9, 0),
            creditedDay: DateTime(2026, 12, 20),
          ),
        );

        final invalidPayloads = [
          '',
          '{not json',
          '[]',
          jsonEncode({
            'app': 'wrong_app',
            'schemaVersion': 1,
            'exportedAtUtc': '2026-12-20T09:00:00Z',
            'settings': {},
            'sessions': [],
          }),
          jsonEncode({
            'app': 'composite_pomodoro_timer',
            'schemaVersion': 99,
            'exportedAtUtc': '2026-12-20T09:00:00Z',
            'settings': {
              'focusMinutes': 25,
              'shortBreakMinutes': 5,
              'longBreakMinutes': 15,
              'workTarget': 6,
              'studyTarget': 6,
            },
            'sessions': [],
          }),
          jsonEncode({
            'app': 'composite_pomodoro_timer',
            'schemaVersion': 1,
            'exportedAtUtc': '2026-12-20T09:00:00Z',
            'settings': {
              'focusMinutes': 0,
              'shortBreakMinutes': 5,
              'longBreakMinutes': 15,
              'workTarget': 6,
              'studyTarget': 6,
            },
            'sessions': [],
          }),
          jsonEncode({
            'app': 'composite_pomodoro_timer',
            'schemaVersion': 1,
            'exportedAtUtc': '2026-12-20T09:00:00Z',
            'settings': {
              'focusMinutes': 25,
              'shortBreakMinutes': 5,
              'longBreakMinutes': 15,
              'workTarget': 6,
              'studyTarget': 6,
            },
            'sessions': [
              {
                'id': 'bad-day',
                'category': 'work',
                'completedAtUtc': '2026-12-20T09:00:00Z',
                'creditedDay': '2026-02-30',
              },
            ],
          }),
        ];

        for (final payload in invalidPayloads) {
          final result = await adapter.validateImportJson(payload);
          expect(result.isValid, isFalse, reason: 'Expected invalid: $payload');
        }

        final settingsAfter = await adapter.readSettings();
        final sessionsAfter = await adapter.readSessions();
        expect(settingsAfter.focusMinutes, 28);
        expect(settingsAfter.workTarget, 7);
        expect(sessionsAfter.map((s) => s.id).toList(), ['keep-me']);
      });
    });
  }

  registerSharedSuite(
    'SqliteStorageAdapter (in-memory)',
    () async => SqliteStorageAdapter.open(databasePath: ':memory:'),
  );

  registerSharedSuite(
    'MemoryTier1StorageAdapter',
    () async => MemoryTier1StorageAdapter(),
  );

  group('SQLite persistence, restart, indexing, and rollback', () {
    test('settings, history, and timer journal survive restart', () async {
      final path = dbPath('restart.db');
      final first = await createLocalStorageAdapter(databasePath: path);
      await first.writeSettings(
        const TimerSettings(
          focusMinutes: 40,
          shortBreakMinutes: 8,
          longBreakMinutes: 20,
          workTarget: 9,
          studyTarget: 5,
        ),
      );
      await first.recordCompletedSession(
        SessionRecord(
          id: 'persist-1',
          category: TimerCategory.work,
          completedAtUtc: DateTime.utc(2026, 12, 20, 15, 0),
          creditedDay: DateTime(2026, 12, 20),
        ),
      );
      await first.writeTimerJournal(
        TimerJournalEntry(
          timerId: 't-persist',
          generation: 3,
          category: TimerCategory.screenBreak,
          phase: TimerPhase.screenTime,
          status: TimerStatus.running,
          remaining: const Duration(minutes: 20),
          deadlineUtc: DateTime.utc(2026, 12, 20, 15, 25),
          updatedAtUtc: DateTime.utc(2026, 12, 20, 15, 5),
        ),
      );
      await first.close();

      final reopened = await createLocalStorageAdapter(databasePath: path);
      addTearDown(reopened.close);

      final settings = await reopened.readSettings();
      expect(settings.focusMinutes, 40);
      expect(settings.shortBreakMinutes, 8);
      expect(settings.longBreakMinutes, 20);
      expect(settings.workTarget, 9);
      expect(settings.studyTarget, 5);

      final sessions = await reopened.readSessions();
      expect(sessions.length, 1);
      expect(sessions.first.id, 'persist-1');
      expect(sessions.first.creditedDay, DateTime(2026, 12, 20));

      final journal = await reopened.readTimerJournal();
      expect(journal, isNotNull);
      expect(journal!.timerId, 't-persist');
      expect(journal.generation, 3);
      expect(journal.category, TimerCategory.screenBreak);
    });

    test('uses indexed query plan for daily and seven-day queries', () async {
      final adapter = await SqliteStorageAdapter.open(databasePath: dbPath('idx.db'));
      addTearDown(adapter.close);

      expect(adapter.schemaVersion, SqliteStorageAdapter.currentSchemaVersion);

      final plan = adapter.database.query(
        'EXPLAIN QUERY PLAN '
        'SELECT credited_day, category, COUNT(*) AS cnt FROM sessions '
        'WHERE credited_day >= ? AND credited_day <= ? '
        'GROUP BY credited_day, category;',
        ['2026-12-14', '2026-12-20'],
      );
      final details = plan.map((r) => r['detail'] as String).join(' ');
      expect(details, contains('idx_sessions_credited_day_category'));
    });

    test('rolls back SQLite transaction on mid-flight error', () async {
      final adapter = await SqliteStorageAdapter.open(
        databasePath: dbPath('rollback.db'),
      );
      addTearDown(adapter.close);

      await adapter.recordCompletedSession(
        SessionRecord(
          id: 'before-err',
          category: TimerCategory.work,
          completedAtUtc: DateTime.utc(2026, 12, 20, 10, 0),
          creditedDay: DateTime(2026, 12, 20),
        ),
      );

      expect(
        () => adapter.database.inTransaction(() {
          adapter.database.query(
            'INSERT INTO sessions (id, category, completed_at_utc, credited_day) '
            'VALUES (?, ?, ?, ?);',
            ['should-rollback', 'study', 1000, '2026-12-20'],
          );
          throw StateError('Simulated failure');
        }),
        throwsStateError,
      );

      final sessions = await adapter.readSessions();
      expect(sessions.map((s) => s.id).toList(), ['before-err']);
    });
  });

  group('Portable file port', () {
    test('NativePortableFilePort writes sanitized JSON and invokes share/pick channel', () async {
      const channel = MethodChannel('composite_pomodoro/portable_file_test');
      String? sharedPath;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            if (call.method == 'shareFile') {
              final args = call.arguments as Map<Object?, Object?>;
              sharedPath = args['path'] as String?;
              return true;
            }
            if (call.method == 'pickJsonFile') {
              return sharedPath;
            }
            return null;
          });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
      });

      final port = NativePortableFilePort(
        exportDirectory: tempDir,
        channel: channel,
      );
      final exportResult = await port.shareOrDownloadJson(
        filename: '../unsafe/backup 2026.json',
        jsonContent: '{"ok":true}',
      );

      expect(exportResult.sharedOrDownloaded, isTrue);
      expect(exportResult.filename, 'backup_2026.json');
      expect(exportResult.savedPath, isNotNull);
      expect(File(exportResult.savedPath!).existsSync(), isTrue);

      final picked = await port.pickJsonFile();
      expect(picked, '{"ok":true}');
    });

    test('MemoryPortableFilePort records exported JSON and returns picked JSON', () async {
      final port = MemoryPortableFilePort(pendingImportJson: '{"v":1}');
      final res = await port.shareOrDownloadJson(
        filename: 'backup.json',
        jsonContent: '{"hello":"world"}',
      );
      expect(res.sharedOrDownloaded, isTrue);
      expect(port.exportedFiles.single.filename, 'backup.json');
      expect(await port.pickJsonFile(), '{"v":1}');
    });
  });
}
