import 'package:material_ui/material_ui.dart';

import '../presentation/app.dart';
import '../presentation/settings/settings_controller.dart';
import 'create_app_services.dart';

/// Starts the services and returns the app. Safe to run again after it
/// throws: `AppBootstrap` calls it again on Try again.
Future<Widget> startApp() async {
  final services = await createAppServices();
  final settings = await SettingsController.load(services.settingsStore);
  return App(services: services, settings: settings);
}
