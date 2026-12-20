import 'package:flutter/foundation.dart';

import '../../bootstrap/contracts.dart';

/// Aggregated session counts for a single local calendar day.
@immutable
class DailyCategoryCounts {
  const DailyCategoryCounts({
    required this.day,
    this.work = 0,
    this.study = 0,
    this.screenBreak = 0,
  });

  /// Local calendar date (year, month, day at midnight).
  final DateTime day;
  final int work;
  final int study;
  final int screenBreak;

  int get total => work + study + screenBreak;

  bool get isZero => total == 0;

  DailyCategoryCounts increment(TimerCategory category) => switch (category) {
    TimerCategory.work => DailyCategoryCounts(
      day: day,
      work: work + 1,
      study: study,
      screenBreak: screenBreak,
    ),
    TimerCategory.study => DailyCategoryCounts(
      day: day,
      work: work,
      study: study + 1,
      screenBreak: screenBreak,
    ),
    TimerCategory.screenBreak => DailyCategoryCounts(
      day: day,
      work: work,
      study: study,
      screenBreak: screenBreak + 1,
    ),
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DailyCategoryCounts &&
          day == other.day &&
          work == other.work &&
          study == other.study &&
          screenBreak == other.screenBreak;

  @override
  int get hashCode => Object.hash(day, work, study, screenBreak);
}

/// Summary of today's progress, the rolling 7-day window, and recent sessions.
@immutable
class HistorySummary {
  const HistorySummary({
    required this.today,
    required this.todayCounts,
    required this.lastSevenDays,
    required this.sevenDayTotals,
    required this.recentSessions,
  });

  final DateTime today;
  final DailyCategoryCounts todayCounts;

  /// Rolling 7-day window ordered from [today] back to `today - 6 days`,
  /// including days with zero completed sessions.
  final List<DailyCategoryCounts> lastSevenDays;

  /// Sum of counts across [lastSevenDays].
  final DailyCategoryCounts sevenDayTotals;

  /// All completed sessions sorted newest first by completion timestamp.
  final List<SessionRecord> recentSessions;

  bool get isEmpty => recentSessions.isEmpty;
}

/// Pure aggregator that groups [SessionRecord]s by their stored [SessionRecord.creditedDay].
abstract final class HistoryAggregator {
  static const int rollingWindowDays = 7;

  /// Normalizes a [DateTime] to its calendar date without time-of-day.
  static DateTime normalizeDay(DateTime date) =>
      DateTime(date.year, date.month, date.day);

  /// Summarizes [sessions] relative to [now] (defaults to `DateTime.now()`).
  static HistorySummary summarize(
    List<SessionRecord> sessions, {
    DateTime? now,
  }) {
    final today = normalizeDay(now ?? DateTime.now());
    final countsByDay = <DateTime, DailyCategoryCounts>{};

    for (final session in sessions) {
      final day = normalizeDay(session.creditedDay);
      final current = countsByDay[day] ?? DailyCategoryCounts(day: day);
      countsByDay[day] = current.increment(session.category);
    }

    var totalWork = 0;
    var totalStudy = 0;
    var totalScreenBreak = 0;

    final lastSevenDays = List<DailyCategoryCounts>.generate(rollingWindowDays, (
      offset,
    ) {
      // Calendar-day subtraction avoids 23h/25h DST drift.
      final day = DateTime(today.year, today.month, today.day - offset);
      final counts = countsByDay[day] ?? DailyCategoryCounts(day: day);
      totalWork += counts.work;
      totalStudy += counts.study;
      totalScreenBreak += counts.screenBreak;
      return counts;
    });

    final sortedSessions = List<SessionRecord>.of(sessions)
      ..sort((a, b) => b.completedAtUtc.compareTo(a.completedAtUtc));

    return HistorySummary(
      today: today,
      todayCounts: lastSevenDays.first,
      lastSevenDays: List.unmodifiable(lastSevenDays),
      sevenDayTotals: DailyCategoryCounts(
        day: today,
        work: totalWork,
        study: totalStudy,
        screenBreak: totalScreenBreak,
      ),
      recentSessions: List.unmodifiable(sortedSessions),
    );
  }
}
