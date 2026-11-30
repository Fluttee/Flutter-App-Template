/// The path of the links that open the app:
/// `https://<APP_LINK_HOST>/open?screen=<name>`. The Android intent filter,
/// the iOS site file (`landing/.well-known`) and the fallback page
/// (`landing/open.html`) use the same path.
const appLinkPath = '/open';

final _screenName = RegExp(r'^[a-z0-9-]+$');

/// The route an app link asks for (`/settings` for `?screen=settings`), or
/// null when [uri] is not a link of this app on [host].
String? appLinkRouteOf(Uri uri, {required String host}) {
  if (host.isEmpty ||
      uri.scheme != 'https' ||
      uri.host != host.toLowerCase() ||
      uri.hasPort ||
      uri.path != appLinkPath) {
    return null;
  }
  final screen = uri.queryParameters['screen'];
  return screen != null && _screenName.hasMatch(screen) ? '/$screen' : null;
}
