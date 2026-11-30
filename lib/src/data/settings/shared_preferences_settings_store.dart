import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/settings/settings_store.dart';

/// [SettingsStore] on shared_preferences, through its async API (no cache to
/// keep in sync). Keep it on that API: on Android it writes DataStore, which
/// Auto Backup restores, while the legacy file holds the Supabase session and
/// is left out (res/xml/data_extraction_rules.xml).
class SharedPreferencesSettingsStore implements SettingsStore {
  SharedPreferencesSettingsStore([SharedPreferencesAsync? preferences])
    : _preferences = preferences ?? SharedPreferencesAsync();

  /// Every key starts with it, so [clear] leaves other packages' keys alone.
  static const _prefix = 'settings.';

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
