import 'package:meta/meta.dart';

/// The device a feedback comes from.
@immutable
class DeviceInfo {
  const DeviceInfo({this.os = '', this.model = ''});

  /// Like `iOS 26.1` or `Android 16 (SDK 36)`. Empty when unknown.
  final String os;

  /// Like `iPhone 17 Pro` or `Google Pixel 9`. Empty when unknown.
  final String model;
}

/// Reads the device and its OS, for a feedback.
abstract interface class DeviceInfoReader {
  /// Empty values when unknown. Never throws.
  Future<DeviceInfo> read();
}

/// Nothing known: the feature off.
class NoDeviceInfo implements DeviceInfoReader {
  const NoDeviceInfo();

  @override
  Future<DeviceInfo> read() async => const DeviceInfo();
}

/// A set device: tests and the sample data build.
class MemoryDeviceInfo implements DeviceInfoReader {
  const MemoryDeviceInfo(this.info);

  final DeviceInfo info;

  @override
  Future<DeviceInfo> read() async => info;
}
