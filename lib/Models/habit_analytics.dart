import 'package:track/Models/habithive.dart';

enum AnalyticsRange { last30Days, last90Days, last6Months, lastYear, allTime }

extension AnalyticsRangeX on AnalyticsRange {
  String get label {
    switch (this) {
      case AnalyticsRange.last30Days:
        return '30D';
      case AnalyticsRange.last90Days:
        return '90D';
      case AnalyticsRange.last6Months:
        return '6M';
      case AnalyticsRange.lastYear:
        return '1Y';
      case AnalyticsRange.allTime:
        return 'All';
    }
  }

  DateTime startDate(DateTime today) {
    switch (this) {
      case AnalyticsRange.last30Days:
        return today.subtract(const Duration(days: 29));
      case AnalyticsRange.last90Days:
        return today.subtract(const Duration(days: 89));
      case AnalyticsRange.last6Months:
        return DateTime(today.year, today.month - 5, 1);
      case AnalyticsRange.lastYear:
        return DateTime(today.year - 1, today.month, today.day);
      case AnalyticsRange.allTime:
        return DateTime(2000);
    }
  }
}

const List<String> weekdayNames = [
  'Mon',
  'Tue',
  'Wed',
  'Thu',
  'Fri',
  'Sat',
  'Sun',
];

const List<String> monthShortNames = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

class WeekdayStat {
  const WeekdayStat({
    required this.weekday,
    required this.completed,
    required this.tracked,
  });

  final int weekday;
  final int completed;
  final int tracked;

  double get rate => tracked == 0 ? 0 : completed / tracked;
}

class MonthStat {
  const MonthStat({
    required this.month,
    required this.completed,
    required this.tracked,
  });

  final DateTime month;
  final int completed;
  final int tracked;

  double get rate => tracked == 0 ? 0 : completed / tracked;
}

class HabitAnalytics {
  const HabitAnalytics({
    required this.habitName,
    required this.isDoneToday,
    required this.currentStreak,
    required this.bestStreak,
    required this.allTimeBestStreak,
    required this.completedDays,
    required this.trackedDays,
    required this.missedDays,
    required this.completionRate,
    required this.consistencyScore,
    required this.last7Days,
    required this.last7Dates,
    required this.weekdays,
    required this.months,
    required this.insights,
    required this.firstTracked,
    required this.lastCompleted,
    required this.completedLast7,
    required this.rateLast7,
    required this.completedLast30,
    required this.rateLast30,
    required this.ratePrev30,
    required this.scheduledDays,
  });

  final String habitName;
  final bool isDoneToday;
  final int currentStreak;
  final int bestStreak;
  final int allTimeBestStreak;
  final int completedDays;
  final int trackedDays;
  final int missedDays;
  final double completionRate;
  final int consistencyScore;
  final List<bool?> last7Days;
  final List<DateTime> last7Dates;
  final List<WeekdayStat> weekdays;
  final List<MonthStat> months;
  final List<String> insights;
  final DateTime? firstTracked;
  final DateTime? lastCompleted;
  final int completedLast7;
  final double rateLast7;
  final int completedLast30;
  final double rateLast30;
  final double? ratePrev30;
  final List<int> scheduledDays;

  int get scheduledLast7 => last7Days.where((day) => day != null).length;

  String get scheduleLabel {
    if (scheduledDays.length == weekdayNames.length) {
      return 'Every day';
    }
    final sorted = scheduledDays.toSet().toList()..sort();
    return sorted.map((day) => weekdayNames[day - 1]).join(', ');
  }
}

HabitAnalytics buildHabitAnalytics({
  required String habitName,
  required Habit habit,
  required Map<DateTime, HabitDayLog> logs,
  required AnalyticsRange range,
}) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);

  final sortedDates = logs.keys.toList()..sort();
  final firstTracked = sortedDates.isEmpty ? today : sortedDates.first;
  final scheduled = habit.scheduledDays.toSet();
  bool isScheduled(DateTime date) => scheduled.contains(date.weekday);

  final rawStart = range.startDate(today);
  var start = rawStart.isAfter(firstTracked) ? rawStart : firstTracked;
  if (start.isAfter(today)) {
    start = today;
  }

  final spanDays = today.difference(start).inDays + 1;

  var trackedDays = 0;
  var completedDays = 0;
  var bestStreak = 0;
  var run = 0;
  DateTime? lastCompleted;

  final weekdayCompleted = List<int>.filled(8, 0);
  final weekdayTracked = List<int>.filled(8, 0);
  final monthBuckets = <String, List<int>>{};
  final monthDates = <String, DateTime>{};

  for (var i = 0; i < spanDays; i++) {
    final date = start.add(Duration(days: i));
    if (!isScheduled(date)) {
      continue;
    }

    trackedDays++;
    final done = logs[date]?.isComplete ?? false;
    final weekday = date.weekday;
    weekdayTracked[weekday]++;

    final monthKey = '${date.year}-${date.month.toString().padLeft(2, '0')}';
    monthDates[monthKey] = DateTime(date.year, date.month);
    final bucket = monthBuckets.putIfAbsent(monthKey, () => [0, 0]);
    bucket[1]++;

    if (done) {
      completedDays++;
      weekdayCompleted[weekday]++;
      bucket[0]++;
      run++;
      if (run > bestStreak) {
        bestStreak = run;
      }
      lastCompleted = date;
    } else {
      run = 0;
    }
  }

  final missedDays = trackedDays >= completedDays
      ? trackedDays - completedDays
      : 0;
  final completionRate = trackedDays == 0 ? 0.0 : completedDays / trackedDays;
  final consistencyScore = (completionRate * 100).round();

  List<bool?> window(int days, int offset) {
    final result = <bool?>[];
    for (var i = days - 1; i >= 0; i--) {
      final date = today.subtract(Duration(days: i + offset));
      if (date.isBefore(firstTracked) || !isScheduled(date)) {
        result.add(null);
      } else {
        result.add(logs[date]?.isComplete ?? false);
      }
    }
    return result;
  }

  int countTrue(List<bool?> values) => values.where((v) => v == true).length;
  int countTracked(List<bool?> values) => values.where((v) => v != null).length;

  final last7Days = window(7, 0);
  final last7Dates = [
    for (var i = 6; i >= 0; i--) today.subtract(Duration(days: i)),
  ];
  final last30 = window(30, 0);
  final prev30 = window(30, 30);

  final completedLast7 = countTrue(last7Days);
  final trackedLast7 = countTracked(last7Days);
  final completedLast30 = countTrue(last30);
  final trackedLast30 = countTracked(last30);
  final trackedPrev30 = countTracked(prev30);

  final rateLast7 = trackedLast7 == 0 ? 0.0 : completedLast7 / trackedLast7;
  final rateLast30 = trackedLast30 == 0 ? 0.0 : completedLast30 / trackedLast30;
  final ratePrev30 = trackedPrev30 == 0
      ? null
      : countTrue(prev30) / trackedPrev30;

  final weekdays = [
    for (var weekday = 1; weekday <= 7; weekday++)
      WeekdayStat(
        weekday: weekday,
        completed: weekdayCompleted[weekday],
        tracked: weekdayTracked[weekday],
      ),
  ];

  final months =
      monthBuckets.entries
          .map(
            (entry) => MonthStat(
              month: monthDates[entry.key]!,
              completed: entry.value[0],
              tracked: entry.value[1],
            ),
          )
          .toList()
        ..sort((a, b) => a.month.compareTo(b.month));

  final insights = <String>[];

  if (trackedDays >= 3) {
    final percent = consistencyScore;
    if (percent >= 80) {
      insights.add(
        'Outstanding consistency — completed on $percent% of tracked days.',
      );
    } else if (percent >= 60) {
      insights.add('Solid consistency at $percent%. Protect this routine.');
    } else if (percent >= 40) {
      insights.add(
        'You completed $percent% of tracked days. A smaller daily target could help.',
      );
    } else {
      insights.add(
        'Only $percent% of tracked days completed. Rebuild with a tiny first step.',
      );
    }
  }

  if (habit.currentStreak >= 3) {
    insights.add(
      'You are on a ${habit.currentStreak}-day streak. Keep the momentum going.',
    );
  } else if (habit.currentStreak == 0) {
    insights.add(
      'No active streak right now. Completing today starts a new one.',
    );
  }

  final activeWeekdays = weekdays.where((w) => w.tracked >= 2).toList();
  if (activeWeekdays.isNotEmpty) {
    final best = activeWeekdays.reduce((a, b) => a.rate >= b.rate ? a : b);
    final worst = activeWeekdays.reduce((a, b) => a.rate <= b.rate ? a : b);
    if (best.rate >= 0.5) {
      insights.add(
        'Most consistent on ${weekdayNames[best.weekday - 1]} '
        '(${(best.rate * 100).round()}%).',
      );
    }
    if (worst.weekday != best.weekday && worst.rate < 0.5) {
      insights.add(
        '${weekdayNames[worst.weekday - 1]} is your weakest day '
        '(${(worst.rate * 100).round()}%). Plan ahead for it.',
      );
    }
  }

  if (ratePrev30 != null) {
    final diff = (rateLast30 - ratePrev30) * 100;
    if (diff >= 5) {
      insights.add(
        'Consistency improved by ${diff.round()}% in the last 30 days.',
      );
    } else if (diff <= -5) {
      insights.add(
        'Consistency dropped by ${diff.abs().round()}% in the last 30 days.',
      );
    } else {
      insights.add('Consistency is steady versus the previous 30 days.');
    }
  }

  if (lastCompleted != null) {
    final daysAgo = today.difference(lastCompleted).inDays;
    if (daysAgo == 0) {
      insights.add('Completed today.');
    } else if (daysAgo == 1) {
      insights.add('Last completed yesterday.');
    } else {
      insights.add('Last completed $daysAgo days ago.');
    }
  }

  return HabitAnalytics(
    habitName: habitName,
    isDoneToday: habit.isDone,
    currentStreak: habit.currentStreak,
    bestStreak: bestStreak,
    allTimeBestStreak: habit.highestStreak,
    completedDays: completedDays,
    trackedDays: trackedDays,
    missedDays: missedDays,
    completionRate: completionRate,
    consistencyScore: consistencyScore,
    last7Days: last7Days,
    last7Dates: last7Dates,
    weekdays: weekdays,
    months: months,
    insights: insights,
    firstTracked: sortedDates.isEmpty ? null : firstTracked,
    lastCompleted: lastCompleted,
    completedLast7: completedLast7,
    rateLast7: rateLast7,
    completedLast30: completedLast30,
    rateLast30: rateLast30,
    ratePrev30: ratePrev30,
    scheduledDays: habit.scheduledDays,
  );
}
