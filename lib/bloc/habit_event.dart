part of 'habit_bloc.dart';

@immutable
sealed class HabitEvent {}

enum ArchivedHabitResolution { restore, startFresh }

final class AddHabit extends HabitEvent {
  final String habitName;
  final List<int> scheduledDays;
  final int? reminderMinutes;
  final ArchivedHabitResolution? archivedHabitResolution;

  AddHabit(
    this.habitName, {
    List<int>? scheduledDays,
    this.reminderMinutes,
    this.archivedHabitResolution,
  }) : scheduledDays = scheduledDays ?? Habit.everyDay;
}

final class GetHabit extends HabitEvent {}

final class ArchiveHabit extends HabitEvent {
  final String habitName;

  ArchiveHabit(this.habitName);
}

final class UnarchiveHabit extends HabitEvent {
  final String habitName;

  UnarchiveHabit(this.habitName);
}

final class SetHabitReminder extends HabitEvent {
  final String habitName;
  final int? reminderMinutes;

  SetHabitReminder(this.habitName, this.reminderMinutes);
}

final class UpdateHabit extends HabitEvent {
  final String currentName;
  final String name;
  final List<int> scheduledDays;
  final List<HabitReminder> reminders;

  UpdateHabit({
    required this.currentName,
    required this.name,
    required this.scheduledDays,
    required this.reminders,
  });
}

final class SetHabitCompletion extends HabitEvent {
  final String habitName;
  final DateTime date;
  final bool completed;

  SetHabitCompletion(
    this.habitName, {
    required this.date,
    required this.completed,
  });
}

final class ToggleHabit extends HabitEvent {
  final String habitName;

  ToggleHabit(this.habitName);
}

final class UnmarkHabit extends HabitEvent {
  final String habitName;

  UnmarkHabit(this.habitName);
}

final class GetHabitLog extends HabitEvent {
  final String habitName;

  GetHabitLog(this.habitName);
}

final class GetAnalytics extends HabitEvent {
  final AnalyticsRange range;

  GetAnalytics(this.range);
}
