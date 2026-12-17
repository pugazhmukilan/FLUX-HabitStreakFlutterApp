part of 'habit_bloc.dart';

@immutable
sealed class HabitState {}

final class HabitInitial extends HabitState {}

final class HabitChanged extends HabitState {
  final Map<String, Habit> habits;

  HabitChanged(this.habits);
}

final class updateheatmap extends HabitState {
  final List<ContributionEntry> dataset;

  updateheatmap(this.dataset);
}

class HabitLoaded extends HabitState {
  final Map<String, Habit> habits;
  final List<ContributionEntry> heatmapEntries;
  final Map<String, HabitDayLog> todayLogs;

  HabitLoaded({
    required this.habits,
    required this.heatmapEntries,
    this.todayLogs = const {},
  });
}

final class HabitLogLoaded extends HabitLoaded {
  final String habitName;
  final List<ContributionEntry> entries;
  final List<HabitDayLog> dayLogs;

  HabitLogLoaded({
    required super.habits,
    required super.heatmapEntries,
    required this.habitName,
    required this.entries,
    required this.dayLogs,
    required super.todayLogs,
  });
}

final class HabitNotice extends HabitLoaded {
  final String message;

  HabitNotice({
    required super.habits,
    required super.heatmapEntries,
    required super.todayLogs,
    required this.message,
  });
}

final class ArchivedHabitConflict extends HabitLoaded {
  final String habitName;
  final List<int> scheduledDays;
  final int? reminderMinutes;

  ArchivedHabitConflict({
    required super.habits,
    required super.heatmapEntries,
    required super.todayLogs,
    required this.habitName,
    required this.scheduledDays,
    required this.reminderMinutes,
  });
}

final class AnalyticsLoaded extends HabitState {
  final AnalyticsRange range;
  final List<HabitAnalytics> habits;

  AnalyticsLoaded({required this.range, required this.habits});
}
