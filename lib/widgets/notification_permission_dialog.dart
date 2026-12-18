import 'package:flutter/material.dart';
import 'package:track/services/notification_service.dart';
import 'package:track/widgets/app_notification.dart';

Future<bool> requestReminderNotificationPermission(BuildContext context) async {
  bool granted;
  try {
    granted = await NotificationService.instance.ensurePermissions();
  } catch (error) {
    if (context.mounted) {
      AppNotification.show(
        context,
        'Could not check notification permission: $error',
        type: AppNotificationType.error,
      );
    }
    return false;
  }
  if (granted || !context.mounted) {
    return granted;
  }

  final openSettings = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Notifications are turned off'),
      content: const Text(
        'System settings are blocking FLUX notifications. Turn on app '
        'notifications in settings to receive your habit reminders.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('Not now'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: const Text('Open settings'),
        ),
      ],
    ),
  );
  if (openSettings == true) {
    try {
      await NotificationService.instance.openAppNotificationSettings();
    } catch (error) {
      if (context.mounted) {
        AppNotification.show(
          context,
          'Could not open notification settings: $error',
          type: AppNotificationType.error,
        );
      }
    }
  }
  return false;
}
