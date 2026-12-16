import 'package:track/Models/habithive.dart';

class ReminderCapacityException implements Exception {
  const ReminderCapacityException(this.message);

  final String message;

  @override
  String toString() => message;
}

abstract class HabitReminderScheduler {
  Future<void> validateCapacity(Habit habit, {Habit? replacingHabit});

  Future<void> syncHabit(
    String habitName,
    Habit habit, {
    Habit? replacingHabit,
  });

  Future<void> cancelHabit(String habitName, Habit habit);

  Future<void> resyncAll(Map<String, Habit> habits);
}

class NoopReminderScheduler implements HabitReminderScheduler {
  const NoopReminderScheduler();

  @override
  Future<void> validateCapacity(Habit habit, {Habit? replacingHabit}) async {}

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
