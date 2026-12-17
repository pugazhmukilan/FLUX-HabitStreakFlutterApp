import 'dart:math';

import 'package:hive/hive.dart';

part 'habithive.g.dart'; // This file will be generated

@HiveType(typeId: 1)
class HabitReminder {
  @HiveField(0)
  int timeMinutes;

  @HiveField(1)
  int? notificationIdBase;

  HabitReminder({required this.timeMinutes, this.notificationIdBase});

  HabitReminder copyWith({int? timeMinutes, int? notificationIdBase}) {
    return HabitReminder(
      timeMinutes: timeMinutes ?? this.timeMinutes,
      notificationIdBase: notificationIdBase ?? this.notificationIdBase,
    );
  }
}

@HiveType(typeId: 0) // Unique ID for this class
class Habit extends HiveObject {
  @HiveField(0)
  late bool isDone;

  @HiveField(1)
  late DateTime lastUpdated;

  @HiveField(2)
  late int currentStreak;

  @HiveField(3)
  late int highestStreak;

  @HiveField(4)
  late DateTime lastStreakUpdate;

  @HiveField(5)
  late List<int> scheduledDays;

  @HiveField(6, defaultValue: false)
  bool archived;

  @HiveField(7)
  DateTime? archivedAt;

  @HiveField(8)
  int? reminderMinutes;

  @HiveField(9)
  int? reminderIdBase;

  @HiveField(10, defaultValue: <HabitReminder>[])
  List<HabitReminder> reminders;

  @HiveField(11)
  String habitId;

  static const List<int> everyDay = [1, 2, 3, 4, 5, 6, 7];

  static const List<String> weekdayLabels = [
    'Mon',
    'Tue',
    'Wed',
    'Thu',
    'Fri',
    'Sat',
    'Sun',
  ];

  Habit({
    required this.isDone,
    required this.lastUpdated,
    this.currentStreak = 0,
    this.highestStreak = 0,
    required this.lastStreakUpdate,
    List<int>? scheduledDays,
    this.archived = false,
    this.archivedAt,
    this.reminderMinutes,
    this.reminderIdBase,
    List<HabitReminder>? reminders,
    String? habitId,
  }) : scheduledDays = normalizeScheduledDays(scheduledDays),
       reminders = List<HabitReminder>.of(reminders ?? const []),
       habitId = habitId ?? generateHabitId();

  static String generateHabitId() {
    final random = Random.secure();
    return List<String>.generate(
      16,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
  }

  static List<int> normalizeScheduledDays(List<int>? days) {
    return List<int>.unmodifiable(
      (days == null || days.isEmpty)
          ? everyDay
          : (days.toSet().toList()..sort()),
    );
  }

  bool isScheduledOn(DateTime date) => scheduledDays.contains(date.weekday);

  bool get isActive => !archived;

  List<HabitReminder> get effectiveReminders {
    if (reminders.isNotEmpty) {
      return reminders;
    }
    final legacyMinutes = reminderMinutes;
    if (legacyMinutes == null) {
      return const [];
    }
    return [
      HabitReminder(
        timeMinutes: legacyMinutes,
        notificationIdBase: reminderIdBase,
      ),
    ];
  }

  bool get hasReminder => effectiveReminders.isNotEmpty;

  int get completionTarget =>
      effectiveReminders.length > 1 ? effectiveReminders.length : 1;

  int? get reminderHour => effectiveReminders.isEmpty
      ? null
      : effectiveReminders.first.timeMinutes ~/ 60;

  int? get reminderMinute => effectiveReminders.isEmpty
      ? null
      : effectiveReminders.first.timeMinutes % 60;

  String get scheduleLabel {
    if (scheduledDays.length == everyDay.length) {
      return 'Every day';
    }
    return scheduledDays
        .map((weekday) => weekdayLabels[weekday - 1])
        .join(', ');
  }

  void setisdonetotrue() {
    isDone = true;
  }

  void setisdonetofalse() {
    isDone = false;
  }

  void updatedate() {
    final now = DateTime.now();
    lastUpdated = DateTime(now.year, now.month, now.day);
  }
}

class HabitDayLog {
  HabitDayLog({
    required DateTime date,
    required this.count,
    required this.target,
    Set<String> processedActionIds = const {},
  }) : date = DateTime(date.year, date.month, date.day),
       processedActionIds = Set.unmodifiable(processedActionIds);

  final DateTime date;
  final int count;
  final int target;
  final Set<String> processedActionIds;

  bool get isComplete => count >= target;

  HabitDayLog copyWith({
    int? count,
    int? target,
    Set<String>? processedActionIds,
  }) {
    final nextTarget = target ?? this.target;
    final nextCount = count ?? this.count;
    return HabitDayLog(
      date: date,
      count: nextCount.clamp(0, nextTarget).toInt(),
      target: nextTarget,
      processedActionIds: processedActionIds ?? this.processedActionIds,
    );
  }

  Map<String, Object> toStorage() => {
    'date': _dateKey(date),
    'count': count,
    'target': target,
    if (processedActionIds.isNotEmpty)
      'processedActionIds': processedActionIds.toList()..sort(),
  };

  static HabitDayLog fromStorage(Object? value, {required DateTime date}) {
    if (value is bool) {
      return HabitDayLog(date: date, count: value ? 1 : 0, target: 1);
    }
    if (value is! Map) {
      throw const FormatException('Habit log record is invalid.');
    }
    final recordDate = value['date'];
    final count = value['count'];
    final target = value['target'];
    final rawProcessedActions = value['processedActionIds'];
    final processedActionIds = <String>{};
    if (rawProcessedActions != null) {
      if (rawProcessedActions is! List ||
          rawProcessedActions.length > 100 ||
          rawProcessedActions.any(
            (actionId) => actionId is! String || actionId.length > 128,
          )) {
        throw const FormatException('Habit log record is invalid.');
      }
      processedActionIds.addAll(rawProcessedActions.cast<String>());
      if (processedActionIds.length != rawProcessedActions.length) {
        throw const FormatException('Habit log record is invalid.');
      }
    }
    if (recordDate != _dateKey(date) ||
        count is! int ||
        target is! int ||
        target < 1 ||
        count < 0 ||
        count > target) {
      throw const FormatException('Habit log record is invalid.');
    }
    return HabitDayLog(
      date: date,
      count: count,
      target: target,
      processedActionIds: processedActionIds,
    );
  }

  static String _dateKey(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';
}
