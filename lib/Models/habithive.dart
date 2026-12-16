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
  }) : scheduledDays = normalizeScheduledDays(scheduledDays),
       reminders = List<HabitReminder>.of(reminders ?? const []);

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
