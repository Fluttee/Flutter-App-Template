import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter_app_template/src/data/feedback/plugin_device_info.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('reads the OS and model, no ids', () {
    final ios = deviceInfoOf(
      IosDeviceInfo.fromMap(const {
        'name': 'My phone',
        'systemName': 'iOS',
        'systemVersion': '26.1',
        'model': 'iPhone',
        'modelName': 'iPhone 17 Pro',
        'localizedModel': 'iPhone',
        'identifierForVendor': 'id',
        'isPhysicalDevice': true,
        'isiOSAppOnMac': false,
        'isiOSAppOnVision': false,
        'physicalRamSize': 0,
        'availableRamSize': 0,
        'freeDiskSize': 0,
        'totalDiskSize': 0,
        'utsname': {
          'sysname': '',
          'nodename': '',
          'release': '',
          'version': '',
          'machine': 'iPhone18,1',
        },
      }),
    );
    expect(ios.os, 'iOS 26.1');
    expect(ios.model, 'iPhone 17 Pro');
  });

  test('an unknown platform reads as empty', () {
    final info = deviceInfoOf(BaseDeviceInfo(const {}));
    expect(info.os, isEmpty);
    expect(info.model, isEmpty);
  });
}
