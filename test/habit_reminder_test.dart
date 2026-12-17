import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:track/Models/habithive.dart';
import 'package:track/bloc/habit_bloc.dart';
import 'package:track/services/habit_reminder_scheduler.dart';

class RecordingScheduler implements HabitReminderScheduler {
  final Map<String, int?> syncedMinutes = {};
  final Map<String, int> syncCalls = {};
  final Map<String, int> cancelCalls = {};
  int resyncCalls = 0;

  @override
  Future<void> validateCapacity(Habit habit, {Habit? replacingHabit}) async {}

  @override
  Future<void> syncHabit(
    String habitName,
    Habit habit, {
    Habit? replacingHabit,
  }) async {
    syncedMinutes[habitName] = habit.reminderMinutes;
    syncCalls[habitName] = (syncCalls[habitName] ?? 0) + 1;
  }

  @override
  Future<void> cancelHabit(String habitName, Habit habit) async {
    cancelCalls[habitName] = (cancelCalls[habitName] ?? 0) + 1;
  }

  @override
  Future<void> resyncAll(Map<String, Habit> habits) async {
    resyncCalls++;
  }
}

class ThrowingScheduler implements HabitReminderScheduler {
  @override
  Future<void> validateCapacity(Habit habit, {Habit? replacingHabit}) async {}

  @override
  Future<void> syncHabit(
    String habitName,
    Habit habit, {
    Habit? replacingHabit,
  }) async {
    throw StateError('scheduler failed');
  }

  @override
  Future<void> cancelHabit(String habitName, Habit habit) async {
    throw StateError('scheduler failed');
  }

  @override
  Future<void> resyncAll(Map<String, Habit> habits) async {
    throw StateError('scheduler failed');
  }
}

class CapacityLimitedScheduler implements HabitReminderScheduler {
  @override
  Future<void> validateCapacity(Habit habit, {Habit? replacingHabit}) async {
    throw const ReminderCapacityException('iOS notification limit reached.');
  }

  @override
  Future<void> syncHabit(
    String habitName,
    Habit habit, {
    Habit? replacingHabit,
  }) async {}

  @override
  Future<void> cancelHabit(String habitName, Habit habit) async {}

  @override
  Future<void> resyncAll(Map<String, Habit> habits) async {}
}

void main() {
  late Directory tempDir;
  late Box<Habit> habitBox;
  late Box<int> heatmapBox;
  late Box logBox;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('flux_hive_reminders');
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

  test('stores, edits, clears and reschedules reminders', () async {
    final scheduler = RecordingScheduler();
    final bloc = HabitBloc(scheduler: scheduler);

    final added = bloc.stream
        .firstWhere((s) => s is HabitLoaded)
        .timeout(const Duration(seconds: 5));
    bloc.add(AddHabit('Read', reminderMinutes: 8 * 60 + 30));
    await added;

    final habit = habitBox.get('Read')!;
    expect(habit.reminderMinutes, 8 * 60 + 30);
    expect(habit.reminderIdBase, isNotNull);
    expect(habit.hasReminder, isTrue);
    expect(habit.reminderHour, 8);
    expect(habit.reminderMinute, 30);
    expect(scheduler.syncCalls['Read'], 1);
    expect(scheduler.syncedMinutes['Read'], 8 * 60 + 30);
    expect(scheduler.resyncCalls, greaterThanOrEqualTo(1));

    final idBase = habit.reminderIdBase;
    final changed = bloc.stream
        .firstWhere((s) => s is HabitNotice)
        .timeout(const Duration(seconds: 5));
    bloc.add(SetHabitReminder('Read', 9 * 60 + 15));
    await changed;

    expect(habitBox.get('Read')!.reminderMinutes, 9 * 60 + 15);
    expect(habitBox.get('Read')!.reminderIdBase, idBase);
    expect(scheduler.syncCalls['Read'], 2);
    expect(scheduler.syncedMinutes['Read'], 9 * 60 + 15);

    final cleared = bloc.stream
        .firstWhere((s) => s is HabitNotice)
        .timeout(const Duration(seconds: 5));
    bloc.add(SetHabitReminder('Read', null));
    await cleared;

    expect(habitBox.get('Read')!.reminderMinutes, isNull);
    expect(habitBox.get('Read')!.hasReminder, isFalse);
    expect(scheduler.cancelCalls['Read'], 1);

    await bloc.close();
  });

  test('updates weekday schedule and stores multiple reminder times', () async {
    final scheduler = RecordingScheduler();
    final bloc = HabitBloc(scheduler: scheduler);
    final added = bloc.stream
        .firstWhere((state) => state is HabitLoaded)
        .timeout(const Duration(seconds: 5));
    bloc.add(AddHabit('Drink Water'));
    await added;

    final updated = bloc.stream
        .firstWhere((state) => state is HabitNotice)
        .timeout(const Duration(seconds: 5));
    bloc.add(
      UpdateHabit(
        currentName: 'Drink Water',
        name: 'Drink Water',
        scheduledDays: [1, 3, 5],
        reminders: [
          HabitReminder(timeMinutes: 8 * 60),
          HabitReminder(timeMinutes: 12 * 60),
          HabitReminder(timeMinutes: 16 * 60),
        ],
      ),
    );
    expect((await updated as HabitNotice).message, 'Habit updated.');

    final habit = habitBox.get('Drink Water')!;
    expect(habit.scheduledDays, [1, 3, 5]);
    expect(habit.reminders.map((item) => item.timeMinutes), [
      8 * 60,
      12 * 60,
      16 * 60,
    ]);
    expect(
      habit.reminders.map((item) => item.notificationIdBase).toSet().length,
      3,
    );
    expect(scheduler.syncCalls['Drink Water'], 1);
    await bloc.close();
  });

  test('capacity rejection leaves the saved habit unchanged', () async {
    final bloc = HabitBloc(scheduler: CapacityLimitedScheduler());
    final added = bloc.stream
        .firstWhere((state) => state is HabitLoaded)
        .timeout(const Duration(seconds: 5));
    bloc.add(AddHabit('Water'));
    await added;

    final rejected = bloc.stream
        .firstWhere((state) => state is HabitNotice)
        .timeout(const Duration(seconds: 5));
    bloc.add(
      UpdateHabit(
        currentName: 'Water',
        name: 'Water',
        scheduledDays: Habit.everyDay,
        reminders: [HabitReminder(timeMinutes: 8 * 60)],
      ),
    );
    expect(
      (await rejected as HabitNotice).message,
      contains('notification limit reached'),
    );
    expect(habitBox.get('Water')!.hasReminder, isFalse);
    await bloc.close();
  });

  test(
    'renaming a habit migrates completion logs without changing the heatmap',
    () async {
      final scheduler = RecordingScheduler();
      final bloc = HabitBloc(scheduler: scheduler);
      final added = bloc.stream
          .firstWhere((state) => state is HabitLoaded)
          .timeout(const Duration(seconds: 5));
      bloc.add(AddHabit('Read', reminderMinutes: 8 * 60));
      await added;

      await logBox.put('Read|2025-02-03', true);
      await heatmapBox.put('2025-02-03', 1);

      final updated = bloc.stream
          .firstWhere((state) => state is HabitNotice)
          .timeout(const Duration(seconds: 5));
      bloc.add(
        UpdateHabit(
          currentName: 'Read',
          name: 'Reading',
          scheduledDays: Habit.everyDay,
          reminders: [
            HabitReminder(
              timeMinutes: 9 * 60,
              notificationIdBase: habitBox.get('Read')!.reminderIdBase,
            ),
          ],
        ),
      );
      await updated;

      expect(habitBox.containsKey('Read'), isFalse);
      expect(habitBox.get('Reading')!.reminderMinutes, 9 * 60);
      expect(logBox.containsKey('Read|2025-02-03'), isFalse);
      expect(
        HabitDayLog.fromStorage(
          logBox.get('Reading|2025-02-03'),
          date: DateTime(2025, 2, 3),
        ).count,
        1,
      );
      expect(heatmapBox.get('2025-02-03'), 1);
      expect(scheduler.syncCalls['Reading'], 1);

      await bloc.close();
    },
  );

  test(
    'choosing restore for an archived habit preserves its reminders',
    () async {
      final scheduler = RecordingScheduler();
      final bloc = HabitBloc(scheduler: scheduler);

      final added = bloc.stream
          .firstWhere((s) => s is HabitLoaded)
          .timeout(const Duration(seconds: 5));
      bloc.add(AddHabit('Gym', reminderMinutes: 7 * 60));
      await added;

      final archived = bloc.stream
          .firstWhere((s) => s is HabitLoaded)
          .timeout(const Duration(seconds: 5));
      bloc.add(ArchiveHabit('Gym'));
      await archived;

      final conflict = bloc.stream
          .firstWhere((s) => s is ArchivedHabitConflict)
          .timeout(const Duration(seconds: 5));
      bloc.add(AddHabit('Gym', reminderMinutes: 9 * 60));
      await conflict;

      final noticed = bloc.stream
          .firstWhere((s) => s is HabitNotice)
          .timeout(const Duration(seconds: 5));
      bloc.add(
        AddHabit(
          'Gym',
          reminderMinutes: 9 * 60,
          archivedHabitResolution: ArchivedHabitResolution.restore,
        ),
      );
      final notice = await noticed;

      expect(notice, isA<HabitNotice>());
      expect((notice as HabitNotice).message, contains('restored'));
      expect(notice.habits['Gym']?.archived, isFalse);
      expect(habitBox.get('Gym')!.archived, isFalse);
      expect(habitBox.get('Gym')!.archivedAt, isNull);
      expect(habitBox.get('Gym')!.reminderMinutes, 9 * 60);
      expect(scheduler.syncCalls['Gym'], 2);

      await bloc.close();
    },
  );

  test(
    're-adding an active habit emits a notice without duplicating',
    () async {
      final bloc = HabitBloc(scheduler: const NoopReminderScheduler());

      final added = bloc.stream
          .firstWhere((s) => s is HabitLoaded)
          .timeout(const Duration(seconds: 5));
      bloc.add(AddHabit('Read'));
      await added;

      final noticed = bloc.stream
          .firstWhere((s) => s is HabitNotice)
          .timeout(const Duration(seconds: 5));
      bloc.add(AddHabit('Read', reminderMinutes: 8 * 60));
      final notice = await noticed;

      expect((notice as HabitNotice).message, contains('already exists'));
      expect(habitBox.length, 1);
      expect(habitBox.get('Read')!.reminderMinutes, 8 * 60);

      await bloc.close();
    },
  );

  test('scheduler failures do not block adding or restoring habits', () async {
    final bloc = HabitBloc(scheduler: ThrowingScheduler());

    final added = bloc.stream
        .firstWhere((s) => s is HabitNotice)
        .timeout(const Duration(seconds: 5));
    bloc.add(AddHabit('Drink Water', reminderMinutes: 8 * 60));
    expect((await added as HabitNotice).message, contains('Habit added'));

    expect(habitBox.get('Drink Water')!.reminderMinutes, 8 * 60);

    final archived = bloc.stream
        .firstWhere((s) => s is HabitNotice)
        .timeout(const Duration(seconds: 5));
    bloc.add(ArchiveHabit('Drink Water'));
    await archived;

    final conflict = bloc.stream
        .firstWhere((s) => s is ArchivedHabitConflict)
        .timeout(const Duration(seconds: 5));
    bloc.add(AddHabit('Drink Water', reminderMinutes: 9 * 60));
    await conflict;

    final noticed = bloc.stream
        .firstWhere((s) => s is HabitNotice)
        .timeout(const Duration(seconds: 5));
    bloc.add(
      AddHabit(
        'Drink Water',
        reminderMinutes: 9 * 60,
        archivedHabitResolution: ArchivedHabitResolution.restore,
      ),
    );
    final notice = await noticed;

    expect(notice, isA<HabitNotice>());
    expect(habitBox.get('Drink Water')!.archived, isFalse);
    expect(habitBox.get('Drink Water')!.reminderMinutes, 9 * 60);

    await bloc.close();
  });

  test('archiving cancels reminders and restoring reschedules them', () async {
    final scheduler = RecordingScheduler();
    final bloc = HabitBloc(scheduler: scheduler);

    final added = bloc.stream
        .firstWhere((s) => s is HabitLoaded)
        .timeout(const Duration(seconds: 5));
    bloc.add(AddHabit('Gym', reminderMinutes: 7 * 60));
    await added;

    expect(scheduler.syncCalls['Gym'], 1);

    final archived = bloc.stream
        .firstWhere((s) => s is HabitLoaded)
        .timeout(const Duration(seconds: 5));
    bloc.add(ArchiveHabit('Gym'));
    await archived;

    expect(habitBox.get('Gym')!.archived, isTrue);
    expect(habitBox.get('Gym')!.archivedAt, isNotNull);
    expect(scheduler.cancelCalls['Gym'], 1);

    final restored = bloc.stream
        .firstWhere((s) => s is HabitLoaded)
        .timeout(const Duration(seconds: 5));
    bloc.add(UnarchiveHabit('Gym'));
    await restored;

    expect(habitBox.get('Gym')!.archived, isFalse);
    expect(habitBox.get('Gym')!.archivedAt, isNull);
    expect(scheduler.syncCalls['Gym'], 2);

    await bloc.close();
  });
}
