import '../core/env/app_env.dart';
import '../core/env/build_flags.dart';
import '../core/features/app_features.dart';
import '../core/features/feature.dart';
import '../core/features/feature_flags.dart';
import '../data/env/dotenv_reader.dart';
import '../data/firebase/firebase_analytics_service.dart';
import '../data/firebase/firebase_crash_reporter.dart';
import '../data/firebase/firebase_performance_tracer.dart';
import '../data/firebase/firebase_remote_values.dart';
import '../data/firebase/firebase_starter.dart';
import '../data/platform/app_version_reader.dart';
import '../data/settings/shared_preferences_settings_store.dart';
import '../domain/app_services.dart';
import '../domain/remote/remote_values.dart';
import '../domain/settings/settings_store.dart';
import '../domain/usage/analytics.dart';
import '../domain/usage/crash_reporter.dart';
import '../domain/usage/performance_tracer.dart';

/// Makes every service once at start. The only place that picks a real
/// adapter from `lib/src/data` or a Noop or in-memory one, from the build
/// ([sampleDataBuild]), `.env`, Firebase's config files and `appFeatures`.
Future<AppServices> createAppServices() async {
  final env = sampleDataBuild
      ? AppEnv.empty
      : AppEnv.fromMap(await readDotEnv());
  final firebase = !sampleDataBuild && await startFirebase();
  final remoteValues = firebase && appFeatures.contains(Feature.remoteConfig)
      ? await FirebaseRemoteValues.start()
      : const NoRemoteValues();
  final features = FeatureFlags(
    enabled: appFeatures,
    configured: {
      for (final feature in env.configuredFeatures)
        if (firebase || !feature.needsFirebase) feature,
    },
    remoteOff: remoteOffFeatures(remoteValues),
  );
  return AppServices(
    env: env,
    features: features,
    settingsStore: sampleDataBuild
        ? MemorySettingsStore()
        : SharedPreferencesSettingsStore(),
    appVersion: await readAppVersion(),
    // Real whenever Firebase started, even with usage data off: the
    // switch must still turn off what an earlier run turned on, since
    // Firebase keeps that choice on the device.
    analytics: firebase ? FirebaseAnalyticsService() : const NoAnalytics(),
    crashReporter: firebase ? FirebaseCrashReporter() : const NoCrashReporter(),
    performanceTracer: firebase
        ? FirebasePerformanceTracer()
        : const NoPerformanceTracer(),
    remoteValues: remoteValues,
  );
}

/// The features Remote Config switches off: `off_<feature>` set to true.
Set<Feature> remoteOffFeatures(RemoteValues values) => {
  for (final feature in Feature.values)
    if (feature.remoteSwitch && (values.boolOf(feature.remoteOffKey) ?? false))
      feature,
};
