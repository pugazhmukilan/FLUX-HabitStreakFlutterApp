import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:track/Models/habit_analytics.dart';
import 'package:track/Models/habithive.dart';
import 'package:track/bloc/habit_bloc.dart';

void main() {
  late Directory tempDir;
  late Box<Habit> habitBox;
  late Box<int> heatmapBox;
  late Box logBox;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('flux_hive_undo_test');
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

  tearDownAll(() async {
    await Hive.close();
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  test(
    'unmarking a completed habit reverts habit, log, heatmap and analytics',
    () async {
      final bloc = HabitBloc();

      final added = bloc.stream
          .firstWhere((s) => s is HabitLoaded)
          .timeout(const Duration(seconds: 5));
      bloc.add(AddHabit('Read'));
      await added;

      final toggled = bloc.stream
          .firstWhere((s) => s is HabitLogLoaded)
          .timeout(const Duration(seconds: 5));
      bloc.add(ToggleHabit('Read'));
      await toggled;

      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final todayKey =
          '${today.year}-${today.month.toString().padLeft(2, '0')}-'
          '${today.day.toString().padLeft(2, '0')}';
      final logKey = 'Read|$todayKey';

      expect(habitBox.get('Read')!.isDone, isTrue);
      expect(habitBox.get('Read')!.currentStreak, 1);
      expect(HabitDayLog.fromStorage(logBox.get(logKey), date: today).count, 1);
      expect(heatmapBox.get(todayKey), 1);

      final undone = bloc.stream
          .firstWhere((s) => s is HabitLogLoaded)
          .timeout(const Duration(seconds: 5));
      bloc.add(UnmarkHabit('Read'));
      await undone;

      expect(habitBox.get('Read')!.isDone, isFalse);
      expect(habitBox.get('Read')!.currentStreak, 0);
      expect(HabitDayLog.fromStorage(logBox.get(logKey), date: today).count, 0);
      expect(heatmapBox.containsKey(todayKey), isFalse);

      final analytics = bloc.computeAnalytics(AnalyticsRange.last30Days);
      final read = analytics.firstWhere((habit) => habit.habitName == 'Read');
      expect(read.isDoneToday, isFalse);
      expect(read.completedDays, 0);

      await bloc.close();
    },
  );
}
