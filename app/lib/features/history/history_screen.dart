import 'package:material_ui/material_ui.dart';

import '../../bootstrap/contracts.dart';
import 'history_summary.dart';

/// Displays today's target progress, a rolling 7-day category breakdown,
/// and the log of completed sessions.
class HistoryScreen extends StatelessWidget {
  const HistoryScreen({
    super.key,
    required this.sessions,
    required this.settings,
    this.clock,
  });

  final Future<List<SessionRecord>> sessions;
  final Future<TimerSettings> settings;
  final DateTime Function()? clock;

  @override
  Widget build(BuildContext context) => FutureBuilder<List<SessionRecord>>(
    future: sessions,
    builder: (context, sessionSnapshot) => FutureBuilder<TimerSettings>(
      future: settings,
      builder: (context, settingsSnapshot) {
        final config = settingsSnapshot.data ?? const TimerSettings();
        final now = (clock ?? DateTime.now)();
        final hasError = sessionSnapshot.hasError || settingsSnapshot.hasError;
        final isLoading =
            sessionSnapshot.connectionState == ConnectionState.waiting &&
            !sessionSnapshot.hasData;
        final records = sessionSnapshot.data ?? const <SessionRecord>[];
        final summary = HistoryAggregator.summarize(records, now: now);

        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 28, 24, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Your rhythm',
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              const SizedBox(height: 4),
              Text(
                'Completed sessions, gathered in one place.',
                style: Theme.of(context).textTheme.bodyLarge,
              ),
              const SizedBox(height: 22),
              if (hasError)
                const _ErrorBanner(
                  message:
                      'Could not load your saved history. Try reopening the app.',
                )
              else if (isLoading)
                const Center(
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: 32),
                    child: CircularProgressIndicator(),
                  ),
                )
              else ...[
                _TodayProgressCard(
                  todayCounts: summary.todayCounts,
                  settings: config,
                ),
                const SizedBox(height: 16),
                _SevenDayCard(summary: summary),
                const SizedBox(height: 16),
                _SessionsLogCard(sessions: summary.recentSessions),
              ],
            ],
          ),
        );
      },
    ),
  );
}

class _TodayProgressCard extends StatelessWidget {
  const _TodayProgressCard({
    required this.todayCounts,
    required this.settings,
  });

  final DailyCategoryCounts todayCounts;
  final TimerSettings settings;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            "Today's focus",
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (context, constraints) {
              final work = _TargetProgress(
                label: 'Work',
                completed: todayCounts.work,
                target: settings.workTarget,
              );
              final study = _TargetProgress(
                label: 'Study',
                completed: todayCounts.study,
                target: settings.studyTarget,
              );
              if (constraints.maxWidth < 420) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [work, const SizedBox(height: 14), study],
                );
              }
              return Row(
                children: [
                  Expanded(child: work),
                  const SizedBox(width: 16),
                  Expanded(child: study),
                ],
              );
            },
          ),
          const SizedBox(height: 14),
          Semantics(
            container: true,
            excludeSemantics: true,
            label:
                'Screen breaks today: ${todayCounts.screenBreak}, no daily target',
            child: Text(
              'Screen breaks today: ${todayCounts.screenBreak} (no daily target)',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
        ],
      ),
    ),
  );
}

class _TargetProgress extends StatelessWidget {
  const _TargetProgress({
    required this.label,
    required this.completed,
    required this.target,
  });

  final String label;
  final int completed;
  final int target;

  @override
  Widget build(BuildContext context) {
    final progress = target <= 0 ? 0.0 : (completed / target).clamp(0.0, 1.0);
    return Semantics(
      container: true,
      excludeSemantics: true,
      label: '$label: $completed of $target completed today',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('$label  $completed/$target'),
          const SizedBox(height: 8),
          LinearProgressIndicator(value: progress),
        ],
      ),
    );
  }
}

class _SevenDayCard extends StatelessWidget {
  const _SevenDayCard({required this.summary});

  final HistorySummary summary;

  @override
  Widget build(BuildContext context) {
    final totals = summary.sevenDayTotals;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Last 7 days',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 6),
            Text(
              'Work ${totals.work}  ·  Study ${totals.study}  ·  Screen break ${totals.screenBreak}',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 14),
            for (var i = 0; i < summary.lastSevenDays.length; i++) ...[
              if (i > 0) const Divider(height: 16),
              _DayCountRow(
                counts: summary.lastSevenDays[i],
                today: summary.today,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _DayCountRow extends StatelessWidget {
  const _DayCountRow({required this.counts, required this.today});

  final DailyCategoryCounts counts;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final label = _relativeDayLabel(counts.day, today);
    final isoDate = _formatIsoDay(counts.day);
    return Semantics(
      container: true,
      excludeSemantics: true,
      label:
          '$label ($isoDate): Work ${counts.work}, Study ${counts.study}, Screen break ${counts.screenBreak}',
      child: Row(
        children: [
          Expanded(
            flex: 3,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: Theme.of(context).textTheme.bodyMedium),
                Text(isoDate, style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
          Expanded(
            flex: 4,
            child: Wrap(
              alignment: WrapAlignment.end,
              spacing: 12,
              runSpacing: 4,
              children: [
                _CountChip(label: 'Work', count: counts.work),
                _CountChip(label: 'Study', count: counts.study),
                _CountChip(label: 'Break', count: counts.screenBreak),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CountChip extends StatelessWidget {
  const _CountChip({required this.label, required this.count});

  final String label;
  final int count;

  @override
  Widget build(BuildContext context) => Text(
    '$label $count',
    style: Theme.of(context).textTheme.bodySmall?.copyWith(
      fontWeight: count > 0 ? FontWeight.w600 : FontWeight.w400,
    ),
  );
}

class _SessionsLogCard extends StatelessWidget {
  const _SessionsLogCard({required this.sessions});

  final List<SessionRecord> sessions;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Completed sessions',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 12),
          if (sessions.isEmpty)
            Semantics(
              container: true,
              excludeSemantics: true,
              label: 'Empty history: no completed sessions yet',
              child: const Text(
                'No completed sessions yet. Completed Work, Study, and Screen break sessions will appear here.',
              ),
            )
          else
            Column(
              children: sessions
                  .map(
                    (record) => ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(_categoryIcon(record.category)),
                      title: Text(_categoryName(record.category)),
                      subtitle: Text(_formatIsoDay(record.creditedDay)),
                    ),
                  )
                  .toList(),
            ),
        ],
      ),
    ),
  );
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      container: true,
      excludeSemantics: true,
      liveRegion: true,
      label: 'Error: $message',
      child: Card(
        color: scheme.errorContainer,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Icon(Icons.error_outline, color: scheme.onErrorContainer),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  message,
                  style: TextStyle(color: scheme.onErrorContainer),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String _relativeDayLabel(DateTime day, DateTime today) {
  final yesterday = DateTime(today.year, today.month, today.day - 1);
  if (day == today) return 'Today';
  if (day == yesterday) return 'Yesterday';
  return const [
    'Mon',
    'Tue',
    'Wed',
    'Thu',
    'Fri',
    'Sat',
    'Sun',
  ][day.weekday - 1];
}

String _formatIsoDay(DateTime day) =>
    '${day.year.toString().padLeft(4, '0')}-'
    '${day.month.toString().padLeft(2, '0')}-'
    '${day.day.toString().padLeft(2, '0')}';

String _categoryName(TimerCategory category) => switch (category) {
  TimerCategory.work => 'Work',
  TimerCategory.study => 'Study',
  TimerCategory.screenBreak => 'Screen break',
};

IconData _categoryIcon(TimerCategory category) => switch (category) {
  TimerCategory.work => Icons.work_outline,
  TimerCategory.study => Icons.menu_book_outlined,
  TimerCategory.screenBreak => Icons.visibility_outlined,
};
