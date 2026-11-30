import 'package:flutter/foundation.dart';
import 'package:go_router/go_router.dart';

import '../features/account/account_screen.dart';
import '../features/account/sign_in_screen.dart';
import '../features/dev_tools/dev_tools_screen.dart';
import '../features/home/home_screen.dart';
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
}

/// The router. Made once per app, not per build.
GoRouter createAppRouter({String initialLocation = AppRoutes.home}) => GoRouter(
  initialLocation: initialLocation,
  routes: [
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
