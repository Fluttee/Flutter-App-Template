import 'package:material_ui/material_ui.dart';

import '../domain/app_services.dart';
import 'ads/ad_views.dart';
import 'settings/settings_controller.dart';

/// Gives every screen the app's services and settings.
class AppScope extends InheritedWidget {
  const AppScope({
    required this.services,
    required this.settings,
    required super.child,
    this.adViews = const NoAdViews(),
    super.key,
  });

  final AppServices services;
  final SettingsController settings;

  /// Banner and native ads: widgets, so not on [services].
  final AdViews adViews;

  static AppScope of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'No AppScope above this context.');
    return scope!;
  }

  /// [of] without a dependency, for `initState`: the scope never changes
  /// while the app runs.
  static AppScope read(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'No AppScope above this context.');
    return scope!;
  }

  @override
  bool updateShouldNotify(AppScope oldWidget) =>
      services != oldWidget.services ||
      settings != oldWidget.settings ||
      adViews != oldWidget.adViews;
}
