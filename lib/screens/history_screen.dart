import 'package:composite_pomodoro/theme/app_theme.dart';
import 'package:composite_pomodoro/widgets/weekly_activity_chart.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

enum HistoryCategory { work, study, screenBreak }

@immutable
class HistorySession {
  const HistorySession({required this.category, required this.completedAt});
  final HistoryCategory category;
  final DateTime completedAt;
}

/// Optional connection to the app's repository/controller. Records are
/// immutable snapshots so this screen remains straightforward to preview.
class HistoryScreenBinding {
  const HistoryScreenBinding({
    required this.listenable,
    required this.readSessions,
    this.workTarget = 6,
    this.studyTarget = 6,
  });
  final Listenable listenable;
  final List<HistorySession> Function() readSessions;
  final int workTarget;
  final int studyTarget;
}

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key, this.binding, this.sessions = const [], this.workTarget = 6, this.studyTarget = 6});
  final HistoryScreenBinding? binding;
  final List<HistorySession> sessions;
  final int workTarget;
  final int studyTarget;

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  @override
  void initState() {
    super.initState();
    widget.binding?.listenable.addListener(_changed);
  }

  @override
  void didUpdateWidget(covariant HistoryScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.binding?.listenable != widget.binding?.listenable) {
      oldWidget.binding?.listenable.removeListener(_changed);
      widget.binding?.listenable.addListener(_changed);
    }
  }

  @override
  void dispose() {
    widget.binding?.listenable.removeListener(_changed);
    super.dispose();
  }

  void _changed() { if (mounted) setState(() {}); }

  List<HistorySession> get _sessions => List.of(widget.binding?.readSessions() ?? widget.sessions)
    ..sort((a, b) => b.completedAt.compareTo(a.completedAt));

  @override
  Widget build(BuildContext context) {
    final sessions = _sessions;
    final now = DateTime.now();
    final today = sessions.where((s) => _sameDay(s.completedAt, now)).toList();
    int count(HistoryCategory category, [Iterable<HistorySession>? source]) =>
        (source ?? today).where((s) => s.category == category).length;
    final workTarget = widget.binding?.workTarget ?? widget.workTarget;
    final studyTarget = widget.binding?.studyTarget ?? widget.studyTarget;
    final weekly = <WeeklyActivityDay>[];
    for (var offset = 6; offset >= 0; offset--) {
      final date = DateTime(now.year, now.month, now.day).subtract(Duration(days: offset));
      final daySessions = sessions.where((s) => _sameDay(s.completedAt, date));
      weekly.add(WeeklyActivityDay(
        date: date,
        work: count(HistoryCategory.work, daySessions),
        study: count(HistoryCategory.study, daySessions),
        screenBreak: count(HistoryCategory.screenBreak, daySessions),
      ));
    }
    final grouped = <DateTime, List<HistorySession>>{};
    for (final session in sessions) {
      final key = DateTime(session.completedAt.year, session.completedAt.month, session.completedAt.day);
      (grouped[key] ??= []).add(session);
    }

    return Scaffold(
      appBar: AppBar(title: const Text('History')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
        children: [
          Text('TODAY', style: Theme.of(context).textTheme.labelMedium?.copyWith(letterSpacing: 1.2)),
          const SizedBox(height: 12),
          _TodayCard(work: count(HistoryCategory.work), workTarget: workTarget,
            study: count(HistoryCategory.study), studyTarget: studyTarget,
            screenBreak: count(HistoryCategory.screenBreak)),
          const SizedBox(height: 28),
          Text('WEEKLY ACTIVITY', style: Theme.of(context).textTheme.labelMedium?.copyWith(letterSpacing: 1.2)),
          const SizedBox(height: 12),
          _Panel(child: WeeklyActivityChart(days: weekly)),
          const SizedBox(height: 28),
          Text('SESSION LOG', style: Theme.of(context).textTheme.labelMedium?.copyWith(letterSpacing: 1.2)),
          const SizedBox(height: 12),
          if (grouped.isEmpty)
            const _Panel(child: Padding(padding: EdgeInsets.all(18), child: Text('Completed sessions will appear here.')))
          else
            for (final entry in grouped.entries) ...[
              Padding(
                padding: const EdgeInsets.only(bottom: 8, top: 4),
                child: Text(_dateLabel(entry.key, now), style: Theme.of(context).textTheme.titleSmall),
              ),
              _Panel(child: Column(children: [
                for (var i = 0; i < entry.value.length; i++) ...[
                  _SessionRow(session: entry.value[i]),
                  if (i < entry.value.length - 1) const Divider(height: 1),
                ],
              ])),
              const SizedBox(height: 14),
            ],
        ],
      ),
    );
  }

  bool _sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;
  String _dateLabel(DateTime date, DateTime now) {
    if (_sameDay(date, now)) return 'Today · ${DateFormat('EEE, MMM d').format(date)}';
    if (_sameDay(date, now.subtract(const Duration(days: 1)))) return 'Yesterday · ${DateFormat('EEE, MMM d').format(date)}';
    return DateFormat('EEEE, MMM d').format(date);
  }
}

class _TodayCard extends StatelessWidget {
  const _TodayCard({required this.work, required this.workTarget, required this.study, required this.studyTarget, required this.screenBreak});
  final int work, workTarget, study, studyTarget, screenBreak;
  @override
  Widget build(BuildContext context) {
    final palette = AppTheme.paletteOf(context);
    return _Panel(child: Column(children: [
      _ProgressLine(label: 'Work', value: work, target: workTarget, color: palette.workAccent),
      const Divider(height: 24),
      _ProgressLine(label: 'Study', value: study, target: studyTarget, color: palette.studyAccent),
      const Divider(height: 24),
      Row(children: [
        _Dot(color: palette.screenBreakAccent), const SizedBox(width: 10),
        const Expanded(child: Text('Screen-break')),
        Text('$screenBreak completed', style: AppTheme.numericLabelStyle(context)),
      ]),
    ]));
  }
}

class _ProgressLine extends StatelessWidget {
  const _ProgressLine({required this.label, required this.value, required this.target, required this.color});
  final String label; final int value, target; final Color color;
  @override
  Widget build(BuildContext context) => Row(children: [
    _Dot(color: color), const SizedBox(width: 10), Expanded(child: Text(label)),
    Text('$value / $target', style: AppTheme.numericLabelStyle(context)),
  ]);
}

class _SessionRow extends StatelessWidget {
  const _SessionRow({required this.session});
  final HistorySession session;
  @override
  Widget build(BuildContext context) {
    final palette = AppTheme.paletteOf(context);
    final color = switch (session.category) { HistoryCategory.work => palette.workAccent, HistoryCategory.study => palette.studyAccent, HistoryCategory.screenBreak => palette.screenBreakAccent };
    final label = switch (session.category) { HistoryCategory.work => 'Work Pomodoro', HistoryCategory.study => 'Study Pomodoro', HistoryCategory.screenBreak => 'Screen-break' };
    return Padding(padding: const EdgeInsets.symmetric(vertical: 12), child: Row(children: [
      _Dot(color: color), const SizedBox(width: 10), Expanded(child: Text(label)),
      Text(DateFormat('h:mm a').format(session.completedAt), style: AppTheme.numericLabelStyle(context, fontSize: 13)),
    ]));
  }
}

class _Dot extends StatelessWidget {
  const _Dot({required this.color}); final Color color;
  @override
  Widget build(BuildContext context) => Container(width: 9, height: 9, decoration: BoxDecoration(color: color, shape: BoxShape.circle));
}

class _Panel extends StatelessWidget {
  const _Panel({required this.child}); final Widget child;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(color: AppTheme.paletteOf(context).surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: AppTheme.paletteOf(context).border)),
    child: child,
  );
}
