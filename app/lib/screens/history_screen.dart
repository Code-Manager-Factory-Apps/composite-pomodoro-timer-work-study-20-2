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

class HistoryScreenBinding {
  const HistoryScreenBinding({
    required this.listenable,
    required this.readSessions,
    this.workTarget = 6,
    this.studyTarget = 6,
  });
  final Listenable listenable;
  final List<HistorySession> Function() readSessions;
  final int workTarget, studyTarget;
}

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({
    super.key,
    this.binding,
    this.sessions = const [],
    this.workTarget = 6,
    this.studyTarget = 6,
  });
  final HistoryScreenBinding? binding;
  final List<HistorySession> sessions;
  final int workTarget, studyTarget;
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

  void _changed() {
    if (mounted) setState(() {});
  }

  List<HistorySession> get _sessions =>
      List.of(widget.binding?.readSessions() ?? widget.sessions)
        ..sort((a, b) => b.completedAt.compareTo(a.completedAt));

  @override
  Widget build(BuildContext context) {
    final sessions = _sessions;
    final now = DateTime.now();
    bool sameDay(DateTime a, DateTime b) =>
        a.year == b.year && a.month == b.month && a.day == b.day;
    final today = sessions.where((s) => sameDay(s.completedAt, now)).toList();
    int count(HistoryCategory category, [Iterable<HistorySession>? source]) =>
        (source ?? today).where((s) => s.category == category).length;
    final wt = widget.binding?.workTarget ?? widget.workTarget,
        st = widget.binding?.studyTarget ?? widget.studyTarget;
    final days = <WeeklyActivityDay>[];
    for (var offset = 6; offset >= 0; offset--) {
      final date = DateTime(
        now.year,
        now.month,
        now.day,
      ).subtract(Duration(days: offset));
      final daySessions = sessions.where((s) => sameDay(s.completedAt, date));
      days.add(
        WeeklyActivityDay(
          date: date,
          work: count(HistoryCategory.work, daySessions),
          study: count(HistoryCategory.study, daySessions),
          screenBreak: count(HistoryCategory.screenBreak, daySessions),
        ),
      );
    }
    final grouped = <DateTime, List<HistorySession>>{};
    for (final s in sessions) {
      final date = DateTime(
        s.completedAt.year,
        s.completedAt.month,
        s.completedAt.day,
      );
      (grouped[date] ??= []).add(s);
    }
    String dateLabel(DateTime d) => sameDay(d, now)
        ? 'Today · ${DateFormat('EEE, MMM d').format(d)}'
        : sameDay(d, now.subtract(const Duration(days: 1)))
        ? 'Yesterday · ${DateFormat('EEE, MMM d').format(d)}'
        : DateFormat('EEEE, MMM d').format(d);
    return Scaffold(
      appBar: AppBar(title: const Text('History')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
        children: [
          _heading(context, 'TODAY'),
          const SizedBox(height: 12),
          _Panel(
            child: Column(
              children: [
                _Progress(
                  label: 'Work',
                  value: count(HistoryCategory.work),
                  target: wt,
                  color: AppTheme.paletteOf(context).workAccent,
                ),
                const Divider(height: 24),
                _Progress(
                  label: 'Study',
                  value: count(HistoryCategory.study),
                  target: st,
                  color: AppTheme.paletteOf(context).studyAccent,
                ),
                const Divider(height: 24),
                Row(
                  children: [
                    _Dot(AppTheme.paletteOf(context).screenBreakAccent),
                    const SizedBox(width: 10),
                    const Expanded(child: Text('Screen-break')),
                    Text(
                      '${count(HistoryCategory.screenBreak)} completed',
                      style: AppTheme.numericLabelStyle(context),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 28),
          _heading(context, 'WEEKLY ACTIVITY'),
          const SizedBox(height: 12),
          _Panel(child: WeeklyActivityChart(days: days)),
          const SizedBox(height: 28),
          _heading(context, 'SESSION LOG'),
          const SizedBox(height: 12),
          if (grouped.isEmpty)
            const _Panel(
              child: Padding(
                padding: EdgeInsets.all(18),
                child: Text('Completed sessions will appear here.'),
              ),
            )
          else
            for (final entry in grouped.entries) ...[
              Padding(
                padding: const EdgeInsets.only(bottom: 8, top: 4),
                child: Text(
                  dateLabel(entry.key),
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ),
              _Panel(
                child: Column(
                  children: [
                    for (var i = 0; i < entry.value.length; i++) ...[
                      _SessionRow(entry.value[i]),
                      if (i < entry.value.length - 1) const Divider(height: 1),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 14),
            ],
        ],
      ),
    );
  }

  Widget _heading(BuildContext c, String text) => Text(
    text,
    style: Theme.of(c).textTheme.labelMedium?.copyWith(letterSpacing: 1.2),
  );
}

class _Progress extends StatelessWidget {
  const _Progress({
    required this.label,
    required this.value,
    required this.target,
    required this.color,
  });
  final String label;
  final int value, target;
  final Color color;
  @override
  Widget build(BuildContext context) => Row(
    children: [
      _Dot(color),
      const SizedBox(width: 10),
      Expanded(child: Text(label)),
      Text('$value / $target', style: AppTheme.numericLabelStyle(context)),
    ],
  );
}

class _SessionRow extends StatelessWidget {
  const _SessionRow(this.session);
  final HistorySession session;
  @override
  Widget build(BuildContext context) {
    final p = AppTheme.paletteOf(context);
    final color = switch (session.category) {
      HistoryCategory.work => p.workAccent,
      HistoryCategory.study => p.studyAccent,
      HistoryCategory.screenBreak => p.screenBreakAccent,
    };
    final label = switch (session.category) {
      HistoryCategory.work => 'Work Pomodoro',
      HistoryCategory.study => 'Study Pomodoro',
      HistoryCategory.screenBreak => 'Screen-break',
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          _Dot(color),
          const SizedBox(width: 10),
          Expanded(child: Text(label)),
          Text(
            DateFormat('h:mm a').format(session.completedAt),
            style: AppTheme.numericLabelStyle(context, fontSize: 13),
          ),
        ],
      ),
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot(this.color);
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
    width: 9,
    height: 9,
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
  );
}

class _Panel extends StatelessWidget {
  const _Panel({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final p = AppTheme.paletteOf(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: p.border),
      ),
      child: child,
    );
  }
}
