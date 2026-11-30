import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../domain/app_services.dart';
import 'app_scope.dart';
import 'keyboard_dismiss.dart';
import 'l10n.dart';
import 'router/app_router.dart';
import 'settings/settings_controller.dart';
import 'theme/app_theme.dart';

/// The started app: its services, settings and router.
class App extends StatefulWidget {
  const App({
    required this.services,
    required this.settings,
    this.initialLocation = AppRoutes.home,
    super.key,
  });

  final AppServices services;
  final SettingsController settings;

  /// The first page, for tests.
  final String initialLocation;

  @override
  State<App> createState() => _AppState();
}

class _AppState extends State<App> {
  late final GoRouter _router = createAppRouter(
    initialLocation: widget.initialLocation,
  );

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settings = widget.settings;
    return AppScope(
      services: widget.services,
      settings: settings,
      child: ListenableBuilder(
        listenable: settings,
        builder: (context, _) => MaterialApp.router(
          debugShowCheckedModeBanner: false,
          onGenerateTitle: (context) => context.l10n.appTitle,
          theme: appTheme(Brightness.light),
          darkTheme: appTheme(Brightness.dark),
          themeMode: settings.themeMode,
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: settings.locale,
          localeListResolutionCallback: (locales, _) => resolveLocale(locales),
          routerConfig: _router,
          builder: (context, child) => withKeyboardDismiss(child!),
        ),
      ),
    );
  }
}
