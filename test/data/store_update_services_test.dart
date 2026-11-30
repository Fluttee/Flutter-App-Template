import 'package:flutter/services.dart';
import 'package:flutter_app_template/src/data/update/store_update_services.dart';
import 'package:flutter_app_template/src/domain/update/update_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_update_flutter/in_app_update_flutter.dart';

class _FakePlugin implements InAppUpdateFlutter {
  AppUpdateInfoAndroid? android;
  Object? iosAnswer;
  final shown = <String>[];

  @override
  Future<AppUpdateInfoAndroid> checkUpdateAndroid() async => android!;

  @override
  Future<AppUpdateInfoIos> checkUpdateIos() async => switch (iosAnswer) {
    final AppUpdateInfoIos info => info,
    final PlatformException error => throw error,
    _ => throw StateError('no answer'),
  };

  @override
  Future<void> showUpdateForIos({required String appStoreId}) async =>
      shown.add(appStoreId);

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName}');
}

AppUpdateInfoAndroid _android(
  UpdateAvailabilityAndroid availability,
  InstallStatusAndroid status,
) => AppUpdateInfoAndroid(
  updateAvailability: availability,
  updatePriority: 0,
  isImmediateUpdateAllowed: true,
  isFlexibleUpdateAllowed: true,
  installStatus: status,
);

AppUpdateInfoIos _ios(UpdateAvailabilityIos availability) => AppUpdateInfoIos(
  updateAvailability: availability,
  installedVersion: '1.0.0',
  storeVersion: '1.0.1',
  appStoreId: '123',
  storeUrl: 'https://apps.apple.com/app/id123',
  country: 'us',
);

void main() {
  group('PlayUpdateService', () {
    test('a finished download waits for a restart', () async {
      final plugin = _FakePlugin()
        ..android = _android(
          UpdateAvailabilityAndroid.updateAvailable,
          InstallStatusAndroid.downloaded,
        );
      final service = PlayUpdateService(packageName: 'app', plugin: plugin);
      final offered = service.downloaded.first;
      expect(await service.check(), UpdateCheck.downloaded);
      await offered;
    });

    test('maps what Play reports', () async {
      final plugin = _FakePlugin();
      final service = PlayUpdateService(packageName: 'app', plugin: plugin);
      Future<UpdateCheck> check(UpdateAvailabilityAndroid availability) {
        plugin.android = _android(availability, InstallStatusAndroid.unknown);
        return service.check();
      }

      expect(
        await check(UpdateAvailabilityAndroid.updateAvailable),
        UpdateCheck.available,
      );
      expect(
        await check(UpdateAvailabilityAndroid.updateNotAvailable),
        UpdateCheck.upToDate,
      );
      expect(
        await check(UpdateAvailabilityAndroid.unknown),
        UpdateCheck.failed,
      );
    });
  });

  group('AppStoreUpdateService', () {
    test('a build newer than the store is up to date', () async {
      final plugin = _FakePlugin()
        ..iosAnswer = _ios(UpdateAvailabilityIos.installedNewer);
      final service = AppStoreUpdateService(appStoreId: '', plugin: plugin);
      expect(await service.check(), UpdateCheck.upToDate);
    });

    test('an app not on the store is up to date', () async {
      final plugin = _FakePlugin()
        ..iosAnswer = PlatformException(code: 'APP_NOT_FOUND');
      final service = AppStoreUpdateService(appStoreId: '', plugin: plugin);
      expect(await service.check(), UpdateCheck.upToDate);
      // Nothing to open without an id.
      expect(await service.update(), UpdateStart.failed);
      expect(plugin.shown, isEmpty);
    });

    test('opens the looked-up page', () async {
      final plugin = _FakePlugin()
        ..iosAnswer = _ios(UpdateAvailabilityIos.updateAvailable);
      final service = AppStoreUpdateService(appStoreId: '', plugin: plugin);
      expect(await service.check(), UpdateCheck.available);
      expect(await service.update(), UpdateStart.started);
      expect(plugin.shown, ['123']);
    });
  });
}
