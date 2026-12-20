import 'dart:math' as math;

import 'package:composite_pomodoro/theme/app_theme.dart';
import 'package:material_ui/material_ui.dart';

/// Formats a [Duration] as `MM:SS` with zero-padded minutes and seconds.
String formatTimerDuration(Duration duration) {
  final totalSeconds = math.max(0, duration.inSeconds);
  final minutes = totalSeconds ~/ 60;
  final seconds = totalSeconds % 60;
  final mm = minutes.toString().padLeft(2, '0');
  final ss = seconds.toString().padLeft(2, '0');
  return '$mm:$ss';
}

/// Large circular hero countdown display with tabular numerals and quiet
/// Reset / Skip controls for the currently focused timer.
class TimerRingDisplay extends StatelessWidget {
  const TimerRingDisplay({
    super.key,
    required this.title,
    required this.phaseLabel,
    required this.remaining,
    required this.total,
    required this.accentColor,
    this.isRunning = false,
    this.isPaused = false,
    this.isRinging = false,
    this.onReset,
    this.onSkip,
    this.size = 244,
  });

  final String title;
  final String phaseLabel;
  final Duration remaining;
  final Duration total;
  final Color accentColor;
  final bool isRunning;
  final bool isPaused;
  final bool isRinging;
  final VoidCallback? onReset;
  final VoidCallback? onSkip;
  final double size;

  double get _progress {
    if (total.inMilliseconds <= 0) return 0.0;
    final ratio = remaining.inMilliseconds / total.inMilliseconds;
    return ratio.clamp(0.0, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppTheme.paletteOf(context);
    final formattedTime = formatTimerDuration(remaining);
    final statusSuffix = isRinging
        ? ' · Ringing'
        : isPaused
            ? ' · Paused'
            : '';

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: size,
          height: size,
          child: CustomPaint(
            painter: _TimerRingPainter(
              progress: _progress,
              accentColor: accentColor,
              trackColor: palette.surfaceMuted,
              isRunning: isRunning,
            ),
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: palette.softTint(accentColor, alpha: 0.13),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '$phaseLabel$statusSuffix',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.labelMedium?.copyWith(
                              color: accentColor,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 0.2,
                            ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Semantics(
                      label: '$title countdown $formattedTime',
                      child: Text(
                        formattedTime,
                        key: const Key('hero_countdown_text'),
                        style: AppTheme.countdownStyle(
                          context,
                          fontSize: 52,
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: palette.inkSecondary,
                            fontWeight: FontWeight.w500,
                          ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextButton.icon(
              key: const Key('hero_reset_button'),
              onPressed: onReset,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Reset'),
              style: TextButton.styleFrom(
                foregroundColor: palette.inkSecondary,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
              ),
            ),
            const SizedBox(width: 8),
            TextButton.icon(
              key: const Key('hero_skip_button'),
              onPressed: onSkip,
              icon: const Icon(Icons.skip_next_rounded, size: 18),
              label: const Text('Skip'),
              style: TextButton.styleFrom(
                foregroundColor: palette.inkSecondary,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _TimerRingPainter extends CustomPainter {
  _TimerRingPainter({
    required this.progress,
    required this.accentColor,
    required this.trackColor,
    required this.isRunning,
  });

  final double progress;
  final Color accentColor;
  final Color trackColor;
  final bool isRunning;

  @override
  void paint(Canvas canvas, Size size) {
    const strokeWidth = 10.0;
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) - strokeWidth) / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);

    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    canvas.drawCircle(center, radius, trackPaint);

    if (progress <= 0) return;

    final activePaint = Paint()
      ..color = accentColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    const startAngle = -math.pi / 2;
    final sweepAngle = 2 * math.pi * progress;
    canvas.drawArc(rect, startAngle, sweepAngle, false, activePaint);

    if (isRunning && progress < 1.0) {
      final tipAngle = startAngle + sweepAngle;
      final tipCenter = Offset(
        center.dx + radius * math.cos(tipAngle),
        center.dy + radius * math.sin(tipAngle),
      );
      final glowPaint = Paint()
        ..color = accentColor.withValues(alpha: 0.25)
        ..style = PaintingStyle.fill;
      canvas.drawCircle(tipCenter, 9, glowPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _TimerRingPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.accentColor != accentColor ||
        oldDelegate.trackColor != trackColor ||
        oldDelegate.isRunning != isRunning;
  }
}
