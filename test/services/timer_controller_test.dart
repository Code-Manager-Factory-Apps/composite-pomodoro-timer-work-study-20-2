import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:composite_pomodoro/platform/desktop_web_alarm_bridge.dart';
import 'package:composite_pomodoro/platform/platform_alarm_bridge.dart';
import 'package:composite_pomodoro/services/timer_controller.dart';

class FakeClock implements Clock {
  int now = 1000000;
  @override
  int nowEpochMs() => now;
  void advance(Duration d) => now += d.inMilliseconds;
}

class StartTimerCall {
  const StartTimerCall({
    required this.id,
    required this.title,
    required this.body,
    required this.endAtEpochMs,
    required this.isScreenBreak,
    this.completionTitle,
    this.completionBody,
  });
  final String id;
  final String title;
  final String body;
  final int endAtEpochMs;
  final bool isScreenBreak;
  final String? completionTitle;
  final String? completionBody;
}

class FakeBridge implements PlatformAlarmBridge {
  final StreamController<NativeTimerEvent> controller =
      StreamController.broadcast();
  final List<String> calls = [];
  final List<StartTimerCall> startCalls = [];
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
    String? completionTitle,
    String? completionBody,
  }) async {
    calls.add('start:$id:$endAtEpochMs');
    startCalls.add(
      StartTimerCall(
        id: id,
        title: title,
        body: body,
        endAtEpochMs: endAtEpochMs,
        isScreenBreak: isScreenBreak,
        completionTitle: completionTitle,
        completionBody: completionBody,
      ),
    );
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
      expect(reopened.stateFor(TimerKind.work).phase, TimerPhase.shortBreak);
      reopened.dispose();
    },
  );

  test('work and study keep independent four focus cycles', () async {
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
      expect(
        c.stateFor(TimerKind.work).phase,
        i == 4 ? TimerPhase.longBreak : TimerPhase.shortBreak,
      );
      expect(
        c.stateFor(TimerKind.study).phase,
        i == 4 ? TimerPhase.longBreak : TimerPhase.shortBreak,
      );
      expect(c.stateFor(TimerKind.work).completedFocusInCycle, i == 4 ? 0 : i);
      expect(c.stateFor(TimerKind.study).completedFocusInCycle, i == 4 ? 0 : i);
      await c.stop(TimerKind.work);
      await c.stop(TimerKind.study);
      if (i < 4) {
        await c.startWork();
        await c.startStudy();
      }
    }
    c.dispose();
  });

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

  test('ongoing notifications use running wording while completion uses complete wording', () async {
    final clock = FakeClock();
    final bridge = FakeBridge();
    final c = TimerController(bridge: bridge, clock: clock);
    await c.initialize();

    await c.startWork();
    await c.startStudy();
    await c.startScreenBreak();

    expect(bridge.startCalls.length, 3);

    final workCall = bridge.startCalls[0];
    expect(workCall.id, 'work');
    expect(workCall.title, 'Work focus — running');
    expect(workCall.body, 'Stay focused · timer running');
    expect(workCall.completionTitle, 'Work focus complete');
    expect(workCall.completionBody, 'Your work timer has finished.');
    expect(workCall.title.toLowerCase(), isNot(contains('complete')));
    expect(workCall.body.toLowerCase(), isNot(contains('finished')));

    final studyCall = bridge.startCalls[1];
    expect(studyCall.id, 'study');
    expect(studyCall.title, 'Study focus — running');
    expect(studyCall.body, 'Stay focused · timer running');
    expect(studyCall.completionTitle, 'Study focus complete');
    expect(studyCall.completionBody, 'Your study timer has finished.');

    final screenCall = bridge.startCalls[2];
    expect(screenCall.id, 'screenBreak');
    expect(screenCall.title, '20-20-20 screen break');
    expect(screenCall.body, 'Screen time running');
    expect(screenCall.completionTitle, '20-20-20 Eye Break!');
    expect(
      screenCall.completionBody,
      'Look 20 feet (about 6 metres) away for 20 seconds.',
    );

    c.dispose();
  });

  test('DesktopWebAlarmBridge notifyCompletion receives completion wording', () async {
    final clock = FakeClock();
    final bridge = _RecordingDesktopBridge();
    final c = TimerController(
      bridge: bridge,
      clock: clock,
      settings: const TimerSettings(focusDuration: Duration(seconds: 10)),
    );
    await c.initialize();

    await c.startWork();
    clock.advance(const Duration(seconds: 10));
    await c.tick();

    expect(bridge.completions.length, 1);
    expect(bridge.completions.single.$1, 'Work focus complete');
    expect(bridge.completions.single.$2, 'Your work timer has finished.');

    c.dispose();
    await bridge.dispose();
  });
}

class _RecordingDesktopBridge extends DesktopWebAlarmBridge {
  final List<(String, String)> completions = [];

  @override
  Future<void> notifyCompletion({
    required String title,
    required String body,
  }) async {
    completions.add((title, body));
  }
}
