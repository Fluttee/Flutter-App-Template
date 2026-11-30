import '../core/env/app_env.dart';
import '../core/features/feature_flags.dart';
import 'settings/settings_store.dart';

/// Every service the app uses, made once at start by `createAppServices`.
/// Screens reach it through `AppScope`, or a Bloc `RepositoryProvider` or
/// Riverpod provider in apps that use one (docs/STATE_MANAGEMENT.md).
class AppServices {
  const AppServices({
    required this.env,
    required this.features,
    required this.settingsStore,
    this.appVersion = '',
  });

  final AppEnv env;
  final FeatureFlags features;
  final SettingsStore settingsStore;

  /// The app's version and build, like `1.2.0 (12)`. Empty when unknown.
  final String appVersion;
}
