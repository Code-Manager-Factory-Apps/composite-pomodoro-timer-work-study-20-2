import 'package:flutter/foundation.dart';

import 'models.dart';

/// Boundary for persisted preferences and completion receipt handoff.
abstract interface class TimerStoragePort {
  Future<TimerSettings> readSettings();
  Future<void> writeSettings(TimerSettings settings);
  Future<List<CompletionReceipt>> readCompletionReceipts();

  /// Must insert by receipt ID idempotently and return only after durable commit.
  Future<void> saveCompletionReceipt(CompletionReceipt receipt);
}

/// Platform runtime boundary. A native implementation can journal commands and
/// wake the device; the UI still reconciles from the returned deadline snapshot.
abstract interface class TimerRuntimePort {
  ValueListenable<TimerSnapshot> get snapshot;
  Future<void> startFocus(TimerCategory category);
  Future<void> startBreak(TimerCategory category);
  Future<void> startScreenBreak();
  Future<void> pause();
  Future<void> resume();
  Future<void> stop();
  Future<void> reconcile();
}

/// Injectable UTC clock and local calendar conversion for deterministic rules.
abstract interface class TimerClock {
  DateTime nowUtc();
  DateTime toLocal(DateTime utc);
}
