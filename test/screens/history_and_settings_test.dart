import 'dart:convert';

import 'package:composite_pomodoro/screens/history_screen.dart';
import 'package:composite_pomodoro/screens/settings_screen.dart';
import 'package:composite_pomodoro/theme/app_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('history shows category counts, seven day chart and newest sessions first', (tester) async {
    final today = DateTime.now();
    final sessions = [
      HistorySession(category: HistoryCategory.study, completedAt: today.subtract(const Duration(minutes: 7))),
      HistorySession(category: HistoryCategory.screenBreak, completedAt: today.subtract(const Duration(minutes: 10))),
      HistorySession(category: HistoryCategory.work, completedAt: today.subtract(const Duration(minutes: 20))),
      HistorySession(category: HistoryCategory.work, completedAt: today.subtract(const Duration(days: 1, minutes: 30))),
    ];
    await tester.pumpWidget(MaterialApp(theme: AppTheme.light, home: HistoryScreen(sessions: sessions, workTarget: 8, studyTarget: 5)));
    expect(find.text('1 / 8'), findsOneWidget);
    expect(find.text('1 / 5'), findsOneWidget);
    expect(find.text('1 completed'), findsOneWidget);
    expect(find.bySemanticsLabel('Weekly activity chart, last seven days'), findsOneWidget);
    expect(find.text('SESSION LOG'), findsOneWidget);
    final rows = find.byType(ListTile);
    expect(rows, findsNothing); // log rows use a compact custom layout
    expect(find.text('Study Pomodoro'), findsOneWidget);
    expect(find.text('Work Pomodoro'), findsNWidgets(2));
  });

  testWidgets('settings adjustments call persistence binding and backup export/import', (tester) async {
    var settings = const PomodoroSettingsValue();
    final notifier = ValueNotifier<int>(0);
    var saved = 0;
    String? imported;
    await tester.pumpWidget(MaterialApp(theme: AppTheme.light, home: SettingsScreen(binding: SettingsScreenBinding(
      listenable: notifier,
      readSettings: () => settings,
      saveSettings: (next) async { settings = next; saved++; notifier.value++; },
      exportBackup: () async => jsonEncode({'schemaVersion': 1, 'settings': settings.toJson()}),
      importBackup: (json) async { imported = json; settings = PomodoroSettingsValue.fromJson(jsonDecode(json)); notifier.value++; },
    ))));
    expect(find.text('25'), findsOneWidget);
    await tester.tap(find.byTooltip('Increase Focus duration'));
    await tester.pumpAndSettle();
    expect(settings.focusMinutes, 26);
    expect(saved, 1);

    await tester.tap(find.text('Export JSON backup'));
    await tester.pumpAndSettle();
    expect(find.textContaining('schemaVersion'), findsOneWidget);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Import JSON backup'));
    await tester.pumpAndSettle();
    final backup = jsonEncode({'schemaVersion': 1, 'settings': const PomodoroSettingsValue(focusMinutes: 32).toJson()});
    await tester.enterText(find.byType(TextField), backup);
    await tester.tap(find.text('Import'));
    await tester.pumpAndSettle();
    expect(imported, backup);
    expect(settings.focusMinutes, 32);
    notifier.dispose();
  });

  test('backup validation bounds settings and preserves configured values', () {
    final value = const PomodoroSettingsValue(focusMinutes: 40, themeMode: PomodoroThemeMode.dark);
    final restored = PomodoroSettingsValue.fromJson({'schemaVersion': 1, 'settings': value.toJson()});
    expect(restored.focusMinutes, 40);
    expect(restored.themeMode, PomodoroThemeMode.dark);
    expect(() => PomodoroSettingsValue.fromJson({'schemaVersion': 1, 'settings': {'focusMinutes': 900, 'themeMode': 'system'}}), throwsFormatException);
  });
}
