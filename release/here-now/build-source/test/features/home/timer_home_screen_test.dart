import 'package:composite_pomodoro_timer/bootstrap/contracts.dart';
import 'package:composite_pomodoro_timer/features/home/timer_home_screen.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _Timer implements TimerPort {
  final ValueNotifier<TimerSnapshot> state = ValueNotifier(
    const TimerSnapshot(
      category: TimerCategory.work,
      phase: TimerPhase.focus,
      status: TimerStatus.idle,
    ),
  );

  @override
  ValueListenable<TimerSnapshot> get snapshot => state;

  @override
  Future<void> start(TimerCategory category, TimerSettings settings) async {
    final screen = category == TimerCategory.screenBreak;
    state.value = TimerSnapshot(
      category: category,
      phase: screen ? TimerPhase.screenTime : TimerPhase.focus,
      status: TimerStatus.running,
      remaining: Duration(minutes: screen ? 20 : settings.focusMinutes),
    );
  }

  @override
  Future<void> pause() async => state.value = TimerSnapshot(
    category: state.value.category,
    phase: state.value.phase,
    status: TimerStatus.paused,
    remaining: state.value.remaining,
  );

  @override
  Future<void> resume() async => state.value = TimerSnapshot(
    category: state.value.category,
    phase: state.value.phase,
    status: TimerStatus.running,
    remaining: state.value.remaining,
  );

  @override
  Future<void> stop() async => state.value = TimerSnapshot(
    category: state.value.category,
    phase: state.value.phase,
    status: TimerStatus.idle,
  );

  @override
  Future<void> reconcile() async {}
}

void main() {
  testWidgets(
    'separate work, study, and screen break controls start expected timers',
    (tester) async {
      final timer = _Timer();
      await tester.pumpWidget(
        MaterialApp(
          home: TimerHomeScreen(
            timer: timer,
            settings: Future.value(const TimerSettings()),
            sessions: Future.value(const []),
            onCompletedOrStopped: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Start Work'), findsOneWidget);
      expect(find.text('Start Study'), findsOneWidget);
      expect(find.text('Start Screen break'), findsOneWidget);
      expect(find.text('20 minutes'), findsOneWidget);

      await tester.ensureVisible(find.text('Start Study'));
      await tester.tap(find.text('Start Study'));
      await tester.pumpAndSettle();
      expect(timer.snapshot.value.category, TimerCategory.study);
      expect(timer.snapshot.value.remaining, const Duration(minutes: 25));

      await tester.ensureVisible(find.text('Start Screen break'));
      await tester.tap(find.text('Start Screen break'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Replace timer'));
      await tester.pumpAndSettle();
      expect(timer.snapshot.value.category, TimerCategory.screenBreak);
      expect(timer.snapshot.value.remaining, const Duration(minutes: 20));
      expect(find.text('Work  0/6'), findsNothing);
      expect(find.textContaining('Screen break'), findsWidgets);
    },
  );

  testWidgets("shows today's completed focus sessions and Android readiness", (
    tester,
  ) async {
    final timer = _Timer();
    final today = DateTime.now();
    final sessions = [
      SessionRecord(
        id: 'a',
        category: TimerCategory.work,
        completedAtUtc: today.toUtc(),
        creditedDay: DateTime(today.year, today.month, today.day),
      ),
      SessionRecord(
        id: 'b',
        category: TimerCategory.work,
        completedAtUtc: today.toUtc(),
        creditedDay: DateTime(today.year, today.month, today.day),
      ),
      SessionRecord(
        id: 'c',
        category: TimerCategory.study,
        completedAtUtc: today.toUtc(),
        creditedDay: DateTime(today.year, today.month, today.day),
      ),
      SessionRecord(
        id: 'old',
        category: TimerCategory.study,
        completedAtUtc: today.toUtc(),
        creditedDay: DateTime(today.year, today.month, today.day - 1),
      ),
    ];
    await tester.pumpWidget(
      MaterialApp(
        home: TimerHomeScreen(
          timer: timer,
          settings: Future.value(const TimerSettings()),
          sessions: Future.value(sessions),
          showAndroidReadiness: true,
          onCompletedOrStopped: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('2/6'), findsOneWidget);
    expect(find.text('1/6'), findsOneWidget);
    expect(find.text('Keep your timer reliable on Android'), findsOneWidget);
    await tester.ensureVisible(find.text('Review setup'));
    await tester.tap(find.text('Review setup'));
    await tester.pumpAndSettle();
    expect(find.text('Android timer access'), findsOneWidget);
  });

  testWidgets('paused timer exposes resume, stopped timer returns to ready', (
    tester,
  ) async {
    final timer = _Timer();
    await tester.pumpWidget(
      MaterialApp(
        home: TimerHomeScreen(
          timer: timer,
          settings: Future.value(const TimerSettings()),
          sessions: Future.value(const []),
          onCompletedOrStopped: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Start Work'));
    await tester.tap(find.text('Start Work'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Pause'));
    await tester.tap(find.text('Pause'));
    await tester.pumpAndSettle();
    expect(find.text('Resume'), findsOneWidget);
    await tester.ensureVisible(find.text('Stop'));
    await tester.tap(find.text('Stop'));
    await tester.pumpAndSettle();
    expect(find.text('Ready when you are'), findsOneWidget);
  });
}
