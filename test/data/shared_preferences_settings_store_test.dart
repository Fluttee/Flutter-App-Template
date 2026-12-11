import 'package:flutter_app_template/src/data/settings/shared_preferences_settings_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

void main() {
  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
  });

  test('writes, reads and removes a value', () async {
    final store = SharedPreferencesSettingsStore();
    await store.write('theme_mode', 'dark');
    expect(await store.read('theme_mode'), 'dark');
    await store.write('theme_mode', null);
    expect(await store.read('theme_mode'), isNull);
  });

  test('clear removes only its own keys', () async {
    final preferences = SharedPreferencesAsync();
    await preferences.setString('other_package', 'kept');
    final store = SharedPreferencesSettingsStore(preferences);
    await store.write('language', 'vi');
    await store.clear();
    expect(await store.read('language'), isNull);
    expect(await preferences.getString('other_package'), 'kept');
  });

  test('a prefixed store and the settings never clear each other', () async {
    final settings = SharedPreferencesSettingsStore();
    final data = SharedPreferencesSettingsStore.prefixed('data.');
    await settings.write('language', 'vi');
    await data.write('language', 'saved work');
    expect(await settings.read('language'), 'vi');

    await settings.clear();
    expect(await data.read('language'), 'saved work');
    await settings.write('language', 'vi');
    await data.clear();
    expect(await settings.read('language'), 'vi');
  });
}
