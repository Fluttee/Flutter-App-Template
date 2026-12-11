import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/settings/settings_store.dart';

/// [SettingsStore] on shared_preferences, through its async API (no cache to
/// keep in sync). Keep it on that API: on Android it writes DataStore, which
/// Auto Backup restores, while the legacy file holds the Supabase session and
/// is left out (res/xml/data_extraction_rules.xml).
class SharedPreferencesSettingsStore implements SettingsStore {
  SharedPreferencesSettingsStore([SharedPreferencesAsync? preferences])
    : this.prefixed(settingsPrefix, preferences);

  /// A store of its own, for app data that Reset settings must keep (saved
  /// work, purchases handed out): its keys start with [prefix], so the
  /// settings' [clear] never touches them, nor its [clear] the settings.
  /// No prefix may start with another one, such as `settings.x.`.
  SharedPreferencesSettingsStore.prefixed(
    String prefix, [
    SharedPreferencesAsync? preferences,
  ]) : _prefix = prefix,
       _preferences = preferences ?? SharedPreferencesAsync();

  static const settingsPrefix = 'settings.';

  /// Every key starts with it, so [clear] leaves other keys alone.
  final String _prefix;

  final SharedPreferencesAsync _preferences;

  @override
  Future<String?> read(String key) => _preferences.getString('$_prefix$key');

  @override
  Future<void> write(String key, String? value) => value == null
      ? _preferences.remove('$_prefix$key')
      : _preferences.setString('$_prefix$key', value);

  @override
  Future<void> clear() async {
    final keys = await _preferences.getKeys();
    for (final key in keys.where((key) => key.startsWith(_prefix))) {
      await _preferences.remove(key);
    }
  }
}
