import 'package:flutter_test/flutter_test.dart';

import 'package:track/Models/habithive.dart';
import 'package:track/bloc/habit_bloc.dart';
import 'package:track/services/home_widget_snapshot.dart';

void main() {
  final wednesday = DateTime(2026, 3, 4);

  Habit habit({
    List<int>? schedule,
    List<HabitReminder>? reminders,
    bool archived = false,
    int streak = 0,
  }) => Habit(
    isDone: false,
    lastUpdated: wednesday,
    lastStreakUpdate: wednesday,
    scheduledDays: schedule,
    reminders: reminders,
    archived: archived,
    currentStreak: streak,
    habitId: '0123456789abcdef0123456789abcdef',
  );

  test(
    'snapshot keeps Home order and only includes scheduled active habits',
    () {
      final recurring = habit(
        reminders: [
          HabitReminder(timeMinutes: 480),
          HabitReminder(timeMinutes: 720),
        ],
        streak: 4,
      );
      final standard = habit(streak: 8);
      final restDay = habit(schedule: [DateTime.tuesday]);
      final archived = habit(archived: true);
      final state = HabitLoaded(
        habits: {
          'Water': recurring,
          'Walk': standard,
          'Rest day habit': restDay,
          'Archived': archived,
        },
        heatmapEntries: const [],
        todayLogs: {
          'Water': HabitDayLog(date: wednesday, count: 1, target: 2),
          'Walk': HabitDayLog(date: wednesday, count: 1, target: 1),
        },
      );

      final snapshot = HomeWidgetSnapshot.fromHabitState(state, now: wednesday);

      expect(snapshot.habits.map((habit) => habit.name), ['Water', 'Walk']);
      expect(snapshot.habits.first.count, 1);
      expect(snapshot.habits.first.target, 2);
      expect(snapshot.doneCount, 1);
      expect(snapshot.totalCount, 2);
      expect(snapshot.hasHabits, isTrue);
      expect(snapshot.hasScheduledHabits, isTrue);
    },
  );

  test('stale day logs do not carry progress into the new day', () {
    final yesterday = wednesday.subtract(const Duration(days: 1));
    final recurring = habit(
      reminders: [
        HabitReminder(timeMinutes: 480),
        HabitReminder(timeMinutes: 720),
        HabitReminder(timeMinutes: 960),
      ],
    );
    final snapshot = HomeWidgetSnapshot.fromHabitState(
      HabitLoaded(
        habits: {'Practice': recurring},
        heatmapEntries: const [],
        todayLogs: {
          'Practice': HabitDayLog(date: yesterday, count: 3, target: 3),
        },
      ),
      now: wednesday,
    );

    expect(snapshot.date, wednesday);
    expect(snapshot.habits.single.count, 0);
    expect(snapshot.habits.single.target, 3);
    expect(snapshot.doneCount, 0);
  });

  test('snapshot distinguishes rest day from no habits', () {
    final restDayState = HabitLoaded(
      habits: {
        'Read': habit(schedule: [DateTime.tuesday]),
      },
      heatmapEntries: const [],
      todayLogs: const {},
    );
    final emptyState = HabitLoaded(
      habits: const {},
      heatmapEntries: const [],
      todayLogs: const {},
    );

    final restDay = HomeWidgetSnapshot.fromHabitState(
      restDayState,
      now: wednesday,
    );
    final empty = HomeWidgetSnapshot.fromHabitState(emptyState, now: wednesday);

    expect(restDay.hasHabits, isTrue);
    expect(restDay.hasScheduledHabits, isFalse);
    expect(restDay.totalCount, 0);
    expect(empty.hasHabits, isFalse);
    expect(empty.hasScheduledHabits, isFalse);
  });

  test('snapshot preserves app light and dark theme flag', () {
    final state = HabitLoaded(
      habits: {'Read': habit()},
      heatmapEntries: const [],
      todayLogs: const {},
    );

    final light = HomeWidgetSnapshot.fromHabitState(
      state,
      now: wednesday,
      isDark: false,
    );
    final dark = HomeWidgetSnapshot.fromHabitState(
      state,
      now: wednesday,
      isDark: true,
    );

    expect(light.isDark, isFalse);
    expect(light.toJson()['isDark'], isFalse);
    expect(dark.isDark, isTrue);
    expect(dark.toJson()['isDark'], isTrue);
  });
}
