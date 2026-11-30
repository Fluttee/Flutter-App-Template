import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart';

import '../../domain/links/app_link_service.dart';

/// App links through the app_links plugin. Its stream also brings the link
/// that started the app.
class PluginAppLinks implements AppLinkService {
  PluginAppLinks([AppLinks? plugin]) : _plugin = plugin ?? AppLinks();

  final AppLinks _plugin;

  @override
  Stream<Uri> get opened => _plugin.uriLinkStream.handleError(
    (Object error) => debugPrint('App link not read: $error'),
  );
}
