import 'package:flutter/foundation.dart';
import 'package:go_router/go_router.dart';

import '../features/account/account_screen.dart';
import '../features/account/sign_in_screen.dart';
import '../features/dev_tools/dev_tools_screen.dart';
import '../features/home/home_screen.dart';
import '../features/onboarding/onboarding_screen.dart';
import '../features/pro/pro_screen.dart';
import '../features/settings/settings_screen.dart';

/// The app's paths. The others sit over Home, so Back returns there.
abstract final class AppRoutes {
  static const home = '/';
  static const settings = '/settings';

  /// The paywall.
  static const pro = '/pro';

  /// Closes with `true` once signed in. `?again=true` before a delete.
  static const signIn = '/sign-in';

  /// The signed-in user's profile, Sign out and Delete account.
  static const account = '/account';

  /// Debug and profile builds only.
  static const devTools = '/dev-tools';

  /// The welcome pages. Every path leads here while they are due.
  static const welcome = '/welcome';
}

/// The router. Made once per app, not per build. While [onboarding] is
/// true, every path goes to the welcome pages, which set it to false.
GoRouter createAppRouter({
  String initialLocation = AppRoutes.home,
  ValueNotifier<bool>? onboarding,
}) => GoRouter(
  initialLocation: initialLocation,
  refreshListenable: onboarding,
  redirect: (context, state) {
    final due = onboarding?.value ?? false;
    final atWelcome = state.matchedLocation == AppRoutes.welcome;
    if (due && !atWelcome) {
      return AppRoutes.welcome;
    }
    return !due && atWelcome ? AppRoutes.home : null;
  },
  routes: [
    // Not under Home: Home's prompts wait until the pages are done, and so
    // do the link and the push that started the app. A push tapped or a
    // link opened while the pages show is dropped.
    GoRoute(
      path: AppRoutes.welcome,
      builder: (context, state) =>
          OnboardingScreen(onDone: () => onboarding?.value = false),
    ),
    GoRoute(
      path: AppRoutes.home,
      builder: (context, state) => const HomeScreen(),
      routes: [
        GoRoute(
          path: AppRoutes.settings.substring(1),
          builder: (context, state) => const SettingsScreen(),
        ),
        GoRoute(
          path: AppRoutes.pro.substring(1),
          builder: (context, state) => const ProScreen(),
        ),
        GoRoute(
          path: AppRoutes.signIn.substring(1),
          builder: (context, state) =>
              SignInScreen(again: state.uri.queryParameters['again'] == 'true'),
        ),
        GoRoute(
          path: AppRoutes.account.substring(1),
          builder: (context, state) => const AccountScreen(),
        ),
        if (!kReleaseMode)
          GoRoute(
            path: AppRoutes.devTools.substring(1),
            builder: (context, state) => const DevToolsScreen(),
          ),
      ],
    ),
  ],
);
