import 'package:material_ui/material_ui.dart';

import '../../domain/settings/settings_store.dart';
import '../l10n.dart';

/// The theme and language picked in Settings. The app and Settings listen
/// to it. Changes show at once and are saved after.
class SettingsController extends ChangeNotifier {
  SettingsController(
    this._store, {
    this._themeMode = ThemeMode.system,
    this._locale,
  });

  static const _themeKey = 'theme_mode';
  static const _languageKey = 'language';

  final SettingsStore _store;
  ThemeMode _themeMode;
  Locale? _locale;

  /// Reads the saved settings. Ones that cannot be read follow the system.
  static Future<SettingsController> load(SettingsStore store) async {
    var themeMode = ThemeMode.system;
    Locale? locale;
    try {
      final savedTheme = await store.read(_themeKey);
      themeMode = ThemeMode.values.firstWhere(
        (mode) => mode.name == savedTheme,
        orElse: () => ThemeMode.system,
      );
      locale = localeOfCode(await store.read(_languageKey));
    } on Object catch (error) {
      debugPrint('Settings not read: $error');
    }
    return SettingsController(store, themeMode: themeMode, locale: locale);
  }

  ThemeMode get themeMode => _themeMode;

  /// Null follows the system's languages.
  Locale? get locale => _locale;

  Future<void> setThemeMode(ThemeMode mode) async {
    if (mode == _themeMode) {
      return;
    }
    _themeMode = mode;
    notifyListeners();
    await _save(_themeKey, mode == ThemeMode.system ? null : mode.name);
  }

  Future<void> setLocale(Locale? locale) async {
    if (locale == _locale) {
      return;
    }
    _locale = locale;
    notifyListeners();
    await _save(_languageKey, locale?.languageCode);
  }

  /// Back to the system theme and language, and forgets what was saved.
  Future<void> reset() async {
    _themeMode = ThemeMode.system;
    _locale = null;
    notifyListeners();
    try {
      await _store.clear();
    } on Object catch (error) {
      debugPrint('Settings not cleared: $error');
    }
  }

  Future<void> _save(String key, String? value) async {
    try {
      await _store.write(key, value);
    } on Object catch (error) {
      // Still applied for this run.
      debugPrint('Setting $key not saved: $error');
    }
  }
}
