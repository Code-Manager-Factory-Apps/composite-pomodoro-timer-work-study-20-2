import 'dart:collection';

import 'package:flutter/foundation.dart';

import 'models.dart';
import 'ports.dart';

class SystemTimerClock implements TimerClock {
  const SystemTimerClock();

  @override
  DateTime nowUtc() => DateTime.now().toUtc();

  @override
  DateTime toLocal(DateTime utc) => utc.toLocal();
}

/// Deterministic deadline-based timer state machine.
///
/// Focus progress is credited only by completed focus receipts. Break timers
/// are explicit user-started timers and never change that count.
class TimerEngine extends ChangeNotifier implements TimerRuntimePort {
  TimerEngine({
    required TimerSettings settings,
    this._clock = const SystemTimerClock(),
    Map<TimerCategory, int> completedFocus = const {},
    String Function()? createTimerId,
  }) : _settings = settings,
       _completedFocus = Map.of(completedFocus),
       _createTimerId = createTimerId ?? _defaultTimerId {
    settings.validate();
  }

  TimerSettings _settings;
  final TimerClock _clock;
  final Map<TimerCategory, int> _completedFocus;
  final Map<TimerCategory, int> _breakConsumedThrough = {};
  final String Function() _createTimerId;
  TimerSnapshot _snapshot = TimerSnapshot.idle;
  final Set<String> _acceptedReceiptIds = {};
  final LinkedHashMap<String, CompletionReceipt> _pendingReceipts =
      LinkedHashMap();

  static String _defaultTimerId() =>
      'timer-${DateTime.now().microsecondsSinceEpoch}';

  TimerSettings get settings => _settings;

  TimerSnapshot get value => _snapshot;

  @override
  ValueListenable<TimerSnapshot> get snapshot => _snapshotListenable;

  final ValueNotifier<TimerSnapshot> _snapshotListenable =
      ValueNotifier<TimerSnapshot>(TimerSnapshot.idle);

  TimerProgress get progress => TimerProgress(
    work: _completedFocus[TimerCategory.work] ?? 0,
    study: _completedFocus[TimerCategory.study] ?? 0,
  );

  BreakOffer? breakOfferFor(TimerCategory category) {
    if (category == TimerCategory.screenBreak) return null;
    final count = _completedFocus[category] ?? 0;
    if (count == 0 || count <= (_breakConsumedThrough[category] ?? 0)) {
      return null;
    }
    return BreakOffer(
      category: category,
      phase: count % 4 == 0 ? TimerPhase.longBreak : TimerPhase.shortBreak,
    );
  }

  List<CompletionReceipt> get pendingReceipts =>
      List.unmodifiable(_pendingReceipts.values);

  void updateSettings(TimerSettings settings) {
    settings.validate();
    _settings = settings;
  }

  @override
  Future<void> startFocus(TimerCategory category) async {
    _requirePomodoro(category);
    _start(category, TimerPhase.focus, _settings.focusDuration);
  }

  @override
  Future<void> startBreak(TimerCategory category) async {
    _requirePomodoro(category);
    final offer = breakOfferFor(category);
    if (offer == null) {
      throw StateError('A break is offered after a completed focus session.');
    }
    final duration = offer.phase == TimerPhase.longBreak
        ? _settings.longBreakDuration
        : _settings.shortBreakDuration;
    _start(category, offer.phase, duration);
  }

  @override
  Future<void> startScreenBreak() async => _start(
    TimerCategory.screenBreak,
    TimerPhase.screenTime,
    const Duration(minutes: 20),
  );

  void _start(TimerCategory category, TimerPhase phase, Duration duration) {
    if (_snapshot.status == TimerStatus.running ||
        _snapshot.status == TimerStatus.paused) {
      throw StateError('Stop the active timer before starting another.');
    }
    final now = _clock.nowUtc().toUtc();
    final timerId = _createTimerId();
    _publish(
      TimerSnapshot(
        timerId: timerId,
        generation: _snapshot.generation + 1,
        category: category,
        phase: phase,
        status: TimerStatus.running,
        remaining: duration,
        deadlineUtc: now.add(duration),
      ),
    );
  }

  @override
  Future<void> pause() async {
    if (_snapshot.status != TimerStatus.running) return;
    await reconcile();
    if (_snapshot.status != TimerStatus.running) return;
    final now = _clock.nowUtc().toUtc();
    _publish(
      TimerSnapshot(
        timerId: _snapshot.timerId,
        generation: _snapshot.generation + 1,
        category: _snapshot.category,
        phase: _snapshot.phase,
        status: TimerStatus.paused,
        remaining: _snapshot.remainingAt(now),
      ),
    );
  }

  @override
  Future<void> resume() async {
    if (_snapshot.status != TimerStatus.paused) return;
    final now = _clock.nowUtc().toUtc();
    _publish(
      TimerSnapshot(
        timerId: _snapshot.timerId,
        generation: _snapshot.generation + 1,
        category: _snapshot.category,
        phase: _snapshot.phase,
        status: TimerStatus.running,
        remaining: _snapshot.remaining,
        deadlineUtc: now.add(_snapshot.remaining),
      ),
    );
  }

  @override
  Future<void> stop() async {
    if (_snapshot.status == TimerStatus.idle ||
        _snapshot.status == TimerStatus.stopped) {
      return;
    }
    _publish(
      TimerSnapshot(
        timerId: _snapshot.timerId,
        generation: _snapshot.generation + 1,
        category: _snapshot.category,
        phase: _snapshot.phase,
        status: TimerStatus.stopped,
        remaining: _snapshot.remainingAt(_clock.nowUtc()),
      ),
    );
  }

  @override
  Future<void> reconcile() async {
    if (_snapshot.status != TimerStatus.running) return;
    final now = _clock.nowUtc().toUtc();
    if (now.isBefore(_snapshot.deadlineUtc!)) return;
    _finish(_snapshot.timerId!, _snapshot.generation);
  }

  /// Handles a native alarm or delayed completion callback. Returns false for
  /// stale generations, early events, and duplicates.
  bool handleCompletion(
    String timerId,
    int generation,
    DateTime deliveredAtUtc,
  ) {
    if (_snapshot.status != TimerStatus.running ||
        _snapshot.timerId != timerId ||
        _snapshot.generation != generation ||
        deliveredAtUtc.toUtc().isBefore(_snapshot.deadlineUtc!)) {
      return false;
    }
    return _finish(timerId, generation);
  }

  bool _finish(String timerId, int generation) {
    if (_snapshot.status != TimerStatus.running ||
        _snapshot.timerId != timerId ||
        _snapshot.generation != generation) {
      return false;
    }
    final deadline = _snapshot.deadlineUtc!;
    final receiptId = '$timerId:$generation';
    if (!_acceptedReceiptIds.add(receiptId)) return false;
    final category = _snapshot.category!;
    final phase = _snapshot.phase!;
    final receipt = CompletionReceipt(
      id: receiptId,
      timerId: timerId,
      generation: generation,
      category: category,
      phase: phase,
      completedAtUtc: deadline,
      creditedDay: _calendarDay(_clock.toLocal(deadline)),
    );
    _pendingReceipts[receipt.id] = receipt;
    if (phase == TimerPhase.focus) {
      _completedFocus[category] = (_completedFocus[category] ?? 0) + 1;
    } else if (phase == TimerPhase.shortBreak ||
        phase == TimerPhase.longBreak) {
      _breakConsumedThrough[category] = _completedFocus[category] ?? 0;
    }
    _publish(
      TimerSnapshot(
        timerId: timerId,
        generation: generation,
        category: category,
        phase: phase,
        status: TimerStatus.finished,
        remaining: Duration.zero,
        completionReceipt: receipt,
      ),
    );
    return true;
  }

  /// Acknowledge only after storage commits the receipt.
  void acknowledgeReceipt(String receiptId) =>
      _pendingReceipts.remove(receiptId);

  DateTime _calendarDay(DateTime local) =>
      DateTime.utc(local.year, local.month, local.day);

  void _publish(TimerSnapshot snapshot) {
    _snapshot = snapshot;
    _snapshotListenable.value = snapshot;
    notifyListeners();
  }

  void _requirePomodoro(TimerCategory category) {
    if (category == TimerCategory.screenBreak) {
      throw ArgumentError('Screen-break uses startScreenBreak().');
    }
  }

  @override
  void dispose() {
    _snapshotListenable.dispose();
    super.dispose();
  }
}
