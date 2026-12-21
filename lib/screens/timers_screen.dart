import 'dart:async';

import 'package:composite_pomodoro/theme/app_theme.dart';
import 'package:composite_pomodoro/widgets/completion_alarm_sheet.dart';
import 'package:composite_pomodoro/widgets/timer_lane_card.dart';
import 'package:composite_pomodoro/widgets/timer_ring_display.dart';
import 'package:material_ui/material_ui.dart';

/// Immutable view-model for a single timer lane on [TimersScreen].
@immutable
class TimerLaneViewModel {
  const TimerLaneViewModel({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.phaseLabel,
    required this.status,
    required this.remaining,
    required this.total,
    required this.completedToday,
    this.dailyTarget,
    this.isScreenBreak = false,
    this.breakCtaLabel,
  });

  final String id;
  final String title;
  final String subtitle;
  final String phaseLabel;
  final TimerLaneStatus status;
  final Duration remaining;
  final Duration total;
  final int completedToday;
  final int? dailyTarget;
  final bool isScreenBreak;
  final String? breakCtaLabel;

  bool get isActive => status != TimerLaneStatus.idle;

  TimerLaneViewModel copyWith({
    String? title,
    String? subtitle,
    String? phaseLabel,
    TimerLaneStatus? status,
    Duration? remaining,
    Duration? total,
    int? completedToday,
    int? dailyTarget,
    bool? isScreenBreak,
    String? breakCtaLabel,
  }) {
    return TimerLaneViewModel(
      id: id,
      title: title ?? this.title,
      subtitle: subtitle ?? this.subtitle,
      phaseLabel: phaseLabel ?? this.phaseLabel,
      status: status ?? this.status,
      remaining: remaining ?? this.remaining,
      total: total ?? this.total,
      completedToday: completedToday ?? this.completedToday,
      dailyTarget: dailyTarget ?? this.dailyTarget,
      isScreenBreak: isScreenBreak ?? this.isScreenBreak,
      breakCtaLabel: breakCtaLabel ?? this.breakCtaLabel,
    );
  }
}

/// Optional external binding for [TimersScreen]. When omitted, [TimersScreen]
/// manages its own local countdown state.
class TimersScreenBinding {
  const TimersScreenBinding({
    required this.listenable,
    required this.readLanes,
    required this.onStart,
    required this.onPause,
    required this.onResume,
    required this.onReset,
    required this.onSkip,
    required this.onDismissAlarm,
    this.onStartBreak,
    this.onStartNextFocus,
  });

  final Listenable listenable;
  final List<TimerLaneViewModel> Function() readLanes;
  final void Function(String laneId) onStart;
  final void Function(String laneId) onPause;
  final void Function(String laneId) onResume;
  final void Function(String laneId) onReset;
  final void Function(String laneId) onSkip;
  final void Function(String laneId) onDismissAlarm;
  final void Function(String laneId)? onStartBreak;
  final void Function(String laneId)? onStartNextFocus;
}

/// Primary Timers screen displaying the focused hero countdown, concurrent
/// running chips, and three clearly separated, always-visible start cards
/// (Work Pomodoro, Study Pomodoro, Screen-break 20-20-20).
class TimersScreen extends StatefulWidget {
  const TimersScreen({
    super.key,
    this.binding,
    this.initialLanes,
    this.initialFocusedLaneId = 'work',
  });

  final TimersScreenBinding? binding;
  final List<TimerLaneViewModel>? initialLanes;
  final String initialFocusedLaneId;

  @override
  State<TimersScreen> createState() => _TimersScreenState();
}

class _TimersScreenState extends State<TimersScreen> {
  static const Duration _defaultFocus = Duration(minutes: 25);
  static const Duration _defaultBreak = Duration(minutes: 5);
  static const Duration _defaultScreenBreak = Duration(minutes: 20);

  late List<TimerLaneViewModel> _localLanes;
  late String _focusedLaneId;
  Timer? _ticker;
  String? _openAlarmLaneId;

  @override
  void initState() {
    super.initState();
    _focusedLaneId = widget.initialFocusedLaneId;
    _localLanes = widget.initialLanes ?? _defaultInitialLanes();
    widget.binding?.listenable.addListener(_handleExternalUpdate);
    _syncTicker();
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkRingingAlarm());
  }

  @override
  void didUpdateWidget(covariant TimersScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.binding?.listenable != widget.binding?.listenable) {
      oldWidget.binding?.listenable.removeListener(_handleExternalUpdate);
      widget.binding?.listenable.addListener(_handleExternalUpdate);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkRingingAlarm());
  }

  @override
  void dispose() {
    widget.binding?.listenable.removeListener(_handleExternalUpdate);
    _ticker?.cancel();
    super.dispose();
  }

  List<TimerLaneViewModel> _defaultInitialLanes() {
    return const [
      TimerLaneViewModel(
        id: 'work',
        title: 'Work Pomodoro',
        subtitle: '25 min focus · 5 min break',
        phaseLabel: 'Focus',
        status: TimerLaneStatus.idle,
        remaining: _defaultFocus,
        total: _defaultFocus,
        completedToday: 0,
        dailyTarget: 6,
        breakCtaLabel: 'Start 5m Short Break',
      ),
      TimerLaneViewModel(
        id: 'study',
        title: 'Study Pomodoro',
        subtitle: '25 min focus · 5 min break',
        phaseLabel: 'Focus',
        status: TimerLaneStatus.idle,
        remaining: _defaultFocus,
        total: _defaultFocus,
        completedToday: 0,
        dailyTarget: 6,
        breakCtaLabel: 'Start 5m Short Break',
      ),
      TimerLaneViewModel(
        id: 'screenBreak',
        title: 'Screen-break 20-20-20',
        subtitle: '20 min screen time · Eye-care reminder',
        phaseLabel: 'Screen Time',
        status: TimerLaneStatus.idle,
        remaining: _defaultScreenBreak,
        total: _defaultScreenBreak,
        completedToday: 0,
        dailyTarget: null,
        isScreenBreak: true,
      ),
    ];
  }

  List<TimerLaneViewModel> get _lanes =>
      widget.binding?.readLanes() ?? _localLanes;

  void _handleExternalUpdate() {
    if (!mounted) return;
    setState(() {});
    _checkRingingAlarm();
  }

  void _syncTicker() {
    if (widget.binding != null) {
      _ticker?.cancel();
      _ticker = null;
      return;
    }
    final hasRunning =
        _localLanes.any((lane) => lane.status == TimerLaneStatus.running);
    if (hasRunning && _ticker == null) {
      _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _onTick());
    } else if (!hasRunning && _ticker != null) {
      _ticker?.cancel();
      _ticker = null;
    }
  }

  void _onTick() {
    if (!mounted) return;
    var anyCompleted = false;
    setState(() {
      _localLanes = _localLanes.map((lane) {
        if (lane.status != TimerLaneStatus.running) return lane;
        final nextRemaining = lane.remaining - const Duration(seconds: 1);
        if (nextRemaining <= Duration.zero) {
          anyCompleted = true;
          final incremented =
              lane.phaseLabel == 'Focus' && !lane.isScreenBreak
                  ? lane.completedToday + 1
                  : lane.completedToday;
          return lane.copyWith(
            status: TimerLaneStatus.ringing,
            remaining: Duration.zero,
            completedToday: incremented,
          );
        }
        return lane.copyWith(remaining: nextRemaining);
      }).toList(growable: false);
    });
    _syncTicker();
    if (anyCompleted) {
      _checkRingingAlarm();
    }
  }

  void _checkRingingAlarm() {
    if (!mounted) return;
    final ringing = _lanes.where((l) => l.status == TimerLaneStatus.ringing);
    if (ringing.isEmpty) {
      if (_openAlarmLaneId != null && Navigator.of(context).canPop()) {
        _openAlarmLaneId = null;
        Navigator.of(context).pop();
      }
      return;
    }
    final target = ringing.first;
    if (_openAlarmLaneId == target.id) return;
    _openAlarmLaneId = target.id;
    _showAlarmSheet(target);
  }

  Future<void> _showAlarmSheet(TimerLaneViewModel lane) async {
    final accent = _accentFor(context, lane);
    final isBreakPhase =
        lane.phaseLabel == 'Short Break' || lane.phaseLabel == 'Long Break';
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      isDismissible: false,
      enableDrag: false,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return CompletionAlarmSheet(
          timerTitle: lane.title,
          completedPhaseLabel: lane.phaseLabel,
          accentColor: accent,
          isScreenBreak: lane.isScreenBreak,
          breakCtaLabel: (lane.isScreenBreak || isBreakPhase)
              ? null
              : lane.breakCtaLabel,
          onDismissBell: () {
            Navigator.of(sheetContext).pop();
            _dismissAlarm(lane.id);
          },
          onStartBreak: (lane.isScreenBreak || isBreakPhase)
              ? null
              : () {
                  Navigator.of(sheetContext).pop();
                  _startBreak(lane.id);
                },
          nextFocusCtaLabel: (!lane.isScreenBreak && isBreakPhase)
              ? 'Start next focus'
              : null,
          onStartNextFocus: (!lane.isScreenBreak && isBreakPhase)
              ? () {
                  Navigator.of(sheetContext).pop();
                  _startNextFocus(lane.id);
                }
              : null,
        );
      },
    );
    if (mounted && _openAlarmLaneId == lane.id) {
      _openAlarmLaneId = null;
    }
  }

  Color _accentFor(BuildContext context, TimerLaneViewModel lane) {
    final palette = AppTheme.paletteOf(context);
    if (lane.isScreenBreak || lane.id == 'screenBreak') {
      return palette.screenBreakAccent;
    }
    if (lane.id == 'study') {
      return palette.studyAccent;
    }
    return palette.workAccent;
  }

  IconData _iconFor(TimerLaneViewModel lane) {
    if (lane.isScreenBreak || lane.id == 'screenBreak') {
      return Icons.visibility_outlined;
    }
    if (lane.id == 'study') {
      return Icons.menu_book_rounded;
    }
    return Icons.work_outline_rounded;
  }

  void _focusLane(String laneId) {
    setState(() {
      _focusedLaneId = laneId;
    });
  }

  void _handlePrimaryAction(TimerLaneViewModel lane) {
    setState(() {
      _focusedLaneId = lane.id;
    });

    if (widget.binding != null) {
      switch (lane.status) {
        case TimerLaneStatus.idle:
          widget.binding!.onStart(lane.id);
        case TimerLaneStatus.running:
          widget.binding!.onPause(lane.id);
        case TimerLaneStatus.paused:
          widget.binding!.onResume(lane.id);
        case TimerLaneStatus.ringing:
          widget.binding!.onDismissAlarm(lane.id);
      }
      return;
    }

    switch (lane.status) {
      case TimerLaneStatus.idle:
      case TimerLaneStatus.paused:
        setState(() {
          _updateLocalLane(
            lane.id,
            (l) => l.copyWith(status: TimerLaneStatus.running),
          );
        });
        _syncTicker();
      case TimerLaneStatus.running:
        setState(() {
          _updateLocalLane(
            lane.id,
            (l) => l.copyWith(status: TimerLaneStatus.paused),
          );
        });
        _syncTicker();
      case TimerLaneStatus.ringing:
        _dismissAlarm(lane.id);
    }
  }

  void _resetLane(String laneId) {
    if (widget.binding != null) {
      widget.binding!.onReset(laneId);
      return;
    }
    setState(() {
      _updateLocalLane(laneId, (l) {
        final defaultTotal = l.isScreenBreak ? _defaultScreenBreak : _defaultFocus;
        return l.copyWith(
          status: TimerLaneStatus.idle,
          phaseLabel: l.isScreenBreak ? 'Screen Time' : 'Focus',
          remaining: defaultTotal,
          total: defaultTotal,
        );
      });
    });
    _syncTicker();
  }

  void _skipLane(String laneId) {
    if (widget.binding != null) {
      widget.binding!.onSkip(laneId);
      return;
    }
    setState(() {
      _updateLocalLane(laneId, (l) {
        if (l.isScreenBreak) {
          return l.copyWith(
            status: TimerLaneStatus.idle,
            phaseLabel: 'Screen Time',
            remaining: _defaultScreenBreak,
            total: _defaultScreenBreak,
          );
        }
        final isFocus = l.phaseLabel == 'Focus';
        final nextDuration = isFocus ? _defaultBreak : _defaultFocus;
        return l.copyWith(
          status: TimerLaneStatus.idle,
          phaseLabel: isFocus ? 'Short Break' : 'Focus',
          remaining: nextDuration,
          total: nextDuration,
        );
      });
    });
    _syncTicker();
  }

  void _dismissAlarm(String laneId) {
    _openAlarmLaneId = null;
    if (widget.binding != null) {
      widget.binding!.onDismissAlarm(laneId);
      return;
    }
    _resetLane(laneId);
  }

  void _startBreak(String laneId) {
    _openAlarmLaneId = null;
    if (widget.binding != null) {
      widget.binding!.onStartBreak?.call(laneId);
      return;
    }
    setState(() {
      _updateLocalLane(
        laneId,
        (l) => l.copyWith(
          status: TimerLaneStatus.running,
          phaseLabel: 'Short Break',
          remaining: _defaultBreak,
          total: _defaultBreak,
        ),
      );
    });
    _syncTicker();
  }

  void _startNextFocus(String laneId) {
    _openAlarmLaneId = null;
    if (widget.binding != null) {
      if (widget.binding!.onStartNextFocus != null) {
        widget.binding!.onStartNextFocus!(laneId);
      } else {
        widget.binding!.onStart(laneId);
      }
      return;
    }
    setState(() {
      _updateLocalLane(
        laneId,
        (l) => l.copyWith(
          status: TimerLaneStatus.running,
          phaseLabel: 'Focus',
          remaining: _defaultFocus,
          total: _defaultFocus,
        ),
      );
    });
    _syncTicker();
  }

  void _updateLocalLane(
    String laneId,
    TimerLaneViewModel Function(TimerLaneViewModel) transform,
  ) {
    _localLanes = _localLanes
        .map((lane) => lane.id == laneId ? transform(lane) : lane)
        .toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    final lanes = _lanes;
    final focused = lanes.firstWhere(
      (l) => l.id == _focusedLaneId,
      orElse: () => lanes.first,
    );
    final concurrentActive = lanes
        .where((l) => l.id != focused.id && l.isActive)
        .toList(growable: false);

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 840;
        final heroSection = _buildHeroSection(
          context,
          focused: focused,
          concurrentActive: concurrentActive,
        );
        final lanesSection = _buildLanesSection(context, lanes, focused.id);

        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1080),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
              child: isWide
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 5, child: heroSection),
                        const SizedBox(width: 28),
                        Expanded(flex: 6, child: lanesSection),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        heroSection,
                        const SizedBox(height: 24),
                        lanesSection,
                      ],
                    ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildHeroSection(
    BuildContext context, {
    required TimerLaneViewModel focused,
    required List<TimerLaneViewModel> concurrentActive,
  }) {
    final palette = AppTheme.paletteOf(context);
    final accent = _accentFor(context, focused);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TimerRingDisplay(
            title: focused.title,
            phaseLabel: focused.phaseLabel,
            remaining: focused.remaining,
            total: focused.total,
            accentColor: accent,
            isRunning: focused.status == TimerLaneStatus.running,
            isPaused: focused.status == TimerLaneStatus.paused,
            isRinging: focused.status == TimerLaneStatus.ringing,
            onReset: () => _resetLane(focused.id),
            onSkip: () => _skipLane(focused.id),
          ),
          if (concurrentActive.isNotEmpty) ...[
            const SizedBox(height: 16),
            Divider(color: palette.border),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: concurrentActive.map((lane) {
                final chipAccent = _accentFor(context, lane);
                return ActionChip(
                  key: Key('concurrent_chip_${lane.id}'),
                  avatar: Icon(
                    _iconFor(lane),
                    size: 16,
                    color: chipAccent,
                  ),
                  label: Text(
                    '${lane.title} · ${formatTimerDuration(lane.remaining)}',
                    style: AppTheme.numericLabelStyle(
                      context,
                      fontSize: 12.5,
                      color: palette.inkPrimary,
                    ),
                  ),
                  backgroundColor: palette.softTint(chipAccent, alpha: 0.1),
                  side: BorderSide(color: chipAccent.withValues(alpha: 0.35)),
                  onPressed: () => _focusLane(lane.id),
                );
              }).toList(growable: false),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildLanesSection(
    BuildContext context,
    List<TimerLaneViewModel> lanes,
    String focusedId,
  ) {
    final palette = AppTheme.paletteOf(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 12),
          child: Text(
            'Timers',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: palette.inkSecondary,
                ),
          ),
        ),
        for (var i = 0; i < lanes.length; i++) ...[
          TimerLaneCard(
            laneId: lanes[i].id,
            title: lanes[i].title,
            subtitle: lanes[i].subtitle,
            icon: _iconFor(lanes[i]),
            accentColor: _accentFor(context, lanes[i]),
            status: lanes[i].status,
            remaining: lanes[i].remaining,
            phaseLabel: lanes[i].phaseLabel,
            isFocused: lanes[i].id == focusedId,
            completedToday: lanes[i].completedToday,
            dailyTarget: lanes[i].dailyTarget,
            onFocus: () => _focusLane(lanes[i].id),
            onPrimaryAction: () => _handlePrimaryAction(lanes[i]),
          ),
          if (i < lanes.length - 1) const SizedBox(height: 12),
        ],
      ],
    );
  }
}
