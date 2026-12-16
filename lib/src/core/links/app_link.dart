/// The path of the links that open the app:
/// `https://<APP_LINK_HOST>/open?screen=<name>`. The Android intent filter,
/// the iOS site file (`landing/.well-known`) and the fallback page
/// (`landing/open.html`) use the same path.
const appLinkPath = '/open';

/// The app's own scheme: `<scheme>://open/<name>` opens a screen too, with
/// no domain to set up (an App Store In-App Event needs such a link).
/// `Info.plist` and `AndroidManifest.xml` hold the same name, and
/// `tool/new_app.sh` renames all three. Another app can claim the same
/// scheme: never put a code or a token in these links.
const appLinkScheme = 'flutterapptemplate';

/// What follows the scheme: `<scheme>://open/<name>`.
const appLinkSchemeHost = 'open';

final _screenName = RegExp(r'^[a-z0-9-]+$');

/// The route a link asks for (`/settings` for `<scheme>://open/settings` and
/// for `?screen=settings` on [host]), or null when [uri] is not a link of
/// this app. [host] is empty in an app without a domain.
String? appLinkRouteOf(Uri uri, {required String host}) {
  final screen = switch (uri.scheme) {
    appLinkScheme => _schemeScreenOf(uri),
    'https' => _siteScreenOf(uri, host.toLowerCase()),
    _ => null,
  };
  return screen != null && _screenName.hasMatch(screen) ? '/$screen' : null;
}

String? _schemeScreenOf(Uri uri) => uri.authority == appLinkSchemeHost
    ? switch (uri.pathSegments) {
        [final name] => name,
        _ => null,
      }
    : null;

String? _siteScreenOf(Uri uri, String host) =>
    host.isNotEmpty &&
        uri.host == host &&
        !uri.hasPort &&
        uri.path == appLinkPath
    ? uri.queryParameters['screen']
    : null;
