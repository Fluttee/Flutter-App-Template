import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';

import '../../domain/feedback/device_info_reader.dart';

/// The device and OS through device_info_plus. No ids: model and OS only.
class PluginDeviceInfo implements DeviceInfoReader {
  PluginDeviceInfo([DeviceInfoPlugin? plugin])
    : _plugin = plugin ?? DeviceInfoPlugin();

  final DeviceInfoPlugin _plugin;

  @override
  Future<DeviceInfo> read() async {
    try {
      return deviceInfoOf(await _plugin.deviceInfo);
    } on Object catch (error) {
      debugPrint('Device info not read: $error');
      return const DeviceInfo();
    }
  }
}

/// The OS and model of [info], from the plugin's platform type.
@visibleForTesting
DeviceInfo deviceInfoOf(BaseDeviceInfo info) => switch (info) {
  AndroidDeviceInfo() => DeviceInfo(
    os: 'Android ${info.version.release} (SDK ${info.version.sdkInt})',
    model: '${info.manufacturer} ${info.model}',
  ),
  IosDeviceInfo() => DeviceInfo(
    os: '${info.systemName} ${info.systemVersion}',
    model: info.modelName,
  ),
  MacOsDeviceInfo() => DeviceInfo(
    os: 'macOS ${info.majorVersion}.${info.minorVersion}.${info.patchVersion}',
    model: info.modelName,
  ),
  WindowsDeviceInfo() => DeviceInfo(
    os: '${info.productName} ${info.displayVersion}'.trim(),
  ),
  LinuxDeviceInfo() => DeviceInfo(os: info.prettyName),
  WebBrowserInfo() => DeviceInfo(
    os: 'Web ${info.platform ?? ''}'.trim(),
    model: info.browserName.name,
  ),
  _ => const DeviceInfo(),
};
