import 'dart:async';
import 'dart:convert';
import 'dart:isolate';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

import 'package:track/Models/habithive.dart';
import 'package:track/services/habit_reminder_scheduler.dart';
import 'package:track/services/pending_reminder_action_store.dart';
import 'package:track/services/reminder_action.dart';

class NotificationService implements HabitReminderScheduler {
  NotificationService._();

  static final NotificationService instance = NotificationService._();

  static const String _channelId = 'habit_reminders';
  static const String _channelName = 'Habit reminders';
  static const String _channelDescription =
      'Reminders for the habits you scheduled.';
  static const String _darwinCategoryId = 'habit_reminder_actions_v1';
  static const String _pendingActionsPortName =
      'com.pugazh.flux.pendingReminderActions';
  static const MethodChannel _appSettingsChannel = MethodChannel(
    'com.pugazh.flux/app_settings',
  );

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  final PendingReminderActionStore _pendingActionStore =
      PendingReminderActionStore();

  bool _initialized = false;
  bool _supported = false;
  bool _useExactAlarms = false;
  Object? _initializationError;
  String? _pendingTapPayload;
  ReceivePort? _pendingActionsPort;
  Future<void> Function()? _onPendingActionsAvailable;

  bool get isSupported => _supported;

  static const int _iosPendingNotificationLimit = 64;

  Future<void> initialize({
    required void Function(String payload) onOpenHabit,
    required Future<void> Function() onPendingActionsAvailable,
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

    try {
      await _configureTimeZone();
      _onPendingActionsAvailable = onPendingActionsAvailable;
      _registerPendingActionsPort();

      const android = AndroidInitializationSettings('ic_stat_flux');
      final darwin = DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
        notificationCategories: [
          DarwinNotificationCategory(
            _darwinCategoryId,
            actions: [
              DarwinNotificationAction.plain(
                ReminderAction.markDoneActionId,
                'Mark as done',
              ),
            ],
          ),
        ],
      );
      final settings = InitializationSettings(android: android, iOS: darwin);

      await _plugin.initialize(
        settings: settings,
        onDidReceiveNotificationResponse: (response) async {
          if (response.actionId == ReminderAction.markDoneActionId) {
            await _queueReminderAction(response);
            return;
          }
          final payload = response.payload;
          if (payload != null && payload.isNotEmpty) {
            onOpenHabit(payload);
          }
        },
        onDidReceiveBackgroundNotificationResponse:
            reminderNotificationActionBackground,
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
      final launchResponse = launchDetails?.notificationResponse;
      final launchPayload = launchResponse?.payload;
      if (launchDetails?.didNotificationLaunchApp == true &&
          launchPayload != null &&
          launchPayload.isNotEmpty) {
        if (launchResponse?.actionId == ReminderAction.markDoneActionId) {
          await _queueReminderAction(launchResponse!);
        } else {
          _pendingTapPayload = launchPayload;
        }
      }

      _initializationError = null;
      _initialized = true;
    } catch (error) {
      _initializationError = error;
      rethrow;
    }
  }

  String? takePendingTapPayload() {
    final payload = _pendingTapPayload;
    _pendingTapPayload = null;
    return payload;
  }

  Future<bool> ensurePermissions() async {
    if (!_supported) {
      return false;
    }
    if (!_initialized) {
      if (_initializationError != null) {
        throw StateError(
          'Notifications failed to initialize: $_initializationError',
        );
      }
      return false;
    }

    if (defaultTargetPlatform == TargetPlatform.android) {
      final androidPlugin = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      if (androidPlugin == null) {
        return false;
      }
      var notificationsEnabled =
          await androidPlugin.areNotificationsEnabled() ?? false;
      if (!notificationsEnabled) {
        await androidPlugin.requestNotificationsPermission();
        notificationsEnabled =
            await androidPlugin.areNotificationsEnabled() ?? false;
      }
      if (!notificationsEnabled) {
        return false;
      }
      final exact = await androidPlugin.requestExactAlarmsPermission();
      _useExactAlarms =
          exact ?? await androidPlugin.canScheduleExactNotifications() ?? false;
      return notificationsEnabled;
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
  }

  Future<bool> openAppNotificationSettings() async {
    if (!_supported) {
      return false;
    }
    if (defaultTargetPlatform == TargetPlatform.android) {
      if (_initialized) {
        try {
          final androidPlugin = _plugin
              .resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin
              >();
          final opened = await androidPlugin?.openAppNotificationSettings();
          if (opened == true) {
            return true;
          }
        } catch (_) {
          // Fall through to the native intent fallback below.
        }
      }
      return await _appSettingsChannel.invokeMethod<bool>(
            'openNotificationSettings',
          ) ??
          false;
    }
    if (!_initialized) {
      return false;
    }
    final iosPlugin = _plugin
        .resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin
        >();
    return await iosPlugin?.openAppNotificationSettings() ?? false;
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
          payload: jsonEncode({
            'habitId': habit.habitId,
            'reminderIdBase': idBase,
            'weekday': weekday,
            'timeMinutes': reminder.timeMinutes,
            'target': habit.completionTarget,
          }),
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
        actions: [
          AndroidNotificationAction(
            ReminderAction.markDoneActionId,
            'Mark as done',
            showsUserInterface: false,
            cancelNotification: true,
          ),
        ],
      ),
      iOS: DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: false,
        presentSound: true,
        categoryIdentifier: _darwinCategoryId,
      ),
    );
  }

  void _registerPendingActionsPort() {
    final existing = _pendingActionsPort;
    if (existing != null) {
      return;
    }
    IsolateNameServer.removePortNameMapping(_pendingActionsPortName);
    final port = ReceivePort();
    if (!IsolateNameServer.registerPortWithName(
      port.sendPort,
      _pendingActionsPortName,
    )) {
      port.close();
      throw StateError('Could not register the reminder action port.');
    }
    _pendingActionsPort = port;
    port.listen((_) {
      final callback = _onPendingActionsAvailable;
      if (callback != null) {
        unawaited(callback());
      }
    });
  }

  Future<void> _queueReminderAction(NotificationResponse response) async {
    final action = ReminderAction.fromResponse(response);
    if (action == null) {
      return;
    }
    await _pendingActionStore.enqueue(action);
    final notificationId = response.id;
    if (defaultTargetPlatform == TargetPlatform.iOS && notificationId != null) {
      await _plugin.cancel(id: notificationId);
    }
    await _onPendingActionsAvailable?.call();
  }
}

@pragma('vm:entry-point')
void reminderNotificationActionBackground(NotificationResponse response) async {
  if (response.actionId != ReminderAction.markDoneActionId) {
    return;
  }
  WidgetsFlutterBinding.ensureInitialized();
  DartPluginRegistrant.ensureInitialized();
  try {
    final action = ReminderAction.fromResponse(response);
    if (action == null) {
      return;
    }
    await PendingReminderActionStore().enqueue(action);
    IsolateNameServer.lookupPortByName(
      NotificationService._pendingActionsPortName,
    )?.send(null);
  } catch (error, stackTrace) {
    debugPrint('Could not persist reminder action: $error');
    debugPrintStack(stackTrace: stackTrace);
  }
}
