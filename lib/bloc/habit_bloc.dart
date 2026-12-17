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

  HabitBloc({HabitReminderScheduler? scheduler})
    : reminderScheduler = scheduler ?? NotificationService.instance,
      super(HabitInitial()) {
    // Run the daily refresh check when the BLoC is created
    _refreshthehabits();
    unawaited(_resyncAllReminders());

    on<GetHabit>((event, emit) {
      // Load all data from Hive and emit the loaded state
      final snapshot = _loadSnapshot();
      emit(
        HabitLoaded(
          habits: snapshot.habits,
          heatmapEntries: snapshot.heatmapEntries,
        ),
      );
    });

    on<GetHabitLog>((event, emit) {
      final prefix = '${event.habitName}|';
      final entries = <ContributionEntry>[];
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
        final completed = logBox.get(keyString) ?? false;
        entries.add(
          ContributionEntry(
            DateTime(entryDate.year, entryDate.month, entryDate.day),
            completed ? 1 : 0,
          ),
        );
      }
      entries.sort((a, b) => a.date.compareTo(b.date));
      final snapshot = _loadSnapshot();
      emit(
        HabitLogLoaded(
          habits: snapshot.habits,
          heatmapEntries: snapshot.heatmapEntries,
          habitName: event.habitName,
          entries: entries,
        ),
      );
    });

    on<GetAnalytics>((event, emit) {
      emit(
        AnalyticsLoaded(
          range: event.range,
          habits: computeAnalytics(event.range),
        ),
      );
    });

    on<AddHabit>((event, emit) async {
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
          if (updated.isDone && updated.lastUpdated.isBefore(today)) {
            updated.isDone = false;
          }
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
          await logBox.put(logKey, false);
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
      if (habit.isDone && habit.lastUpdated.isBefore(today)) {
        habit.isDone = false;
      }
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
      updated.currentStreak = _currentStreakFor(
        updated,
        event.currentName,
        _today(),
      );
      if (updated.currentStreak > updated.highestStreak) {
        updated.highestStreak = updated.currentStreak;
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

    on<ToggleHabit>((event, emit) async {
      final habit = habitBox.get(event.habitName);
      if (habit == null || habit.archived || habit.isDone) {
        return;
      }

      final today = _today();
      if (!habit.isScheduledOn(today)) {
        return;
      }

      await _applyCompletion(event.habitName, today, true);
    });

    on<UnmarkHabit>((event, emit) async {
      final habit = habitBox.get(event.habitName);
      if (habit == null || habit.archived || !habit.isDone) {
        return;
      }

      await _applyCompletion(event.habitName, _today(), false);
    });

    on<SetHabitCompletion>((event, emit) async {
      await _applyCompletion(event.habitName, event.date, event.completed);
    });
  }

  List<HabitAnalytics> computeAnalytics(AnalyticsRange range) {
    final logsByHabit = <String, Map<DateTime, bool>>{};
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
      logsByHabit.putIfAbsent(habitName, () => <DateTime, bool>{})[day] =
          (logBox.get(key) ?? false) == true;
    }

    final habits = habitBox.toMap().cast<String, Habit>();
    final analytics = <HabitAnalytics>[
      for (final entry in habits.entries)
        if (entry.value.isActive)
          buildHabitAnalytics(
            habitName: entry.key,
            habit: entry.value,
            logs: logsByHabit[entry.key] ?? const <DateTime, bool>{},
            range: range,
          ),
    ]..sort((a, b) => b.consistencyScore.compareTo(a.consistencyScore));

    return analytics;
  }

  void _refreshthehabits() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    for (final key in habitBox.keys) {
      final habit = habitBox.get(key);
      if (habit == null || habit.archived) {
        continue;
      }

      var changesMade = false;

      if (habit.isDone && habit.lastUpdated.isBefore(today)) {
        habit.setisdonetofalse();
        habit.updatedate();
        if (habit.isScheduledOn(today)) {
          final logKey = _logKey(key.toString(), today);
          if (!logBox.containsKey(logKey)) {
            logBox.put(logKey, false);
          }
        }
        changesMade = true;
      }

      final streak = _currentStreakFor(habit, key.toString(), today);
      if (streak != habit.currentStreak) {
        habit.currentStreak = streak;
        changesMade = true;
      }
      if (habit.currentStreak > habit.highestStreak) {
        habit.highestStreak = habit.currentStreak;
        changesMade = true;
      }

      if (changesMade) {
        habit.save();
      }
    }
  }

  Future<void> _applyCompletion(
    String habitName,
    DateTime date,
    bool completed,
  ) async {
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
    final wasCompleted = logBox.get(logKey) == true;
    final isToday = day.isAtSameMomentAs(today);
    final logChanged = wasCompleted != completed;
    if (!logChanged && (!isToday || habit.isDone == completed)) {
      return;
    }

    if (logChanged) {
      await logBox.put(logKey, completed);
      await _adjustHeatmapCount(day, completed ? 1 : -1);
    }

    habit.currentStreak = _currentStreakFor(habit, habitName, today);
    if (habit.currentStreak > habit.highestStreak) {
      habit.highestStreak = habit.currentStreak;
    }
    if (isToday) {
      habit.isDone = completed;
    }
    habit.lastUpdated = today;
    habit.lastStreakUpdate = today;
    await habit.save();
    add(GetHabit()); // Reload all data and update UI
    add(GetHabitLog(habitName)); // Reload this habit log for the detail view
  }

  Future<void> _resyncAllReminders() async {
    try {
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
        await logBox.putAll(backup.habitLogs);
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
      if (logBox.get(key) == true) {
        final date = DateTime.tryParse(key.substring(prefix.length));
        if (date != null) {
          await _adjustHeatmapCount(date, -1);
        }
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
      await logBox.put(
        '$newName|${key.substring(prefix.length)}',
        logBox.get(key),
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

  ({Map<String, Habit> habits, List<ContributionEntry> heatmapEntries})
  _loadSnapshot() {
    final habits = habitBox.toMap().cast<String, Habit>();
    final heatmapEntries = heatmapBox.toMap().entries.map((entry) {
      // Keys are stored as strings 'yyyy-MM-dd', parse them back to DateTime
      return ContributionEntry(DateTime.parse(entry.key), entry.value);
    }).toList();
    return (habits: habits, heatmapEntries: heatmapEntries);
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

  int _currentStreakFor(Habit habit, String habitName, DateTime today) {
    final scheduled = habit.scheduledDays.toSet();
    if (scheduled.isEmpty) {
      return 0;
    }

    var cursor = _previousScheduledOnOrBefore(today, scheduled);
    if (cursor.isAtSameMomentAs(today) &&
        logBox.get(_logKey(habitName, today)) != true) {
      cursor = _previousScheduled(cursor, scheduled);
    }

    var streak = 0;
    while (logBox.get(_logKey(habitName, cursor)) == true) {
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
