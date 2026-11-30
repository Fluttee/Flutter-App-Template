import 'package:flutter_app_template/src/domain/settings/settings_store.dart';
import 'package:flutter_app_template/src/domain/usage/analytics.dart';
import 'package:flutter_app_template/src/domain/usage/crash_reporter.dart';
import 'package:flutter_app_template/src/domain/usage/usage_collector.dart';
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

  group('share usage data', () {
    test('applies the saved choice at load, in release only', () async {
      final store = MemorySettingsStore({'share_usage_data': 'true'});
      final analytics = MemoryAnalytics();
      final crashes = MemoryCrashReporter();

      await SettingsController.load(
        store,
        usageDataAvailable: true,
        usageCollectors: [analytics, crashes],
        releaseBuild: true,
      );
      expect(analytics.enabled, isTrue);
      expect(crashes.enabled, isTrue);

      await SettingsController.load(
        store,
        usageDataAvailable: true,
        usageCollectors: [analytics],
        releaseBuild: false,
      );
      expect(analytics.enabled, isFalse);
    });

    test('turns collectors off when the feature is off', () async {
      final analytics = MemoryAnalytics();
      final settings = await SettingsController.load(
        MemorySettingsStore({'share_usage_data': 'true'}),
        usageCollectors: [analytics],
        releaseBuild: true,
      );
      expect(settings.usageDataAvailable, isFalse);
      expect(analytics.enabled, isFalse);
    });

    test('saves the switch and applies it', () async {
      final store = MemorySettingsStore();
      final analytics = MemoryAnalytics();
      final settings = await SettingsController.load(
        store,
        usageDataAvailable: true,
        usageCollectors: [analytics],
        releaseBuild: true,
      );
      expect(settings.shareUsageData, isTrue);

      await settings.setShareUsageData(share: false);
      expect(analytics.enabled, isFalse);
      expect(await store.read('share_usage_data'), 'false');

      await settings.reset();
      expect(settings.shareUsageData, isTrue);
      expect(analytics.enabled, isTrue);
    });

    test('a choice that cannot be read means off', () async {
      final analytics = MemoryAnalytics();
      final settings = await SettingsController.load(
        _BrokenStore(),
        usageDataAvailable: true,
        usageCollectors: [analytics],
        releaseBuild: true,
      );
      expect(settings.shareUsageData, isFalse);
      expect(analytics.enabled, isFalse);
    });

    test('a collector that throws does not stop the others', () async {
      final analytics = MemoryAnalytics();
      await SettingsController.load(
        MemorySettingsStore(),
        usageDataAvailable: true,
        usageCollectors: [_ThrowingCollector(), analytics],
        releaseBuild: true,
      );
      expect(analytics.enabled, isTrue);
    });

    test('fast toggles end with the last choice', () async {
      final analytics = MemoryAnalytics();
      final settings = await SettingsController.load(
        MemorySettingsStore(),
        usageDataAvailable: true,
        usageCollectors: [analytics],
        releaseBuild: true,
      );
      await Future.wait([
        settings.setShareUsageData(share: false),
        settings.setShareUsageData(share: true),
        settings.setShareUsageData(share: false),
      ]);
      expect(settings.shareUsageData, isFalse);
      expect(analytics.enabled, isFalse);
    });
  });
}

class _ThrowingCollector implements UsageCollector {
  @override
  Future<void> setEnabled({required bool enabled}) =>
      Future.error(StateError('plugin broke'));
}
