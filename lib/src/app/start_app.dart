import 'package:material_ui/material_ui.dart';

import '../core/features/feature.dart';
import '../presentation/app.dart';
import '../presentation/settings/settings_controller.dart';
import 'crash_hooks.dart';
import 'create_app_services.dart';

/// Starts the services and returns the app. Safe to run again after it
/// throws: `AppBootstrap` calls it again on Try again.
Future<Widget> startApp() async {
  final services = await createAppServices();
  installCrashHooks(services.crashReporter);
  final settings = await SettingsController.load(
    services.settingsStore,
    usageDataAvailable: services.features.isOn(Feature.usageData),
    usageCollectors: services.usageCollectors,
  );
  return App(services: services, settings: settings);
}
