import 'package:flutter_app_template/src/core/env/app_env.dart';
import 'package:flutter_app_template/src/core/features/feature.dart';
import 'package:flutter_app_template/src/core/features/feature_flags.dart';
import 'package:flutter_app_template/src/domain/app_services.dart';
import 'package:flutter_app_template/src/domain/settings/settings_store.dart';
import 'package:flutter_app_template/src/presentation/app.dart';
import 'package:flutter_app_template/src/presentation/router/app_router.dart';
import 'package:flutter_app_template/src/presentation/settings/settings_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Services for a test: every feature in `appFeatures`, configured by [env]
/// (none by default), settings in memory.
AppServices testServices({
  AppEnv env = AppEnv.empty,
  FeatureFlags? features,
  SettingsStore? settingsStore,
  String appVersion = '1.0.0 (1)',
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
);

/// Pumps the started app (no splash) at [location].
Future<SettingsController> pumpTestApp(
  WidgetTester tester, {
  AppServices? services,
  String location = AppRoutes.home,
}) async {
  final appServices = services ?? testServices();
  final settings = await SettingsController.load(appServices.settingsStore);
  await tester.pumpWidget(
    App(
      // A new state each pump: the router keeps its first location.
      key: UniqueKey(),
      services: appServices,
      settings: settings,
      initialLocation: location,
    ),
  );
  await tester.pumpAndSettle();
  return settings;
}
