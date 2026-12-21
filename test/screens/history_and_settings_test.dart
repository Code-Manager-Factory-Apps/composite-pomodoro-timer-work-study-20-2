import 'dart:convert';

import 'package:composite_pomodoro/screens/history_screen.dart';
import 'package:composite_pomodoro/screens/settings_screen.dart';
import 'package:composite_pomodoro/theme/app_theme.dart';
import 'package:composite_pomodoro/widgets/weekly_activity_chart.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'history shows category daily counts, week chart and chronological day groups',
    (tester) async {
      final now = DateTime.now();
      final sessions = [
        HistorySession(
          category: HistoryCategory.study,
          completedAt: now.subtract(const Duration(minutes: 7)),
        ),
        HistorySession(
          category: HistoryCategory.screenBreak,
          completedAt: now.subtract(const Duration(minutes: 10)),
        ),
        HistorySession(
          category: HistoryCategory.work,
          completedAt: now.subtract(const Duration(minutes: 20)),
        ),
        HistorySession(
          category: HistoryCategory.work,
          completedAt: now.subtract(const Duration(days: 1)),
        ),
      ];
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: HistoryScreen(
            sessions: sessions,
            workTarget: 8,
            studyTarget: 5,
          ),
        ),
      );
      expect(find.text('1 / 8'), findsOneWidget);
      expect(find.text('1 / 5'), findsOneWidget);
      expect(find.text('1 completed'), findsOneWidget);
      expect(find.byType(WeeklyActivityChart), findsOneWidget);
      expect(find.text('SESSION LOG'), findsOneWidget);
      expect(find.text('Study Pomodoro'), findsOneWidget);
      expect(find.text('Work Pomodoro'), findsOneWidget);
      expect(find.text('Screen-break'), findsNWidgets(3));
    },
  );

  testWidgets('settings persist adjustments and export/import JSON backup', (
    tester,
  ) async {
    var value = const PomodoroSettingsValue();
    final notifier = ValueNotifier<int>(0);
    var saves = 0;
    String? imported;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: SettingsScreen(
          binding: SettingsScreenBinding(
            listenable: notifier,
            readSettings: () => value,
            saveSettings: (next) async {
              value = next;
              saves++;
              notifier.value++;
            },
            exportBackup: () async =>
                jsonEncode({'schemaVersion': 1, 'settings': value.toJson()}),
            importBackup: (json) async {
              imported = json;
              value = PomodoroSettingsValue.fromJson(jsonDecode(json));
              notifier.value++;
            },
          ),
        ),
      ),
    );
    await tester.tap(find.byTooltip('Increase Focus duration'));
    await tester.pumpAndSettle();
    expect(value.focusMinutes, 26);
    expect(saves, 1);
    await tester.scrollUntilVisible(find.text('Export JSON backup'), 420);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Export JSON backup'));
    await tester.pumpAndSettle();
    expect(find.textContaining('schemaVersion'), findsOneWidget);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Import JSON backup'), 420);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Import JSON backup'));
    await tester.pumpAndSettle();
    final json = jsonEncode({
      'schemaVersion': 1,
      'settings': const PomodoroSettingsValue(focusMinutes: 32).toJson(),
    });
    await tester.enterText(find.byType(TextField), json);
    await tester.tap(find.text('Import'));
    await tester.pumpAndSettle();
    expect(imported, json);
    expect(value.focusMinutes, 32);
    notifier.dispose();
  });

  test(
    'backup validation accepts settings and rejects out of range values',
    () {
      const source = PomodoroSettingsValue(
        focusMinutes: 40,
        themeMode: PomodoroThemeMode.dark,
      );
      final restored = PomodoroSettingsValue.fromJson({
        'schemaVersion': 1,
        'settings': source.toJson(),
      });
      expect(restored.focusMinutes, 40);
      expect(restored.themeMode, PomodoroThemeMode.dark);
      expect(
        () => PomodoroSettingsValue.fromJson({
          'schemaVersion': 1,
          'settings': {'focusMinutes': 900, 'themeMode': 'system'},
        }),
        throwsFormatException,
      );
    },
  );

  test(
    'settings import accepts the storage export schema and rejects versions',
    () {
      final restored = PomodoroSettingsValue.fromJson({
        'schemaVersion': 1,
        'settings': {
          'focusDurationMs': 25 * 60000,
          'shortBreakDurationMs': 5 * 60000,
          'longBreakDurationMs': 15 * 60000,
          'pomodorosPerLongBreak': 4,
          'workDailyTarget': 7,
          'studyDailyTarget': 8,
          'screenBreakDurationMs': 20 * 60000,
        },
        'timerSlots': [],
        'sessions': [],
      });
      expect(restored.focusMinutes, 25);
      expect(restored.workDailyTarget, 7);
      expect(restored.studyDailyTarget, 8);
      expect(
        () => PomodoroSettingsValue.fromJson({
          'schemaVersion': 99,
          'settings': const PomodoroSettingsValue().toJson(),
        }),
        throwsA(
          isA<FormatException>().having(
            (error) => error.message,
            'message',
            contains('Unsupported backup version'),
          ),
        ),
      );
    },
  );
}
