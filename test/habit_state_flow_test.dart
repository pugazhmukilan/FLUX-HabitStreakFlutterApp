import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:track/Models/habithive.dart';
import 'package:track/bloc/habit_bloc.dart';

void main() {
  late Directory tempDir;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('flux_hive_state_test');
    Hive.init(tempDir.path);
    if (!Hive.isAdapterRegistered(1)) {
      Hive.registerAdapter(HabitReminderAdapter());
    }
    if (!Hive.isAdapterRegistered(0)) {
      Hive.registerAdapter(HabitAdapter());
    }
    await Hive.openBox<Habit>('habits');
    await Hive.openBox<int>('heatmap');
    await Hive.openBox('settings');
    await Hive.openBox('habitLogs');
  });

  tearDownAll(() async {
    await Hive.close();
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('toggle emits self-contained habit data for the home heatmap', () async {
    final bloc = HabitBloc();
    final states = <HabitState>[];
    final subscription = bloc.stream.listen(states.add);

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
    final latest = states.last;
    expect(latest, isA<HabitLogLoaded>());
    expect(latest, isA<HabitLoaded>());

    final loaded = latest as HabitLoaded;
    final todayEntry = loaded.heatmapEntries.firstWhere(
      (entry) =>
          entry.date.year == today.year &&
          entry.date.month == today.month &&
          entry.date.day == today.day,
    );

    expect(todayEntry.count, 1);
    expect(loaded.habits['Read']?.isDone, isTrue);

    await subscription.cancel();
    await bloc.close();
  });
}
