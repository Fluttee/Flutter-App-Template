import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/features/app_features.dart';
import '../../domain/settings/settings_store.dart';
import '../../domain/usage/usage_collector.dart';
import '../l10n.dart';

/// The theme, language and "Share usage data" picked in Settings. The app
/// and Settings listen to it. Changes show at once and are saved after.
class SettingsController extends ChangeNotifier {
  SettingsController(
    this._store, {
    this._themeMode = ThemeMode.system,
    this._locale,
    this._shareUsageData = usageDataOnByDefault,
    this.usageDataAvailable = false,
    this._usageCollectors = const [],
    this._releaseBuild = kReleaseMode,
  });

  static const _themeKey = 'theme_mode';
  static const _languageKey = 'language';
  static const _usageDataKey = 'share_usage_data';

  final SettingsStore _store;
  final List<UsageCollector> _usageCollectors;
  final bool _releaseBuild;
  ThemeMode _themeMode;
  Locale? _locale;
  bool _shareUsageData;

  /// Whether the app can send usage data at all (`Feature.usageData` on).
  /// Settings hides the switch when false.
  final bool usageDataAvailable;

  /// Reads the saved settings and applies the usage data choice to
  /// [usageCollectors]. A theme or language that cannot be read follows the
  /// system; a usage data choice that cannot be read means off.
  static Future<SettingsController> load(
    SettingsStore store, {
    bool usageDataAvailable = false,
    List<UsageCollector> usageCollectors = const [],
    bool releaseBuild = kReleaseMode,
  }) async {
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
    var shareUsageData = false;
    try {
      final saved = await store.read(_usageDataKey);
      shareUsageData = saved == null ? usageDataOnByDefault : saved == 'true';
    } on Object catch (error) {
      debugPrint('Usage data choice not read: $error');
    }
    final controller = SettingsController(
      store,
      themeMode: themeMode,
      locale: locale,
      shareUsageData: shareUsageData,
      usageDataAvailable: usageDataAvailable,
      usageCollectors: usageCollectors,
      releaseBuild: releaseBuild,
    );
    await controller._applyUsageData();
    return controller;
  }

  ThemeMode get themeMode => _themeMode;

  /// Null follows the system's languages.
  Locale? get locale => _locale;

  /// The user's choice. Data goes out only in release builds and while
  /// [usageDataAvailable].
  bool get shareUsageData => _shareUsageData;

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

  /// Saves first, then applies only if the choice still holds (fast
  /// toggles).
  Future<void> setShareUsageData({required bool share}) async {
    if (share == _shareUsageData) {
      return;
    }
    _shareUsageData = share;
    notifyListeners();
    await _save(_usageDataKey, '$share');
    if (_shareUsageData == share) {
      await _applyUsageData();
    }
  }

  /// Back to the system theme and language and the default usage data
  /// choice, and forgets what was saved.
  Future<void> reset() async {
    _themeMode = ThemeMode.system;
    _locale = null;
    _shareUsageData = usageDataOnByDefault;
    notifyListeners();
    try {
      await _store.clear();
    } on Object catch (error) {
      debugPrint('Settings not cleared: $error');
    }
    await _applyUsageData();
  }

  Future<void> _applyUsageData() async {
    // Never true in debug: Firebase keeps the choice on the device, so a
    // debug run after a release one would keep sending.
    final enabled = usageDataAvailable && _shareUsageData && _releaseBuild;
    for (final collector in _usageCollectors) {
      try {
        // Bounded: a stuck plugin call must not hold start-up.
        await collector
            .setEnabled(enabled: enabled)
            .timeout(const Duration(seconds: 5));
      } on Object catch (error) {
        debugPrint('Usage data switch failed: $error');
      }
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
