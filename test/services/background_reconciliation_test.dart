import 'dart:async';

import 'package:composite_pomodoro/models/session_record.dart' as model;
import 'package:composite_pomodoro/models/timer_kind.dart' as model;
import 'package:composite_pomodoro/models/timer_settings.dart' as model;
import 'package:composite_pomodoro/models/timer_state.dart' as model;
import 'package:composite_pomodoro/platform/ios_alarm_bridge.dart';
import 'package:composite_pomodoro/platform/platform_alarm_bridge.dart';
import 'package:composite_pomodoro/services/app_coordinator.dart';
import 'package:composite_pomodoro/services/timer_controller.dart';
import 'package:composite_pomodoro/storage/pomodoro_repository.dart';
import 'package:composite_pomodoro/storage/storage_adapter.dart';
import 'package:composite_pomodoro/widgets/timer_lane_card.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeClock implements Clock {
  _FakeClock([this.now = 1_000_000]);
  int now;
  @override
  int nowEpochMs() => now;
  void advance(Duration d) => now += d.inMilliseconds;
}

class _FakeBridge implements PlatformAlarmBridge {
  final StreamController<NativeTimerEvent> _events =
      StreamController<NativeTimerEvent>.broadcast();
  final List<String> calls = [];
  Map<String, Object?> nativeState = {};

  @override
  Stream<NativeTimerEvent> get events => _events.stream;

  void emit(NativeTimerEvent event) => _events.add(event);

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
  Future<Map<String, Object?>> syncNativeState() async => nativeState;
}

class _MemoryStorageAdapter implements StorageAdapter {
  model.TimerSettings settings = const model.TimerSettings(
    focusDuration: Duration(minutes: 25),
    shortBreakDuration: Duration(minutes: 5),
    longBreakDuration: Duration(minutes: 15),
    screenBreakDuration: Duration(minutes: 20),
  );
  final Map<model.TimerKind, model.TimerSlotState> slots = {};
  final List<model.SessionRecord> sessions = [];

  @override
  Future<model.TimerSettings> loadSettings() async => settings;

  @override
  Future<void> saveSettings(model.TimerSettings value) async {
    settings = value;
  }

  @override
  Future<List<model.TimerSlotState>> loadTimerSlots() async =>
      slots.values.toList();

  @override
  Future<void> saveTimerSlot(model.TimerSlotState state) async {
    slots[state.kind] = state;
  }

  @override
  Future<List<model.SessionRecord>> loadSessions() async =>
      List.unmodifiable(sessions);

  @override
  Future<bool> recordSession(model.SessionRecord record) async {
    if (sessions.any((s) => s.id == record.id)) return false;
    sessions.add(record);
    return true;
  }

  @override
  Future<String> exportJson() async => '{}';

  @override
  Future<void> importJson(String source) async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Android native envelope reconciliation', () {
    test(
      'reconciles ringing focus from native timers map and computes elapsed break time',
      () async {
        final clock = _FakeClock(1_000_000);
        final bridge = _FakeBridge();
        final store = MemoryTimerPersistence();

        final first = TimerController(
          bridge: bridge,
          clock: clock,
          persistence: store,
          settings: const TimerSettings(
            focusDuration: Duration(minutes: 25),
            shortBreakDuration: Duration(minutes: 5),
          ),
        );
        await first.initialize();
        await first.startWork();
        final focusEnd = first.stateFor(TimerKind.work).endAtEpochMs!;
        first.dispose();

        // Advance 25m focus + 2m into the break while app was closed.
        clock.advance(const Duration(minutes: 27));
        bridge.nativeState = {
          'timers': {
            'work': {
              'id': 'work',
              'status': 'ringing',
              'endAtEpochMs': focusEnd,
              'remainingMs': 0,
              'completedAtEpochMs': focusEnd,
            },
          },
          'nowEpochMs': clock.now,
        };

        final reopened = TimerController(
          bridge: bridge,
          clock: clock,
          persistence: store,
          settings: const TimerSettings(
            focusDuration: Duration(minutes: 25),
            shortBreakDuration: Duration(minutes: 5),
          ),
        );
        await reopened.initialize();

        expect(store.sessions.length, 1);
        expect(reopened.stateFor(TimerKind.work).phase, TimerPhase.shortBreak);
        expect(reopened.stateFor(TimerKind.work).status, TimerStatus.running);
        expect(
          reopened.remainingMs(TimerKind.work),
          const Duration(minutes: 3).inMilliseconds,
        );
        reopened.dispose();
      },
    );

    test(
      'resets running slot to idle when stopped from notification while app closed',
      () async {
        final clock = _FakeClock(1_000_000);
        final bridge = _FakeBridge();
        final store = MemoryTimerPersistence();

        final first = TimerController(
          bridge: bridge,
          clock: clock,
          persistence: store,
          settings: const TimerSettings(focusDuration: Duration(minutes: 25)),
        );
        await first.initialize();
        await first.startWork();
        first.dispose();

        // User tapped Stop on notification while app was closed -> removed from native store.
        clock.advance(const Duration(minutes: 2));
        bridge.nativeState = {'timers': <String, Object?>{}, 'nowEpochMs': clock.now};

        final reopened = TimerController(
          bridge: bridge,
          clock: clock,
          persistence: store,
          settings: const TimerSettings(focusDuration: Duration(minutes: 25)),
        );
        await reopened.initialize();

        expect(reopened.stateFor(TimerKind.work).status, TimerStatus.idle);
        expect(store.sessions, isEmpty);
        reopened.dispose();
      },
    );

    test(
      'logs session without re-ringing when completed alarm was dismissed from notification',
      () async {
        final clock = _FakeClock(1_000_000);
        final bridge = _FakeBridge();
        final store = MemoryTimerPersistence();

        final first = TimerController(
          bridge: bridge,
          clock: clock,
          persistence: store,
          settings: const TimerSettings(focusDuration: Duration(minutes: 10)),
        );
        await first.initialize();
        await first.startScreenBreak();
        first.dispose();

        // Timer completed and user dismissed notification while app was closed.
        clock.advance(const Duration(minutes: 25));
        bridge.nativeState = {'timers': <String, Object?>{}, 'nowEpochMs': clock.now};

        final reopened = TimerController(
          bridge: bridge,
          clock: clock,
          persistence: store,
          settings: const TimerSettings(focusDuration: Duration(minutes: 10)),
        );
        await reopened.initialize();

        expect(store.sessions.length, 1);
        expect(
          reopened.stateFor(TimerKind.screenBreak).status,
          TimerStatus.idle,
        );
        reopened.dispose();
      },
    );
  });

  group('IosAlarmBridge', () {
    test(
      'schedules and cancels notifications and forwards action events',
      () async {
        debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);

        const channel = MethodChannel(
          'com.ahmed.composite_pomodoro/ios_notifications',
        );
        final calls = <MethodCall>[];
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, (call) async {
              calls.add(call);
              return true;
            });
        addTearDown(() {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(channel, null);
        });

        final bridge = IosAlarmBridge(channel: channel);
        final events = <NativeTimerEvent>[];
        final sub = bridge.events.listen(events.add);
        addTearDown(sub.cancel);

        final futureEnd = DateTime.now().millisecondsSinceEpoch + 60_000;
        await bridge.startTimer(
          id: 'work',
          title: 'Work focus complete',
          body: 'Done',
          endAtEpochMs: futureEnd,
          isScreenBreak: false,
        );
        await bridge.pauseTimer(id: 'work', remainingMs: 30_000);
        await bridge.stopTimer(id: 'work');
        await bridge.dismissAlarm(id: 'work');

        expect(calls.map((c) => c.method).toList(), [
          'scheduleNotification',
          'cancelNotification',
          'cancelNotification',
          'cancelNotification',
        ]);

        await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .handlePlatformMessage(
              channel.name,
              channel.codec.encodeMethodCall(
                const MethodCall('onNativeTimerEvent', {
                  'id': 'work',
                  'action': 'stop',
                }),
              ),
              (_) {},
            );
        await Future<void>.delayed(Duration.zero);

        expect(events.length, 1);
        expect(events.single.id, 'work');
        expect(events.single.action, AlarmAction.stop);
      },
    );
  });

  group('AppCoordinator end-to-end persistence', () {
    test(
      'preserves paused state and elapsed background completion across reopen',
      () async {
        final clock = _FakeClock(10_000_000);
        final storage = _MemoryStorageAdapter();
        final repo = PomodoroRepository(storage);
        final bridge1 = _FakeBridge();

        final coord1 = AppCoordinator(
          repository: repo,
          bridge: bridge1,
          clock: clock,
        );
        await coord1.initialize();

        // Start Work and Study; pause Study after 5 minutes.
        coord1.timersBinding.onStart('work');
        coord1.timersBinding.onStart('study');
        await Future<void>.delayed(Duration.zero);

        clock.advance(const Duration(minutes: 5));
        coord1.timersBinding.onPause('study');
        await Future<void>.delayed(Duration.zero);
        coord1.dispose();

        // Simulate app closed for 21 minutes (total 26m for Work -> 1m into 5m break).
        clock.advance(const Duration(minutes: 21));

        final bridge2 = _FakeBridge();
        final coord2 = AppCoordinator(
          repository: repo,
          bridge: bridge2,
          clock: clock,
        );
        await coord2.initialize();

        final lanes = coord2.timersBinding.readLanes();
        final work = lanes.firstWhere((l) => l.id == 'work');
        final study = lanes.firstWhere((l) => l.id == 'study');

        expect(work.status, TimerLaneStatus.running);
        expect(work.phaseLabel, 'Short Break');
        expect(work.remaining, const Duration(minutes: 4));
        expect(work.completedToday, 1);

        expect(study.status, TimerLaneStatus.paused);
        expect(study.remaining, const Duration(minutes: 20));
        expect(coord2.historyBinding.readSessions().length, 1);

        // Stop from notification updates coordinator immediately.
        bridge2.emit(
          const NativeTimerEvent(id: 'study', action: AlarmAction.stop),
        );
        await Future<void>.delayed(Duration.zero);
        final studyAfterStop = coord2.timersBinding
            .readLanes()
            .firstWhere((l) => l.id == 'study');
        expect(studyAfterStop.status, TimerLaneStatus.idle);

        coord2.dispose();
      },
    );
  });
}
