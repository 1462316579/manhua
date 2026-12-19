import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ThemeController {
  static const _key = 'dark_mode_enabled';
  static final ValueNotifier<bool> isDark = ValueNotifier<bool>(false);

  static Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    isDark.value = prefs.getBool(_key) ?? false;
  }

  static Future<void> setDark(bool value) async {
    isDark.value = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_key, value);
  }

  static Future<void> toggle() => setDark(!isDark.value);
}

class AppColors {
  static bool get dark => ThemeController.isDark.value;

  static Color pageBg(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? const Color(0xFF111111) : const Color(0xFFF8F8F8);
  static Color cardBg(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? const Color(0xFF1C1C1E) : Colors.white;
  static Color title(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? const Color(0xFFF2F2F7) : const Color(0xFF222222);
  static Color sub(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? const Color(0xFF8E8E93) : const Color(0xFF888888);
  static Color divider(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? const Color(0xFF2C2C2E) : const Color(0xFFF2F2F2);
  static Color border(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? const Color(0xFF2A2A2C) : const Color(0xFFEEEEEE);
  static Color navBg(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? const Color(0xFF141414) : Colors.white;
}
