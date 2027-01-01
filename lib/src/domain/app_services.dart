import '../core/env/app_env.dart';
import '../core/features/feature_flags.dart';
import 'account/auth_service.dart';
import 'account/profile_service.dart';
import 'ads/ad_service.dart';
import 'ads/ads_config.dart';
import 'feedback/device_info_reader.dart';
import 'links/app_link_service.dart';
import 'messages/in_app_message_service.dart';
import 'network/connection_service.dart';
import 'onboarding/onboarding.dart';
import 'purchases/purchase_service.dart';
import 'push/push_registration.dart';
import 'push/push_service.dart';
import 'reminders/daily_reminder.dart';
import 'reminders/reminder_service.dart';
import 'remote/remote_values.dart';
import 'review/review_prompter.dart';
import 'review/review_service.dart';
import 'settings/settings_store.dart';
import 'shortcuts/shortcut_service.dart';
import 'update/startup_update_check.dart';
import 'update/update_service.dart';
import 'usage/analytics.dart';
import 'usage/app_events.dart';
import 'usage/crash_reporter.dart';
import 'usage/performance_tracer.dart';
import 'usage/usage_collector.dart';

/// Every service the app uses, made once at start by `createAppServices`.
/// Screens reach it through `AppScope`, or a Bloc `RepositoryProvider` or
/// Riverpod provider in apps that use one (docs/STATE_MANAGEMENT.md).
class AppServices {
  AppServices({
    required this.env,
    required this.features,
    required this.settingsStore,
    this.appVersion = '',
    this.analytics = const NoAnalytics(),
    this.crashReporter = const NoCrashReporter(),
    this.performanceTracer = const NoPerformanceTracer(),
    this.remoteValues = const NoRemoteValues(),
    this.ads = const NoAds(),
    this.purchases = const NoPurchases(),
    this.auth = const NoAuth(),
    this.profiles = const NoProfiles(),
    this.review = const NoReview(),
    this.update = const NoUpdates(),
    this.updateRequired = false,
    this.reminders = const NoReminders(),
    this.push = const NoPush(),
    this.pushTokens = const NoPushTokens(),
    this.shortcuts = const NoShortcuts(),
    this.appLinks = const NoAppLinks(),
    this.inAppMessages = const NoInAppMessages(),
    this.deviceInfo = const NoDeviceInfo(),
    this.connection = const NoConnectionCheck(),
  });

  final AppEnv env;
  final FeatureFlags features;
  final SettingsStore settingsStore;

  /// The app's version and build, like `1.2.0 (12)`. Empty when unknown.
  final String appVersion;

  final Analytics analytics;
  final CrashReporter crashReporter;
  final PerformanceTracer performanceTracer;
  final RemoteValues remoteValues;
  final AdService ads;

  /// Which ads show where, from Remote Config.
  AdsConfig get adsConfig =>
      AdsConfig.parse(remoteValues.stringOf(AdsConfig.key));

  final PurchaseService purchases;
  final AuthService auth;
  final ProfileService profiles;
  final ReviewService review;

  /// Call its `moment(source)` after a good moment to ask for a rating in
  /// time.
  ReviewPrompter get reviewPrompter =>
      ReviewPrompter(review, settingsStore, events: AppEvents(analytics));

  final UpdateService update;

  StartupUpdateCheck get startupUpdateCheck => StartupUpdateCheck(update);

  /// This build is below the Remote Config minimum: the app shows only the
  /// Update screen.
  final bool updateRequired;

  final ReminderService reminders;

  /// The daily reminder's switch and time.
  DailyReminder get dailyReminder => DailyReminder(reminders, settingsStore);

  final PushService push;

  /// Where [pushRegistration] saves the token.
  final PushTokenStore pushTokens;

  /// Keeps this device's token saved for the signed-in user, and the
  /// Notifications switch. One for the app, started by startApp: it keeps
  /// its calls in order.
  late final PushRegistration pushRegistration = PushRegistration(
    push,
    pushTokens,
    auth,
    settingsStore,
  );

  /// App icon shortcuts.
  final ShortcutService shortcuts;

  /// Links on the app's domain that open a screen.
  final AppLinkService appLinks;

  /// Firebase In-App Messaging, real whenever Firebase started.
  final InAppMessageService inAppMessages;

  /// The popups on Home.
  HomeMessages get homeMessages => HomeMessages(inAppMessages, settingsStore);

  /// The device and OS a feedback carries.
  final DeviceInfoReader deviceInfo;

  /// Whether the device has a network.
  final ConnectionService connection;

  /// Whether the welcome pages were seen.
  Onboarding get onboarding => Onboarding(settingsStore);

  /// Asks to notify once, on the second start.
  PushPrompt get pushPrompt => PushPrompt(push, settingsStore);

  /// What the "Share usage data" switch turns on and off.
  List<UsageCollector> get usageCollectors => [
    analytics,
    crashReporter,
    performanceTracer,
  ];
}
