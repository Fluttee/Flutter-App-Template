import 'package:flutter_app_template/src/core/env/app_env.dart';
import 'package:flutter_app_template/src/core/features/feature.dart';
import 'package:flutter_app_template/src/core/features/feature_flags.dart';
import 'package:flutter_app_template/src/domain/account/auth_service.dart';
import 'package:flutter_app_template/src/domain/account/profile_service.dart';
import 'package:flutter_app_template/src/domain/ads/ad_service.dart';
import 'package:flutter_app_template/src/domain/app_services.dart';
import 'package:flutter_app_template/src/domain/feedback/device_info_reader.dart';
import 'package:flutter_app_template/src/domain/links/app_link_service.dart';
import 'package:flutter_app_template/src/domain/messages/in_app_message_service.dart';
import 'package:flutter_app_template/src/domain/network/connection_service.dart';
import 'package:flutter_app_template/src/domain/purchases/purchase_service.dart';
import 'package:flutter_app_template/src/domain/push/push_service.dart';
import 'package:flutter_app_template/src/domain/reminders/reminder_service.dart';
import 'package:flutter_app_template/src/domain/remote/remote_values.dart';
import 'package:flutter_app_template/src/domain/review/review_service.dart';
import 'package:flutter_app_template/src/domain/settings/settings_store.dart';
import 'package:flutter_app_template/src/domain/shortcuts/shortcut_service.dart';
import 'package:flutter_app_template/src/domain/update/update_service.dart';
import 'package:flutter_app_template/src/domain/usage/analytics.dart';
import 'package:flutter_app_template/src/presentation/ads/ad_views.dart';
import 'package:flutter_app_template/src/presentation/app.dart';
import 'package:flutter_app_template/src/presentation/router/app_router.dart';
import 'package:flutter_app_template/src/presentation/settings/settings_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Services for a test: every feature enabled, configured by [env] (only
/// the Firebase ones by default, on Noop services), settings in memory.
AppServices testServices({
  AppEnv env = AppEnv.empty,
  FeatureFlags? features,
  SettingsStore? settingsStore,
  String appVersion = '1.0.0 (1)',
  Analytics analytics = const NoAnalytics(),
  RemoteValues remoteValues = const NoRemoteValues(),
  AdService ads = const NoAds(),
  PurchaseService purchases = const NoPurchases(),
  AuthService auth = const NoAuth(),
  ProfileService profiles = const NoProfiles(),
  ReviewService review = const NoReview(),
  UpdateService update = const NoUpdates(),
  bool updateRequired = false,
  ReminderService reminders = const NoReminders(),
  PushService push = const NoPush(),
  ShortcutService shortcuts = const NoShortcuts(),
  AppLinkService appLinks = const NoAppLinks(),
  InAppMessageService inAppMessages = const NoInAppMessages(),
  DeviceInfoReader deviceInfo = const NoDeviceInfo(),
  ConnectionService connection = const NoConnectionCheck(),
}) => AppServices(
  env: env,
  features:
      features ??
      FeatureFlags(
        enabled: Feature.values.toSet(),
        configured: env.configuredFeatures,
      ),
  settingsStore: settingsStore ?? MemorySettingsStore(),
  appVersion: appVersion,
  analytics: analytics,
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
  shortcuts: shortcuts,
  appLinks: appLinks,
  inAppMessages: inAppMessages,
  deviceInfo: deviceInfo,
  connection: connection,
);

/// Pumps the started app (no splash) at [location].
Future<SettingsController> pumpTestApp(
  WidgetTester tester, {
  AppServices? services,
  AdViews adViews = const NoAdViews(),
  String location = AppRoutes.home,
  bool onboardingDue = false,
}) async {
  final appServices = services ?? testServices();
  final settings = await SettingsController.load(
    appServices.settingsStore,
    usageDataAvailable: appServices.features.isOn(Feature.usageData),
    usageCollectors: appServices.usageCollectors,
  );
  await tester.pumpWidget(
    App(
      // A new state each pump: the router keeps its first location.
      key: UniqueKey(),
      services: appServices,
      settings: settings,
      adViews: adViews,
      initialLocation: location,
      onboardingDue: onboardingDue,
    ),
  );
  await tester.pumpAndSettle();
  return settings;
}
