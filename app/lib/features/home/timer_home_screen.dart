import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:material_ui/material_ui.dart';

import '../../bootstrap/contracts.dart';

/// Home for the three independent ways to start a timer.
///
/// This widget only talks to the shared timer and local storage contracts. The
/// platform implementation remains responsible for durable background timing.
class TimerHomeScreen extends StatefulWidget {
  const TimerHomeScreen({
    super.key,
    required this.timer,
    required this.settings,
    required this.sessions,
    required this.onCompletedOrStopped,
    this.showAndroidReadiness,
  });

  final TimerPort timer;
  final Future<TimerSettings> settings;
  final Future<List<SessionRecord>> sessions;
  final VoidCallback onCompletedOrStopped;

  /// Override for previews/tests; otherwise shown automatically on Android.
  final bool? showAndroidReadiness;

  @override
  State<TimerHomeScreen> createState() => _TimerHomeScreenState();
}

class _TimerHomeScreenState extends State<TimerHomeScreen> {
  TimerStatus? _lastStatus;

  @override
  void initState() {
    super.initState();
    _lastStatus = widget.timer.snapshot.value.status;
    widget.timer.snapshot.addListener(_observeTimer);
  }

  @override
  void didUpdateWidget(covariant TimerHomeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.timer != widget.timer) {
      oldWidget.timer.snapshot.removeListener(_observeTimer);
      _lastStatus = widget.timer.snapshot.value.status;
      widget.timer.snapshot.addListener(_observeTimer);
    }
  }

  @override
  void dispose() {
    widget.timer.snapshot.removeListener(_observeTimer);
    super.dispose();
  }

  void _observeTimer() {
    final status = widget.timer.snapshot.value.status;
    if (status == TimerStatus.finished && _lastStatus != TimerStatus.finished) {
      widget.onCompletedOrStopped();
    }
    _lastStatus = status;
  }

  Future<void> _start(TimerCategory category, TimerSettings settings) async {
    final current = widget.timer.snapshot.value;
    if (current.status == TimerStatus.running ||
        current.status == TimerStatus.paused) {
      final replace = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Replace the active timer?'),
          content: Text(
            '${_categoryName(current.category)} is ${current.status == TimerStatus.paused ? 'paused' : 'running'}. Starting ${_categoryName(category)} will stop it.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Keep current'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Replace timer'),
            ),
          ],
        ),
      );
      if (replace != true || !mounted) return;
    }
    await widget.timer.start(category, settings);
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<TimerSettings>(
    future: widget.settings,
    builder: (context, settingsResult) {
      final settings = settingsResult.data ?? const TimerSettings();
      return ValueListenableBuilder<TimerSnapshot>(
        valueListenable: widget.timer.snapshot,
        builder: (context, snapshot, _) => FutureBuilder<List<SessionRecord>>(
          future: widget.sessions,
          builder: (context, sessionResult) {
            final sessions = sessionResult.data ?? const <SessionRecord>[];
            final today = _today();
            final workDone = _countToday(sessions, TimerCategory.work, today);
            final studyDone = _countToday(sessions, TimerCategory.study, today);
            return LayoutBuilder(
              builder: (context, constraints) {
                final wide = constraints.maxWidth >= 740;
                return SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(
                    wide ? 36 : 20,
                    28,
                    wide ? 36 : 20,
                    32,
                  ),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1040),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'Make room to focus',
                            style: Theme.of(context).textTheme.headlineMedium
                                ?.copyWith(fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            'A calmer rhythm for the work in front of you.',
                            style: Theme.of(context).textTheme.bodyLarge
                                ?.copyWith(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
                                ),
                          ),
                          const SizedBox(height: 24),
                          _CountdownPanel(
                            snapshot: snapshot,
                            timer: widget.timer,
                            onStopped: widget.onCompletedOrStopped,
                          ),
                          const SizedBox(height: 22),
                          Text(
                            'Choose your timer',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const SizedBox(height: 12),
                          _StartAreas(
                            wide: wide,
                            onWork: () => _start(TimerCategory.work, settings),
                            onStudy: () =>
                                _start(TimerCategory.study, settings),
                            onScreenBreak: () =>
                                _start(TimerCategory.screenBreak, settings),
                            focusMinutes: settings.focusMinutes,
                          ),
                          const SizedBox(height: 20),
                          _ProgressPanel(
                            work: workDone,
                            workTarget: settings.workTarget,
                            study: studyDone,
                            studyTarget: settings.studyTarget,
                          ),
                          if (widget.showAndroidReadiness ??
                              (defaultTargetPlatform ==
                                  TargetPlatform.android)) ...[
                            const SizedBox(height: 14),
                            const _AndroidReadinessCard(),
                          ],
                        ],
                      ),
                    ),
                  ),
                );
              },
            );
          },
        ),
      );
    },
  );
}

class _CountdownPanel extends StatelessWidget {
  const _CountdownPanel({
    required this.snapshot,
    required this.timer,
    required this.onStopped,
  });
  final TimerSnapshot snapshot;
  final TimerPort timer;
  final VoidCallback onStopped;

  @override
  Widget build(BuildContext context) {
    final active =
        snapshot.status == TimerStatus.running ||
        snapshot.status == TimerStatus.paused;
    final finished = snapshot.status == TimerStatus.finished;
    final title = active || finished
        ? _categoryName(snapshot.category)
        : 'Ready when you are';
    final clock = _formatDuration(snapshot.remaining);
    return Card(
      color: Theme.of(context).colorScheme.surface,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: Column(
          children: [
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 5),
            Text(
              _phaseName(snapshot.phase),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            Semantics(
              label: active ? '$title time remaining, $clock' : title,
              liveRegion: true,
              child: Text(
                active || finished ? clock : '25:00',
                style: Theme.of(context).textTheme.displayLarge?.copyWith(
                  fontWeight: FontWeight.w300,
                  letterSpacing: 3,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            const SizedBox(height: 12),
            if (active)
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 10,
                runSpacing: 8,
                children: [
                  FilledButton.tonalIcon(
                    onPressed: () => snapshot.status == TimerStatus.paused
                        ? timer.resume()
                        : timer.pause(),
                    icon: Icon(
                      snapshot.status == TimerStatus.paused
                          ? Icons.play_arrow_rounded
                          : Icons.pause_rounded,
                    ),
                    label: Text(
                      snapshot.status == TimerStatus.paused
                          ? 'Resume'
                          : 'Pause',
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: () async {
                      await timer.stop();
                      onStopped();
                    },
                    icon: const Icon(Icons.stop_rounded),
                    label: const Text('Stop'),
                  ),
                ],
              )
            else if (finished)
              Text(
                snapshot.category == TimerCategory.screenBreak
                    ? 'Look 20 feet (about 6 metres) away for 20 seconds.'
                    : 'Session complete. Take a moment before your next one.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium,
              )
            else
              Text(
                'Choose a focus area below to begin.',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _StartAreas extends StatelessWidget {
  const _StartAreas({
    required this.wide,
    required this.onWork,
    required this.onStudy,
    required this.onScreenBreak,
    required this.focusMinutes,
  });
  final bool wide;
  final VoidCallback onWork;
  final VoidCallback onStudy;
  final VoidCallback onScreenBreak;
  final int focusMinutes;

  @override
  Widget build(BuildContext context) {
    final cards = [
      _StartCard(
        title: 'Work',
        detail: '$focusMinutes min focus',
        description: 'A focused work session',
        icon: Icons.work_outline_rounded,
        tint: const Color(0xffe6eee8),
        onStart: onWork,
      ),
      _StartCard(
        title: 'Study',
        detail: '$focusMinutes min focus',
        description: 'A focused study session',
        icon: Icons.menu_book_outlined,
        tint: const Color(0xffece9f3),
        onStart: onStudy,
      ),
      _StartCard(
        title: 'Screen break',
        detail: '20 minutes',
        description: 'Finish with a 20-20-20 eye break',
        icon: Icons.visibility_outlined,
        tint: const Color(0xfff2eadc),
        onStart: onScreenBreak,
      ),
    ];
    if (wide) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < cards.length; i++) ...[
            if (i > 0) const SizedBox(width: 12),
            Expanded(child: cards[i]),
          ],
        ],
      );
    }
    return Column(
      children: [
        for (var i = 0; i < cards.length; i++) ...[
          if (i > 0) const SizedBox(height: 10),
          cards[i],
        ],
      ],
    );
  }
}

class _StartCard extends StatelessWidget {
  const _StartCard({
    required this.title,
    required this.detail,
    required this.description,
    required this.icon,
    required this.tint,
    required this.onStart,
  });
  final String title;
  final String detail;
  final String description;
  final IconData icon;
  final Color tint;
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                backgroundColor: tint,
                child: Icon(icon, color: Theme.of(context).colorScheme.primary),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            detail,
            style: Theme.of(context).textTheme.bodyLarge
                ?.copyWith(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 3),
          Text(
            description,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: FilledButton.tonalIcon(
              onPressed: onStart,
              icon: const Icon(Icons.play_arrow_rounded),
              label: Text('Start $title'),
            ),
          ),
        ],
      ),
    ),
  );
}

class _ProgressPanel extends StatelessWidget {
  const _ProgressPanel({
    required this.work,
    required this.workTarget,
    required this.study,
    required this.studyTarget,
  });
  final int work;
  final int workTarget;
  final int study;
  final int studyTarget;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text("Today's focus", style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (context, constraints) {
              final vertical = constraints.maxWidth < 430;
              final workProgress = _TargetProgress(
                label: 'Work',
                complete: work,
                target: workTarget,
                color: const Color(0xff496c5b),
              );
              final studyProgress = _TargetProgress(
                label: 'Study',
                complete: study,
                target: studyTarget,
                color: const Color(0xff76628f),
              );
              return vertical
                  ? Column(
                      children: [
                        workProgress,
                        const SizedBox(height: 14),
                        studyProgress,
                      ],
                    )
                  : Row(
                      children: [
                        Expanded(child: workProgress),
                        const SizedBox(width: 22),
                        Expanded(child: studyProgress),
                      ],
                    );
            },
          ),
        ],
      ),
    ),
  );
}

class _TargetProgress extends StatelessWidget {
  const _TargetProgress({
    required this.label,
    required this.complete,
    required this.target,
    required this.color,
  });
  final String label;
  final int complete;
  final int target;
  final Color color;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          Expanded(child: Text(label)),
          Text(
            '$complete/$target',
            style: Theme.of(context).textTheme.titleSmall
                ?.copyWith(fontWeight: FontWeight.w600),
          ),
        ],
      ),
      const SizedBox(height: 7),
      Semantics(
        label: '$label progress: $complete of $target sessions',
        child: LinearProgressIndicator(
          value: target == 0 ? 0 : (complete / target).clamp(0, 1),
          color: color,
          minHeight: 7,
          borderRadius: BorderRadius.circular(8),
        ),
      ),
    ],
  );
}

class _AndroidReadinessCard extends StatelessWidget {
  const _AndroidReadinessCard();

  @override
  Widget build(BuildContext context) => Card(
    child: ListTile(
      leading: const Icon(Icons.notifications_active_outlined),
      title: const Text('Keep your timer reliable on Android'),
      subtitle: const Text(
        'Allow notifications and exact alarms so a running timer can alert you on time.',
      ),
      trailing: TextButton(
        onPressed: () => showDialog<void>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Android timer access'),
            content: const Text(
              'In Android Settings, allow notifications for Focus Timer and allow alarms and reminders. Return here afterward so the app can check access again.',
            ),
            actions: [
              FilledButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Got it'),
              ),
            ],
          ),
        ),
        child: const Text('Review setup'),
      ),
      isThreeLine: true,
    ),
  );
}

int _countToday(
  List<SessionRecord> sessions,
  TimerCategory category,
  DateTime today,
) => sessions
    .where(
      (record) =>
          record.category == category &&
          record.creditedDay.year == today.year &&
          record.creditedDay.month == today.month &&
          record.creditedDay.day == today.day,
    )
    .length;

DateTime _today() {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day);
}

String _categoryName(TimerCategory category) => switch (category) {
  TimerCategory.work => 'Work',
  TimerCategory.study => 'Study',
  TimerCategory.screenBreak => 'Screen break',
};

String _phaseName(TimerPhase phase) => switch (phase) {
  TimerPhase.focus => 'Focus session',
  TimerPhase.shortBreak => 'Short break',
  TimerPhase.longBreak => 'Long break',
  TimerPhase.screenTime => 'Screen-time timer',
};

String _formatDuration(Duration duration) {
  final seconds = duration.inSeconds < 0 ? 0 : duration.inSeconds;
  return '${(seconds ~/ 60).toString().padLeft(2, '0')}:${(seconds % 60).toString().padLeft(2, '0')}';
}
