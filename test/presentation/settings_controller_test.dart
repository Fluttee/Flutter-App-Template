import 'package:flutter_app_template/src/domain/settings/settings_store.dart';
import 'package:flutter_app_template/src/presentation/settings/settings_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _BrokenStore implements SettingsStore {
  @override
  Future<String?> read(String key) => Future.error(StateError('broken'));

  @override
  Future<void> write(String key, String? value) =>
      Future.error(StateError('broken'));

  @override
  Future<void> clear() => Future.error(StateError('broken'));
}

void main() {
  test('saves and loads the theme and language', () async {
    final store = MemorySettingsStore();
    final settings = await SettingsController.load(store);
    await settings.setThemeMode(ThemeMode.dark);
    await settings.setLocale(const Locale('vi'));

    final reloaded = await SettingsController.load(store);
    expect(reloaded.themeMode, ThemeMode.dark);
    expect(reloaded.locale, const Locale('vi'));
  });

  test('ignores an unknown saved value', () async {
    final settings = await SettingsController.load(
      MemorySettingsStore({'theme_mode': 'sepia', 'language': 'xx'}),
    );
    expect(settings.themeMode, ThemeMode.system);
    expect(settings.locale, isNull);
  });

  test('a store that fails still lets the app run', () async {
    final settings = await SettingsController.load(_BrokenStore());
    expect(settings.themeMode, ThemeMode.system);
    await settings.setThemeMode(ThemeMode.light);
    expect(settings.themeMode, ThemeMode.light);
    await settings.reset();
    expect(settings.themeMode, ThemeMode.system);
  });

  test('reset goes back to the system and clears the store', () async {
    final store = MemorySettingsStore({'theme_mode': 'dark'});
    final settings = await SettingsController.load(store);
    await settings.reset();
    expect(settings.themeMode, ThemeMode.system);
    expect(await store.read('theme_mode'), isNull);
  });
}
