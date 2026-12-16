import 'package:flutter/material.dart';

class AppColors {
  static const Color white = Color(0xFFFFFFFE);
  static const Color blackdark = Color(0xFF232323);
  static const Color greydark = Color(0xFF303030);
  static const Color greylight = Color(0xFFF0F0F0);

  static const Color greenprimary = Color(0xFF50A65C);
  static const Color green1 = Color(0xFF4B9B56);
  static const Color green2 = Color(0xFF6BD278);
  static const Color green3 = Color(0xFFE8F5E8);
  static const Color greenTick = Color(0xFF36BA3C);
}

class AppTheme {
  static final ThemeData lightTheme = ThemeData(
    useMaterial3: true,
    brightness: Brightness.light,
    scaffoldBackgroundColor: AppColors.white,
    primaryColor: AppColors.greenprimary,
    colorScheme: const ColorScheme.light(
      primary: AppColors.greenprimary,
      onPrimary: AppColors.white,
      secondary: AppColors.blackdark,
      onSecondary: AppColors.white,
      surface: Colors.white,
      onSurface: AppColors.greydark,
      error: Colors.red,
      onError: Colors.white,
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: AppColors.green3,
      foregroundColor: AppColors.greydark,
      surfaceTintColor: AppColors.green3,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: AppColors.white,
      surfaceTintColor: Colors.transparent,
      elevation: 10,
      iconColor: AppColors.greenprimary,
      shadowColor: AppColors.blackdark.withValues(alpha: 0.18),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: Color(0x3350A65C)),
      ),
      titleTextStyle: const TextStyle(
        color: AppColors.greydark,
        fontFamily: 'schibstedGrotesk',
        fontSize: 20,
        fontWeight: FontWeight.w600,
      ),
      contentTextStyle: const TextStyle(
        color: AppColors.greydark,
        fontFamily: 'schibstedGrotesk',
        fontSize: 14,
        height: 1.45,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: AppColors.greenprimary),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: AppColors.blackdark,
        foregroundColor: AppColors.white,
      ),
    ),
  );

  static final ThemeData darkTheme = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    scaffoldBackgroundColor: AppColors.blackdark,
    primaryColor: AppColors.greenprimary,
    colorScheme: const ColorScheme.dark(
      primary: AppColors.green2,
      onPrimary: AppColors.blackdark,
      secondary: AppColors.greenprimary,
      onSecondary: AppColors.white,
      surface: AppColors.blackdark,
      onSurface: AppColors.greylight,
      error: Colors.redAccent,
      onError: AppColors.blackdark,
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: AppColors.blackdark,
      foregroundColor: AppColors.greylight,
      surfaceTintColor: AppColors.blackdark,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: AppColors.greydark,
      surfaceTintColor: Colors.transparent,
      elevation: 10,
      iconColor: AppColors.green2,
      shadowColor: Colors.black54,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: Color(0x556BD278)),
      ),
      titleTextStyle: const TextStyle(
        color: AppColors.greylight,
        fontFamily: 'schibstedGrotesk',
        fontSize: 20,
        fontWeight: FontWeight.w600,
      ),
      contentTextStyle: const TextStyle(
        color: AppColors.greylight,
        fontFamily: 'schibstedGrotesk',
        fontSize: 14,
        height: 1.45,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: AppColors.green2),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: AppColors.greenprimary,
        foregroundColor: AppColors.white,
      ),
    ),
  );
}
