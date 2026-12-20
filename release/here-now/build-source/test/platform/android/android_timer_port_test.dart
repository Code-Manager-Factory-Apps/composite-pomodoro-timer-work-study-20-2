import 'dart:async';
import 'dart:io';

import 'package:composite_pomodoro_timer/bootstrap/contracts.dart';
import 'package:composite_pomodoro_timer/platform/android/android_timer_bridge.dart';
import 'package:composite_pomodoro_timer/platform/android/android_timer_models.dart';
import 'package:composite_pomodoro_timer/platform/android/android_timer_port.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeAndroidTimerBridge implements AndroidTimerBridge {
  FakeAndroidTimerBridge({
    AndroidPermissionStatus initialPermissions = const AndroidPermissionStatus(
      notificationsGranted: false,
      exactAlarmsGranted: false,
    ),
  }) : permissions = initialPermissions;

  AndroidPermissionStatus permissions;
  AndroidNativeSnapshot current = AndroidNativeSnapshot.idle;
  final List<AndroidCompletionReceipt> pendingReceipts = [];
  final List<String> acknowledgedIds = [];
  int generationCounter = 0;
  bool openedExactAlarmSettings = false;
  bool openedNotificationSettings = false;

  final StreamController<AndroidNativeSnapshot> _updates =
      StreamController<AndroidNativeSnapshot>.broadcast();

  void emitNativeUpdate(AndroidNativeSnapshot snapshot) {
    current = snapshot;
    _updates.add(snapshot);
  }

  /// Simulates native AlarmManager firing for [timerId] and [generation].
  /// Stale generations are ignored, matching [TimerJournal.expireIfMatching].
  bool simulateNativeExpiry({
    required String timerId,
    required int generation,
    required DateTime completedAtUtc,
    required DateTime creditedDay,
  }) {
    if (current.status != TimerStatus.running ||
        current.timerId != timerId ||
        current.generation != generation) {
      return false;
    }
    generationCounter += 1;
    current = AndroidNativeSnapshot(
      timerId: current.timerId,
      generation: generationCounter,
      category: current.category,
      phase: current.phase,
      status: TimerStatus.finished,
      remaining: Duration.zero,
      deadlineUtc: completedAtUtc,
    );
    if (current.phase == TimerPhase.focus ||
        current.phase == TimerPhase.screenTime) {
      pendingReceipts.add(
        AndroidCompletionReceipt(
          receiptId: timerId,
          timerId: timerId,
          generation: generation,
          category: current.category,
          phase: current.phase,
          completedAtUtc: completedAtUtc,
          creditedDay: creditedDay,
        ),
      );
    }
    return true;
  }

  @override
  Future<AndroidNativeSnapshot> start({
    required String timerId,
    required TimerCategory category,
    required TimerPhase phase,
    required Duration duration,
  }) async {
    generationCounter += 1;
    current = AndroidNativeSnapshot(
      timerId: timerId,
      generation: generationCounter,
      category: category,
      phase: phase,
      status: TimerStatus.running,
      remaining: duration,
      deadlineUtc: DateTime.now().toUtc().add(duration),
    );
    return current;
  }

  @override
  Future<AndroidNativeSnapshot> pause() async {
    if (current.status != TimerStatus.running) return current;
    generationCounter += 1;
    current = AndroidNativeSnapshot(
      timerId: current.timerId,
      generation: generationCounter,
      category: current.category,
      phase: current.phase,
      status: TimerStatus.paused,
      remaining: current.remaining,
    );
    return current;
  }

  @override
  Future<AndroidNativeSnapshot> resume() async {
    if (current.status != TimerStatus.paused) return current;
    generationCounter += 1;
    current = AndroidNativeSnapshot(
      timerId: current.timerId,
      generation: generationCounter,
      category: current.category,
      phase: current.phase,
      status: TimerStatus.running,
      remaining: current.remaining,
      deadlineUtc: DateTime.now().toUtc().add(current.remaining),
    );
    return current;
  }

  @override
  Future<AndroidNativeSnapshot> stop() async {
    generationCounter += 1;
    current = AndroidNativeSnapshot(
      timerId: current.timerId,
      generation: generationCounter,
      category: current.category,
      phase: current.phase,
      status: TimerStatus.idle,
      remaining: Duration.zero,
    );
    return current;
  }

  @override
  Future<AndroidNativeSnapshot> dismissAlarm() async {
    if (current.status == TimerStatus.finished) {
      return stop();
    }
    return current;
  }

  @override
  Future<AndroidReconcileResult> reconcile() async {
    return AndroidReconcileResult(
      snapshot: current,
      receipts: List.unmodifiable(pendingReceipts),
    );
  }

  @override
  Future<void> acknowledgeReceipts(List<String> receiptIds) async {
    acknowledgedIds.addAll(receiptIds);
    pendingReceipts.removeWhere((r) => receiptIds.contains(r.receiptId));
  }

  @override
  Future<AndroidPermissionStatus> checkPermissions() async => permissions;

  @override
  Future<AndroidPermissionStatus> requestPermissions() async => permissions;

  @override
  Future<void> openExactAlarmSettings() async {
    openedExactAlarmSettings = true;
  }

  @override
  Future<void> openNotificationSettings() async {
    openedNotificationSettings = true;
  }

  @override
  Stream<AndroidNativeSnapshot> get snapshotUpdates => _updates.stream;

  void close() {
    _updates.close();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('AndroidTimerPort', () {
    late FakeAndroidTimerBridge bridge;
    late List<SessionRecord> recordedSessions;
    late AndroidTimerPort port;
    var seq = 0;

    setUp(() {
      seq = 0;
      bridge = FakeAndroidTimerBridge();
      recordedSessions = [];
      port = AndroidTimerPort(
        bridge: bridge,
        generateTimerId: () => 'timer-${++seq}',
        onReceipt: (record) async {
          recordedSessions.add(record);
        },
      );
    });

    tearDown(() {
      port.dispose();
      bridge.close();
    });

    test('starts Work, Study, and 20-minute Screen-break timers', () async {
      const settings = TimerSettings(focusMinutes: 30);

      await port.start(TimerCategory.work, settings);
      expect(port.snapshot.value.category, TimerCategory.work);
      expect(port.snapshot.value.phase, TimerPhase.focus);
      expect(port.snapshot.value.status, TimerStatus.running);
      expect(port.snapshot.value.remaining, const Duration(minutes: 30));

      await port.start(TimerCategory.study, settings);
      expect(port.snapshot.value.category, TimerCategory.study);
      expect(port.snapshot.value.phase, TimerPhase.focus);
      expect(port.snapshot.value.remaining, const Duration(minutes: 30));

      await port.start(TimerCategory.screenBreak, settings);
      expect(port.snapshot.value.category, TimerCategory.screenBreak);
      expect(port.snapshot.value.phase, TimerPhase.screenTime);
      expect(port.snapshot.value.remaining, const Duration(minutes: 20));
    });

    test(
      'tracks exact-alarm and notification permission denial and recovery',
      () async {
        final denied = await port.checkPermissions();
        expect(denied.isClockGradeReady, isFalse);
        expect(denied.missingPermissions, ['notifications', 'exactAlarms']);

        await port.openNotificationSettings();
        expect(bridge.openedNotificationSettings, isTrue);

        bridge.permissions = const AndroidPermissionStatus(
          notificationsGranted: true,
          exactAlarmsGranted: false,
        );
        final partial = await port.requestPermissions();
        expect(partial.isClockGradeReady, isFalse);
        expect(partial.missingPermissions, ['exactAlarms']);

        await port.openExactAlarmSettings();
        expect(bridge.openedExactAlarmSettings, isTrue);

        // User grants exact-alarm permission in System Settings and returns.
        bridge.permissions = const AndroidPermissionStatus(
          notificationsGranted: true,
          exactAlarmsGranted: true,
        );
        await port.reconcile();
        expect(port.permissionStatus.value.isClockGradeReady, isTrue);
        expect(port.permissionStatus.value.missingPermissions, isEmpty);
      },
    );

    test(
      'reconciles expired timer after process death and records one session',
      () async {
        await port.start(TimerCategory.work, const TimerSettings());
        final startedTimerId = bridge.current.timerId;
        final startedGen = bridge.current.generation;

        // Deadline was 23:55 on Dec 20; receipt reconciled after midnight.
        final deadlineUtc = DateTime.utc(2026, 12, 20, 23, 55);
        final creditedDay = DateTime(2026, 12, 20);
        final expired = bridge.simulateNativeExpiry(
          timerId: startedTimerId,
          generation: startedGen,
          completedAtUtc: deadlineUtc,
          creditedDay: creditedDay,
        );
        expect(expired, isTrue);

        // Concurrent reconciles must still produce only one session.
        await Future.wait([port.reconcile(), port.reconcile()]);

        expect(port.snapshot.value.status, TimerStatus.finished);
        expect(recordedSessions, hasLength(1));
        expect(recordedSessions.single.id, startedTimerId);
        expect(recordedSessions.single.category, TimerCategory.work);
        expect(recordedSessions.single.creditedDay, creditedDay);
        expect(bridge.acknowledgedIds, [startedTimerId]);
        expect(bridge.pendingReceipts, isEmpty);
      },
    );

    test(
      'does not acknowledge receipt if storage commit fails, then recovers on retry',
      () async {
        var shouldFail = true;
        final flakyPort = AndroidTimerPort(
          bridge: bridge,
          generateTimerId: () => 'timer-flaky',
          onReceipt: (record) async {
            if (shouldFail) {
              throw StateError('disk full');
            }
            recordedSessions.add(record);
          },
        );
        addTearDown(flakyPort.dispose);

        await flakyPort.start(TimerCategory.study, const TimerSettings());
        bridge.simulateNativeExpiry(
          timerId: 'timer-flaky',
          generation: bridge.current.generation,
          completedAtUtc: DateTime.utc(2026, 12, 20, 12, 0),
          creditedDay: DateTime(2026, 12, 20),
        );

        await expectLater(flakyPort.reconcile(), throwsStateError);
        expect(recordedSessions, isEmpty);
        expect(bridge.acknowledgedIds, isEmpty);
        expect(bridge.pendingReceipts, hasLength(1));

        shouldFail = false;
        await flakyPort.reconcile();
        expect(recordedSessions, hasLength(1));
        expect(bridge.acknowledgedIds, ['timer-flaky']);
        expect(bridge.pendingReceipts, isEmpty);
      },
    );

    test('handles action/expiry races and ignores stale generations', () async {
      await port.start(TimerCategory.work, const TimerSettings());
      final timerId = bridge.current.timerId;
      final staleGen = bridge.current.generation;

      // User pauses before expiry.
      await port.pause();
      expect(port.snapshot.value.status, TimerStatus.paused);

      // Stale alarm firing for the old generation must be ignored.
      final staleExpired = bridge.simulateNativeExpiry(
        timerId: timerId,
        generation: staleGen,
        completedAtUtc: DateTime.utc(2026, 12, 20, 10, 0),
        creditedDay: DateTime(2026, 12, 20),
      );
      expect(staleExpired, isFalse);
      expect(bridge.pendingReceipts, isEmpty);

      // Resume gets a new generation; expiring with that generation succeeds.
      await port.resume();
      final activeGen = bridge.current.generation;
      expect(activeGen, greaterThan(staleGen));

      final expired = bridge.simulateNativeExpiry(
        timerId: timerId,
        generation: activeGen,
        completedAtUtc: DateTime.utc(2026, 12, 20, 10, 25),
        creditedDay: DateTime(2026, 12, 20),
      );
      expect(expired, isTrue);

      // Pause after expiry keeps finished state instead of reverting to paused.
      await port.pause();
      expect(port.snapshot.value.status, TimerStatus.finished);

      await port.dismissAlarm();
      expect(port.snapshot.value.status, TimerStatus.idle);
    });

    test('break completions do not create daily-count receipts', () async {
      await port.startPhase(
        category: TimerCategory.work,
        phase: TimerPhase.shortBreak,
        duration: const Duration(minutes: 5),
      );
      bridge.simulateNativeExpiry(
        timerId: bridge.current.timerId,
        generation: bridge.current.generation,
        completedAtUtc: DateTime.utc(2026, 12, 20, 10, 30),
        creditedDay: DateTime(2026, 12, 20),
      );

      await port.reconcile();
      expect(port.snapshot.value.status, TimerStatus.finished);
      expect(recordedSessions, isEmpty);
    });

    test('reflects native notification actions via snapshotUpdates', () async {
      await port.start(TimerCategory.study, const TimerSettings());
      expect(port.snapshot.value.status, TimerStatus.running);

      bridge.emitNativeUpdate(
        const AndroidNativeSnapshot(
          timerId: 'timer-1',
          generation: 2,
          category: TimerCategory.study,
          phase: TimerPhase.focus,
          status: TimerStatus.paused,
          remaining: Duration(minutes: 14),
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(port.snapshot.value.status, TimerStatus.paused);
      expect(port.snapshot.value.remaining, const Duration(minutes: 14));
    });
  });

  group('AndroidCompletionCopy', () {
    test('provides exact 20-20-20 eye-break instructions', () {
      final copy = AndroidCompletionCopy.forCompletion(
        TimerCategory.screenBreak,
        TimerPhase.screenTime,
      );
      expect(copy.title, 'Screen-break complete');
      expect(copy.body, 'Look 20 feet (about 6 metres) away for 20 seconds.');
    });

    test('provides work, study, and break completion copy', () {
      final work = AndroidCompletionCopy.forCompletion(
        TimerCategory.work,
        TimerPhase.focus,
      );
      expect(work.title, 'Work session complete');

      final study = AndroidCompletionCopy.forCompletion(
        TimerCategory.study,
        TimerPhase.focus,
      );
      expect(study.title, 'Study session complete');

      final brk = AndroidCompletionCopy.forCompletion(
        TimerCategory.work,
        TimerPhase.longBreak,
      );
      expect(brk.title, 'Break complete');
    });
  });

  group('MethodChannelAndroidTimerBridge', () {
    test('serializes start, reconcile, and permission calls', () async {
      final calls = <MethodCall>[];
      const channel = MethodChannel(
        MethodChannelAndroidTimerBridge.methodChannelName,
      );

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            calls.add(call);
            switch (call.method) {
              case 'start':
                return <String, Object?>{
                  'timerId': call.arguments['timerId'],
                  'generation': 1,
                  'category': 'screenBreak',
                  'phase': 'screenTime',
                  'status': 'running',
                  'remainingMs': 1200000,
                  'deadlineUtcMs': 1766232000000,
                };
              case 'reconcile':
                return <String, Object?>{
                  'snapshot': <String, Object?>{
                    'timerId': 't-1',
                    'generation': 2,
                    'category': 'screenBreak',
                    'phase': 'screenTime',
                    'status': 'finished',
                    'remainingMs': 0,
                    'deadlineUtcMs': 1766232000000,
                  },
                  'receipts': [
                    <String, Object?>{
                      'receiptId': 't-1',
                      'timerId': 't-1',
                      'generation': 1,
                      'category': 'screenBreak',
                      'phase': 'screenTime',
                      'completedAtUtcMs': 1766232000000,
                      'creditedDay': '2026-12-20',
                    },
                  ],
                };
              case 'checkPermissions':
                return <String, Object?>{
                  'notificationsGranted': true,
                  'exactAlarmsGranted': true,
                };
              default:
                return null;
            }
          });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
      });

      final methodBridge = MethodChannelAndroidTimerBridge();
      final started = await methodBridge.start(
        timerId: 't-1',
        category: TimerCategory.screenBreak,
        phase: TimerPhase.screenTime,
        duration: const Duration(minutes: 20),
      );
      expect(started.status, TimerStatus.running);
      expect(started.category, TimerCategory.screenBreak);

      final reconciled = await methodBridge.reconcile();
      expect(reconciled.snapshot.status, TimerStatus.finished);
      expect(reconciled.receipts, hasLength(1));
      expect(reconciled.receipts.single.creditedDay, DateTime(2026, 12, 20));

      final perms = await methodBridge.checkPermissions();
      expect(perms.isClockGradeReady, isTrue);

      await methodBridge.acknowledgeReceipts(['t-1']);
      expect(calls.map((c) => c.method).toList(), [
        'start',
        'reconcile',
        'checkPermissions',
        'acknowledgeReceipts',
      ]);
    });
  });

  group('Bundled completion bell asset', () {
    test('exists as valid WAV in assets and Android raw resources', () {
      for (final path in [
        'assets/audio/completion_bell.wav',
        'android/app/src/main/res/raw/completion_bell.wav',
      ]) {
        final file = File(path);
        expect(file.existsSync(), isTrue, reason: 'Missing $path');
        final bytes = file.readAsBytesSync();
        expect(bytes.length, greaterThan(44));
        expect(String.fromCharCodes(bytes.sublist(0, 4)), 'RIFF');
        expect(String.fromCharCodes(bytes.sublist(8, 12)), 'WAVE');
      }
    });
  });
}
