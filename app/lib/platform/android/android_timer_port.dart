import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../bootstrap/contracts.dart';
import 'android_timer_bridge.dart';
import 'android_timer_models.dart';

typedef SessionReceiptHandler = Future<void> Function(SessionRecord record);
typedef TimerIdGenerator = String Function();

/// Android [TimerPort] backed by the native Kotlin journal, exact alarms,
/// notification controls, and completion alarm service.
class AndroidTimerPort implements TimerPort {
  AndroidTimerPort({
    required this._bridge,
    required this._onReceipt,
    TimerIdGenerator? generateTimerId,
  }) : _generateTimerId = generateTimerId ?? _defaultTimerId {
    _subscription = _bridge.snapshotUpdates.listen((nativeSnapshot) {
      if (_disposed) return;
      _snapshot.value = nativeSnapshot.toTimerSnapshot();
    });
  }

  final AndroidTimerBridge _bridge;
  final SessionReceiptHandler _onReceipt;
  final TimerIdGenerator _generateTimerId;

  final ValueNotifier<TimerSnapshot> _snapshot = ValueNotifier(
    const TimerSnapshot(
      category: TimerCategory.work,
      phase: TimerPhase.focus,
      status: TimerStatus.idle,
    ),
  );
  final ValueNotifier<AndroidPermissionStatus> _permissionStatus = ValueNotifier(
    AndroidPermissionStatus.unknown,
  );

  final Set<String> _committedReceiptIds = <String>{};
  StreamSubscription<AndroidNativeSnapshot>? _subscription;
  Future<void> _reconcileQueue = Future<void>.value();
  bool _disposed = false;

  static int _idCounter = 0;

  static String _defaultTimerId() {
    _idCounter += 1;
    final micros = DateTime.now().toUtc().microsecondsSinceEpoch;
    return 'android-$micros-$_idCounter';
  }

  @override
  ValueListenable<TimerSnapshot> get snapshot => _snapshot;

  ValueListenable<AndroidPermissionStatus> get permissionStatus =>
      _permissionStatus;

  @override
  Future<void> start(TimerCategory category, TimerSettings settings) {
    final phase = category == TimerCategory.screenBreak
        ? TimerPhase.screenTime
        : TimerPhase.focus;
    final minutes = category == TimerCategory.screenBreak
        ? 20
        : settings.focusMinutes;
    return startPhase(
      category: category,
      phase: phase,
      duration: Duration(minutes: minutes),
    );
  }

  Future<void> startPhase({
    required TimerCategory category,
    required TimerPhase phase,
    required Duration duration,
  }) async {
    final nativeSnapshot = await _bridge.start(
      timerId: _generateTimerId(),
      category: category,
      phase: phase,
      duration: duration,
    );
    if (!_disposed) {
      _snapshot.value = nativeSnapshot.toTimerSnapshot();
    }
  }

  @override
  Future<void> pause() async {
    final nativeSnapshot = await _bridge.pause();
    if (!_disposed) {
      _snapshot.value = nativeSnapshot.toTimerSnapshot();
    }
  }

  @override
  Future<void> resume() async {
    final nativeSnapshot = await _bridge.resume();
    if (!_disposed) {
      _snapshot.value = nativeSnapshot.toTimerSnapshot();
    }
  }

  @override
  Future<void> stop() async {
    final nativeSnapshot = await _bridge.stop();
    if (!_disposed) {
      _snapshot.value = nativeSnapshot.toTimerSnapshot();
    }
  }

  Future<void> dismissAlarm() async {
    final nativeSnapshot = await _bridge.dismissAlarm();
    if (!_disposed) {
      _snapshot.value = nativeSnapshot.toTimerSnapshot();
    }
  }

  @override
  Future<void> reconcile() {
    final next = _reconcileQueue.then((_) => _reconcileInternal());
    _reconcileQueue = next.catchError((Object _) {});
    return next;
  }

  Future<void> _reconcileInternal() async {
    final permissions = await _bridge.checkPermissions();
    if (!_disposed) {
      _permissionStatus.value = permissions;
    }

    final result = await _bridge.reconcile();
    if (!_disposed) {
      _snapshot.value = result.snapshot.toTimerSnapshot();
    }

    final ackedIds = <String>[];
    for (final receipt in result.receipts) {
      if (!_committedReceiptIds.contains(receipt.receiptId)) {
        await _onReceipt(receipt.toSessionRecord());
        _committedReceiptIds.add(receipt.receiptId);
      }
      ackedIds.add(receipt.receiptId);
    }

    if (ackedIds.isNotEmpty) {
      await _bridge.acknowledgeReceipts(ackedIds);
    }
  }

  Future<AndroidPermissionStatus> checkPermissions() async {
    final status = await _bridge.checkPermissions();
    if (!_disposed) {
      _permissionStatus.value = status;
    }
    return status;
  }

  Future<AndroidPermissionStatus> requestPermissions() async {
    final status = await _bridge.requestPermissions();
    if (!_disposed) {
      _permissionStatus.value = status;
    }
    return status;
  }

  Future<void> openExactAlarmSettings() => _bridge.openExactAlarmSettings();

  Future<void> openNotificationSettings() => _bridge.openNotificationSettings();

  void dispose() {
    _disposed = true;
    _subscription?.cancel();
    _snapshot.dispose();
    _permissionStatus.dispose();
  }
}
