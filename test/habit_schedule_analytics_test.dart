import 'package:flutter_test/flutter_test.dart';
import 'package:track/Models/habit_analytics.dart';
import 'package:track/Models/habithive.dart';

void main() {
  test('analytics only counts days selected in the habit schedule', () {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final start = today.subtract(const Duration(days: 29));

    final logs = <DateTime, HabitDayLog>{};
    for (var i = 0; i < 30; i++) {
      final date = start.add(Duration(days: i));
      logs[date] = HabitDayLog(date: date, count: 1, target: 1);
    }

    final habit = Habit(
      isDone: false,
      lastUpdated: today,
      lastStreakUpdate: today.subtract(const Duration(days: 1)),
      scheduledDays: [DateTime.monday],
    );

    var expectedMondays = 0;
    for (var i = 0; i < 30; i++) {
      if (start.add(Duration(days: i)).weekday == DateTime.monday) {
        expectedMondays++;
      }
    }

    final analytics = buildHabitAnalytics(
      habitName: 'Gym',
      habit: habit,
      logs: logs,
      range: AnalyticsRange.last30Days,
    );

    expect(analytics.scheduledDays, equals([DateTime.monday]));
    expect(analytics.scheduleLabel, equals('Mon'));
    expect(analytics.trackedDays, equals(expectedMondays));
    expect(analytics.completedDays, equals(expectedMondays));
    expect(analytics.missedDays, equals(0));

    for (final stat in analytics.weekdays) {
      if (stat.weekday == DateTime.monday) {
        expect(stat.tracked, equals(expectedMondays));
      } else {
        expect(stat.tracked, equals(0));
      }
    }
  });
}
