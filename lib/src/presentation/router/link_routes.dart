import 'dart:async';

import 'package:go_router/go_router.dart';

import 'app_router.dart';

/// The screens a push, an app icon shortcut, a link or an in-app message
/// may open. Anything else is ignored: these come from outside the app.
const linkRoutes = {AppRoutes.settings};

/// Opens [route] over Home when it is one of [linkRoutes]; false otherwise.
bool openLinkRoute(GoRouter router, String? route) {
  if (route == null || !linkRoutes.contains(route)) {
    return false;
  }
  // Already open: a second copy would need two Backs.
  if (router.state.matchedLocation != route) {
    unawaited(router.push(route));
  }
  return true;
}
