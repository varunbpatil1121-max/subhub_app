import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// App-wide preferences. The app rebuilds whenever [themeMode] changes.
class Settings {
  static const _themeKey = 'subhub.themeMode';

  static final themeMode = ValueNotifier<ThemeMode>(ThemeMode.system);

  static Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final name = prefs.getString(_themeKey);
    themeMode.value =
        ThemeMode.values.where((m) => m.name == name).firstOrNull ??
        ThemeMode.system;
  }

  static Future<void> setThemeMode(ThemeMode mode) async {
    themeMode.value = mode;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_themeKey, mode.name);
  }
}
