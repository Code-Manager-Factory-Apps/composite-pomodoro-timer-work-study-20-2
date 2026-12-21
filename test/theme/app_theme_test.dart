import 'package:composite_pomodoro/screens/timers_screen.dart';
import 'package:composite_pomodoro/theme/app_theme.dart';
import 'package:composite_pomodoro/widgets/timer_lane_card.dart';
import 'package:composite_pomodoro/widgets/timer_ring_display.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('AppTheme accent color scheme', () {
    test('uses blue for Work, green for Study, and orange/red for Screen-break', () {
      for (final palette in [PomodoroPalette.dark, PomodoroPalette.light]) {
        expect(palette.workAccent, const Color(0xFF3D5A80));
        expect(palette.studyAccent, const Color(0xFF2F6F5E));
        expect(palette.screenBreakAccent, const Color(0xFFC85A32));

        // Verify hue families: Work is blue-dominant, Study is green-dominant,
        // Screen-break is red/orange-dominant.
        expect(palette.workAccent.b, greaterThan(palette.workAccent.r));
        expect(palette.studyAccent.g, greaterThan(palette.studyAccent.r));
        expect(palette.studyAccent.g, greaterThan(palette.studyAccent.b));
        expect(
          palette.screenBreakAccent.r,
          greaterThan(palette.screenBreakAccent.b),
        );
        expect(
          palette.screenBreakAccent.r,
          greaterThan(palette.screenBreakAccent.g),
        );
      }

      expect(AppTheme.workAccent, PomodoroPalette.dark.workAccent);
      expect(AppTheme.studyAccent, PomodoroPalette.dark.studyAccent);
      expect(
        AppTheme.screenBreakAccent,
        PomodoroPalette.dark.screenBreakAccent,
      );
    });

    testWidgets('TimersScreen in dark theme wires Work=blue, Study=green, Screen-break=orange', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          themeMode: ThemeMode.dark,
          home: const Scaffold(body: TimersScreen()),
        ),
      );
      await tester.pumpAndSettle();

      final workCard = tester.widget<TimerLaneCard>(
        find.ancestor(
          of: find.byKey(const Key('lane_card_work')),
          matching: find.byType(TimerLaneCard),
        ),
      );
      final studyCard = tester.widget<TimerLaneCard>(
        find.ancestor(
          of: find.byKey(const Key('lane_card_study')),
          matching: find.byType(TimerLaneCard),
        ),
      );
      final screenBreakCard = tester.widget<TimerLaneCard>(
        find.ancestor(
          of: find.byKey(const Key('lane_card_screenBreak')),
          matching: find.byType(TimerLaneCard),
        ),
      );
      final ringDisplay = tester.widget<TimerRingDisplay>(
        find.byType(TimerRingDisplay),
      );

      expect(workCard.accentColor, PomodoroPalette.dark.workAccent);
      expect(studyCard.accentColor, PomodoroPalette.dark.studyAccent);
      expect(
        screenBreakCard.accentColor,
        PomodoroPalette.dark.screenBreakAccent,
      );
      expect(ringDisplay.accentColor, PomodoroPalette.dark.workAccent);
    });
  });
}
