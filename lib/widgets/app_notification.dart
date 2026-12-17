import 'package:flutter/material.dart';
import 'package:track/theme/colors.dart';

enum AppNotificationType { success, normal, error }

class AppNotification {
  static AppNotificationType typeForMessage(String message) {
    final value = message.toLowerCase();
    if ([
      'could not',
      'failed',
      'error',
      'invalid',
      'enter a ',
      'select at least',
      'choose a valid',
      'cannot ',
    ].any(value.contains)) {
      return AppNotificationType.error;
    }
    if ([
      'was restored',
      'was deleted',
      'habit added.',
      'habit updated.',
      'backup exported',
      'backup imported',
      'reminders were updated',
    ].any(value.contains)) {
      return AppNotificationType.success;
    }
    return AppNotificationType.normal;
  }

  static void show(
    BuildContext context,
    String message, {
    AppNotificationType type = AppNotificationType.normal,
  }) {
    final messenger = ScaffoldMessenger.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final (backgroundColor, foregroundColor, icon) = switch (type) {
      AppNotificationType.success => (
        const Color(0xFF2E7D32),
        AppColors.white,
        Icons.check_circle_outline_rounded,
      ),
      AppNotificationType.error => (
        const Color(0xFFB3261E),
        AppColors.white,
        Icons.error_outline_rounded,
      ),
      AppNotificationType.normal => (
        isDark ? AppColors.greydark : AppColors.white,
        isDark ? AppColors.greylight : AppColors.greydark,
        Icons.info_outline_rounded,
      ),
    };

    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          padding: EdgeInsets.zero,
          backgroundColor: Colors.transparent,
          elevation: 0,
          duration: const Duration(seconds: 5),
          content: Container(
            decoration: BoxDecoration(
              color: backgroundColor,
              borderRadius: BorderRadius.circular(14),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.32 : 0.14),
                  blurRadius: 16,
                  offset: const Offset(0, 5),
                ),
              ],
            ),
            padding: const EdgeInsets.fromLTRB(16, 8, 6, 8),
            child: Row(
              children: [
                Icon(icon, color: foregroundColor, size: 20),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    message,
                    style: TextStyle(
                      color: foregroundColor,
                      fontFamily: 'schibstedGrotesk',
                      fontSize: 13,
                      height: 1.3,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Dismiss notification',
                  visualDensity: VisualDensity.compact,
                  onPressed: messenger.hideCurrentSnackBar,
                  icon: Icon(
                    Icons.close_rounded,
                    size: 20,
                    color: foregroundColor,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
  }
}
