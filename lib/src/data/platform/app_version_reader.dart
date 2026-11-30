import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';

/// The app's version as Settings shows it (`1.2.0 (12)`), its build
/// number (12) and its package name or bundle id. Empty and 0 when they
/// cannot be read.
typedef AppVersion = ({String label, int build, String packageName});

Future<AppVersion> readAppVersion() async {
  try {
    final info = await PackageInfo.fromPlatform();
    return (
      label: info.buildNumber.isEmpty
          ? info.version
          : '${info.version} (${info.buildNumber})',
      build: int.tryParse(info.buildNumber) ?? 0,
      packageName: info.packageName,
    );
  } on Object catch (error) {
    debugPrint('App version not read: $error');
    return (label: '', build: 0, packageName: '');
  }
}
