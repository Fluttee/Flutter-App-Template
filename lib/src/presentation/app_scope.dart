import 'package:material_ui/material_ui.dart';

import '../domain/app_services.dart';
import 'settings/settings_controller.dart';

/// Gives every screen the app's services and settings.
class AppScope extends InheritedWidget {
  const AppScope({
    required this.services,
    required this.settings,
    required super.child,
    super.key,
  });

  final AppServices services;
  final SettingsController settings;

  static AppScope of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'No AppScope above this context.');
    return scope!;
  }

  @override
  bool updateShouldNotify(AppScope oldWidget) =>
      services != oldWidget.services || settings != oldWidget.settings;
}
