import 'package:flutter_test/flutter_test.dart';
import 'package:composite_pomodoro_timer/timer/engine.dart';
import 'package:composite_pomodoro_timer/timer/models.dart';
import 'package:composite_pomodoro_timer/timer/ports.dart';

class FakeClock implements TimerClock {
  FakeClock(this.currentUtc, {DateTime Function(DateTime)? localize})
    : _localize = localize ?? ((value) => value);

  DateTime currentUtc;
  final DateTime Function(DateTime) _localize;

  @override
  DateTime nowUtc() => currentUtc;

  @override
  DateTime toLocal(DateTime utc) => _localize(utc.toUtc());

  void elapse(Duration duration) => currentUtc = currentUtc.add(duration);
}

void main() {
  late FakeClock clock;
  late int id;

  TimerEngine create({Map<TimerCategory, int> completed = const {}}) =>
      TimerEngine(
        settings: const TimerSettings(),
        clock: clock,
        completedFocus: completed,
        createTimerId: () => 't${++id}',
      );

  setUp(() {
    clock = FakeClock(DateTime.utc(2026, 12, 20, 10));
    id = 0;
  });

  test(
    'defaults are 25 minute focus, 5 minute short and 15 minute long',
    () async {
      const settings = TimerSettings();
      expect(settings.focusDuration, const Duration(minutes: 25));
      expect(settings.shortBreakDuration, const Duration(minutes: 5));
      expect(settings.longBreakDuration, const Duration(minutes: 15));

      final engine = create();
      await engine.startFocus(TimerCategory.work);
      expect(
        engine.value.deadlineUtc,
        clock.currentUtc.add(const Duration(minutes: 25)),
      );
      engine.dispose();
    },
  );

  test(
    'long break is offered every fourth focus separately per category',
    () async {
      final engine = create(
        completed: {TimerCategory.work: 3, TimerCategory.study: 4},
      );
      expect(
        engine.breakOfferFor(TimerCategory.work)?.phase,
        TimerPhase.shortBreak,
      );
      expect(
        engine.breakOfferFor(TimerCategory.study)?.phase,
        TimerPhase.longBreak,
      );
      await engine.startBreak(TimerCategory.study);
      expect(engine.value.phase, TimerPhase.longBreak);
      expect(engine.value.remaining, const Duration(minutes: 15));
      expect(engine.progress.study, 4);
      clock.elapse(const Duration(minutes: 15));
      await engine.reconcile();
      expect(engine.progress.study, 4, reason: 'breaks never count as focus');
      expect(engine.breakOfferFor(TimerCategory.study), isNull);
      engine.dispose();
    },
  );

  test(
    'screen break is fixed at twenty minutes and credits its deadline day',
    () async {
      final engine = create();
      await engine.startScreenBreak();
      expect(engine.value.remaining, const Duration(minutes: 20));
      clock.elapse(const Duration(minutes: 20));
      await engine.reconcile();
      final receipt = engine.value.completionReceipt!;
      expect(receipt.category, TimerCategory.screenBreak);
      expect(receipt.phase, TimerPhase.screenTime);
      expect(receipt.creditedDay, DateTime.utc(2026, 12, 20));
      expect(engine.progress.work, 0);
      expect(engine.progress.study, 0);
      engine.dispose();
    },
  );

  test(
    'midnight and timezone conversion credit the local deadline day',
    () async {
      // Local time is UTC+6. Deadline occurs at 23:59 UTC, which is next day
      // locally; delayed delivery happens well after that date has changed.
      clock = FakeClock(
        DateTime.utc(2026, 12, 20, 23, 34),
        localize: (value) => value.add(const Duration(hours: 6)),
      );
      final engine = create();
      await engine.startFocus(TimerCategory.work);
      clock.currentUtc = DateTime.utc(2026, 12, 22, 8);
      await engine.reconcile();
      expect(engine.value.status, TimerStatus.finished);
      expect(
        engine.value.completionReceipt!.completedAtUtc,
        DateTime.utc(2026, 12, 20, 23, 59),
      );
      expect(
        engine.value.completionReceipt!.creditedDay,
        DateTime.utc(2026, 12, 21),
      );
      expect(engine.progress.work, 1);
      engine.dispose();
    },
  );

  test(
    'delayed reopen finishes once; stale and duplicate events are ignored',
    () async {
      final engine = create();
      await engine.startFocus(TimerCategory.work);
      final timerId = engine.value.timerId!;
      final generation = engine.value.generation;
      clock.elapse(const Duration(minutes: 25, seconds: 5));
      expect(
        engine.handleCompletion(timerId, generation - 1, clock.currentUtc),
        isFalse,
      );
      expect(
        engine.handleCompletion(timerId, generation, clock.currentUtc),
        isTrue,
      );
      expect(
        engine.handleCompletion(timerId, generation, clock.currentUtc),
        isFalse,
      );
      await engine.reconcile();
      expect(engine.pendingReceipts, hasLength(1));
      expect(engine.progress.work, 1);
      engine.dispose();
    },
  );

  test(
    'pause, resume and stale pre-pause alarm preserve remaining time',
    () async {
      final engine = create();
      await engine.startFocus(TimerCategory.study);
      final oldId = engine.value.timerId!;
      final oldGeneration = engine.value.generation;
      clock.elapse(const Duration(minutes: 7));
      await engine.pause();
      expect(engine.value.status, TimerStatus.paused);
      expect(engine.value.remaining, const Duration(minutes: 18));
      clock.elapse(const Duration(hours: 2));
      await engine.resume();
      expect(
        engine.value.deadlineUtc,
        clock.currentUtc.add(const Duration(minutes: 18)),
      );
      expect(
        engine.handleCompletion(
          oldId,
          oldGeneration,
          clock.currentUtc.add(const Duration(days: 1)),
        ),
        isFalse,
      );
      clock.elapse(const Duration(minutes: 18));
      await engine.reconcile();
      expect(engine.progress.study, 1);
      engine.dispose();
    },
  );

  test(
    'stop cancels completion and stale alarm cannot credit progress',
    () async {
      final engine = create();
      await engine.startFocus(TimerCategory.work);
      final timerId = engine.value.timerId!;
      final generation = engine.value.generation;
      await engine.stop();
      clock.elapse(const Duration(hours: 1));
      expect(
        engine.handleCompletion(timerId, generation, clock.currentUtc),
        isFalse,
      );
      await engine.reconcile();
      expect(engine.value.status, TimerStatus.stopped);
      expect(engine.progress.work, 0);
      expect(engine.pendingReceipts, isEmpty);
      engine.dispose();
    },
  );
}
