import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

import 'package:track/Models/habithive.dart';
import 'package:track/services/habit_reminder_scheduler.dart';

class NotificationService implements HabitReminderScheduler {
  NotificationService._();

  static final NotificationService instance = NotificationService._();

  static const String _channelId = 'habit_reminders';
  static const String _channelName = 'Habit reminders';
  static const String _channelDescription =
      'Reminders for the habits you scheduled.';

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  bool _initialized = false;
  bool _supported = false;
  bool _useExactAlarms = false;
  String? _pendingHabitName;

  bool get isSupported => _supported;

  static const int _iosPendingNotificationLimit = 64;

  Future<void> initialize({
    required void Function(String habitName) onOpenHabit,
  }) async {
    if (_initialized) {
      return;
    }

    _supported =
        !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS);
    if (!_supported) {
      _initialized = true;
      return;
    }

    await _configureTimeZone();

    const android = AndroidInitializationSettings('ic_stat_flux');
    const darwin = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );
    const settings = InitializationSettings(android: android, iOS: darwin);

    await _plugin.initialize(
      settings: settings,
      onDidReceiveNotificationResponse: (response) {
        final habitName = response.payload;
        if (habitName != null && habitName.isNotEmpty) {
          onOpenHabit(habitName);
        }
      },
    );

    final androidPlugin = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    await androidPlugin?.createNotificationChannel(
      const AndroidNotificationChannel(
        _channelId,
        _channelName,
        description: _channelDescription,
        importance: Importance.high,
      ),
    );
    _useExactAlarms =
        await androidPlugin?.canScheduleExactNotifications() ?? false;

    final launchDetails = await _plugin.getNotificationAppLaunchDetails();
    final launchPayload = launchDetails?.notificationResponse?.payload;
    if (launchDetails?.didNotificationLaunchApp == true &&
        launchPayload != null &&
        launchPayload.isNotEmpty) {
      _pendingHabitName = launchPayload;
    }

    _initialized = true;
  }

  String? takePendingHabit() {
    final habitName = _pendingHabitName;
    _pendingHabitName = null;
    return habitName;
  }

  Future<bool> ensurePermissions() async {
    if (!_supported) {
      return false;
    }
    if (!_initialized) {
      return false;
    }

    try {
      if (defaultTargetPlatform == TargetPlatform.android) {
        final androidPlugin = _plugin
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >();
        final notifications =
            await androidPlugin?.requestNotificationsPermission() ?? true;
        final exact = await androidPlugin?.requestExactAlarmsPermission();
        _useExactAlarms =
            exact ??
            await androidPlugin?.canScheduleExactNotifications() ??
            false;
        return notifications;
      }

      final iosPlugin = _plugin
          .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin
          >();
      return await iosPlugin?.requestPermissions(
            alert: true,
            badge: false,
            sound: true,
          ) ??
          false;
    } catch (_) {
      // A permission failure must not stop the habit from being saved.
      return false;
    }
  }

  @override
  Future<void> validateCapacity(Habit habit, {Habit? replacingHabit}) async {
    if (!_initialized ||
        !_supported ||
        defaultTargetPlatform != TargetPlatform.iOS ||
        habit.archived) {
      return;
    }

    final pending = await _plugin.pendingNotificationRequests();
    final replacedIds = _notificationIds(replacingHabit ?? habit);
    final otherPendingCount = pending
        .where((request) => !replacedIds.contains(request.id))
        .length;
    final requestedCount =
        habit.scheduledDays.length * habit.effectiveReminders.length;
    if (otherPendingCount + requestedCount > _iosPendingNotificationLimit) {
      throw const ReminderCapacityException(
        'iOS allows up to 64 scheduled notifications. Remove reminders or '
        'select fewer habit days before adding this reminder.',
      );
    }
  }

  @override
  Future<void> syncHabit(
    String habitName,
    Habit habit, {
    Habit? replacingHabit,
  }) async {
    if (!_initialized || !_supported) {
      return;
    }

    if (!habit.archived && habit.effectiveReminders.isNotEmpty) {
      await validateCapacity(habit, replacingHabit: replacingHabit ?? habit);
    }
    await cancelHabit(habitName, replacingHabit ?? habit);

    if (habit.archived || habit.effectiveReminders.isEmpty) {
      return;
    }

    final details = _notificationDetails();
    final reminders = habit.effectiveReminders;

    for (var index = 0; index < reminders.length; index++) {
      final reminder = reminders[index];
      final idBase = reminder.notificationIdBase;
      if (idBase == null) {
        throw StateError('A saved reminder is missing its notification ID.');
      }
      final hour = reminder.timeMinutes ~/ 60;
      final minute = reminder.timeMinutes % 60;
      for (final weekday in habit.scheduledDays) {
        final scheduledDate = _nextInstanceOfWeekday(weekday, hour, minute);
        await _plugin.zonedSchedule(
          id: idBase + weekday - 1,
          title: 'Time for $habitName',
          body: reminders.length == 1
              ? 'A small step keeps your streak alive.'
              : 'Reminder ${index + 1} of ${reminders.length}.',
          scheduledDate: scheduledDate,
          notificationDetails: details,
          androidScheduleMode: _useExactAlarms
              ? AndroidScheduleMode.exactAllowWhileIdle
              : AndroidScheduleMode.inexactAllowWhileIdle,
          matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
          payload: habitName,
        );
      }
    }
  }

  @override
  Future<void> cancelHabit(String habitName, Habit habit) async {
    if (!_initialized || !_supported) {
      return;
    }
    for (final id in _notificationIds(habit)) {
      await _plugin.cancel(id: id);
    }
  }

  @override
  Future<void> resyncAll(Map<String, Habit> habits) async {
    if (!_initialized || !_supported) {
      return;
    }
    for (final entry in habits.entries) {
      await syncHabit(entry.key, entry.value, replacingHabit: entry.value);
    }
  }

  Set<int> _notificationIds(Habit habit) {
    final ids = <int>{};
    final bases = <int>{
      if (habit.reminderIdBase != null) habit.reminderIdBase!,
      for (final reminder in habit.effectiveReminders)
        if (reminder.notificationIdBase != null) reminder.notificationIdBase!,
    };
    for (final base in bases) {
      for (var offset = 0; offset < 7; offset++) {
        ids.add(base + offset);
      }
    }
    return ids;
  }

  Future<void> _configureTimeZone() async {
    tz.initializeTimeZones();
    try {
      final timeZone = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(timeZone.identifier));
    } catch (_) {
      // Keep the package default if the platform cannot report a timezone.
    }
  }

  tz.TZDateTime _nextInstanceOfWeekday(int weekday, int hour, int minute) {
    final now = tz.TZDateTime.now(tz.local);
    final daysAhead = (weekday - now.weekday) % 7;
    var scheduled = tz.TZDateTime(
      tz.local,
      now.year,
      now.month,
      now.day + daysAhead,
      hour,
      minute,
    );
    if (!scheduled.isAfter(now)) {
      scheduled = tz.TZDateTime(
        tz.local,
        now.year,
        now.month,
        now.day + daysAhead + 7,
        hour,
        minute,
      );
    }
    return scheduled;
  }

  NotificationDetails _notificationDetails() {
    return const NotificationDetails(
      android: AndroidNotificationDetails(
        _channelId,
        _channelName,
        channelDescription: _channelDescription,
        importance: Importance.high,
        priority: Priority.high,
        category: AndroidNotificationCategory.reminder,
        icon: 'ic_stat_flux',
      ),
      iOS: DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: false,
        presentSound: true,
      ),
    );
  }
}
