import 'package:flutter/material.dart';

import 'package:track/theme/colors.dart';

Future<int?> pickReminderTime(
  BuildContext context, {
  int? initialMinutes,
}) async {
  final initial = initialMinutes == null
      ? const TimeOfDay(hour: 9, minute: 0)
      : TimeOfDay(hour: initialMinutes ~/ 60, minute: initialMinutes % 60);
  final picked = await showTimePicker(
    context: context,
    initialTime: initial,
    helpText: 'Reminder time',
    builder: (context, child) {
      final base = Theme.of(context);
      final isDark = base.brightness == Brightness.dark;
      final surface = isDark ? AppColors.blackdark : AppColors.white;
      final onSurface = isDark ? AppColors.greylight : AppColors.greydark;
      final fieldColor = isDark ? AppColors.greydark : AppColors.greylight;
      const accent = AppColors.greenprimary;

      return Theme(
        data: base.copyWith(
          colorScheme: base.colorScheme.copyWith(
            primary: accent,
            onPrimary: AppColors.white,
            surface: surface,
            onSurface: onSurface,
          ),
          textSelectionTheme: TextSelectionThemeData(
            cursorColor: accent,
            selectionColor: accent.withValues(alpha: 0.35),
            selectionHandleColor: accent,
          ),
          textButtonTheme: TextButtonThemeData(
            style: TextButton.styleFrom(
              foregroundColor: accent,
              textStyle: const TextStyle(
                fontFamily: 'schibstedGrotesk',
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          timePickerTheme: TimePickerThemeData(
            backgroundColor: surface,
            dialBackgroundColor: fieldColor,
            dialHandColor: accent,
            dialTextColor: onSurface,
            entryModeIconColor: onSurface,
            hourMinuteColor: fieldColor,
            hourMinuteTextColor: onSurface,
            helpTextStyle: TextStyle(
              fontFamily: 'schibstedGrotesk',
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: onSurface,
            ),
          ),
        ),
        child: child!,
      );
    },
  );
  if (picked == null) {
    return null;
  }
  return picked.hour * 60 + picked.minute;
}

String formatReminderTime(BuildContext context, int? minutes) {
  if (minutes == null) {
    return 'Off';
  }
  return TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60).format(context);
}
