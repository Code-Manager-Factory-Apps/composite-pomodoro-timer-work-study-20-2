import 'package:composite_pomodoro_timer/bootstrap/contracts.dart';
import 'package:composite_pomodoro_timer/bootstrap/dependencies.dart';
import 'package:composite_pomodoro_timer/features/settings/data_transfer.dart';
import 'package:composite_pomodoro_timer/features/settings/portable_data.dart';
import 'package:composite_pomodoro_timer/features/settings/settings_screen.dart';
import 'package:composite_pomodoro_timer/features/settings/settings_validation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('SettingsValidator', () {
    test('accepts whole numbers from 1 to 240', () {
      final result = SettingsValidator.validateAll(
        focus: '30',
        shortBreak: '10',
        longBreak: '20',
        workTarget: '8',
        studyTarget: '4',
      );
      expect(result, isA<SettingsValidationSuccess>());
      final settings = (result as SettingsValidationSuccess).settings;
      expect(settings.focusMinutes, 30);
      expect(settings.shortBreakMinutes, 10);
      expect(settings.longBreakMinutes, 20);
      expect(settings.workTarget, 8);
      expect(settings.studyTarget, 4);
    });

    test('rejects empty, non-numeric, zero, and out-of-range values', () {
      final result = SettingsValidator.validateAll(
        focus: '0',
        shortBreak: 'abc',
        longBreak: '241',
        workTarget: '',
        studyTarget: '-2',
      );
      expect(result, isA<SettingsValidationFailure>());
      final errors = (result as SettingsValidationFailure).fieldErrors;
      expect(errors.keys, containsAll(SettingsField.values));
    });
  });

  group('PortableDataCodec', () {
    test('round-trips settings and sessions and counts duplicates', () {
      final settings = const TimerSettings(
        focusMinutes: 40,
        shortBreakMinutes: 8,
        longBreakMinutes: 20,
        workTarget: 7,
        studyTarget: 5,
      );
      final sessions = [
        SessionRecord(
          id: 's-1',
          category: TimerCategory.work,
          completedAtUtc: DateTime.utc(2026, 12, 20, 10, 0),
          creditedDay: DateTime(2026, 12, 20),
        ),
        SessionRecord(
          id: 's-2',
          category: TimerCategory.screenBreak,
          completedAtUtc: DateTime.utc(2026, 12, 20, 10, 30),
          creditedDay: DateTime(2026, 12, 20),
        ),
      ];

      final encoded = PortableDataCodec.encode(
        settings,
        sessions,
        exportedAtUtc: DateTime.utc(2026, 12, 20, 12, 0),
      );
      final result = PortableDataCodec.decodeAndValidate(
        encoded,
        existingSessions: [sessions.first],
      );

      expect(result, isA<ImportValidationSuccess>());
      final preview = (result as ImportValidationSuccess).preview;
      expect(preview.settings.focusMinutes, 40);
      expect(preview.settings.workTarget, 7);
      expect(preview.totalSessionsCount, 2);
      expect(preview.newSessionsCount, 1);
      expect(preview.duplicateSessionsCount, 1);
    });

    test('rejects malformed JSON and unsupported schema versions', () {
      expect(
        PortableDataCodec.decodeAndValidate('{not json'),
        isA<ImportValidationFailure>(),
      );
      expect(
        PortableDataCodec.decodeAndValidate(
          '{"schemaVersion": 99, "settings": {}, "sessions": []}',
        ),
        isA<ImportValidationFailure>(),
      );
      expect(
        PortableDataCodec.decodeAndValidate('   '),
        isA<ImportValidationFailure>(),
      );
    });
  });

  group('SettingsScreen', () {
    testWidgets('edits, validates, and persists all settings for new timers', (
      tester,
    ) async {
      final storage = InMemoryStorageAdapter();
      var savedCount = 0;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SettingsScreen(
              storage: storage,
              settings: storage.readSettings(),
              onSaved: () => savedCount++,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextField, 'Focus length (minutes)'),
        '45',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Short break (minutes)'),
        '10',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Long break (minutes)'),
        '20',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Work target per day'),
        '8',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Study target per day'),
        '4',
      );

      await tester.tap(find.widgetWithText(FilledButton, 'Save settings'));
      await tester.pumpAndSettle();

      expect(savedCount, 1);
      final persisted = await storage.readSettings();
      expect(persisted.focusMinutes, 45);
      expect(persisted.shortBreakMinutes, 10);
      expect(persisted.longBreakMinutes, 20);
      expect(persisted.workTarget, 8);
      expect(persisted.studyTarget, 4);
      expect(
        find.text('Settings saved. Changes apply to newly started timers.'),
        findsWidgets,
      );

      // Verify newly started timer uses persisted settings.
      final timer = IdleTimerPort();
      await timer.start(TimerCategory.work, persisted);
      expect(timer.snapshot.value.remaining, const Duration(minutes: 45));
    });

    testWidgets('shows accessible validation errors and does not overwrite storage', (
      tester,
    ) async {
      final storage = InMemoryStorageAdapter(
        settings: const TimerSettings(focusMinutes: 25),
      );
      var savedCount = 0;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SettingsScreen(
              storage: storage,
              settings: storage.readSettings(),
              onSaved: () => savedCount++,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextField, 'Focus length (minutes)'),
        '0',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Save settings'));
      await tester.pumpAndSettle();

      expect(savedCount, 0);
      expect((await storage.readSettings()).focusMinutes, 25);
      expect(
        find.text('Enter a whole number from 1 to 240 for Focus length.'),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel(
          'Validation error: Enter a whole number from 1 to 240.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('exports data and shows accessible success message', (
      tester,
    ) async {
      final storage = InMemoryStorageAdapter(
        sessions: [
          SessionRecord(
            id: '1',
            category: TimerCategory.work,
            completedAtUtc: DateTime.utc(2026, 12, 20, 10, 0),
            creditedDay: DateTime(2026, 12, 20),
          ),
        ],
      );
      String? exportedJson;
      final transfer = StorageBackedDataTransfer(
        storage: storage,
        onExportJson: (json) async => exportedJson = json,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SettingsScreen(
              storage: storage,
              settings: storage.readSettings(),
              onSaved: () {},
              dataTransfer: transfer,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Export data'));
      await tester.tap(find.text('Export data'));
      await tester.pumpAndSettle();

      expect(exportedJson, isNotNull);
      expect(exportedJson, contains('"schemaVersion": 1'));
      expect(find.text('Exported 1 sessions and settings.'), findsWidgets);
    });

    testWidgets('shows accessible import validation error without writing', (
      tester,
    ) async {
      final storage = InMemoryStorageAdapter(
        settings: const TimerSettings(focusMinutes: 25),
      );
      final transfer = StorageBackedDataTransfer(
        storage: storage,
        onPickImportJson: () async => '{"schemaVersion": 99}',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SettingsScreen(
              storage: storage,
              settings: storage.readSettings(),
              onSaved: () {},
              dataTransfer: transfer,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Import data'));
      await tester.tap(find.text('Import data'));
      await tester.pumpAndSettle();

      expect(
        find.text('Import failed: Unsupported or missing backup schema version.'),
        findsWidgets,
      );
      expect((await storage.readSettings()).focusMinutes, 25);
    });

    testWidgets('shows import confirmation dialog and commits only on confirm', (
      tester,
    ) async {
      final storage = InMemoryStorageAdapter(
        settings: const TimerSettings(focusMinutes: 25),
      );
      final merged = <SessionRecord>[];
      var savedCount = 0;

      final payload = PortableDataCodec.encode(
        const TimerSettings(
          focusMinutes: 50,
          shortBreakMinutes: 10,
          longBreakMinutes: 30,
          workTarget: 9,
          studyTarget: 3,
        ),
        [
          SessionRecord(
            id: 'imp-1',
            category: TimerCategory.study,
            completedAtUtc: DateTime.utc(2026, 12, 20, 9, 0),
            creditedDay: DateTime(2026, 12, 20),
          ),
        ],
      );

      final transfer = StorageBackedDataTransfer(
        storage: storage,
        onPickImportJson: () async => payload,
        onMergeSessions: (sessions) async => merged.addAll(sessions),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SettingsScreen(
              storage: storage,
              settings: storage.readSettings(),
              onSaved: () => savedCount++,
              dataTransfer: transfer,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // First attempt: open dialog and cancel.
      await tester.ensureVisible(find.text('Import data'));
      await tester.tap(find.text('Import data'));
      await tester.pumpAndSettle();

      expect(find.text('Import confirmation'), findsOneWidget);
      expect(
        find.text('Sessions: 1 new to add (0 already saved).'),
        findsOneWidget,
      );
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect((await storage.readSettings()).focusMinutes, 25);
      expect(merged, isEmpty);
      expect(savedCount, 0);

      // Second attempt: confirm import.
      await tester.tap(find.text('Import data'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirm import'));
      await tester.pumpAndSettle();

      expect((await storage.readSettings()).focusMinutes, 50);
      expect(merged, hasLength(1));
      expect(savedCount, 1);
      expect(
        find.text('Imported 1 new sessions and updated settings.'),
        findsWidgets,
      );
    });
  });
}
