import 'package:composite_pomodoro/app.dart';
import 'package:composite_pomodoro/screens/downloads_dialog.dart';
import 'package:composite_pomodoro/screens/timers_screen.dart';
import 'package:composite_pomodoro/widgets/timer_lane_card.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('CompositePomodoroApp smoke tests', () {
    testWidgets(
      'launches cleanly on narrow screen and navigates Timers, History, Settings',
      (tester) async {
        tester.view.physicalSize = const Size(400, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(const CompositePomodoroApp());
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('app_navigation_bar')), findsOneWidget);
        expect(find.byKey(const Key('app_navigation_rail')), findsNothing);
        expect(find.byKey(const Key('lane_card_work')), findsOneWidget);
        expect(find.byKey(const Key('lane_card_study')), findsOneWidget);
        expect(find.byKey(const Key('lane_card_screenBreak')), findsOneWidget);

        // Navigate to History.
        await tester.tap(find.text('History'));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('history_screen_view')), findsOneWidget);

        // Navigate to Settings.
        await tester.tap(find.text('Settings'));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('settings_screen_view')), findsOneWidget);

        // Navigate back to Timers.
        await tester.tap(find.text('Timers'));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('lane_card_work')), findsOneWidget);
      },
    );

    testWidgets(
      'uses NavigationRail on wide desktop/web screens and navigates tabs',
      (tester) async {
        tester.view.physicalSize = const Size(1100, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(const CompositePomodoroApp());
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('app_navigation_rail')), findsOneWidget);
        expect(find.byKey(const Key('app_navigation_bar')), findsNothing);

        await tester.tap(find.text('History'));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('history_screen_view')), findsOneWidget);

        await tester.tap(find.text('Settings'));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('settings_screen_view')), findsOneWidget);
      },
    );

    testWidgets(
      'opens Downloads dialog from app bar and lists Android APK and Desktop builds',
      (tester) async {
        await tester.pumpWidget(const CompositePomodoroApp());
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('appbar_downloads_button')));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('downloads_dialog')), findsOneWidget);
        expect(
          find.text('downloads/composite-pomodoro-timer-android.apk'),
          findsOneWidget,
        );
        expect(find.byKey(const Key('download_android_apk')), findsOneWidget);
        expect(find.byKey(const Key('download_linux')), findsOneWidget);
        expect(find.byKey(const Key('download_windows')), findsOneWidget);
        expect(find.byKey(const Key('download_macos')), findsOneWidget);

        // Close dialog.
        await tester.tap(find.byKey(const Key('downloads_close_button')));
        await tester.pumpAndSettle();
        expect(find.byType(DownloadsDialog), findsNothing);
      },
    );

    testWidgets(
      'reconciles on app resume and presents CompletionAlarmSheet for ringing timer',
      (tester) async {
        final notifier = ValueNotifier<int>(0);
        addTearDown(notifier.dispose);

        var lanes = const [
          TimerLaneViewModel(
            id: 'work',
            title: 'Work Pomodoro',
            subtitle: '25 min focus · 5 min break',
            phaseLabel: 'Focus',
            status: TimerLaneStatus.running,
            remaining: Duration(seconds: 10),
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
        ];

        var resumeCalls = 0;
        final binding = TimersScreenBinding(
          listenable: notifier,
          readLanes: () => lanes,
          onStart: (_) {},
          onPause: (_) {},
          onResume: (_) {},
          onReset: (_) {},
          onSkip: (_) {},
          onDismissAlarm: (id) {
            lanes = lanes
                .map((l) => l.id == id
                    ? l.copyWith(
                        status: TimerLaneStatus.idle,
                        remaining: const Duration(minutes: 25),
                      )
                    : l)
                .toList(growable: false);
            notifier.value++;
          },
        );

        await tester.pumpWidget(
          CompositePomodoroApp(
            timersBinding: binding,
            onResumeReconcile: () {
              resumeCalls++;
              lanes = lanes
                  .map((l) => l.id == 'work'
                      ? l.copyWith(
                          status: TimerLaneStatus.ringing,
                          remaining: Duration.zero,
                          completedToday: 3,
                        )
                      : l)
                  .toList(growable: false);
              notifier.value++;
            },
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('completion_alarm_sheet')), findsNothing);

        // Simulate app lifecycle resume.
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        tester.binding
            .handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        expect(resumeCalls, 1);
        expect(find.byKey(const Key('completion_alarm_sheet')), findsOneWidget);
        expect(find.byKey(const Key('dismiss_bell_button')), findsOneWidget);

        // Dismiss the alarm sheet.
        await tester.tap(find.byKey(const Key('dismiss_bell_button')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('completion_alarm_sheet')), findsNothing);
      },
    );
  });
}
