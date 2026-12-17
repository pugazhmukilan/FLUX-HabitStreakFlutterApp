import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:track/Models/habithive.dart';
import 'package:track/bloc/habit_bloc.dart';
import 'package:track/services/habit_reminder_scheduler.dart';

String _dateKey(DateTime date) =>
    '${date.year}-${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';

String _logKey(String habitName, DateTime date) =>
    '$habitName|${_dateKey(date)}';

Future<HabitLoaded> _load(HabitBloc bloc) async {
  final loaded = bloc.stream
      .firstWhere((state) => state is HabitLoaded)
      .timeout(const Duration(seconds: 5));
  bloc.add(GetHabit());
  return await loaded as HabitLoaded;
}

Future<HabitLogLoaded> _dispatchLogEvent(
  HabitBloc bloc,
  HabitEvent event,
) async {
  final loaded = bloc.stream
      .firstWhere((state) => state is HabitLogLoaded)
      .timeout(const Duration(seconds: 5));
  bloc.add(event);
  return await loaded as HabitLogLoaded;
}

Habit _recurringHabit({bool isDone = false}) {
  final today = DateTime.now();
  return Habit(
    isDone: isDone,
    lastUpdated: DateTime(today.year, today.month, today.day),
    currentStreak: 0,
    highestStreak: 0,
    lastStreakUpdate: DateTime(today.year, today.month, today.day),
    reminders: [
      HabitReminder(timeMinutes: 8 * 60, notificationIdBase: 800),
      HabitReminder(timeMinutes: 12 * 60, notificationIdBase: 1200),
      HabitReminder(timeMinutes: 18 * 60, notificationIdBase: 1800),
    ],
  );
}

void main() {
  late Directory tempDir;
  late Box<Habit> habitBox;
  late Box<int> heatmapBox;
  late Box logBox;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('flux_recurring_test');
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

  test(
    'recurring taps increment to target and count once on the heatmap',
    () async {
      final today = DateTime.now();
      final todayDate = DateTime(today.year, today.month, today.day);
      final yesterday = todayDate.subtract(const Duration(days: 1));
      await habitBox.put('Read', _recurringHabit());
      await logBox.put(
        _logKey('Read', yesterday),
        HabitDayLog(date: yesterday, count: 3, target: 3).toStorage(),
      );
      await heatmapBox.put(_dateKey(yesterday), 1);
      final bloc = HabitBloc(scheduler: const NoopReminderScheduler());
      addTearDown(bloc.close);

      final initial = await _load(bloc);
      expect(initial.todayLogs['Read']?.count, 0);
      expect(initial.todayLogs['Read']?.target, 3);

      for (final expectedCount in [1, 2, 3]) {
        final result = await _dispatchLogEvent(bloc, ToggleHabit('Read'));
        final log = HabitDayLog.fromStorage(
          logBox.get(_logKey('Read', todayDate)),
          date: todayDate,
        );
        expect(log.count, expectedCount);
        expect(log.target, 3);
        expect(heatmapBox.get(_dateKey(todayDate)), 1);
        expect(
          result.habits['Read']?.currentStreak,
          expectedCount == 3 ? 2 : 1,
        );
      }

      bloc.add(ToggleHabit('Read'));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(
        HabitDayLog.fromStorage(
          logBox.get(_logKey('Read', todayDate)),
          date: todayDate,
        ).count,
        3,
      );
      expect(habitBox.get('Read')?.isDone, isTrue);
    },
  );

  test('long press completion undo restores the prior partial count', () async {
    final today = DateTime.now();
    final todayDate = DateTime(today.year, today.month, today.day);
    await habitBox.put('Read', _recurringHabit());
    final bloc = HabitBloc(scheduler: const NoopReminderScheduler());
    addTearDown(bloc.close);
    await _load(bloc);

    await _dispatchLogEvent(bloc, ToggleHabit('Read'));
    await _dispatchLogEvent(bloc, CompleteHabitToTarget('Read'));
    expect(
      HabitDayLog.fromStorage(
        logBox.get(_logKey('Read', todayDate)),
        date: todayDate,
      ).count,
      3,
    );

    await _dispatchLogEvent(bloc, UnmarkHabit('Read'));
    expect(
      HabitDayLog.fromStorage(
        logBox.get(_logKey('Read', todayDate)),
        date: todayDate,
      ).count,
      1,
    );
    expect(heatmapBox.get(_dateKey(todayDate)), 1);

    await _dispatchLogEvent(bloc, UnmarkHabit('Read'));
    expect(heatmapBox.containsKey(_dateKey(todayDate)), isFalse);
  });

  test(
    'a past partial day breaks a streak but a partial today does not',
    () async {
      final today = DateTime.now();
      final todayDate = DateTime(today.year, today.month, today.day);
      final yesterday = todayDate.subtract(const Duration(days: 1));
      final twoDaysAgo = todayDate.subtract(const Duration(days: 2));
      await habitBox.put('Read', _recurringHabit());
      await logBox.put(
        _logKey('Read', twoDaysAgo),
        HabitDayLog(date: twoDaysAgo, count: 3, target: 3).toStorage(),
      );
      await logBox.put(
        _logKey('Read', yesterday),
        HabitDayLog(date: yesterday, count: 1, target: 3).toStorage(),
      );
      final bloc = HabitBloc(scheduler: const NoopReminderScheduler());
      addTearDown(bloc.close);

      final loaded = await _load(bloc);
      expect(loaded.habits['Read']?.currentStreak, 0);

      await _dispatchLogEvent(
        bloc,
        SetHabitCompletion('Read', date: yesterday, completed: true, count: 3),
      );
      expect(habitBox.get('Read')?.currentStreak, 2);

      await _dispatchLogEvent(bloc, ToggleHabit('Read'));
      expect(habitBox.get('Read')?.currentStreak, 2);
      expect(
        HabitDayLog.fromStorage(
          logBox.get(_logKey('Read', todayDate)),
          date: todayDate,
        ).count,
        1,
      );
    },
  );

  test(
    'reminder target changes clamp today but preserve past targets',
    () async {
      final today = DateTime.now();
      final todayDate = DateTime(today.year, today.month, today.day);
      final yesterday = todayDate.subtract(const Duration(days: 1));
      await habitBox.put('Read', _recurringHabit(isDone: true));
      await logBox.put(
        _logKey('Read', yesterday),
        HabitDayLog(date: yesterday, count: 1, target: 3).toStorage(),
      );
      await logBox.put(
        _logKey('Read', todayDate),
        HabitDayLog(date: todayDate, count: 3, target: 3).toStorage(),
      );
      await heatmapBox.put(_dateKey(yesterday), 1);
      await heatmapBox.put(_dateKey(todayDate), 1);
      final bloc = HabitBloc(scheduler: const NoopReminderScheduler());
      addTearDown(bloc.close);
      await _load(bloc);

      final updated = bloc.stream
          .firstWhere((state) => state is HabitNotice)
          .timeout(const Duration(seconds: 5));
      bloc.add(
        UpdateHabit(
          currentName: 'Read',
          name: 'Read',
          scheduledDays: Habit.everyDay,
          reminders: [
            HabitReminder(timeMinutes: 9 * 60),
            HabitReminder(timeMinutes: 15 * 60),
          ],
        ),
      );
      await updated;

      final todayLog = HabitDayLog.fromStorage(
        logBox.get(_logKey('Read', todayDate)),
        date: todayDate,
      );
      final yesterdayLog = HabitDayLog.fromStorage(
        logBox.get(_logKey('Read', yesterday)),
        date: yesterday,
      );
      expect(todayLog.count, 2);
      expect(todayLog.target, 2);
      expect(habitBox.get('Read')?.isDone, isTrue);
      expect(yesterdayLog.count, 1);
      expect(yesterdayLog.target, 3);
      expect(heatmapBox.get(_dateKey(todayDate)), 1);
    },
  );

  test(
    'legacy boolean logs migrate idempotently without changing streaks',
    () async {
      final today = DateTime.now();
      final todayDate = DateTime(today.year, today.month, today.day);
      final yesterday = todayDate.subtract(const Duration(days: 1));
      final habit = _recurringHabit()
        ..currentStreak = 1
        ..highestStreak = 4;
      await habitBox.put('Read', habit);
      await logBox.put(_logKey('Read', yesterday), true);
      await heatmapBox.put(_dateKey(yesterday), 1);

      final firstBloc = HabitBloc(scheduler: const NoopReminderScheduler());
      addTearDown(firstBloc.close);
      await _load(firstBloc);
      final migrated = HabitDayLog.fromStorage(
        logBox.get(_logKey('Read', yesterday)),
        date: yesterday,
      );
      expect(migrated.count, 1);
      expect(migrated.target, 1);
      expect(habitBox.get('Read')?.currentStreak, 1);
      expect(habitBox.get('Read')?.highestStreak, 4);
      expect(heatmapBox.get(_dateKey(yesterday)), 1);

      await firstBloc.close();
      final secondBloc = HabitBloc(scheduler: const NoopReminderScheduler());
      addTearDown(secondBloc.close);
      await _load(secondBloc);
      final migratedAgain = HabitDayLog.fromStorage(
        logBox.get(_logKey('Read', yesterday)),
        date: yesterday,
      );
      expect(migratedAgain.count, 1);
      expect(migratedAgain.target, 1);
      expect(habitBox.get('Read')?.currentStreak, 1);
      expect(habitBox.get('Read')?.highestStreak, 4);
    },
  );
}
