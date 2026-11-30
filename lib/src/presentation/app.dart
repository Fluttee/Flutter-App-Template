import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/features/feature.dart';
import '../domain/app_services.dart';
import 'ads/ad_views.dart';
import 'app_scope.dart';
import 'connection_bar.dart';
import 'features/update/update_required_screen.dart';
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
    this.adViews = const NoAdViews(),
    this.initialLocation = AppRoutes.home,
    this.onboardingDue = false,
    super.key,
  });

  final AppServices services;
  final SettingsController settings;
  final AdViews adViews;

  /// The first page, for tests.
  final String initialLocation;

  /// Shows the welcome pages before anything else.
  final bool onboardingDue;

  @override
  State<App> createState() => _AppState();
}

class _AppState extends State<App> {
  late final _onboarding = ValueNotifier(widget.onboardingDue);
  late final GoRouter _router = createAppRouter(
    initialLocation: widget.initialLocation,
    onboarding: _onboarding,
  );
  String? _lastScreen;

  @override
  void initState() {
    super.initState();
    _router.routerDelegate.addListener(_logScreen);
    WidgetsBinding.instance.addPostFrameCallback((_) => _logScreen());
  }

  @override
  void dispose() {
    _router.routerDelegate.removeListener(_logScreen);
    _router.dispose();
    _onboarding.dispose();
    super.dispose();
  }

  /// Logs the route pattern (`/settings`), never the location, which can
  /// hold ids.
  void _logScreen() {
    final String? screen;
    try {
      screen = _router.state.fullPath;
    } on Object catch (_) {
      // No match, for example an unknown deep link.
      return;
    }
    if (!mounted || screen == null || screen == _lastScreen) {
      return;
    }
    _lastScreen = screen;
    unawaited(widget.services.analytics.logScreen(screen));
  }

  @override
  Widget build(BuildContext context) {
    final settings = widget.settings;
    return AppScope(
      services: widget.services,
      settings: settings,
      adViews: widget.adViews,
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
          // Below the minimum build, nothing else of the app shows.
          builder: (context, child) => SystemBarsRegion(
            child: widget.services.updateRequired
                ? const UpdateRequiredScreen()
                : withKeyboardDismiss(
                    widget.services.features.isOn(Feature.connectionBar)
                        ? ConnectionBar(
                            connection: widget.services.connection,
                            child: child!,
                          )
                        : child!,
                  ),
          ),
        ),
      ),
    );
  }
}
