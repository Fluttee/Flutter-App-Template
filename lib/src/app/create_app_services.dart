import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/ads/ad_mob_ids.dart';
import '../core/env/app_env.dart';
import '../core/env/build_flags.dart';
import '../core/features/app_features.dart';
import '../core/features/feature.dart';
import '../core/features/feature_flags.dart';
import '../core/update/minimum_build.dart';
import '../data/account/apple_id_token_source.dart';
import '../data/account/google_id_token_source.dart';
import '../data/account/supabase_auth_service.dart';
import '../data/account/supabase_profile_service.dart';
import '../data/account/supabase_starter.dart';
import '../data/ads/google_ads.dart';
import '../data/env/dotenv_reader.dart';
import '../data/feedback/plugin_device_info.dart';
import '../data/firebase/firebase_analytics_service.dart';
import '../data/firebase/firebase_crash_reporter.dart';
import '../data/firebase/firebase_performance_tracer.dart';
import '../data/firebase/firebase_remote_values.dart';
import '../data/firebase/firebase_starter.dart';
import '../data/links/plugin_app_links.dart';
import '../data/messages/firebase_in_app_messages.dart';
import '../data/network/plugin_connection.dart';
import '../data/platform/app_version_reader.dart';
import '../data/purchases/revenuecat_purchases.dart';
import '../data/push/firebase_push_service.dart';
import '../data/push/supabase_push_token_store.dart';
import '../data/reminders/local_reminder_service.dart';
import '../data/review/in_app_review_service.dart';
import '../data/settings/shared_preferences_settings_store.dart';
import '../data/shortcuts/quick_actions_shortcuts.dart';
import '../data/update/store_update_services.dart';
import '../domain/account/auth_service.dart';
import '../domain/account/profile_service.dart';
import '../domain/ads/ad_service.dart';
import '../domain/ads/ads_config.dart';
import '../domain/app_services.dart';
import '../domain/feedback/device_info_reader.dart';
import '../domain/links/app_link_service.dart';
import '../domain/messages/in_app_message_service.dart';
import '../domain/network/connection_service.dart';
import '../domain/onboarding/onboarding.dart';
import '../domain/purchases/purchase_service.dart';
import '../domain/push/push_service.dart';
import '../domain/reminders/reminder_service.dart';
import '../domain/remote/remote_values.dart';
import '../domain/review/review_service.dart';
import '../domain/settings/settings_store.dart';
import '../domain/shortcuts/shortcut_service.dart';
import '../domain/update/update_service.dart';
import '../domain/update/update_wait.dart';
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
  final supabase =
      !sampleDataBuild &&
      env.hasSupabase &&
      appFeatures.contains(Feature.account) &&
      await startSupabase(url: env.supabaseUrl, key: env.supabaseKey);
  // Until Supabase is set up, accounts live in memory, in debug builds and
  // the sample data build only: a store build must not fake them.
  final memoryAccounts = !env.hasSupabase && (sampleDataBuild || !kReleaseMode);
  final features = FeatureFlags(
    enabled: appFeatures,
    configured: configuredFeatures(
      env,
      firebase: firebase,
      mobile: ios || android,
      revenueCatKey: revenueCatKey,
      accounts: supabase || memoryAccounts,
    ),
    remoteOff: remoteOffFeatures(remoteValues),
  );
  final version = await readAppVersion();
  // Sample data starts past the welcome pages: every path leads to them
  // while they are due, and the store screenshots would all show them.
  final settingsStore = sampleDataBuild
      ? MemorySettingsStore({Onboarding.doneKey: 'true'})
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
          interstitials: AdsConfig.parse(remoteValues.stringOf(AdsConfig.key))
              .interstitial,
        )
      : const NoAds();
  final purchases = !sampleDataBuild && features.isOn(Feature.purchases)
      ? await RevenueCatPurchases.start(
          apiKey: revenueCatKey,
          entitlement: env.proEntitlement,
          store: settingsStore,
          // Its own store: Reset settings must not hand a purchase out again.
          deliveries: sampleDataBuild
              ? MemorySettingsStore()
              : SharedPreferencesSettingsStore.prefixed('purchases.'),
        )
      : const NoPurchases();
  final methods = signInMethodsOf(
    env,
    ios: ios,
    android: android,
    memory: memoryAccounts,
  );
  final (auth, profiles) = !features.isOn(Feature.account)
      ? (const NoAuth(), const NoProfiles())
      : supabase
      ? (
          SupabaseAuthService(
            supabaseClient,
            methods: methods,
            google: methods.contains(SignInMethod.google)
                ? GoogleIdTokenSource(
                    webClientId: env.googleWebClientId,
                    iosClientId: ios ? env.googleIosClientId : null,
                  )
                : null,
            apple: ios ? AppleIdTokenSource() : null,
          ),
          SupabaseProfileService(supabaseClient),
        )
      : sampleDataBuild
      ? (
          MemoryAuth(
            methods: methods,
            user: const AppUser(id: 'sample', email: 'email@example.com'),
          ),
          MemoryProfiles(const Profile(name: 'Alex')),
        )
      : (MemoryAuth(methods: methods), MemoryProfiles());
  final review = !features.isOn(Feature.review)
      ? const NoReview()
      : sampleDataBuild
      ? MemoryReview()
      : InAppReviewService(appStoreId: env.appStoreId, ios: ios);
  final updatesOn = features.isOn(Feature.update);
  final update = !updatesOn || sampleDataBuild
      ? const NoUpdates()
      : ios
      ? AppStoreUpdateService(appStoreId: env.appStoreId)
      : PlayUpdateService(
          packageName: version.packageName,
          wait: UpdateWait.fromRemote(settingsStore, remoteValues),
        );
  final updateRequired =
      updatesOn &&
      mustUpdate(
        build: version.build,
        minimum: remoteValues.intOf(minimumBuildKey(ios: ios)),
        ios: ios,
        appStoreId: env.appStoreId,
      );
  final reminders = !features.isOn(Feature.reminders)
      ? const NoReminders()
      : sampleDataBuild
      ? MemoryReminders()
      : LocalReminderService();
  final push = !features.isOn(Feature.push)
      ? const NoPush()
      : sampleDataBuild
      ? MemoryPush()
      : FirebasePushService(ios: ios);
  final shortcuts = !features.isOn(Feature.shortcuts)
      ? const NoShortcuts()
      : sampleDataBuild
      ? MemoryShortcuts()
      : QuickActionsShortcuts(android: android);
  final appLinks = features.isOn(Feature.appLinks)
      ? PluginAppLinks()
      : const NoAppLinks();
  // Real whenever Firebase started, so the feature off also stops what an
  // earlier run turned on. Each start begins suppressed: Home shows them.
  final inAppMessages = firebase && (ios || android)
      ? FirebaseInAppMessages()
      : const NoInAppMessages();
  // Nothing that can throw from here on: Try again would leave these
  // running (startApp disposes them on a later throw).
  removeAdsWhilePro(ads, purchases);
  // Real whenever Firebase started, even with usage data off: the
  // switch must still turn off what an earlier run turned on, since
  // Firebase keeps that choice on the device.
  final analytics = firebase ? FirebaseAnalyticsService() : const NoAnalytics();
  countPro(analytics, purchases);
  nameBuyer(auth, purchases);
  return AppServices(
    env: env,
    features: features,
    settingsStore: settingsStore,
    appVersion: version.label,
    analytics: analytics,
    // Real whenever Firebase started, as analytics above.
    crashReporter: firebase ? FirebaseCrashReporter() : const NoCrashReporter(),
    performanceTracer: firebase
        ? FirebasePerformanceTracer()
        : const NoPerformanceTracer(),
    remoteValues: remoteValues,
    ads: ads,
    purchases: purchases,
    auth: auth,
    profiles: profiles,
    review: review,
    update: update,
    updateRequired: updateRequired,
    reminders: reminders,
    push: push,
    // Users are reached by id only through Supabase (send-push).
    pushTokens: supabase
        ? SupabasePushTokenStore(supabaseClient)
        : const NoPushTokens(),
    shortcuts: shortcuts,
    appLinks: appLinks,
    inAppMessages: inAppMessages,
    deviceInfo: features.isOn(Feature.feedback)
        ? PluginDeviceInfo()
        : const NoDeviceInfo(),
    // The sample data build is always online.
    connection: features.isOn(Feature.connectionBar) && !sampleDataBuild
        ? PluginConnection()
        : const NoConnectionCheck(),
  );
}

/// The features whose config is there: `.env`, Firebase when they need it,
/// Android or iOS for the mobile only ones, the platform's RevenueCat key
/// for purchases, and Supabase or in-memory [accounts].
Set<Feature> configuredFeatures(
  AppEnv env, {
  required bool firebase,
  required bool mobile,
  required String revenueCatKey,
  required bool accounts,
}) => {
  for (final feature in env.configuredFeatures)
    if ((firebase || !feature.needsFirebase) &&
        (mobile || !feature.mobileOnly) &&
        (feature != Feature.purchases || revenueCatKey.isNotEmpty) &&
        (feature != Feature.account || accounts))
      feature,
};

/// The sign-in buttons for this platform. Apple on iOS only, so Google on
/// iOS always comes with it (App Store guideline 4.8). Google needs its
/// client ids, or [memory] accounts on Android and iOS.
List<SignInMethod> signInMethodsOf(
  AppEnv env, {
  required bool ios,
  required bool android,
  required bool memory,
}) {
  final google =
      env.googleWebClientId.isNotEmpty &&
      (android || (ios && env.googleIosClientId.isNotEmpty));
  return [
    if (ios) SignInMethod.apple,
    if (google || (memory && (ios || android))) SignInMethod.google,
    SignInMethod.emailCode,
  ];
}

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

/// Tells [analytics] whether the user has Pro, now and on each change.
void countPro(Analytics analytics, PurchaseService purchases) {
  unawaited(analytics.setPro(pro: purchases.isPro));
  purchases.proChanges.listen((pro) => analytics.setPro(pro: pro));
}

/// Gives the store [analytics]' id of this install, so a purchase in
/// RevenueCat leads to its usage data. Only while the user shares usage
/// data, and once the analytics are switched on.
Future<void> linkPurchasesToAnalytics(
  Analytics analytics,
  PurchaseService purchases,
) async {
  if (await analytics.appInstanceId() case final id? when id.isNotEmpty) {
    await purchases.linkAnalytics(id);
  }
}

/// Gives the store the signed-in account's email, now and at each sign-in,
/// so a purchase leads to its buyer. Signing out keeps it: the purchases on
/// this device are still theirs.
void nameBuyer(AuthService auth, PurchaseService purchases) {
  void tell(AppUser? user) {
    if (user != null && user.email.isNotEmpty) {
      unawaited(purchases.setEmail(user.email));
    }
  }

  tell(auth.currentUser);
  auth.userChanges.listen(tell);
}

/// The features Remote Config switches off: `off_<feature>` set to true, and
/// the ads with `global_enabled` false in [AdsConfig].
Set<Feature> remoteOffFeatures(RemoteValues values) => {
  for (final feature in Feature.values)
    if (feature.remoteSwitch && (values.boolOf(feature.remoteOffKey) ?? false))
      feature,
  if (!AdsConfig.parse(values.stringOf(AdsConfig.key)).enabled) Feature.ads,
};
