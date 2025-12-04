import 'package:shared_preferences/shared_preferences.dart';

class LocalStorageRepository {
  static SharedPreferences? _preferences;

  Future<void> init() async {
    _preferences = await SharedPreferences.getInstance();
  }

  static Future<bool> setBool(String key, bool value) async {
    return await _preferences!.setBool(key, value);
  }

  static bool? getBool(String key) {
    return _preferences?.getBool(key);
  }

  static Future<bool> setString(String key, String value) async {
    return await _preferences!.setString(key, value);
  }

  static String? getString(String key) {
    return _preferences?.getString(key);
  }

  // FIX: Handle null safely and provide a default value
  static bool getTheme() {
    final themeValue = _preferences?.getBool("isDark");
    return themeValue ?? false; // Default to light theme if null
  }

  static Future<bool> setTheme(bool isDark) async {
    return await _preferences!.setBool("isDark", isDark);
  }
}