import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:track/Models/habithive.dart';
import 'package:track/bloc/habit_bloc.dart';
import 'package:track/services/habit_reminder_scheduler.dart';

void main() {
  late Directory tempDir;
  late Box<Habit> habitBox;
  late Box<int> heatmapBox;
  late Box logBox;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('flux_archive_test');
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

  test('archiving and re-adding a habit preserves its history', () async {
    final bloc = HabitBloc(scheduler: const NoopReminderScheduler());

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

    expect(logBox.keys, isNotEmpty);
    expect(heatmapBox.isNotEmpty, isTrue);

    final archived = bloc.stream
        .firstWhere(
          (s) => s is HabitLoaded && s.habits['Read']?.archived == true,
        )
        .timeout(const Duration(seconds: 5));
    bloc.add(ArchiveHabit('Read'));
    await archived;

    expect(habitBox.get('Read')!.archived, isTrue);
    expect(logBox.keys, isNotEmpty);
    expect(heatmapBox.values.first, 1);

    final conflict = bloc.stream
        .firstWhere((s) => s is ArchivedHabitConflict)
        .timeout(const Duration(seconds: 5));
    bloc.add(AddHabit('Read'));
    await conflict;
    expect(habitBox.get('Read')!.archived, isTrue);

    final restored = bloc.stream
        .firstWhere((s) => s is HabitNotice && s.message.contains('restored'))
        .timeout(const Duration(seconds: 5));
    bloc.add(
      AddHabit(
        'Read',
        archivedHabitResolution: ArchivedHabitResolution.restore,
      ),
    );
    await restored;

    expect(habitBox.length, 1);
    expect(habitBox.get('Read')!.archived, isFalse);
    expect(logBox.keys, isNotEmpty);
    expect(heatmapBox.values.first, 1);

    await bloc.close();
  });

  test(
    'starting fresh removes archived logs and its heatmap contribution',
    () async {
      final bloc = HabitBloc(scheduler: const NoopReminderScheduler());
      final today = DateTime.now();
      final todayDate = DateTime(today.year, today.month, today.day);
      final dateKey =
          '${today.year}-${today.month.toString().padLeft(2, '0')}-'
          '${today.day.toString().padLeft(2, '0')}';

      Future<void> addAndComplete(String name) async {
        final added = bloc.stream
            .firstWhere(
              (state) => state is HabitLoaded && state.habits.containsKey(name),
            )
            .timeout(const Duration(seconds: 5));
        bloc.add(AddHabit(name));
        await added;

        final completed = bloc.stream
            .firstWhere((state) => state is HabitLogLoaded)
            .timeout(const Duration(seconds: 5));
        bloc.add(ToggleHabit(name));
        await completed;
      }

      await addAndComplete('Read');
      await addAndComplete('Work');
      expect(heatmapBox.get(dateKey), 2);

      final archived = bloc.stream
          .firstWhere(
            (state) =>
                state is HabitLoaded && state.habits['Read']?.archived == true,
          )
          .timeout(const Duration(seconds: 5));
      bloc.add(ArchiveHabit('Read'));
      await archived;

      final conflict = bloc.stream
          .firstWhere((state) => state is ArchivedHabitConflict)
          .timeout(const Duration(seconds: 5));
      bloc.add(AddHabit('Read'));
      await conflict;

      final fresh = bloc.stream
          .firstWhere(
            (state) =>
                state is HabitLoaded &&
                state.habits['Read']?.isActive == true &&
                state.habits['Read']?.currentStreak == 0,
          )
          .timeout(const Duration(seconds: 5));
      bloc.add(
        AddHabit(
          'Read',
          archivedHabitResolution: ArchivedHabitResolution.startFresh,
        ),
      );
      await fresh;

      expect(habitBox.get('Read')!.archived, isFalse);
      expect(habitBox.get('Read')!.currentStreak, 0);
      expect(
        HabitDayLog.fromStorage(
          logBox.get('Read|$dateKey'),
          date: todayDate,
        ).count,
        0,
      );
      expect(
        HabitDayLog.fromStorage(
          logBox.get('Work|$dateKey'),
          date: todayDate,
        ).count,
        1,
      );
      expect(heatmapBox.get(dateKey), 1);

      await bloc.close();
    },
  );
}
