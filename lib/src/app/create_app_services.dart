import 'package:flutter/foundation.dart';

import '../core/ads/ad_mob_ids.dart';
import '../core/env/app_env.dart';
import '../core/env/build_flags.dart';
import '../core/features/app_features.dart';
import '../core/features/feature.dart';
import '../core/features/feature_flags.dart';
import '../data/ads/google_ads.dart';
import '../data/env/dotenv_reader.dart';
import '../data/firebase/firebase_analytics_service.dart';
import '../data/firebase/firebase_crash_reporter.dart';
import '../data/firebase/firebase_performance_tracer.dart';
import '../data/firebase/firebase_remote_values.dart';
import '../data/firebase/firebase_starter.dart';
import '../data/platform/app_version_reader.dart';
import '../data/purchases/revenuecat_purchases.dart';
import '../data/settings/shared_preferences_settings_store.dart';
import '../domain/ads/ad_service.dart';
import '../domain/app_services.dart';
import '../domain/purchases/purchase_service.dart';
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
  final ios = !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;
  final android = !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  final revenueCatKey = revenueCatKeyOf(
    env,
    ios: ios,
    android: android,
    release: kReleaseMode,
  );
  final features = FeatureFlags(
    enabled: appFeatures,
    configured: configuredFeatures(
      env,
      firebase: firebase,
      mobile: ios || android,
      revenueCatKey: revenueCatKey,
    ),
    remoteOff: remoteOffFeatures(remoteValues),
  );
  final appVersion = await readAppVersion();
  final settingsStore = sampleDataBuild
      ? MemorySettingsStore()
      : SharedPreferencesSettingsStore();
  // The sample data build never shows an ad or reaches a store.
  final ads = !sampleDataBuild && features.isOn(Feature.ads)
      ? GoogleAds(
          ids: AdMobIds.forPlatform(
            ios: ios,
            release: kReleaseMode,
            env: env.adMobValue,
          ),
          interstitialGap: interstitialGap,
        )
      : const NoAds();
  final purchases = !sampleDataBuild && features.isOn(Feature.purchases)
      ? await RevenueCatPurchases.start(
          apiKey: revenueCatKey,
          entitlement: env.proEntitlement,
          store: settingsStore,
        )
      : const NoPurchases();
  // Nothing that can throw from here on: Try again would leave these
  // running (startApp disposes them on a later throw).
  removeAdsWhilePro(ads, purchases);
  return AppServices(
    env: env,
    features: features,
    settingsStore: settingsStore,
    appVersion: appVersion,
    // Real whenever Firebase started, even with usage data off: the
    // switch must still turn off what an earlier run turned on, since
    // Firebase keeps that choice on the device.
    analytics: firebase ? FirebaseAnalyticsService() : const NoAnalytics(),
    crashReporter: firebase ? FirebaseCrashReporter() : const NoCrashReporter(),
    performanceTracer: firebase
        ? FirebasePerformanceTracer()
        : const NoPerformanceTracer(),
    remoteValues: remoteValues,
    ads: ads,
    purchases: purchases,
  );
}

/// The features whose config is there: `.env`, Firebase when they need it,
/// Android or iOS for the mobile only ones, and the platform's RevenueCat
/// key for purchases.
Set<Feature> configuredFeatures(
  AppEnv env, {
  required bool firebase,
  required bool mobile,
  required String revenueCatKey,
}) => {
  for (final feature in env.configuredFeatures)
    if ((firebase || !feature.needsFirebase) &&
        (mobile || !feature.mobileOnly) &&
        (feature != Feature.purchases || revenueCatKey.isNotEmpty))
      feature,
};

/// The platform's RevenueCat key, or empty. A Test Store key (`test_...`)
/// counts as empty in a release build: RevenueCat stops a release app that
/// starts with one.
String revenueCatKeyOf(
  AppEnv env, {
  required bool ios,
  required bool android,
  required bool release,
}) {
  final key = ios
      ? env.revenueCatIosKey
      : android
      ? env.revenueCatAndroidKey
      : '';
  return release && key.startsWith('test_') ? '' : key;
}

/// No ads while Pro, from the saved state at once so a Pro user never sees
/// one flash, then on each change.
void removeAdsWhilePro(AdService ads, PurchaseService purchases) {
  ads.setRemoved(removed: purchases.isPro);
  purchases.proChanges.listen((pro) => ads.setRemoved(removed: pro));
}

/// The features Remote Config switches off: `off_<feature>` set to true.
Set<Feature> remoteOffFeatures(RemoteValues values) => {
  for (final feature in Feature.values)
    if (feature.remoteSwitch && (values.boolOf(feature.remoteOffKey) ?? false))
      feature,
};
