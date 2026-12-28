import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/features/feature.dart';
import '../domain/app_services.dart';
import '../presentation/app.dart';
import '../presentation/settings/settings_controller.dart';
import 'crash_hooks.dart';
import 'create_app_services.dart';
import 'google_ad_views.dart';

/// Starts the services and returns the app. Safe to run again after it
/// throws: `AppBootstrap` calls it again on Try again.
Future<Widget> startApp() async {
  final services = await createAppServices();
  final SettingsController settings;
  try {
    installCrashHooks(services.crashReporter);
    settings = await SettingsController.load(
      services.settingsStore,
      usageDataAvailable: services.features.isOn(Feature.usageData),
      usageCollectors: services.usageCollectors,
    );
  } on Object {
    // Try again makes new ones: these would still listen.
    services.ads.dispose();
    services.purchases.dispose();
    services.auth.dispose();
    rethrow;
  }
  if (services.features.isOn(Feature.usageData) && settings.shareUsageData) {
    unawaited(linkPurchasesToAnalytics(services.analytics, services.purchases));
  }
  // Also off while the user does not share usage data: it sends a device
  // id. A change in Settings applies on the next start.
  unawaited(
    services.inAppMessages.start(
      on:
          services.features.isOn(Feature.inAppMessages) &&
          settings.shareUsageData,
    ),
  );
  if (services.features.isOn(Feature.push)) {
    services.pushRegistration.start();
  }
  return App(
    services: services,
    settings: settings,
    adViews: adViewsFor(services.ads),
    onboardingDue: await onboardingDueFor(services),
  );
}

/// The welcome pages show on this start.
Future<bool> onboardingDueFor(AppServices services) async =>
    services.features.isOn(Feature.onboarding) &&
    await services.onboarding.isDue();
