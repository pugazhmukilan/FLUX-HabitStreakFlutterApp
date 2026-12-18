import 'dart:io';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:track/Models/habithive.dart';
import 'package:track/bloc/habit_bloc.dart';
import 'package:track/services/habit_reminder_scheduler.dart';
import 'package:track/services/pending_reminder_action_store.dart';
import 'package:track/services/reminder_action.dart';

String _dateKey(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';

String _logKey(String habitName, DateTime date) =>
    '$habitName|${_dateKey(date)}';

ReminderAction _action({
  required String habitId,
  required int reminderIdBase,
  required int weekday,
  required int timeMinutes,
  int target = 2,
  required DateTime date,
}) {
  final day = DateTime(date.year, date.month, date.day);
  return ReminderAction(
    habitId: habitId,
    reminderIdBase: reminderIdBase,
    weekday: weekday,
    timeMinutes: timeMinutes,
    target: target,
    occurrenceDate: day,
    actionId: '$habitId:$reminderIdBase:${_dateKey(day)}',
  );
}

void main() {
  late Directory tempDir;
  late Box<Habit> habitBox;
  late Box<int> heatmapBox;
  late Box logBox;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('flux_notification_action');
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
    'an action increments once and duplicate deliveries are idempotent',
    () async {
      final today = DateTime.now();
      final day = DateTime(today.year, today.month, today.day);
      const habitId = '0123456789abcdef0123456789abcdef';
      await habitBox.put(
        'Read',
        Habit(
          isDone: false,
          lastUpdated: day,
          lastStreakUpdate: day,
          habitId: habitId,
          reminders: [
            HabitReminder(timeMinutes: 8 * 60, notificationIdBase: 800),
            HabitReminder(timeMinutes: 12 * 60, notificationIdBase: 1200),
          ],
        ),
      );
      final bloc = HabitBloc(scheduler: const NoopReminderScheduler());
      addTearDown(bloc.close);

      final first = _action(
        habitId: habitId,
        reminderIdBase: 800,
        weekday: day.weekday,
        timeMinutes: 8 * 60,
        date: day,
      );
      await bloc.applyReminderAction(first);
      await bloc.applyReminderAction(first);
      expect(
        HabitDayLog.fromStorage(
          logBox.get(_logKey('Read', day)),
          date: day,
        ).count,
        1,
      );

      final second = _action(
        habitId: habitId,
        reminderIdBase: 1200,
        weekday: day.weekday,
        timeMinutes: 12 * 60,
        date: day,
      );
      await bloc.applyReminderAction(second);
      expect(
        HabitDayLog.fromStorage(
          logBox.get(_logKey('Read', day)),
          date: day,
        ).count,
        2,
      );

      final unmarked = bloc.stream.firstWhere((state) => state is HabitLoaded);
      bloc.add(UnmarkHabit('Read'));
      await unmarked;
      await bloc.applyReminderAction(second);
      expect(
        HabitDayLog.fromStorage(
          logBox.get(_logKey('Read', day)),
          date: day,
        ).count,
        1,
      );
      expect(heatmapBox.get(_dateKey(day)), 1);
    },
  );

  test(
    'a one-reminder habit is completed for the credited reminder date',
    () async {
      final today = DateTime.now();
      final creditedDay = DateTime(
        today.year,
        today.month,
        today.day,
      ).subtract(const Duration(days: 1));
      const habitId = '1234567890abcdef1234567890abcdef';
      await habitBox.put(
        'Walk',
        Habit(
          isDone: false,
          lastUpdated: creditedDay,
          lastStreakUpdate: creditedDay,
          habitId: habitId,
          scheduledDays: Habit.everyDay,
          reminders: [
            HabitReminder(timeMinutes: 23 * 60 + 50, notificationIdBase: 700),
          ],
        ),
      );
      final bloc = HabitBloc(scheduler: const NoopReminderScheduler());
      addTearDown(bloc.close);

      await bloc.applyReminderAction(
        _action(
          habitId: habitId,
          reminderIdBase: 700,
          weekday: creditedDay.weekday,
          timeMinutes: 23 * 60 + 50,
          target: 1,
          date: creditedDay,
        ),
      );

      final log = HabitDayLog.fromStorage(
        logBox.get(_logKey('Walk', creditedDay)),
        date: creditedDay,
      );
      expect(log.count, 1);
      expect(log.target, 1);
      expect(heatmapBox.get(_dateKey(creditedDay)), 1);
      expect(habitBox.get('Walk')?.isDone, isFalse);
    },
  );

  test('actions for missing or archived habits do nothing', () async {
    final today = DateTime.now();
    final day = DateTime(today.year, today.month, today.day);
    const habitId = 'abcdef0123456789abcdef0123456789';
    await habitBox.put(
      'Archived',
      Habit(
        isDone: false,
        lastUpdated: day,
        lastStreakUpdate: day,
        habitId: habitId,
        archived: true,
        reminders: [HabitReminder(timeMinutes: 600, notificationIdBase: 600)],
      ),
    );
    final bloc = HabitBloc(scheduler: const NoopReminderScheduler());
    addTearDown(bloc.close);

    await bloc.applyReminderAction(
      _action(
        habitId: habitId,
        reminderIdBase: 600,
        weekday: day.weekday,
        timeMinutes: 600,
        target: 1,
        date: day,
      ),
    );
    await bloc.applyReminderAction(
      _action(
        habitId: '00000000000000000000000000000000',
        reminderIdBase: 900,
        weekday: day.weekday,
        timeMinutes: 600,
        target: 1,
        date: day,
      ),
    );
    expect(logBox.isEmpty, isTrue);
    expect(heatmapBox.isEmpty, isTrue);
  });

  test(
    'widget actions use the shared capped and idempotent completion path',
    () async {
      final today = DateTime.now();
      final day = DateTime(today.year, today.month, today.day);
      const habitId = 'fedcba9876543210fedcba9876543210';
      await habitBox.put(
        'Practice',
        Habit(
          isDone: false,
          lastUpdated: day,
          lastStreakUpdate: day,
          habitId: habitId,
          reminders: [
            HabitReminder(timeMinutes: 480),
            HabitReminder(timeMinutes: 720),
          ],
        ),
      );
      final bloc = HabitBloc(scheduler: const NoopReminderScheduler());
      addTearDown(bloc.close);
      final firstActionId = List.filled(32, 'a').join();
      final secondActionId = List.filled(32, 'b').join();
      final thirdActionId = List.filled(32, 'c').join();

      await bloc.applyWidgetCompletion(habitId, firstActionId);
      expect(
        HabitDayLog.fromStorage(
          logBox.get(_logKey('Practice', day)),
          date: day,
        ).count,
        1,
      );

      await bloc.applyWidgetCompletion(habitId, secondActionId);
      await bloc.applyWidgetCompletion(habitId, thirdActionId);
      final log = HabitDayLog.fromStorage(
        logBox.get(_logKey('Practice', day)),
        date: day,
      );
      expect(log.count, 2);
      expect(log.target, 2);
      expect(log.processedActionIds, {firstActionId, secondActionId});
      expect(heatmapBox.get(_dateKey(day)), 1);
    },
  );

  test('late-night action credits the prior scheduled day after midnight', () {
    final response = NotificationResponse(
      id: 700 + DateTime.monday - 1,
      actionId: ReminderAction.markDoneActionId,
      notificationResponseType:
          NotificationResponseType.selectedNotificationAction,
      payload:
          '{"habitId":"0123456789abcdef0123456789abcdef",'
          '"reminderIdBase":700,"weekday":1,"timeMinutes":1430,'
          '"target":1}',
    );
    final action = ReminderAction.fromResponse(
      response,
      now: DateTime(2026, 3, 10, 0, 10),
    );

    expect(action?.occurrenceDate, DateTime(2026, 3, 9));
  });

  test('pending actions persist once and can be acknowledged', () async {
    final directory = await Directory.systemTemp.createTemp(
      'flux_pending_action_store',
    );
    addTearDown(() => directory.delete(recursive: true));
    final store = PendingReminderActionStore(directory: directory);
    final action = _action(
      habitId: '0123456789abcdef0123456789abcdef',
      reminderIdBase: 800,
      weekday: DateTime.monday,
      timeMinutes: 480,
      target: 1,
      date: DateTime(2026, 3, 9),
    );

    await store.enqueue(action);
    await store.enqueue(action);
    expect((await store.readPending()).map((item) => item.actionId), [
      action.actionId,
    ]);

    await store.remove(action);
    expect(await store.readPending(), isEmpty);
  });

  test('legacy local habits receive a stable migrated ID', () async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    await habitBox.put(
      'Legacy',
      Habit(
        isDone: false,
        lastUpdated: today,
        lastStreakUpdate: today,
        habitId: '',
      ),
    );
    final bloc = HabitBloc(scheduler: const NoopReminderScheduler());
    final loaded = bloc.stream.firstWhere((state) => state is HabitLoaded);
    bloc.add(GetHabit());
    await loaded;
    final migratedId = habitBox.get('Legacy')!.habitId;
    expect(migratedId, matches(RegExp(r'^[a-f0-9]{32}$')));
    await bloc.close();

    final nextBloc = HabitBloc(scheduler: const NoopReminderScheduler());
    addTearDown(nextBloc.close);
    expect(await nextBloc.resolveNotificationHabit(migratedId), 'Legacy');
    expect(habitBox.get('Legacy')?.habitId, migratedId);
  });
}
