import 'package:flutter/services.dart';
import 'package:flutter_app_template/src/data/update/store_update_services.dart';
import 'package:flutter_app_template/src/domain/settings/settings_store.dart';
import 'package:flutter_app_template/src/domain/update/update_service.dart';
import 'package:flutter_app_template/src/domain/update/update_wait.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_update_flutter/in_app_update_flutter.dart';

class _FakePlugin implements InAppUpdateFlutter {
  AppUpdateInfoAndroid? android;
  Object? iosAnswer;
  final shown = <String>[];
  UpdateResultAndroid flexible = UpdateResultAndroid.success;
  int flexibleStarts = 0;

  @override
  Future<UpdateResultAndroid> startFlexibleUpdateAndroid({
    bool allowAssetPackDeletion = false,
  }) async {
    flexibleStarts++;
    return flexible;
  }

  @override
  Stream<InstallStateAndroid> get installStateStreamAndroid =>
      const Stream.empty();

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
  InstallStatusAndroid status, {
  int? staleDays,
}) => AppUpdateInfoAndroid(
  updateAvailability: availability,
  clientVersionStalenessDays: staleDays,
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

class _BrokenStore implements SettingsStore {
  @override
  Future<String?> read(String key) async => throw StateError('disk');

  @override
  Future<void> write(String key, String? value) async =>
      throw StateError('disk');

  @override
  Future<void> clear() async {}
}

void main() {
  group('PlayUpdateService', () {
    test('a finished download waits for a restart', () async {
      final plugin = _FakePlugin()
        ..android = _android(
          UpdateAvailabilityAndroid.updateAvailable,
          InstallStatusAndroid.downloaded,
        );
      final service = PlayUpdateService(
        packageName: 'app',
        plugin: plugin,
        wait: UpdateWait(MemorySettingsStore()),
      );
      final offered = service.downloaded.first;
      expect(await service.check(), UpdateCheck.downloaded);
      await offered;
    });

    test('maps what Play reports', () async {
      final plugin = _FakePlugin();
      final service = PlayUpdateService(
        packageName: 'app',
        plugin: plugin,
        wait: UpdateWait(MemorySettingsStore()),
      );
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

  group('PlayUpdateService waits', () {
    final now = DateTime.utc(2026, 12, 14);
    late _FakePlugin plugin;
    late MemorySettingsStore store;
    var clock = DateTime.utc(2026, 12, 14);

    PlayUpdateService service({int askAfter = 7, int pause = 7}) =>
        PlayUpdateService(
          packageName: 'app',
          plugin: plugin,
          wait: UpdateWait(
            store,
            askAfterDays: askAfter,
            pauseDays: pause,
            now: () => clock,
          ),
        );

    void play(
      int? staleDays, {
      InstallStatusAndroid status = InstallStatusAndroid.unknown,
      UpdateAvailabilityAndroid availability =
          UpdateAvailabilityAndroid.updateAvailable,
    }) => plugin.android = _android(availability, status, staleDays: staleDays);

    setUp(() {
      plugin = _FakePlugin();
      store = MemorySettingsStore();
      clock = now;
    });

    test('waits below the days, asks at them', () async {
      play(6);
      expect(await service().check(automatic: true), UpdateCheck.postponed);
      play(7);
      expect(await service().check(automatic: true), UpdateCheck.available);
    });

    test('unknown age counts as 0', () async {
      play(null);
      expect(await service().check(automatic: true), UpdateCheck.postponed);
      expect(
        await service(askAfter: 0).check(automatic: true),
        UpdateCheck.available,
      );
    });

    test('a manual check never waits', () async {
      play(0);
      expect(await service().check(), UpdateCheck.available);
      await store.write(UpdateWait.declinedAtKey, now.toIso8601String());
      expect(await service().check(), UpdateCheck.available);
    });

    test('a download never waits', () async {
      play(0, status: InstallStatusAndroid.downloaded);
      expect(await service().check(automatic: true), UpdateCheck.downloaded);
      for (final status in [
        InstallStatusAndroid.downloading,
        InstallStatusAndroid.pending,
        InstallStatusAndroid.installing,
      ]) {
        play(0, status: status);
        expect(await service().check(automatic: true), UpdateCheck.inProgress);
      }
      play(
        0,
        availability:
            UpdateAvailabilityAndroid.developerTriggeredUpdateInProgress,
      );
      expect(await service().check(automatic: true), UpdateCheck.available);
    });

    test('a decline pauses the automatic check, then it ends', () async {
      play(30);
      plugin.flexible = UpdateResultAndroid.userCanceled;
      expect(await service().update(background: true), UpdateStart.declined);
      clock = now.add(const Duration(days: 3));
      expect(await service().check(automatic: true), UpdateCheck.postponed);
      clock = now.add(const Duration(days: 7));
      expect(await service().check(automatic: true), UpdateCheck.available);
    });

    test('0 days of pause never pauses', () async {
      play(30);
      plugin.flexible = UpdateResultAndroid.userCanceled;
      await service(pause: 0).update(background: true);
      expect(
        await service(pause: 0).check(automatic: true),
        UpdateCheck.available,
      );
    });

    test('a failed save still returns the decline', () async {
      plugin.flexible = UpdateResultAndroid.userCanceled;
      final broken = PlayUpdateService(
        packageName: 'app',
        plugin: plugin,
        wait: UpdateWait(_BrokenStore()),
      );
      expect(await broken.update(background: true), UpdateStart.declined);
    });

    test('a started update does not pause', () async {
      play(30);
      expect(await service().update(background: true), UpdateStart.started);
      expect(await service().check(automatic: true), UpdateCheck.available);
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
