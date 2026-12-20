import 'package:composite_pomodoro/theme/app_theme.dart';
import 'package:material_ui/material_ui.dart';

@immutable
class WeeklyActivityDay {
  const WeeklyActivityDay({
    required this.date,
    this.work = 0,
    this.study = 0,
    this.screenBreak = 0,
  });
  final DateTime date;
  final int work, study, screenBreak;
  int get total => work + study + screenBreak;
}

class WeeklyActivityChart extends StatelessWidget {
  const WeeklyActivityChart({super.key, required this.days});
  final List<WeeklyActivityDay> days;
  @override
  Widget build(BuildContext context) {
    final palette = AppTheme.paletteOf(context);
    final last = days.isEmpty
        ? DateTime.now()
        : days.map((d) => d.date).reduce((a, b) => a.isAfter(b) ? a : b);
    final end = DateTime(last.year, last.month, last.day);
    final indexed = {
      for (final d in days) DateTime(d.date.year, d.date.month, d.date.day): d,
    };
    final week = List.generate(7, (i) {
      final date = end.subtract(Duration(days: 6 - i));
      return indexed[date] ?? WeeklyActivityDay(date: date);
    });
    final maxValue = week.fold<int>(
      0,
      (max, d) => d.total > max ? d.total : max,
    );
    return Semantics(
      label: 'Weekly activity chart, last seven days',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 128,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final day in week)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 5),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          Text(
                            '${day.total}',
                            style: AppTheme.numericLabelStyle(
                              context,
                              fontSize: 11,
                            ),
                          ),
                          const SizedBox(height: 5),
                          _StackedBar(day: day, maxValue: maxValue),
                          const SizedBox(height: 8),
                          Text(
                            _weekday(day.date),
                            style: Theme.of(context).textTheme.labelSmall,
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 16,
            runSpacing: 8,
            children: [
              _LegendDot(color: palette.workAccent, label: 'Work'),
              _LegendDot(color: palette.studyAccent, label: 'Study'),
              _LegendDot(
                color: palette.screenBreakAccent,
                label: 'Screen-break',
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _weekday(DateTime d) =>
      const ['M', 'T', 'W', 'T', 'F', 'S', 'S'][d.weekday - 1];
}

class _StackedBar extends StatelessWidget {
  const _StackedBar({required this.day, required this.maxValue});
  final WeeklyActivityDay day;
  final int maxValue;
  @override
  Widget build(BuildContext context) {
    final p = AppTheme.paletteOf(context);
    final double height = maxValue == 0
        ? 2
        : (day.total / maxValue * 82).clamp(2, 82).toDouble();
    final work = day.total == 0 ? 0.0 : height * day.work / day.total;
    final study = day.total == 0 ? 0.0 : height * day.study / day.total;
    final screen = day.total == 0 ? 0.0 : height * day.screenBreak / day.total;
    return Container(
      height: 84,
      alignment: Alignment.bottomCenter,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(5),
        child: SizedBox(
          width: 22,
          height: height,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              if (day.screenBreak > 0)
                Container(height: screen, color: p.screenBreakAccent),
              if (day.study > 0) Container(height: study, color: p.studyAccent),
              if (day.work > 0) Container(height: work, color: p.workAccent),
              if (day.total == 0) Container(height: 2, color: p.border),
            ],
          ),
        ),
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});
  final Color color;
  final String label;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 8,
        height: 8,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
      const SizedBox(width: 6),
      Text(label, style: Theme.of(context).textTheme.labelSmall),
    ],
  );
}
