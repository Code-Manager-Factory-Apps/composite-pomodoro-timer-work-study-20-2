import 'dart:async';

import 'package:composite_pomodoro_timer/bootstrap/contracts.dart';
import 'package:composite_pomodoro_timer/features/history/history_screen.dart';
import 'package:composite_pomodoro_timer/features/history/history_summary.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('HistoryAggregator', () {
    test('builds 7 zero days when history is empty', () {
      final now = DateTime(2026, 12, 20, 14, 30);
      final summary = HistoryAggregator.summarize(const [], now: now);

      expect(summary.isEmpty, isTrue);
      expect(summary.today, DateTime(2026, 12, 20));
      expect(summary.lastSevenDays, hasLength(7));
      expect(summary.lastSevenDays.first.day, DateTime(2026, 12, 20));
      expect(summary.lastSevenDays.last.day, DateTime(2026, 12, 14));
      for (final day in summary.lastSevenDays) {
        expect(day.isZero, isTrue);
      }
      expect(summary.sevenDayTotals.total, 0);
    });

    test('aggregates all three categories and excludes sessions older than 7 days', () {
      final now = DateTime(2026, 12, 20, 18, 0);
      final sessions = [
        SessionRecord(
          id: 'w1',
          category: TimerCategory.work,
          completedAtUtc: DateTime.utc(2026, 12, 20, 9, 0),
          creditedDay: DateTime(2026, 12, 20),
        ),
        SessionRecord(
          id: 'w2',
          category: TimerCategory.work,
          completedAtUtc: DateTime.utc(2026, 12, 20, 11, 0),
          creditedDay: DateTime(2026, 12, 20),
        ),
        SessionRecord(
          id: 's1',
          category: TimerCategory.study,
          completedAtUtc: DateTime.utc(2026, 12, 18, 15, 0),
          creditedDay: DateTime(2026, 12, 18),
        ),
        SessionRecord(
          id: 'b1',
          category: TimerCategory.screenBreak,
          completedAtUtc: DateTime.utc(2026, 12, 14, 10, 0),
          creditedDay: DateTime(2026, 12, 14),
        ),
        SessionRecord(
          id: 'old',
          category: TimerCategory.work,
          completedAtUtc: DateTime.utc(2026, 12, 13, 10, 0),
          creditedDay: DateTime(2026, 12, 13),
        ),
      ];

      final summary = HistoryAggregator.summarize(sessions, now: now);

      expect(summary.todayCounts.work, 2);
      expect(summary.todayCounts.study, 0);
      expect(summary.todayCounts.screenBreak, 0);
      expect(summary.sevenDayTotals.work, 2);
      expect(summary.sevenDayTotals.study, 1);
      expect(summary.sevenDayTotals.screenBreak, 1);
      expect(summary.lastSevenDays[1].isZero, isTrue); // 2026-12-19 zero day
      expect(summary.lastSevenDays[2].study, 1); // 2026-12-18
      expect(summary.lastSevenDays[6].screenBreak, 1); // 2026-12-14
      expect(summary.recentSessions.first.id, 'w2');
      expect(summary.recentSessions.last.id, 'old');
    });
  });

  group('HistoryScreen', () {
    testWidgets('shows accessible empty history state', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: HistoryScreen(
              sessions: Future.value(const []),
              settings: Future.value(const TimerSettings()),
              clock: () => DateTime(2026, 12, 20, 12, 0),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Your rhythm'), findsOneWidget);
      expect(
        find.text(
          'No completed sessions yet. Completed Work, Study, and Screen break sessions will appear here.',
        ),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel('Empty history: no completed sessions yet'),
        findsOneWidget,
      );
      expect(find.text('2026-12-14'), findsOneWidget);
      expect(find.text('2026-12-20'), findsOneWidget);
    });

    testWidgets('distinguishes load errors from empty history', (tester) async {
      final completer = Completer<List<SessionRecord>>();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: HistoryScreen(
              sessions: completer.future,
              settings: Future.value(const TimerSettings()),
              clock: () => DateTime(2026, 12, 20, 12, 0),
            ),
          ),
        ),
      );
      completer.completeError(Exception('disk error'));
      await tester.pumpAndSettle();

      expect(
        find.text('Could not load your saved history. Try reopening the app.'),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel('Empty history: no completed sessions yet'),
        findsNothing,
      );
    });

    testWidgets('shows today target progress and 7-day counts including zero days', (
      tester,
    ) async {
      final sessions = [
        SessionRecord(
          id: '1',
          category: TimerCategory.work,
          completedAtUtc: DateTime.utc(2026, 12, 20, 9, 0),
          creditedDay: DateTime(2026, 12, 20),
        ),
        SessionRecord(
          id: '2',
          category: TimerCategory.work,
          completedAtUtc: DateTime.utc(2026, 12, 20, 10, 0),
          creditedDay: DateTime(2026, 12, 20),
        ),
        SessionRecord(
          id: '3',
          category: TimerCategory.study,
          completedAtUtc: DateTime.utc(2026, 12, 20, 11, 0),
          creditedDay: DateTime(2026, 12, 20),
        ),
        SessionRecord(
          id: '4',
          category: TimerCategory.screenBreak,
          completedAtUtc: DateTime.utc(2026, 12, 18, 12, 0),
          creditedDay: DateTime(2026, 12, 18),
        ),
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: HistoryScreen(
              sessions: Future.value(sessions),
              settings: Future.value(
                const TimerSettings(workTarget: 6, studyTarget: 4),
              ),
              clock: () => DateTime(2026, 12, 20, 15, 0),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Work  2/6'), findsOneWidget);
      expect(find.text('Study  1/4'), findsOneWidget);
      expect(
        find.text('Screen breaks today: 0 (no daily target)'),
        findsOneWidget,
      );
      expect(
        find.text('Work 2  ·  Study 1  ·  Screen break 1'),
        findsOneWidget,
      );
      expect(find.text('Today'), findsOneWidget);
      expect(find.text('Yesterday'), findsOneWidget);
      expect(find.text('2026-12-19'), findsOneWidget);
      expect(find.text('2026-12-14'), findsOneWidget);
      expect(
        find.bySemanticsLabel('Work: 2 of 6 completed today'),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel(
          'Yesterday (2026-12-19): Work 0, Study 0, Screen break 0',
        ),
        findsOneWidget,
      );
    });
  });
}
