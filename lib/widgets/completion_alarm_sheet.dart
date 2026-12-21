import 'dart:async';

import 'package:composite_pomodoro/theme/app_theme.dart';
import 'package:composite_pomodoro/widgets/timer_ring_display.dart';
import 'package:material_ui/material_ui.dart';

/// Prominent completion modal displayed when a timer finishes and rings.
///
/// Supports:
/// - Large **Dismiss Bell** button to silence the alarm.
/// - Work/Study break launch CTA (e.g., Short Break or Long Break).
/// - Explicit 20-20-20 eye-break guidance (`Look 20 feet / ~6 metres away for
///   20 seconds`) with an optional live 20-second rest countdown.
class CompletionAlarmSheet extends StatefulWidget {
  const CompletionAlarmSheet({
    super.key,
    required this.timerTitle,
    required this.completedPhaseLabel,
    required this.accentColor,
    required this.isScreenBreak,
    required this.onDismissBell,
    this.breakCtaLabel,
    this.onStartBreak,
    this.nextFocusCtaLabel,
    this.onStartNextFocus,
    this.onStartEyeRest,
    this.eyeRestDuration = const Duration(seconds: 20),
  });

  final String timerTitle;
  final String completedPhaseLabel;
  final Color accentColor;
  final bool isScreenBreak;
  final VoidCallback onDismissBell;

  /// Optional CTA label for launching a Pomodoro break (e.g., "Start 5m Short Break").
  final String? breakCtaLabel;
  final VoidCallback? onStartBreak;

  /// Optional CTA label for launching the next focus session after a break ends.
  final String? nextFocusCtaLabel;
  final VoidCallback? onStartNextFocus;

  /// Optional callback invoked when the user starts the 20-second eye rest.
  final VoidCallback? onStartEyeRest;
  final Duration eyeRestDuration;

  @override
  State<CompletionAlarmSheet> createState() => _CompletionAlarmSheetState();
}

class _CompletionAlarmSheetState extends State<CompletionAlarmSheet>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseController;
  Timer? _eyeRestTimer;
  int? _eyeRestSecondsRemaining;
  bool _eyeRestFinished = false;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _eyeRestTimer?.cancel();
    _pulseController.dispose();
    super.dispose();
  }

  void _startEyeRestCountdown() {
    _eyeRestTimer?.cancel();
    widget.onStartEyeRest?.call();
    setState(() {
      _eyeRestFinished = false;
      _eyeRestSecondsRemaining = widget.eyeRestDuration.inSeconds;
    });

    _eyeRestTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() {
        final current = _eyeRestSecondsRemaining ?? 0;
        if (current <= 1) {
          _eyeRestSecondsRemaining = 0;
          _eyeRestFinished = true;
          timer.cancel();
        } else {
          _eyeRestSecondsRemaining = current - 1;
        }
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppTheme.paletteOf(context);
    final bottomPadding = MediaQuery.viewInsetsOf(context).bottom;

    return Container(
      key: const Key('completion_alarm_sheet'),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        border: Border.all(color: palette.border),
      ),
      padding: EdgeInsets.fromLTRB(24, 16, 24, 24 + bottomPadding),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: palette.border,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
            const SizedBox(height: 20),
            Center(
              child: AnimatedBuilder(
                animation: _pulseController,
                builder: (context, child) {
                  final scale = 1.0 + (_pulseController.value * 0.08);
                  return Transform.scale(scale: scale, child: child);
                },
                child: Container(
                  width: 68,
                  height: 68,
                  decoration: BoxDecoration(
                    color: palette.softTint(widget.accentColor, alpha: 0.16),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: widget.accentColor.withValues(alpha: 0.45),
                      width: 1.5,
                    ),
                  ),
                  child: Icon(
                    widget.isScreenBreak
                        ? Icons.visibility_outlined
                        : Icons.notifications_active_rounded,
                    color: widget.accentColor,
                    size: 32,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              '${widget.timerTitle} Complete',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
            ),
            const SizedBox(height: 6),
            Text(
              '${widget.completedPhaseLabel} finished · Alarm ringing',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: palette.inkSecondary,
                  ),
            ),
            if (widget.isScreenBreak) ...[
              const SizedBox(height: 20),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: palette.softTint(widget.accentColor, alpha: 0.08),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: widget.accentColor.withValues(alpha: 0.25),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      '20-20-20 Eye Break',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            color: widget.accentColor,
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Look 20 feet / ~6 metres away for 20 seconds',
                      key: const Key('eye_break_guidance_text'),
                      style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                            fontWeight: FontWeight.w500,
                          ),
                    ),
                    const SizedBox(height: 12),
                    if (_eyeRestSecondsRemaining == null)
                      OutlinedButton.icon(
                        key: const Key('start_eye_rest_button'),
                        onPressed: _startEyeRestCountdown,
                        icon: const Icon(Icons.timer_outlined, size: 18),
                        label: Text(
                          'Start ${widget.eyeRestDuration.inSeconds}s Eye Rest',
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: widget.accentColor,
                          side: BorderSide(
                            color: widget.accentColor.withValues(alpha: 0.5),
                          ),
                        ),
                      )
                    else
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: palette.surface,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: palette.border),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              _eyeRestFinished
                                  ? 'Eye rest complete!'
                                  : 'Relax your gaze…',
                              style: Theme.of(context)
                                  .textTheme
                                  .bodyMedium
                                  ?.copyWith(
                                    color: _eyeRestFinished
                                        ? widget.accentColor
                                        : palette.inkPrimary,
                                    fontWeight: FontWeight.w600,
                                  ),
                            ),
                            Text(
                              formatTimerDuration(
                                Duration(seconds: _eyeRestSecondsRemaining ?? 0),
                              ),
                              key: const Key('eye_rest_countdown_text'),
                              style: AppTheme.numericLabelStyle(
                                context,
                                fontSize: 18,
                                color: widget.accentColor,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 22),
            FilledButton.icon(
              key: const Key('dismiss_bell_button'),
              onPressed: widget.onDismissBell,
              icon: const Icon(Icons.notifications_off_rounded, size: 22),
              label: const Text('Dismiss Bell'),
              style: FilledButton.styleFrom(
                backgroundColor: widget.accentColor,
                foregroundColor: Colors.white,
                minimumSize: const Size.fromHeight(54),
                textStyle: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            if (widget.nextFocusCtaLabel != null &&
                widget.onStartNextFocus != null) ...[
              const SizedBox(height: 10),
              OutlinedButton.icon(
                key: const Key('start_next_focus_cta_button'),
                onPressed: widget.onStartNextFocus,
                icon: const Icon(Icons.play_arrow_rounded, size: 20),
                label: Text(widget.nextFocusCtaLabel!),
                style: OutlinedButton.styleFrom(
                  foregroundColor: widget.accentColor,
                  side: BorderSide(
                    color: widget.accentColor.withValues(alpha: 0.45),
                  ),
                  minimumSize: const Size.fromHeight(48),
                ),
              ),
            ] else if (widget.breakCtaLabel != null &&
                widget.onStartBreak != null) ...[
              const SizedBox(height: 10),
              OutlinedButton.icon(
                key: const Key('start_break_cta_button'),
                onPressed: widget.onStartBreak,
                icon: const Icon(Icons.coffee_outlined, size: 20),
                label: Text(widget.breakCtaLabel!),
                style: OutlinedButton.styleFrom(
                  foregroundColor: widget.accentColor,
                  side: BorderSide(
                    color: widget.accentColor.withValues(alpha: 0.45),
                  ),
                  minimumSize: const Size.fromHeight(48),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
