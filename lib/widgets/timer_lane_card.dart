import 'dart:math' as math;

import 'package:composite_pomodoro/theme/app_theme.dart';
import 'package:composite_pomodoro/widgets/timer_ring_display.dart';
import 'package:material_ui/material_ui.dart';

/// Lifecycle status for a timer lane.
enum TimerLaneStatus {
  idle,
  running,
  paused,
  ringing,
}

/// A clearly separated, always-visible start card for one of the three timers
/// (Work Pomodoro, Study Pomodoro, or Screen-break 20-20-20).
class TimerLaneCard extends StatelessWidget {
  const TimerLaneCard({
    super.key,
    required this.laneId,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.accentColor,
    required this.status,
    required this.remaining,
    required this.phaseLabel,
    required this.isFocused,
    required this.onFocus,
    required this.onPrimaryAction,
    this.completedToday = 0,
    this.dailyTarget,
  });

  final String laneId;
  final String title;
  final String subtitle;
  final IconData icon;
  final Color accentColor;
  final TimerLaneStatus status;
  final Duration remaining;
  final String phaseLabel;
  final bool isFocused;
  final VoidCallback onFocus;
  final VoidCallback onPrimaryAction;

  /// Number of sessions completed today. Ignored when [dailyTarget] is null.
  final int completedToday;

  /// Daily target count (e.g. 6 for Work/Study). Null for Screen-break so no
  /// daily target is rendered.
  final int? dailyTarget;

  String get _actionLabel {
    return switch (status) {
      TimerLaneStatus.idle => 'Start',
      TimerLaneStatus.running => 'Pause',
      TimerLaneStatus.paused => 'Resume',
      TimerLaneStatus.ringing => 'Dismiss',
    };
  }

  IconData get _actionIcon {
    return switch (status) {
      TimerLaneStatus.idle => Icons.play_arrow_rounded,
      TimerLaneStatus.running => Icons.pause_rounded,
      TimerLaneStatus.paused => Icons.play_arrow_rounded,
      TimerLaneStatus.ringing => Icons.notifications_off_rounded,
    };
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppTheme.paletteOf(context);
    final isActive = status != TimerLaneStatus.idle;
    final hasTarget = dailyTarget != null && dailyTarget! > 0;

    final borderColor = isFocused
        ? accentColor.withValues(alpha: 0.75)
        : isActive
            ? accentColor.withValues(alpha: 0.45)
            : palette.border;

    final cardBackground = isFocused
        ? Color.alphaBlend(
            palette.softTint(accentColor, alpha: 0.04),
            palette.surface,
          )
        : palette.surface;

    return Material(
      color: cardBackground,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(
          color: borderColor,
          width: isFocused ? 1.6 : 1.0,
        ),
      ),
      child: InkWell(
        key: Key('lane_card_$laneId'),
        onTap: onFocus,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: palette.softTint(accentColor, alpha: 0.14),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(icon, color: accentColor, size: 22),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                            ),
                            if (isActive) ...[
                              const SizedBox(width: 8),
                              _StatusPill(
                                label:
                                    '${formatTimerDuration(remaining)} · $phaseLabel',
                                color: accentColor,
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          subtitle,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  _PrimaryLaneButton(
                    key: Key('lane_action_$laneId'),
                    label: _actionLabel,
                    icon: _actionIcon,
                    accentColor: accentColor,
                    isRunning: status == TimerLaneStatus.running,
                    onPressed: onPrimaryAction,
                  ),
                ],
              ),
              if (hasTarget) ...[
                const SizedBox(height: 14),
                _DailyTargetProgress(
                  laneId: laneId,
                  completed: completedToday,
                  target: dailyTarget!,
                  accentColor: accentColor,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({
    required this.label,
    required this.color,
  });

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final palette = AppTheme.paletteOf(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: palette.softTint(color, alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: AppTheme.numericLabelStyle(
          context,
          fontSize: 11.5,
          color: color,
        ),
      ),
    );
  }
}

class _PrimaryLaneButton extends StatelessWidget {
  const _PrimaryLaneButton({
    super.key,
    required this.label,
    required this.icon,
    required this.accentColor,
    required this.isRunning,
    required this.onPressed,
  });

  final String label;
  final IconData icon;
  final Color accentColor;
  final bool isRunning;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    if (isRunning) {
      return OutlinedButton.icon(
        onPressed: onPressed,
        icon: Icon(icon, size: 18),
        label: Text(label),
        style: OutlinedButton.styleFrom(
          foregroundColor: accentColor,
          side: BorderSide(color: accentColor.withValues(alpha: 0.55)),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          minimumSize: const Size(100, 42),
        ),
      );
    }

    return FilledButton.icon(
      onPressed: onPressed,
      icon: Icon(icon, size: 18),
      label: Text(label),
      style: FilledButton.styleFrom(
        backgroundColor: accentColor,
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        minimumSize: const Size(100, 42),
      ),
    );
  }
}

class _DailyTargetProgress extends StatelessWidget {
  const _DailyTargetProgress({
    required this.laneId,
    required this.completed,
    required this.target,
    required this.accentColor,
  });

  final String laneId;
  final int completed;
  final int target;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    final palette = AppTheme.paletteOf(context);
    final pipCount = math.min(target, 12);
    final filledPips = completed.clamp(0, pipCount);

    return Row(
      children: [
        Text(
          'Today',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: palette.inkSecondary,
                fontWeight: FontWeight.w500,
              ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Row(
            children: List.generate(pipCount, (index) {
              final isFilled = index < filledPips;
              return Expanded(
                child: Container(
                  height: 7,
                  margin: EdgeInsets.only(right: index == pipCount - 1 ? 0 : 5),
                  decoration: BoxDecoration(
                    color: isFilled ? accentColor : palette.surfaceMuted,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              );
            }),
          ),
        ),
        const SizedBox(width: 10),
        Text(
          '$completed/$target',
          key: Key('lane_target_$laneId'),
          style: AppTheme.numericLabelStyle(
            context,
            fontSize: 13,
            color: completed >= target ? accentColor : palette.inkSecondary,
          ),
        ),
      ],
    );
  }
}
