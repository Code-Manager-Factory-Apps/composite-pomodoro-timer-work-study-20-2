import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:composite_pomodoro/platform/platform_alarm_bridge.dart';
import 'package:composite_pomodoro/services/timer_controller.dart';

class FakeClock implements Clock {
  int now = 1000000;
  @override
  int nowEpochMs() => now;
  void advance(Duration d) => now += d.inMilliseconds;
}

class FakeBridge implements PlatformAlarmBridge {
  final StreamController<NativeTimerEvent> controller =
      StreamController.broadcast();
  final List<String> calls = [];
  Map<String, Object?> native = {};
  @override
  Stream<NativeTimerEvent> get events => controller.stream;
  @override
  Future<void> startTimer({
    required String id,
    required String title,
    required String body,
    required int endAtEpochMs,
    required bool isScreenBreak,
  }) async {
    calls.add('start:$id:$endAtEpochMs');
  }

  @override
  Future<void> pauseTimer({
    required String id,
    required int remainingMs,
  }) async {
    calls.add('pause:$id:$remainingMs');
  }

  @override
  Future<void> stopTimer({required String id}) async {
    calls.add('stop:$id');
  }

  @override
  Future<void> dismissAlarm({required String id}) async {
    calls.add('dismiss:$id');
  }

  @override
  Future<Map<String, Object?>> syncNativeState() async => native;
}

void main() {
  test(
    'wall clock deadline survives close and logs missed focus once',
    () async {
      final clock = FakeClock();
      final bridge = FakeBridge();
      final store = MemoryTimerPersistence();
      final first = TimerController(
        bridge: bridge,
        clock: clock,
        persistence: store,
        settings: const TimerSettings(focusDuration: Duration(seconds: 10)),
      );
      await first.initialize();
      await first.startWork();
      final deadline = first.stateFor(TimerKind.work).endAtEpochMs!;
      clock.advance(const Duration(seconds: 4));
      expect(first.remainingMs(TimerKind.work), 6000);
      first.dispose();
      clock.advance(const Duration(seconds: 7));
      final reopened = TimerController(
        bridge: bridge,
        clock: clock,
        persistence: store,
        settings: const TimerSettings(focusDuration: Duration(seconds: 10)),
      );
      await reopened.initialize();
      expect(deadline, lessThan(clock.now));
      expect(store.sessions.length, 1);
      await reopened.onAppResumed();
      await reopened.tick();
      expect(store.sessions.length, 1);
      expect(reopened.stateFor(TimerKind.work).phase, TimerPhase.focus);
      expect(reopened.stateFor(TimerKind.work).status, TimerStatus.ringing);
      expect(
        bridge.calls.where((call) => call.startsWith('start:work:')).length,
        1,
      );
      reopened.dispose();
    },
  );

  test(
    'focus completion rings before a user-started break for work and study',
    () async {
      final clock = FakeClock();
      final bridge = FakeBridge();
      final c = TimerController(
        bridge: bridge,
        clock: clock,
        settings: const TimerSettings(
          focusDuration: Duration(seconds: 1),
          shortBreakDuration: Duration(seconds: 1),
          longBreakDuration: Duration(seconds: 4),
        ),
      );
      await c.initialize();
      await c.startWork();
      await c.startStudy();
      for (var i = 1; i <= 4; i++) {
        clock.advance(const Duration(seconds: 1));
        await c.tick();
        expect(c.stateFor(TimerKind.work).status, TimerStatus.ringing);
        expect(c.stateFor(TimerKind.study).status, TimerStatus.ringing);
        expect(c.stateFor(TimerKind.work).phase, TimerPhase.focus);
        expect(c.stateFor(TimerKind.study).phase, TimerPhase.focus);
        expect(
          c.nextBreakPhase(TimerKind.work),
          i == 4 ? TimerPhase.longBreak : TimerPhase.shortBreak,
        );
        expect(
          c.nextBreakPhase(TimerKind.study),
          i == 4 ? TimerPhase.longBreak : TimerPhase.shortBreak,
        );
        await c.startBreak(TimerKind.work);
        await c.startBreak(TimerKind.study);
        expect(c.stateFor(TimerKind.work).status, TimerStatus.running);
        expect(
          c.stateFor(TimerKind.work).phase,
          i == 4 ? TimerPhase.longBreak : TimerPhase.shortBreak,
        );
        expect(
          c.stateFor(TimerKind.work).completedFocusInCycle,
          i == 4 ? 0 : i,
        );
        await c.stop(TimerKind.work);
        await c.stop(TimerKind.study);
        if (i < 4) {
          await c.startWork();
          await c.startStudy();
        }
      }
      c.dispose();
    },
  );

  test(
    'screen completion has no target and can begin 20 second eye rest',
    () async {
      final clock = FakeClock();
      final store = MemoryTimerPersistence();
      final c = TimerController(
        bridge: FakeBridge(),
        clock: clock,
        persistence: store,
        settings: const TimerSettings(
          screenBreakDuration: Duration(seconds: 3),
          eyeRestDuration: Duration(seconds: 20),
        ),
      );
      await c.initialize();
      await c.startScreenBreak();
      clock.advance(const Duration(seconds: 3));
      await c.tick();
      expect(c.stateFor(TimerKind.screenBreak).status, TimerStatus.ringing);
      expect(store.sessions.length, 1);
      await c.dismiss(TimerKind.screenBreak);
      expect(c.stateFor(TimerKind.screenBreak).phase, TimerPhase.eyeRest);
      expect(c.remainingMs(TimerKind.screenBreak), 20000);
      c.dispose();
    },
  );

  test('dismiss leaves the selected break ready, then break completion offers focus', () async {
    final clock = FakeClock();
    final c = TimerController(
      bridge: FakeBridge(),
      clock: clock,
      settings: const TimerSettings(
        focusDuration: Duration(seconds: 25),
        shortBreakDuration: Duration(seconds: 5),
      ),
    );
    await c.initialize();
    await c.startStudy();
    clock.advance(const Duration(seconds: 25));
    await c.tick();
    expect(c.stateFor(TimerKind.study).status, TimerStatus.ringing);
    await c.dismiss(TimerKind.study);
    expect(c.stateFor(TimerKind.study).status, TimerStatus.idle);
    expect(c.stateFor(TimerKind.study).phase, TimerPhase.shortBreak);
    await c.startStudy();
    expect(c.stateFor(TimerKind.study).phase, TimerPhase.shortBreak);
    expect(c.remainingMs(TimerKind.study), 5000);
    clock.advance(const Duration(seconds: 5));
    await c.tick();
    expect(c.stateFor(TimerKind.study).status, TimerStatus.ringing);
    expect(c.stateFor(TimerKind.study).phase, TimerPhase.shortBreak);
    await c.startNextFocus(TimerKind.study);
    expect(c.stateFor(TimerKind.study).phase, TimerPhase.focus);
    expect(c.remainingMs(TimerKind.study), 25000);
    c.dispose();
  });

  test('notification actions sync pause, resume, stop; settings update running timer', () async {
    final clock = FakeClock();
    final bridge = FakeBridge();
    final c = TimerController(
      bridge: bridge,
      clock: clock,
      settings: const TimerSettings(focusDuration: Duration(seconds: 30)),
    );
    await c.initialize();
    await c.startStudy();
    clock.advance(const Duration(seconds: 5));
    await c.pause(TimerKind.study);
    expect(bridge.calls.any((call) => call.startsWith('pause:study')), isTrue);
    await c.resume(TimerKind.study);
    bridge.controller.add(
      const NativeTimerEvent(
        id: 'study',
        action: AlarmAction.pause,
        remainingMs: 25000,
      ),
    );
    await Future<void>.delayed(Duration.zero);
    expect(c.stateFor(TimerKind.study).status, TimerStatus.paused);
    expect(c.remainingMs(TimerKind.study), 25000);
    await c.updateSettings(
      const TimerSettings(focusDuration: Duration(seconds: 45)),
    );
    expect(c.remainingMs(TimerKind.study), 45000);
    await c.resume(TimerKind.study);
    expect(c.remainingMs(TimerKind.study), 45000);
    bridge.controller.add(
      const NativeTimerEvent(id: 'study', action: AlarmAction.stop),
    );
    await Future<void>.delayed(Duration.zero);
    expect(c.stateFor(TimerKind.study).status, TimerStatus.idle);
    expect(
      bridge.calls.where((call) => call.startsWith('pause:study')).length,
      1,
    );
    expect(
      bridge.calls.any((call) => call.startsWith('stop:study')),
      isFalse,
    ); // native initiated stop
    c.dispose();
  });
}
