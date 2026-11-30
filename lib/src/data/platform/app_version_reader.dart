import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';

/// The app's version and build, like `1.2.0 (12)`. Empty when it cannot be
/// read.
Future<String> readAppVersion() async {
  try {
    final info = await PackageInfo.fromPlatform();
    return info.buildNumber.isEmpty
        ? info.version
        : '${info.version} (${info.buildNumber})';
  } on Object catch (error) {
    debugPrint('App version not read: $error');
    return '';
  }
}
