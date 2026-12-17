import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:track/Models/habit_analytics.dart';
import 'package:track/Models/habithive.dart';
import 'package:track/bloc/habit_bloc.dart';
import 'package:track/services/habit_reminder_scheduler.dart';

String dateKey(DateTime date) {
  return '${date.year}-${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';
}

String logKey(String habitName, DateTime date) {
  return '$habitName|${dateKey(date)}';
}

void main() {
  late Directory tempDir;
  late Box<Habit> habitBox;
  late Box<int> heatmapBox;
  late Box logBox;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('flux_hive_backfill');
    Hive.init(tempDir.path);
    if (!Hive.isAdapterRegistered(1)) {
      Hive.registerAdapter(HabitReminderAdapter());
    }
    if (!Hive.isAdapterRegistered(0)) {
      Hive.registerAdapter(HabitAdapter());
    }
    habitBox = await Hive.openBox<Habit>('habits');
    heatmapBox = await Hive.openBox<int>('heatmap');
    await Hive.openBox('settings');
    logBox = await Hive.openBox('habitLogs');
  });

  setUp(() async {
    await habitBox.clear();
    await heatmapBox.clear();
    await logBox.clear();
  });

  tearDownAll(() async {
    await Hive.close();
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('backfilling past days updates logs, heatmap and streaks', () async {
    final today = DateTime.now();
    final todayDate = DateTime(today.year, today.month, today.day);
    final yesterday = todayDate.subtract(const Duration(days: 1));
    final bloc = HabitBloc(scheduler: const NoopReminderScheduler());

    final added = bloc.stream
        .firstWhere((s) => s is HabitLoaded)
        .timeout(const Duration(seconds: 5));
    bloc.add(AddHabit('Read'));
    await added;

    final backfilled = bloc.stream
        .firstWhere((s) => s is HabitLogLoaded)
        .timeout(const Duration(seconds: 5));
    bloc.add(SetHabitCompletion('Read', date: yesterday, completed: true));
    await backfilled;

    expect(
      HabitDayLog.fromStorage(
        logBox.get(logKey('Read', yesterday)),
        date: yesterday,
      ).count,
      1,
    );
    expect(heatmapBox.get(dateKey(yesterday)), 1);
    expect(habitBox.get('Read')!.currentStreak, 1);
    expect(habitBox.get('Read')!.isDone, isFalse);

    final completedToday = bloc.stream
        .firstWhere((s) => s is HabitLogLoaded)
        .timeout(const Duration(seconds: 5));
    bloc.add(SetHabitCompletion('Read', date: todayDate, completed: true));
    await completedToday;

    expect(
      HabitDayLog.fromStorage(
        logBox.get(logKey('Read', todayDate)),
        date: todayDate,
      ).count,
      1,
    );
    expect(heatmapBox.get(dateKey(todayDate)), 1);
    expect(habitBox.get('Read')!.currentStreak, 2);
    expect(habitBox.get('Read')!.isDone, isTrue);

    final missedYesterday = bloc.stream
        .firstWhere((s) => s is HabitLogLoaded)
        .timeout(const Duration(seconds: 5));
    bloc.add(SetHabitCompletion('Read', date: yesterday, completed: false));
    await missedYesterday;

    expect(
      HabitDayLog.fromStorage(
        logBox.get(logKey('Read', yesterday)),
        date: yesterday,
      ).count,
      0,
    );
    expect(heatmapBox.get(dateKey(yesterday)), isNull);
    expect(habitBox.get('Read')!.currentStreak, 1);

    final unmarkedToday = bloc.stream
        .firstWhere((s) => s is HabitLogLoaded)
        .timeout(const Duration(seconds: 5));
    bloc.add(SetHabitCompletion('Read', date: todayDate, completed: false));
    await unmarkedToday;

    expect(habitBox.get('Read')!.currentStreak, 0);
    expect(habitBox.get('Read')!.isDone, isFalse);
    expect(heatmapBox.isEmpty, isTrue);

    await bloc.close();
  });

  test('rejects future, rest day and archived edits', () async {
    final today = DateTime.now();
    final todayDate = DateTime(today.year, today.month, today.day);
    final tomorrow = todayDate.add(const Duration(days: 1));
    final bloc = HabitBloc(scheduler: const NoopReminderScheduler());

    final added = bloc.stream
        .firstWhere((s) => s is HabitLoaded)
        .timeout(const Duration(seconds: 5));
    bloc.add(AddHabit('Read'));
    await added;

    bloc.add(SetHabitCompletion('Read', date: tomorrow, completed: true));
    await Future<void>.delayed(const Duration(milliseconds: 100));

    expect(logBox.get(logKey('Read', tomorrow)), isNull);
    expect(heatmapBox.get(dateKey(tomorrow)), isNull);

    final restWeekday = (todayDate.weekday % 7) + 1;
    final restAdded = bloc.stream
        .firstWhere((s) => s is HabitLoaded)
        .timeout(const Duration(seconds: 5));
    bloc.add(AddHabit('Gym', scheduledDays: [restWeekday]));
    await restAdded;

    bloc.add(SetHabitCompletion('Gym', date: todayDate, completed: true));
    await Future<void>.delayed(const Duration(milliseconds: 100));

    expect(logBox.get(logKey('Gym', todayDate)), isNull);
    expect(heatmapBox.get(dateKey(todayDate)), isNull);

    final archived = bloc.stream
        .firstWhere((s) => s is HabitLoaded)
        .timeout(const Duration(seconds: 5));
    bloc.add(ArchiveHabit('Read'));
    await archived;

    bloc.add(SetHabitCompletion('Read', date: todayDate, completed: true));
    await Future<void>.delayed(const Duration(milliseconds: 100));

    expect(heatmapBox.isEmpty, isTrue);
    expect(habitBox.get('Read')!.isDone, isFalse);
    final analytics = bloc.computeAnalytics(AnalyticsRange.allTime);
    expect(analytics.any((entry) => entry.habitName == 'Read'), isFalse);
    expect(analytics.any((entry) => entry.habitName == 'Gym'), isTrue);

    await bloc.close();
  });
}
