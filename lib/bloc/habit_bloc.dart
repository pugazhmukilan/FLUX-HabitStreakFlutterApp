import 'dart:async';
import 'dart:math';

import 'package:bloc/bloc.dart';
import 'package:contribution_heatmap/contribution_heatmap.dart';
import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';
import 'package:track/Models/habit_analytics.dart';
import 'package:track/Models/habithive.dart';
import 'package:track/local_storage_repository.dart';
import 'package:track/services/habit_reminder_scheduler.dart';
import 'package:track/services/local_backup_service.dart';
import 'package:track/services/notification_service.dart';
import 'package:track/services/reminder_action.dart';

part 'habit_event.dart';
part 'habit_state.dart';

class HabitBloc extends Bloc<HabitEvent, HabitState> {
  // Get references to the Hive boxes
  final Box<Habit> habitBox = Hive.box<Habit>('habits');
  final Box<int> heatmapBox = Hive.box<int>('heatmap');
  final Box logBox = Hive.box('habitLogs');
  final Box settingsBox = Hive.box('settings');

  final HabitReminderScheduler reminderScheduler;
  final Random _random = Random.secure();
  final Map<String, int> _preLongPressCounts = {};
  late final Future<void> _dataReady;
  Future<void> _completionQueue = Future<void>.value();

  HabitBloc({
    HabitReminderScheduler? scheduler,
    bool resyncRemindersOnStart = true,
  }) : reminderScheduler = scheduler ?? NotificationService.instance,
       super(HabitInitial()) {
    _dataReady = _initializeHabitData();
    if (resyncRemindersOnStart) {
      unawaited(_resyncAllReminders());
    }

    on<GetHabit>((event, emit) async {
      await _dataReady;
      await _refreshForToday();
      final snapshot = _loadSnapshot();
      emit(
        HabitLoaded(
          habits: snapshot.habits,
          heatmapEntries: snapshot.heatmapEntries,
          todayLogs: snapshot.todayLogs,
        ),
      );
    });

    on<GetHabitLog>((event, emit) async {
      await _dataReady;
      await _refreshForToday();
      final prefix = '${event.habitName}|';
      final entries = <ContributionEntry>[];
      final dayLogs = <HabitDayLog>[];
      for (var key in logBox.keys) {
        if (key is! String) {
          continue;
        }
        final keyString = key;
        if (!keyString.startsWith(prefix)) {
          continue;
        }
        final entryDate = DateTime.tryParse(keyString.substring(prefix.length));
        if (entryDate == null) {
          continue;
        }
        final dayLog = _readLog(
          keyString,
          date: entryDate,
          fallbackTarget: habitBox.get(event.habitName)?.completionTarget ?? 1,
        );
        dayLogs.add(dayLog);
        entries.add(ContributionEntry(dayLog.date, dayLog.count > 0 ? 1 : 0));
      }
      entries.sort((a, b) => a.date.compareTo(b.date));
      dayLogs.sort((a, b) => a.date.compareTo(b.date));
      final snapshot = _loadSnapshot();
      emit(
        HabitLogLoaded(
          habits: snapshot.habits,
          heatmapEntries: snapshot.heatmapEntries,
          todayLogs: snapshot.todayLogs,
          habitName: event.habitName,
          entries: entries,
          dayLogs: dayLogs,
        ),
      );
    });

    on<GetAnalytics>((event, emit) async {
      await _dataReady;
      await _refreshForToday();
      emit(
        AnalyticsLoaded(
          range: event.range,
          habits: computeAnalytics(event.range),
        ),
      );
    });

    on<AddHabit>((event, emit) async {
      await _dataReady;
      final habitName = event.habitName.trim();
      if (habitName.isEmpty) {
        _emitNotice(emit, 'Enter a habit name before saving.');
        return;
      }

      var existing = habitBox.get(habitName);
      Habit? replacedArchivedHabit;
      final archivedHabit = existing;
      if (archivedHabit != null && archivedHabit.archived) {
        if (event.archivedHabitResolution == null) {
          final snapshot = _loadSnapshot();
          emit(
            ArchivedHabitConflict(
              habits: snapshot.habits,
              heatmapEntries: snapshot.heatmapEntries,
              todayLogs: snapshot.todayLogs,
              habitName: habitName,
              scheduledDays: event.scheduledDays,
              reminderMinutes: event.reminderMinutes,
            ),
          );
          return;
        }

        if (event.archivedHabitResolution ==
            ArchivedHabitResolution.startFresh) {
          replacedArchivedHabit = archivedHabit;
          existing = null;
        }
      }

      if (existing != null) {
        final previous = _copyHabit(existing);
        final updated = _copyHabit(existing);
        var reminderUpdated = false;
        if (event.reminderMinutes != null) {
          if (!_isValidReminderTime(event.reminderMinutes!)) {
            _emitNotice(emit, 'Choose a valid reminder time.');
            return;
          }
          final reminders = _storedReminders(updated);
          if (reminders.isEmpty) {
            reminders.add(
              HabitReminder(
                timeMinutes: event.reminderMinutes!,
                notificationIdBase: _newReminderIdBase(
                  _usedReminderBases(excludingHabit: habitName),
                ),
              ),
            );
          } else {
            reminders[0] = reminders[0].copyWith(
              timeMinutes: event.reminderMinutes,
            );
          }
          _storeReminders(updated, reminders);
          reminderUpdated = true;
        }

        if (existing.archived) {
          final today = _today();
          updated.archived = false;
          updated.archivedAt = null;
          final logKey = _logKey(habitName, today);
          if (updated.isScheduledOn(today) && !logBox.containsKey(logKey)) {
            await _writeLog(
              logKey,
              HabitDayLog(
                date: today,
                count: 0,
                target: updated.completionTarget,
              ),
            );
          }
          updated.isDone =
              updated.isScheduledOn(today) &&
              _readLog(
                logKey,
                date: today,
                fallbackTarget: updated.completionTarget,
              ).isComplete;
          updated.lastUpdated = today;
          updated.currentStreak = _currentStreakFor(updated, habitName, today);
          if (updated.currentStreak > updated.highestStreak) {
            updated.highestStreak = updated.currentStreak;
          }
        } else if (!reminderUpdated) {
          _emitNotice(emit, 'A habit named "$habitName" already exists.');
          return;
        }

        if (updated.effectiveReminders.isNotEmpty) {
          final capacityError = await _validateReminderCapacity(
            updated,
            replacingHabit: previous,
          );
          if (capacityError != null) {
            _emitNotice(emit, capacityError);
            return;
          }
        }

        await habitBox.put(habitName, updated);
        String? reminderError;
        if (existing.archived || updated.effectiveReminders.isNotEmpty) {
          reminderError = await _syncReminder(
            habitName,
            updated,
            replacingHabit: previous,
          );
        }
        final message = existing.archived
            ? '"$habitName" was restored from your archive.'
            : 'A habit named "$habitName" already exists; its reminders were updated.';
        _emitNotice(
          emit,
          reminderError == null ? message : '$message $reminderError',
        );
        return;
      }

      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final reminderMinutes = event.reminderMinutes;
      if (reminderMinutes != null && !_isValidReminderTime(reminderMinutes)) {
        _emitNotice(emit, 'Choose a valid reminder time.');
        return;
      }
      final reminders = <HabitReminder>[];
      if (reminderMinutes != null) {
        reminders.add(
          HabitReminder(
            timeMinutes: reminderMinutes,
            notificationIdBase: _newReminderIdBase(_usedReminderBases()),
          ),
        );
      }
      final newHabit = Habit(
        isDone: false,
        lastUpdated: today,
        currentStreak: 0,
        highestStreak: 0,
        lastStreakUpdate: today.subtract(const Duration(days: 1)),
        scheduledDays: event.scheduledDays,
        reminderMinutes: reminderMinutes,
        reminderIdBase: reminders.isEmpty
            ? null
            : reminders.first.notificationIdBase,
        reminders: reminders,
      );
      if (reminders.isNotEmpty) {
        final capacityError = await _validateReminderCapacity(
          newHabit,
          replacingHabit: replacedArchivedHabit,
        );
        if (capacityError != null) {
          _emitNotice(emit, capacityError);
          return;
        }
      }
      if (replacedArchivedHabit != null) {
        final cancellationError = await _cancelReminder(
          habitName,
          replacedArchivedHabit,
        );
        if (cancellationError != null) {
          _emitNotice(
            emit,
            'Could not start fresh because the archived reminders could '
            'not be cancelled. $cancellationError',
          );
          return;
        }
        await _deleteHabitHistory(habitName);
        await habitBox.delete(habitName);
      }
      await habitBox.put(habitName, newHabit);
      if (newHabit.isScheduledOn(today)) {
        final logKey = _logKey(habitName, today);
        if (!logBox.containsKey(logKey)) {
          await _writeLog(
            logKey,
            HabitDayLog(
              date: today,
              count: 0,
              target: newHabit.completionTarget,
            ),
          );
        }
      }
      String? reminderError;
      if (reminders.isNotEmpty) {
        reminderError = await _syncReminder(habitName, newHabit);
      }
      if (reminderError == null) {
        add(GetHabit());
      } else {
        _emitNotice(emit, 'Habit added. $reminderError');
      }
    });

    on<ArchiveHabit>((event, emit) async {
      await _dataReady;
      final habit = habitBox.get(event.habitName);
      if (habit == null || habit.archived) {
        add(GetHabit());
        return;
      }

      final previous = _copyHabit(habit);
      habit.archived = true;
      habit.archivedAt = DateTime.now();
      await habit.save();
      final cancellationError = await _cancelReminder(
        event.habitName,
        previous,
      );
      if (cancellationError == null) {
        _emitNotice(
          emit,
          '"${event.habitName}" was deleted and can be restored from Settings.',
        );
      } else {
        _emitNotice(
          emit,
          '"${event.habitName}" was deleted and can be restored from Settings. '
          '$cancellationError',
        );
      }
    });

    on<UnarchiveHabit>((event, emit) async {
      await _dataReady;
      final habit = habitBox.get(event.habitName);
      if (habit == null || !habit.archived) {
        add(GetHabit());
        return;
      }

      final previous = _copyHabit(habit);
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      habit.archived = false;
      habit.archivedAt = null;
      final todayLogKey = _logKey(event.habitName, today);
      if (habit.isScheduledOn(today) && !logBox.containsKey(todayLogKey)) {
        await _writeLog(
          todayLogKey,
          HabitDayLog(date: today, count: 0, target: habit.completionTarget),
        );
      }
      habit.isDone = habit.isScheduledOn(today)
          ? _readLog(
              todayLogKey,
              date: today,
              fallbackTarget: habit.completionTarget,
            ).isComplete
          : false;
      habit.lastUpdated = today;
      habit.currentStreak = _currentStreakFor(habit, event.habitName, today);
      if (habit.currentStreak > habit.highestStreak) {
        habit.highestStreak = habit.currentStreak;
      }
      _ensureStoredReminders(habit, excludingHabit: event.habitName);
      await habit.save();
      final reminderError = await _syncReminder(
        event.habitName,
        habit,
        replacingHabit: previous,
      );
      if (reminderError == null) {
        add(GetHabit());
      } else {
        _emitNotice(emit, '"${event.habitName}" was restored. $reminderError');
      }
    });

    on<SetHabitReminder>((event, emit) async {
      await _dataReady;
      final habit = habitBox.get(event.habitName);
      if (habit == null || habit.archived) {
        add(GetHabit());
        return;
      }

      final reminders = _storedReminders(habit);
      if (event.reminderMinutes == null) {
        reminders.clear();
      } else {
        if (reminders.isEmpty) {
          reminders.add(HabitReminder(timeMinutes: event.reminderMinutes!));
        } else {
          reminders[0] = reminders[0].copyWith(
            timeMinutes: event.reminderMinutes,
          );
        }
      }
      add(
        UpdateHabit(
          currentName: event.habitName,
          name: event.habitName,
          scheduledDays: habit.scheduledDays,
          reminders: reminders,
        ),
      );
    });

    on<UpdateHabit>((event, emit) async {
      await _dataReady;
      final habit = habitBox.get(event.currentName);
      if (habit == null || habit.archived) {
        _emitNotice(emit, 'Restore this habit before editing it.');
        return;
      }

      final name = event.name.trim();
      if (name.isEmpty) {
        _emitNotice(emit, 'Enter a habit name before saving.');
        return;
      }
      if (name != event.currentName && habitBox.containsKey(name)) {
        _emitNotice(emit, 'A habit named "$name" already exists.');
        return;
      }
      if (event.scheduledDays.isEmpty ||
          event.scheduledDays.any((day) => day < 1 || day > 7)) {
        _emitNotice(emit, 'Select at least one valid habit day.');
        return;
      }
      if (event.reminders.any(
            (reminder) => !_isValidReminderTime(reminder.timeMinutes),
          ) ||
          event.reminders
                  .map((reminder) => reminder.timeMinutes)
                  .toSet()
                  .length !=
              event.reminders.length) {
        _emitNotice(
          emit,
          'Reminder times must be valid and cannot be duplicated.',
        );
        return;
      }

      final previous = _copyHabit(habit);
      final usedBases = _usedReminderBases(excludingHabit: event.currentName);
      final reminders = _assignReminderBases(event.reminders, usedBases);
      final updated = _copyHabit(habit)
        ..scheduledDays = Habit.normalizeScheduledDays(event.scheduledDays);
      _storeReminders(updated, reminders);
      final today = _today();
      if (updated.isScheduledOn(today)) {
        final todayKey = _logKey(event.currentName, today);
        final currentLog = logBox.containsKey(todayKey)
            ? _readLog(
                todayKey,
                date: today,
                fallbackTarget: previous.completionTarget,
              )
            : HabitDayLog(
                date: today,
                count: 0,
                target: updated.completionTarget,
              );
        final targetChanged =
            previous.completionTarget != updated.completionTarget;
        final nextLog = targetChanged
            ? currentLog.copyWith(
                count: currentLog.count,
                target: updated.completionTarget,
              )
            : currentLog;
        if (!logBox.containsKey(todayKey) || targetChanged) {
          await _writeLog(todayKey, nextLog);
        }
        updated.isDone = nextLog.isComplete;
      } else {
        updated.isDone = false;
      }
      updated.currentStreak = _currentStreakFor(
        updated,
        event.currentName,
        today,
      );
      if (updated.currentStreak > updated.highestStreak) {
        updated.highestStreak = updated.currentStreak;
      }
      if (event.currentName != name) {
        _preLongPressCounts.remove(event.currentName);
      }

      if (updated.effectiveReminders.isNotEmpty) {
        final capacityError = await _validateReminderCapacity(
          updated,
          replacingHabit: previous,
        );
        if (capacityError != null) {
          _emitNotice(emit, capacityError);
          return;
        }
      }

      if (name == event.currentName) {
        habit
          ..scheduledDays = updated.scheduledDays
          ..reminders = updated.reminders
          ..reminderMinutes = updated.reminderMinutes
          ..reminderIdBase = updated.reminderIdBase
          ..isDone = updated.isDone
          ..currentStreak = updated.currentStreak
          ..highestStreak = updated.highestStreak;
        await habit.save();
      } else {
        await _renameHabitAndLogs(event.currentName, name, updated);
      }

      final reminderError = updated.effectiveReminders.isEmpty
          ? await _cancelReminder(name, previous)
          : await _syncReminder(name, updated, replacingHabit: previous);
      final message = reminderError == null
          ? 'Habit updated.'
          : 'Habit updated. $reminderError';
      _emitNotice(emit, message);
    });

    on<ToggleHabit>(
      (event, emit) => _serializeCompletion(() async {
        await _dataReady;
        final habit = habitBox.get(event.habitName);
        if (habit == null || habit.archived) {
          return;
        }

        final today = _today();
        if (!habit.isScheduledOn(today)) {
          return;
        }

        await _incrementToday(event.habitName, habit);
      }),
    );

    on<ApplyReminderCompletion>((event, emit) {
      return _serializeCompletion(() async {
        try {
          await _dataReady;
          await _applyReminderCompletion(event.action);
          if (!event.completed.isCompleted) {
            event.completed.complete();
          }
        } catch (error, stackTrace) {
          if (!event.completed.isCompleted) {
            event.completed.completeError(error, stackTrace);
          }
        }
      });
    });

    on<ApplyWidgetCompletion>((event, emit) {
      return _serializeCompletion(() async {
        try {
          await _dataReady;
          await _applyWidgetCompletion(event.habitId, event.actionId);
          await _refreshForToday();
          final snapshot = _loadSnapshot();
          emit(
            HabitLoaded(
              habits: snapshot.habits,
              heatmapEntries: snapshot.heatmapEntries,
              todayLogs: snapshot.todayLogs,
            ),
          );
          if (!event.completed.isCompleted) {
            event.completed.complete();
          }
        } catch (error, stackTrace) {
          if (!event.completed.isCompleted) {
            event.completed.completeError(error, stackTrace);
          }
        }
      });
    });

    on<CompleteHabitToTarget>(
      (event, emit) => _serializeCompletion(() async {
        await _dataReady;
        final habit = habitBox.get(event.habitName);
        if (habit == null || habit.archived) {
          return;
        }
        final today = _today();
        if (!habit.isScheduledOn(today)) {
          return;
        }
        await _completeToday(event.habitName, habit);
      }),
    );

    on<UnmarkHabit>(
      (event, emit) => _serializeCompletion(() async {
        await _dataReady;
        final habit = habitBox.get(event.habitName);
        if (habit == null || habit.archived) {
          return;
        }

        await _decrementToday(event.habitName, habit);
      }),
    );

    on<SetHabitCompletion>(
      (event, emit) => _serializeCompletion(() async {
        await _dataReady;
        await _applyCompletion(
          event.habitName,
          event.date,
          completed: event.completed,
          count: event.count,
        );
      }),
    );
  }

  Future<void> applyReminderAction(ReminderAction action) async {
    final completed = Completer<void>();
    add(ApplyReminderCompletion(action, completed));
    await completed.future;
  }

  Future<void> applyWidgetCompletion(String habitId, String actionId) async {
    final completed = Completer<void>();
    add(ApplyWidgetCompletion(habitId, actionId, completed));
    await completed.future;
  }

  Future<String?> resolveNotificationHabit(String identifier) async {
    await _dataReady;
    for (final entry in habitBox.toMap().entries) {
      if (entry.value.habitId == identifier) {
        return entry.key.toString();
      }
    }
    return habitBox.containsKey(identifier) ? identifier : null;
  }

  List<HabitAnalytics> computeAnalytics(AnalyticsRange range) {
    final logsByHabit = <String, Map<DateTime, HabitDayLog>>{};
    for (var key in logBox.keys) {
      if (key is! String) {
        continue;
      }
      final separator = key.indexOf('|');
      if (separator <= 0) {
        continue;
      }
      final habitName = key.substring(0, separator);
      final parsedDate = DateTime.tryParse(key.substring(separator + 1));
      if (parsedDate == null) {
        continue;
      }
      final day = DateTime(parsedDate.year, parsedDate.month, parsedDate.day);
      final habit = habitBox.get(habitName);
      logsByHabit.putIfAbsent(
        habitName,
        () => <DateTime, HabitDayLog>{},
      )[day] = _readLog(
        key,
        date: day,
        fallbackTarget: habit?.completionTarget ?? 1,
      );
    }

    final habits = habitBox.toMap().cast<String, Habit>();
    final analytics = <HabitAnalytics>[
      for (final entry in habits.entries)
        if (entry.value.isActive)
          buildHabitAnalytics(
            habitName: entry.key,
            habit: entry.value,
            logs: logsByHabit[entry.key] ?? const <DateTime, HabitDayLog>{},
            range: range,
          ),
    ]..sort((a, b) => b.consistencyScore.compareTo(a.consistencyScore));

    return analytics;
  }

  Future<void> _initializeHabitData() async {
    await _migrateHabitIds();
    await _migrateLegacyHabitLogs();
    await _refreshForToday();
  }

  Future<void> _migrateHabitIds() async {
    final usedIds = <String>{};
    final validId = RegExp(r'^[a-f0-9]{32}$');
    for (final key in habitBox.keys.toList()) {
      final habit = habitBox.get(key);
      if (habit == null) {
        continue;
      }
      if (!validId.hasMatch(habit.habitId) || !usedIds.add(habit.habitId)) {
        habit.habitId = Habit.generateHabitId();
        while (!usedIds.add(habit.habitId)) {
          habit.habitId = Habit.generateHabitId();
        }
        await habit.save();
      }
    }
  }

  Future<void> _migrateLegacyHabitLogs() async {
    for (final key in logBox.keys.whereType<String>().toList()) {
      final separator = key.lastIndexOf('|');
      if (separator <= 0) {
        continue;
      }
      final parsedDate = DateTime.tryParse(key.substring(separator + 1));
      if (parsedDate == null) {
        continue;
      }
      final date = DateTime(parsedDate.year, parsedDate.month, parsedDate.day);
      final value = logBox.get(key);
      if (value is bool) {
        await _writeLog(
          key,
          HabitDayLog(date: date, count: value ? 1 : 0, target: 1),
        );
      } else {
        _readLog(key, date: date, fallbackTarget: 1);
      }
    }
  }

  Future<void> _refreshForToday() async {
    final today = _today();
    for (final key in habitBox.keys) {
      final habitName = key.toString();
      final habit = habitBox.get(key);
      if (habit == null || habit.archived) {
        continue;
      }

      final logKey = _logKey(habitName, today);
      final scheduledToday = habit.isScheduledOn(today);
      var changed = false;
      if (scheduledToday && !logBox.containsKey(logKey)) {
        final completedToday =
            habit.isDone &&
            habit.lastUpdated.year == today.year &&
            habit.lastUpdated.month == today.month &&
            habit.lastUpdated.day == today.day;
        await _writeLog(
          logKey,
          HabitDayLog(
            date: today,
            count: completedToday ? 1 : 0,
            target: completedToday ? 1 : habit.completionTarget,
          ),
        );
        changed = true;
      }
      final isDone =
          scheduledToday &&
          _readLog(
            logKey,
            date: today,
            fallbackTarget: habit.completionTarget,
          ).isComplete;
      if (habit.isDone != isDone) {
        habit.isDone = isDone;
        changed = true;
      }
      if (habit.lastUpdated.isBefore(today)) {
        habit.lastUpdated = today;
        changed = true;
      }

      final streak = _currentStreakFor(habit, habitName, today);
      if (streak != habit.currentStreak) {
        habit.currentStreak = streak;
        changed = true;
      }
      if (habit.currentStreak > habit.highestStreak) {
        habit.highestStreak = habit.currentStreak;
        changed = true;
      }

      if (changed) {
        await habit.save();
      }
    }
  }

  Future<void> _applyCompletion(
    String habitName,
    DateTime date, {
    required bool completed,
    int? count,
  }) async {
    final habit = habitBox.get(habitName);
    if (habit == null || habit.archived) {
      return;
    }

    final today = _today();
    final day = DateTime(date.year, date.month, date.day);
    if (day.isAfter(today)) {
      return;
    }
    if (day.isBefore(today.subtract(const Duration(days: 365)))) {
      return;
    }
    if (!habit.isScheduledOn(day)) {
      return;
    }

    final logKey = _logKey(habitName, day);
    final previous = _readLog(
      logKey,
      date: day,
      fallbackTarget: habit.completionTarget,
    );
    final nextCount = count == null
        ? (completed ? previous.target : 0)
        : count.clamp(0, previous.target).toInt();
    final updated = previous.copyWith(count: nextCount);
    if (updated.count == previous.count && logBox.containsKey(logKey)) {
      return;
    }
    if (day.isAtSameMomentAs(today)) {
      _preLongPressCounts.remove(habitName);
    }

    await _saveDayCount(habitName, habit, previous: previous, updated: updated);
  }

  Future<void> _incrementToday(String habitName, Habit habit) async {
    await _incrementOnDate(habitName, habit, _today());
  }

  Future<void> _incrementOnDate(
    String habitName,
    Habit habit,
    DateTime date, {
    String? actionId,
    int? fallbackTarget,
  }) async {
    final day = DateTime(date.year, date.month, date.day);
    final logKey = _logKey(habitName, day);
    final current = logBox.containsKey(logKey)
        ? _readLog(logKey, date: day, fallbackTarget: habit.completionTarget)
        : HabitDayLog(
            date: day,
            count: 0,
            target: fallbackTarget ?? habit.completionTarget,
          );
    if (actionId != null && current.processedActionIds.contains(actionId)) {
      await _reconcileHeatmapDate(day);
      return;
    }
    if (actionId != null && current.count >= current.target) {
      return;
    }
    final nextCount = current.count < current.target
        ? current.count + 1
        : current.count;
    final processedActionIds = {...current.processedActionIds};
    if (actionId != null) {
      processedActionIds.add(actionId);
    }
    if (nextCount == current.count &&
        processedActionIds.length == current.processedActionIds.length) {
      return;
    }
    if (day.isAtSameMomentAs(_today()) && nextCount != current.count) {
      _preLongPressCounts.remove(habitName);
    }
    await _saveDayCount(
      habitName,
      habit,
      previous: current,
      updated: current.copyWith(
        count: nextCount,
        processedActionIds: processedActionIds,
      ),
    );
  }

  Future<void> _applyWidgetCompletion(String habitId, String actionId) async {
    Habit? habit;
    String? habitName;
    for (final entry in habitBox.toMap().entries) {
      if (entry.value.habitId == habitId) {
        habitName = entry.key.toString();
        habit = entry.value;
        break;
      }
    }
    if (habit == null || habitName == null || habit.archived) {
      return;
    }
    final today = _today();
    if (!habit.isScheduledOn(today)) {
      return;
    }
    await _incrementOnDate(habitName, habit, today, actionId: actionId);
  }

  Future<void> _applyReminderCompletion(ReminderAction action) async {
    Habit? habit;
    String? habitName;
    for (final entry in habitBox.toMap().entries) {
      if (entry.value.habitId == action.habitId) {
        habitName = entry.key.toString();
        habit = entry.value;
        break;
      }
    }
    if (habit == null || habitName == null || habit.archived) {
      return;
    }
    final reminderIsCurrent = habit.effectiveReminders.any(
      (reminder) =>
          reminder.notificationIdBase == action.reminderIdBase &&
          reminder.timeMinutes == action.timeMinutes,
    );
    if (!reminderIsCurrent || !habit.scheduledDays.contains(action.weekday)) {
      return;
    }

    final today = _today();
    final day = DateTime(
      action.occurrenceDate.year,
      action.occurrenceDate.month,
      action.occurrenceDate.day,
    );
    if (day.isAfter(today) || day.weekday != action.weekday) {
      return;
    }
    await _incrementOnDate(
      habitName,
      habit,
      day,
      actionId: action.actionId,
      fallbackTarget: action.target,
    );
  }

  Future<void> _reconcileHeatmapDate(DateTime date) async {
    var completedHabits = 0;
    for (final key in habitBox.keys) {
      final habitName = key.toString();
      final logKey = _logKey(habitName, date);
      if (!logBox.containsKey(logKey)) {
        continue;
      }
      if (_readLog(logKey, date: date, fallbackTarget: 1).count > 0) {
        completedHabits++;
      }
    }

    final dateKey = _dateKey(date);
    if (completedHabits == 0) {
      await heatmapBox.delete(dateKey);
    } else {
      await heatmapBox.put(dateKey, completedHabits);
    }
  }

  Future<void> _serializeCompletion(Future<void> Function() operation) {
    final result = _completionQueue.then((_) => operation());
    _completionQueue = result.then<void>(
      (_) {},
      onError: (Object error, StackTrace stackTrace) {},
    );
    return result;
  }

  Future<void> _completeToday(String habitName, Habit habit) async {
    final today = _today();
    final logKey = _logKey(habitName, today);
    final current = _readLog(
      logKey,
      date: today,
      fallbackTarget: habit.completionTarget,
    );
    if (current.count >= current.target) {
      return;
    }
    _preLongPressCounts[habitName] = current.count;
    await _saveDayCount(
      habitName,
      habit,
      previous: current,
      updated: current.copyWith(count: current.target),
    );
  }

  Future<void> _decrementToday(String habitName, Habit habit) async {
    final today = _today();
    final logKey = _logKey(habitName, today);
    final current = _readLog(
      logKey,
      date: today,
      fallbackTarget: habit.completionTarget,
    );
    if (current.count == 0) {
      return;
    }
    final restoredCount =
        _preLongPressCounts.remove(habitName) ?? current.count - 1;
    await _saveDayCount(
      habitName,
      habit,
      previous: current,
      updated: current.copyWith(count: restoredCount),
    );
  }

  Future<void> _saveDayCount(
    String habitName,
    Habit habit, {
    required HabitDayLog previous,
    required HabitDayLog updated,
  }) async {
    final logKey = _logKey(habitName, updated.date);
    await _writeLog(logKey, updated);
    if (previous.count == 0 && updated.count > 0) {
      await _adjustHeatmapCount(updated.date, 1);
    } else if (previous.count > 0 && updated.count == 0) {
      await _adjustHeatmapCount(updated.date, -1);
    }

    final today = _today();
    final isToday = updated.date.isAtSameMomentAs(today);
    habit.currentStreak = _currentStreakFor(habit, habitName, today);
    if (habit.currentStreak > habit.highestStreak) {
      habit.highestStreak = habit.currentStreak;
    }
    if (isToday) {
      habit.isDone = updated.isComplete;
    }
    habit.lastUpdated = today;
    habit.lastStreakUpdate = today;
    await habit.save();
    add(GetHabit()); // Reload all data and update UI
    add(GetHabitLog(habitName)); // Reload this habit log for the detail view
  }

  Future<void> _resyncAllReminders() async {
    try {
      await _dataReady;
      final usedBases = <int>{};
      for (final habit in habitBox.values) {
        final reminders = _assignReminderBases(
          _storedReminders(habit),
          usedBases,
        );
        final needsMigration =
            habit.reminders.length != reminders.length ||
            reminders.asMap().entries.any(
              (entry) =>
                  habit.reminders.isEmpty ||
                  habit.reminders[entry.key].notificationIdBase !=
                      entry.value.notificationIdBase,
            );
        if (needsMigration) {
          _storeReminders(habit, reminders);
          await habit.save();
        }
      }
      await reminderScheduler.resyncAll(_loadSnapshot().habits);
    } catch (error, stackTrace) {
      debugPrint('Reminder resync failed: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  Future<void> replaceWithBackup(LocalBackupData backup) async {
    await _dataReady;
    final oldHabits = Map<dynamic, dynamic>.from(habitBox.toMap());
    final oldHeatmap = Map<dynamic, dynamic>.from(heatmapBox.toMap());
    final oldLogs = Map<dynamic, dynamic>.from(logBox.toMap());
    final oldSettings = Map<dynamic, dynamic>.from(settingsBox.toMap());
    final oldIsLight = LocalStorageRepository.getTheme();
    final importedHabits = <String, Habit>{};
    final usedReminderBases = <int>{};
    for (final entry in backup.habits.entries) {
      final habit = _copyHabit(entry.value);
      _storeReminders(
        habit,
        _assignReminderBases(_storedReminders(habit), usedReminderBases),
      );
      importedHabits[entry.key] = habit;
    }

    try {
      for (final entry in oldHabits.entries) {
        await reminderScheduler.cancelHabit(
          entry.key as String,
          entry.value as Habit,
        );
      }
    } catch (error) {
      try {
        await reminderScheduler.resyncAll(oldHabits.cast<String, Habit>());
      } catch (restoreError) {
        throw StateError(
          'Could not stop existing reminders ($error), and restoring them '
          'also failed ($restoreError).',
        );
      }
      throw StateError('Could not prepare reminders for import: $error');
    }

    try {
      await habitBox.clear();
      await heatmapBox.clear();
      await logBox.clear();
      await settingsBox.clear();
      if (importedHabits.isNotEmpty) {
        await habitBox.putAll(importedHabits);
      }
      if (backup.heatmap.isNotEmpty) {
        await heatmapBox.putAll(backup.heatmap);
      }
      if (backup.habitLogs.isNotEmpty) {
        await logBox.putAll({
          for (final entry in backup.habitLogs.entries)
            entry.key: entry.value.toStorage(),
        });
      }
      if (backup.settings.isNotEmpty) {
        await settingsBox.putAll(backup.settings);
      }
      if (!await LocalStorageRepository.setTheme(backup.isLight)) {
        throw StateError('Could not save the imported theme preference.');
      }
      await reminderScheduler.resyncAll(importedHabits);
      add(GetHabit());
    } catch (error) {
      try {
        await _restoreBackupSnapshot(
          habits: oldHabits,
          heatmap: oldHeatmap,
          logs: oldLogs,
          settings: oldSettings,
          isLight: oldIsLight,
        );
        await reminderScheduler.resyncAll(oldHabits.cast<String, Habit>());
      } catch (restoreError) {
        throw StateError(
          'Import failed ($error), and restoring the previous data also '
          'failed ($restoreError).',
        );
      }
      throw StateError(
        'Import failed; your previous data was restored: $error',
      );
    }
  }

  Future<void> _restoreBackupSnapshot({
    required Map<dynamic, dynamic> habits,
    required Map<dynamic, dynamic> heatmap,
    required Map<dynamic, dynamic> logs,
    required Map<dynamic, dynamic> settings,
    required bool isLight,
  }) async {
    await habitBox.clear();
    await heatmapBox.clear();
    await logBox.clear();
    await settingsBox.clear();
    if (habits.isNotEmpty) {
      await habitBox.putAll(habits.cast<String, Habit>());
    }
    if (heatmap.isNotEmpty) {
      await heatmapBox.putAll(heatmap.cast<String, int>());
    }
    if (logs.isNotEmpty) {
      await logBox.putAll(logs);
    }
    if (settings.isNotEmpty) {
      await settingsBox.putAll(settings);
    }
    if (!await LocalStorageRepository.setTheme(isLight)) {
      throw StateError('Could not restore the previous theme preference.');
    }
  }

  Future<String?> _validateReminderCapacity(
    Habit habit, {
    Habit? replacingHabit,
  }) async {
    try {
      await reminderScheduler.validateCapacity(
        habit,
        replacingHabit: replacingHabit,
      );
      return null;
    } on ReminderCapacityException catch (error) {
      return error.message;
    } catch (error) {
      return 'Could not verify reminder availability: $error';
    }
  }

  Future<String?> _syncReminder(
    String habitName,
    Habit habit, {
    Habit? replacingHabit,
  }) async {
    try {
      await reminderScheduler.syncHabit(
        habitName,
        habit,
        replacingHabit: replacingHabit,
      );
      return null;
    } on ReminderCapacityException catch (error) {
      return error.message;
    } catch (error) {
      return 'Could not schedule notifications: $error';
    }
  }

  Future<String?> _cancelReminder(String habitName, Habit habit) async {
    try {
      await reminderScheduler.cancelHabit(habitName, habit);
      return null;
    } catch (error) {
      return 'Could not cancel scheduled notifications: $error';
    }
  }

  Future<void> _deleteHabitHistory(String habitName) async {
    final prefix = '$habitName|';
    final keys = logBox.keys
        .whereType<String>()
        .where((key) => key.startsWith(prefix))
        .toList();
    for (final key in keys) {
      final date = DateTime.tryParse(key.substring(prefix.length));
      if (date != null &&
          _readLog(key, date: date, fallbackTarget: 1).count > 0) {
        await _adjustHeatmapCount(date, -1);
      }
      await logBox.delete(key);
    }
  }

  void _emitNotice(Emitter<HabitState> emit, String message) {
    final snapshot = _loadSnapshot();
    emit(
      HabitNotice(
        habits: snapshot.habits,
        heatmapEntries: snapshot.heatmapEntries,
        todayLogs: snapshot.todayLogs,
        message: message,
      ),
    );
  }

  bool _isValidReminderTime(int minutes) => minutes >= 0 && minutes <= 1439;

  List<HabitReminder> _storedReminders(Habit habit) {
    return habit.effectiveReminders
        .map(
          (reminder) => HabitReminder(
            timeMinutes: reminder.timeMinutes,
            notificationIdBase: reminder.notificationIdBase,
          ),
        )
        .toList();
  }

  void _storeReminders(Habit habit, List<HabitReminder> reminders) {
    habit.reminders = reminders
        .map(
          (reminder) => HabitReminder(
            timeMinutes: reminder.timeMinutes,
            notificationIdBase: reminder.notificationIdBase,
          ),
        )
        .toList();
    habit.reminderMinutes = habit.reminders.isEmpty
        ? null
        : habit.reminders.first.timeMinutes;
    habit.reminderIdBase = habit.reminders.isEmpty
        ? null
        : habit.reminders.first.notificationIdBase;
  }

  void _ensureStoredReminders(Habit habit, {required String excludingHabit}) {
    final reminders = _assignReminderBases(
      _storedReminders(habit),
      _usedReminderBases(excludingHabit: excludingHabit),
    );
    _storeReminders(habit, reminders);
  }

  List<HabitReminder> _assignReminderBases(
    List<HabitReminder> reminders,
    Set<int> usedBases,
  ) {
    return reminders.map((reminder) {
      var idBase = reminder.notificationIdBase;
      if (idBase == null || usedBases.contains(idBase)) {
        idBase = _newReminderIdBase(usedBases);
      } else {
        usedBases.add(idBase);
      }
      return HabitReminder(
        timeMinutes: reminder.timeMinutes,
        notificationIdBase: idBase,
      );
    }).toList();
  }

  Set<int> _usedReminderBases({String? excludingHabit}) {
    final usedBases = <int>{};
    for (final entry in habitBox.toMap().entries) {
      if (entry.key == excludingHabit) {
        continue;
      }
      final habit = entry.value;
      if (habit.reminderIdBase != null) {
        usedBases.add(habit.reminderIdBase!);
      }
      for (final reminder in habit.effectiveReminders) {
        if (reminder.notificationIdBase != null) {
          usedBases.add(reminder.notificationIdBase!);
        }
      }
    }
    return usedBases;
  }

  Habit _copyHabit(Habit habit) {
    return Habit(
      isDone: habit.isDone,
      lastUpdated: habit.lastUpdated,
      currentStreak: habit.currentStreak,
      highestStreak: habit.highestStreak,
      lastStreakUpdate: habit.lastStreakUpdate,
      scheduledDays: habit.scheduledDays,
      archived: habit.archived,
      archivedAt: habit.archivedAt,
      reminderMinutes: habit.reminderMinutes,
      reminderIdBase: habit.reminderIdBase,
      reminders: _storedReminders(habit),
      habitId: habit.habitId,
    );
  }

  Future<void> _renameHabitAndLogs(
    String oldName,
    String newName,
    Habit habit,
  ) async {
    final prefix = '$oldName|';
    final oldKeys = logBox.keys
        .whereType<String>()
        .where((key) => key.startsWith(prefix))
        .toList();
    await habitBox.put(newName, habit);
    for (final key in oldKeys) {
      final parsedDate = DateTime.tryParse(key.substring(prefix.length));
      if (parsedDate == null) {
        continue;
      }
      final date = DateTime(parsedDate.year, parsedDate.month, parsedDate.day);
      await _writeLog(
        _logKey(newName, date),
        _readLog(key, date: date, fallbackTarget: habit.completionTarget),
      );
    }
    for (final key in oldKeys) {
      await logBox.delete(key);
    }
    await habitBox.delete(oldName);
  }

  Future<void> _adjustHeatmapCount(DateTime date, int delta) async {
    final dateKey = _dateKey(date);
    final current = heatmapBox.get(dateKey) ?? 0;
    final next = current + delta;
    if (next <= 0) {
      await heatmapBox.delete(dateKey);
    } else {
      await heatmapBox.put(dateKey, next);
    }
  }

  ({
    Map<String, Habit> habits,
    List<ContributionEntry> heatmapEntries,
    Map<String, HabitDayLog> todayLogs,
  })
  _loadSnapshot() {
    final habits = habitBox.toMap().cast<String, Habit>();
    final today = _today();
    final todayLogs = <String, HabitDayLog>{
      for (final entry in habits.entries)
        entry.key: _readLog(
          _logKey(entry.key, today),
          date: today,
          fallbackTarget: entry.value.completionTarget,
        ),
    };
    final heatmapEntries = heatmapBox.toMap().entries.map((entry) {
      // Keys are stored as strings 'yyyy-MM-dd', parse them back to DateTime
      return ContributionEntry(DateTime.parse(entry.key), entry.value);
    }).toList();
    return (
      habits: habits,
      heatmapEntries: heatmapEntries,
      todayLogs: todayLogs,
    );
  }

  DateTime _today() {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }

  int _newReminderIdBase(Set<int> usedBases) {
    // Leave room for seven weekday slots while keeping IDs in the 32-bit range.
    var idBase = _random.nextInt(0x0FFFFFFF) * 8;
    while (usedBases.contains(idBase)) {
      idBase = _random.nextInt(0x0FFFFFFF) * 8;
    }
    usedBases.add(idBase);
    return idBase;
  }

  String _dateKey(DateTime date) {
    return '${date.year}-${date.month.toString().padLeft(2, '0')}-'
        '${date.day.toString().padLeft(2, '0')}';
  }

  String _logKey(String habitName, DateTime date) {
    return '$habitName|${_dateKey(date)}';
  }

  HabitDayLog _readLog(
    String key, {
    required DateTime date,
    required int fallbackTarget,
  }) {
    final value = logBox.get(key);
    if (value == null) {
      return HabitDayLog(date: date, count: 0, target: fallbackTarget);
    }
    return HabitDayLog.fromStorage(value, date: date);
  }

  Future<void> _writeLog(String key, HabitDayLog log) =>
      logBox.put(key, log.toStorage());

  int _currentStreakFor(Habit habit, String habitName, DateTime today) {
    final scheduled = habit.scheduledDays.toSet();
    if (scheduled.isEmpty) {
      return 0;
    }

    var cursor = _previousScheduledOnOrBefore(today, scheduled);
    if (cursor.isAtSameMomentAs(today) &&
        !_readLog(
          _logKey(habitName, today),
          date: today,
          fallbackTarget: habit.completionTarget,
        ).isComplete) {
      cursor = _previousScheduled(cursor, scheduled);
    }

    var streak = 0;
    while (_readLog(
      _logKey(habitName, cursor),
      date: cursor,
      fallbackTarget: habit.completionTarget,
    ).isComplete) {
      streak++;
      cursor = _previousScheduled(cursor, scheduled);
    }
    return streak;
  }

  DateTime _previousScheduledOnOrBefore(DateTime date, Set<int> scheduled) {
    var cursor = date;
    while (!scheduled.contains(cursor.weekday)) {
      cursor = cursor.subtract(const Duration(days: 1));
    }
    return cursor;
  }

  DateTime _previousScheduled(DateTime date, Set<int> scheduled) {
    var cursor = date.subtract(const Duration(days: 1));
    while (!scheduled.contains(cursor.weekday)) {
      cursor = cursor.subtract(const Duration(days: 1));
    }
    return cursor;
  }
}
