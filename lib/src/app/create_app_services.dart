import '../core/env/app_env.dart';
import '../core/env/build_flags.dart';
import '../core/features/app_features.dart';
import '../core/features/feature_flags.dart';
import '../data/env/dotenv_reader.dart';
import '../data/platform/app_version_reader.dart';
import '../data/settings/shared_preferences_settings_store.dart';
import '../domain/app_services.dart';
import '../domain/settings/settings_store.dart';

/// Makes every service once at start. The only place that picks a real
/// adapter from `lib/src/data` or a Noop or in-memory one, from the build
/// ([sampleDataBuild]), `.env` and `appFeatures`.
Future<AppServices> createAppServices() async {
  final env = sampleDataBuild
      ? AppEnv.empty
      : AppEnv.fromMap(await readDotEnv());
  return AppServices(
    env: env,
    features: FeatureFlags(
      enabled: appFeatures,
      configured: env.configuredFeatures,
    ),
    settingsStore: sampleDataBuild
        ? MemorySettingsStore()
        : SharedPreferencesSettingsStore(),
    appVersion: await readAppVersion(),
  );
}
