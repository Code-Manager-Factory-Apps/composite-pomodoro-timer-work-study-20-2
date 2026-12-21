import 'package:composite_pomodoro/screens/timers_screen.dart';
import 'package:composite_pomodoro/theme/app_theme.dart';
import 'package:composite_pomodoro/widgets/timer_lane_card.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget _wrapScreen(Widget child) {
  return MaterialApp(
    theme: AppTheme.light,
    home: Scaffold(body: child),
  );
}

void main() {
  group('TimersScreen', () {
    testWidgets(
      'displays all three start areas and X/6 targets on Work & Study only',
      (tester) async {
        await tester.pumpWidget(
          _wrapScreen(
            const TimersScreen(
              initialLanes: [
                TimerLaneViewModel(
                  id: 'work',
                  title: 'Work Pomodoro',
                  subtitle: '25 min focus · 5 min break',
                  phaseLabel: 'Focus',
                  status: TimerLaneStatus.idle,
                  remaining: Duration(minutes: 25),
                  total: Duration(minutes: 25),
                  completedToday: 3,
                  dailyTarget: 6,
                  breakCtaLabel: 'Start 5m Short Break',
                ),
                TimerLaneViewModel(
                  id: 'study',
                  title: 'Study Pomodoro',
                  subtitle: '25 min focus · 5 min break',
                  phaseLabel: 'Focus',
                  status: TimerLaneStatus.idle,
                  remaining: Duration(minutes: 25),
                  total: Duration(minutes: 25),
                  completedToday: 1,
                  dailyTarget: 6,
                  breakCtaLabel: 'Start 5m Short Break',
                ),
                TimerLaneViewModel(
                  id: 'screenBreak',
                  title: 'Screen-break 20-20-20',
                  subtitle: '20 min screen time · Eye-care reminder',
                  phaseLabel: 'Screen Time',
                  status: TimerLaneStatus.idle,
                  remaining: Duration(minutes: 20),
                  total: Duration(minutes: 20),
                  completedToday: 4,
                  dailyTarget: null,
                  isScreenBreak: true,
                ),
              ],
            ),
          ),
        );

        expect(find.byKey(const Key('lane_card_work')), findsOneWidget);
        expect(find.byKey(const Key('lane_card_study')), findsOneWidget);
        expect(find.byKey(const Key('lane_card_screenBreak')), findsOneWidget);

        expect(find.text('Work Pomodoro'), findsWidgets);
        expect(find.text('Study Pomodoro'), findsWidgets);
        expect(find.text('Screen-break 20-20-20'), findsWidgets);

        expect(find.byKey(const Key('lane_target_work')), findsOneWidget);
        expect(find.text('3/6'), findsOneWidget);
        expect(find.byKey(const Key('lane_target_study')), findsOneWidget);
        expect(find.text('1/6'), findsOneWidget);

        expect(find.byKey(const Key('lane_target_screenBreak')), findsNothing);
        expect(find.text('4/6'), findsNothing);
      },
    );

    testWidgets(
      'starts timers independently, supports pause/resume, and shows concurrent chips',
      (tester) async {
        await tester.pumpWidget(_wrapScreen(const TimersScreen()));

        // Hero starts focused on Work Pomodoro at 25:00.
        expect(find.byKey(const Key('hero_countdown_text')), findsOneWidget);
        expect(find.text('25:00'), findsOneWidget);

        // Start Work Pomodoro.
        await tester.ensureVisible(find.byKey(const Key('lane_action_work')));
        await tester.tap(find.byKey(const Key('lane_action_work')));
        await tester.pump();

        expect(
          find.descendant(
            of: find.byKey(const Key('lane_action_work')),
            matching: find.text('Pause'),
          ),
          findsOneWidget,
        );

        // Advance 2 seconds.
        await tester.pump(const Duration(seconds: 2));
        expect(find.text('24:58'), findsOneWidget);

        // Start Screen-break concurrently (focuses Screen-break; Work becomes concurrent chip).
        await tester
            .ensureVisible(find.byKey(const Key('lane_action_screenBreak')));
        await tester.tap(find.byKey(const Key('lane_action_screenBreak')));
        await tester.pump();

        expect(find.text('20:00'), findsOneWidget);
        expect(find.byKey(const Key('concurrent_chip_work')), findsOneWidget);

        // Tap Work concurrent chip to focus Work again, then Pause and Resume.
        await tester.ensureVisible(find.byKey(const Key('concurrent_chip_work')));
        await tester.tap(find.byKey(const Key('concurrent_chip_work')));
        await tester.pump();

        expect(
          find.byKey(const Key('concurrent_chip_screenBreak')),
          findsOneWidget,
        );

        await tester.ensureVisible(find.byKey(const Key('lane_action_work')));
        await tester.tap(find.byKey(const Key('lane_action_work')));
        await tester.pump();

        expect(
          find.descendant(
            of: find.byKey(const Key('lane_action_work')),
            matching: find.text('Resume'),
          ),
          findsOneWidget,
        );

        await tester.tap(find.byKey(const Key('lane_action_work')));
        await tester.pump();

        expect(
          find.descendant(
            of: find.byKey(const Key('lane_action_work')),
            matching: find.text('Pause'),
          ),
          findsOneWidget,
        );

        // Quiet Reset returns Work to 25:00 idle.
        await tester.ensureVisible(find.byKey(const Key('hero_reset_button')));
        await tester.tap(find.byKey(const Key('hero_reset_button')));
        await tester.pump();
        expect(find.text('25:00'), findsOneWidget);
      },
    );

    testWidgets(
      'completion sheet renders 20-20-20 guidance, optional 20s rest countdown, and dismisses alarm',
      (tester) async {
        await tester.pumpWidget(
          _wrapScreen(
            const TimersScreen(
              initialFocusedLaneId: 'screenBreak',
              initialLanes: [
                TimerLaneViewModel(
                  id: 'work',
                  title: 'Work Pomodoro',
                  subtitle: '25 min focus · 5 min break',
                  phaseLabel: 'Focus',
                  status: TimerLaneStatus.idle,
                  remaining: Duration(minutes: 25),
                  total: Duration(minutes: 25),
                  completedToday: 0,
                  dailyTarget: 6,
                  breakCtaLabel: 'Start 5m Short Break',
                ),
                TimerLaneViewModel(
                  id: 'study',
                  title: 'Study Pomodoro',
                  subtitle: '25 min focus · 5 min break',
                  phaseLabel: 'Focus',
                  status: TimerLaneStatus.idle,
                  remaining: Duration(minutes: 25),
                  total: Duration(minutes: 25),
                  completedToday: 0,
                  dailyTarget: 6,
                  breakCtaLabel: 'Start 5m Short Break',
                ),
                TimerLaneViewModel(
                  id: 'screenBreak',
                  title: 'Screen-break 20-20-20',
                  subtitle: '20 min screen time · Eye-care reminder',
                  phaseLabel: 'Screen Time',
                  status: TimerLaneStatus.running,
                  remaining: Duration(seconds: 1),
                  total: Duration(minutes: 20),
                  completedToday: 0,
                  dailyTarget: null,
                  isScreenBreak: true,
                ),
              ],
            ),
          ),
        );

        // Tick 1 second to complete the Screen-break timer.
        await tester.pump(const Duration(seconds: 1));
        await tester.pump(const Duration(milliseconds: 250));

        expect(find.byKey(const Key('completion_alarm_sheet')), findsOneWidget);
        expect(
          find.text('Look 20 feet / ~6 metres away for 20 seconds'),
          findsOneWidget,
        );
        expect(find.byKey(const Key('dismiss_bell_button')), findsOneWidget);

        // Start optional 20-second eye rest countdown.
        await tester.tap(find.byKey(const Key('start_eye_rest_button')));
        await tester.pump();
        expect(find.text('00:20'), findsOneWidget);

        await tester.pump(const Duration(seconds: 2));
        expect(find.text('00:18'), findsOneWidget);

        // Dismiss the alarm bell.
        await tester.tap(find.byKey(const Key('dismiss_bell_button')));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('completion_alarm_sheet')), findsNothing);
        expect(find.text('20:00'), findsOneWidget);
      },
    );

    testWidgets(
      'completion sheet for Work Pomodoro offers break launch CTA',
      (tester) async {
        await tester.pumpWidget(
          _wrapScreen(
            const TimersScreen(
              initialFocusedLaneId: 'work',
              initialLanes: [
                TimerLaneViewModel(
                  id: 'work',
                  title: 'Work Pomodoro',
                  subtitle: '25 min focus · 5 min break',
                  phaseLabel: 'Focus',
                  status: TimerLaneStatus.running,
                  remaining: Duration(seconds: 1),
                  total: Duration(minutes: 25),
                  completedToday: 2,
                  dailyTarget: 6,
                  breakCtaLabel: 'Start 5m Short Break',
                ),
                TimerLaneViewModel(
                  id: 'study',
                  title: 'Study Pomodoro',
                  subtitle: '25 min focus · 5 min break',
                  phaseLabel: 'Focus',
                  status: TimerLaneStatus.idle,
                  remaining: Duration(minutes: 25),
                  total: Duration(minutes: 25),
                  completedToday: 0,
                  dailyTarget: 6,
                  breakCtaLabel: 'Start 5m Short Break',
                ),
                TimerLaneViewModel(
                  id: 'screenBreak',
                  title: 'Screen-break 20-20-20',
                  subtitle: '20 min screen time · Eye-care reminder',
                  phaseLabel: 'Screen Time',
                  status: TimerLaneStatus.idle,
                  remaining: Duration(minutes: 20),
                  total: Duration(minutes: 20),
                  completedToday: 0,
                  dailyTarget: null,
                  isScreenBreak: true,
                ),
              ],
            ),
          ),
        );

        await tester.pump(const Duration(seconds: 1));
        await tester.pump(const Duration(milliseconds: 250));

        expect(find.byKey(const Key('completion_alarm_sheet')), findsOneWidget);
        expect(find.text('Start 5m Short Break'), findsOneWidget);
        expect(find.text('3/6'), findsOneWidget);

        await tester.tap(find.byKey(const Key('start_break_cta_button')));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('completion_alarm_sheet')), findsNothing);
        expect(find.text('05:00'), findsOneWidget);
      },
    );

    testWidgets(
      'TimersScreen break-end completion sheet shows Start next focus and never offers another break',
      (tester) async {
        final notifier = ValueNotifier<int>(0);
        addTearDown(notifier.dispose);
        var startBreakCalls = 0;
        var startNextFocusCalls = 0;

        var lanes = const [
          TimerLaneViewModel(
            id: 'work',
            title: 'Work Pomodoro',
            subtitle: '25 min focus · 5 min break',
            phaseLabel: 'Short Break',
            status: TimerLaneStatus.ringing,
            remaining: Duration.zero,
            total: Duration(minutes: 5),
            completedToday: 1,
            dailyTarget: 6,
            breakCtaLabel: 'Start next focus',
          ),
        ];

        final binding = TimersScreenBinding(
          listenable: notifier,
          readLanes: () => lanes,
          onStart: (_) {},
          onPause: (_) {},
          onResume: (_) {},
          onReset: (_) {},
          onSkip: (_) {},
          onDismissAlarm: (_) {},
          onStartBreak: (_) => startBreakCalls++,
          onStartNextFocus: (id) {
            startNextFocusCalls++;
            lanes = [
              lanes.first.copyWith(
                status: TimerLaneStatus.running,
                phaseLabel: 'Focus',
                remaining: const Duration(minutes: 25),
                total: const Duration(minutes: 25),
              ),
            ];
            notifier.value++;
          },
        );

        await tester.pumpWidget(_wrapScreen(TimersScreen(binding: binding)));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));

        expect(find.byKey(const Key('completion_alarm_sheet')), findsOneWidget);
        expect(find.text('Short Break finished · Alarm ringing'), findsOneWidget);
        expect(find.text('Start next focus'), findsOneWidget);
        expect(find.byKey(const Key('start_next_focus_cta_button')), findsOneWidget);
        expect(find.byKey(const Key('start_break_cta_button')), findsNothing);
        expect(find.text('Start 5m Short Break'), findsNothing);

        await tester.tap(find.byKey(const Key('start_next_focus_cta_button')));
        await tester.pumpAndSettle();

        expect(startNextFocusCalls, 1);
        expect(startBreakCalls, 0);
        expect(find.byKey(const Key('completion_alarm_sheet')), findsNothing);
        expect(find.text('25:00'), findsOneWidget);
      },
    );
  });
}
