import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:in_app_update_flutter/in_app_update_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../domain/update/update_service.dart';
import '../../domain/update/update_wait.dart';

/// Offline lookups can hang.
const _checkTimeout = Duration(seconds: 15);

/// Google Play's in-app updates. Works only for an app installed from Play:
/// a debug or side-loaded build fails the check.
class PlayUpdateService implements UpdateService {
  /// [packageName] opens the Play page when the in-app update cannot run.
  /// [wait] holds the automatic check back (see `UpdateWait`).
  PlayUpdateService({
    required this.packageName,
    required this.wait,
    InAppUpdateFlutter? plugin,
  }) : _plugin = plugin ?? InAppUpdateFlutter();

  final String packageName;
  final UpdateWait wait;
  final InAppUpdateFlutter _plugin;
  final _downloaded = StreamController<void>.broadcast();
  // ignore: cancel_subscriptions, the service lives as long as the app.
  StreamSubscription<InstallStateAndroid>? _installStates;

  @override
  bool get checksByItself => true;

  @override
  Future<UpdateCheck> check({bool automatic = false}) async {
    try {
      final info = await _plugin.checkUpdateAndroid().timeout(_checkTimeout);
      if (info.installStatus == InstallStatusAndroid.downloaded) {
        // Downloaded on an earlier run and not installed yet: Play reports
        // it as available, and starting it again would ask again.
        _downloaded.add(null);
        return UpdateCheck.downloaded;
      }
      if (info.installStatus == InstallStatusAndroid.downloading ||
          info.installStatus == InstallStatusAndroid.pending ||
          info.installStatus == InstallStatusAndroid.installing) {
        return UpdateCheck.inProgress;
      }
      return switch (info.updateAvailability) {
        // Let Play's own auto-update land first, and respect a "No thanks".
        UpdateAvailabilityAndroid.updateAvailable =>
          automatic &&
                  (!wait.isStaleEnough(info.clientVersionStalenessDays) ||
                      await wait.isPaused())
              ? UpdateCheck.postponed
              : UpdateCheck.available,
        // Resuming a stalled update never waits.
        UpdateAvailabilityAndroid.developerTriggeredUpdateInProgress =>
          UpdateCheck.available,
        UpdateAvailabilityAndroid.updateNotAvailable => UpdateCheck.upToDate,
        UpdateAvailabilityAndroid.unknown => UpdateCheck.failed,
      };
    } on Object catch (error) {
      debugPrint('Update check failed: $error');
      return UpdateCheck.failed;
    }
  }

  @override
  Future<UpdateStart> update({bool background = false}) async {
    try {
      // No timeout: these return when the user answers Play's prompt, and
      // the full-screen one only after the install.
      if (background) {
        _installStates ??= _plugin.installStateStreamAndroid.listen((state) {
          if (state.status == InstallStatusAndroid.downloaded) {
            _downloaded.add(null);
          }
        }, onError: (Object error) => debugPrint('Install state: $error'));
        final result = await _plugin.startFlexibleUpdateAndroid();
        if (result == UpdateResultAndroid.userCanceled) {
          await wait.rememberDecline();
        }
        return _startOf(result);
      }
      final result = await _plugin.startImmediateUpdateAndroid();
      if (result == UpdateResultAndroid.inAppUpdateFailed) {
        return await _openPlayPage();
      }
      return _startOf(result);
    } on PlatformException catch (error) {
      debugPrint('Update failed: $error');
      // Not installed from Play, or Play cannot update it in the app.
      return background ? UpdateStart.failed : await _openPlayPage();
    }
  }

  static UpdateStart _startOf(UpdateResultAndroid result) => switch (result) {
    UpdateResultAndroid.success => UpdateStart.started,
    UpdateResultAndroid.userCanceled => UpdateStart.declined,
    UpdateResultAndroid.inAppUpdateFailed => UpdateStart.failed,
  };

  Future<UpdateStart> _openPlayPage() async {
    try {
      final opened = await launchUrl(
        Uri.https('play.google.com', '/store/apps/details', {
          'id': packageName,
        }),
        mode: LaunchMode.externalApplication,
      );
      return opened ? UpdateStart.started : UpdateStart.failed;
    } on Object catch (error) {
      debugPrint('Play page failed: $error');
      return UpdateStart.failed;
    }
  }

  @override
  Stream<void> get downloaded => _downloaded.stream;

  @override
  Future<bool> install() async {
    try {
      await _plugin.completeUpdateAndroid();
      return true;
    } on Object catch (error) {
      debugPrint('Install failed: $error');
      return false;
    }
  }
}

/// The App Store lookup by bundle id, and the store page over the app.
/// Works once the app is live on the App Store in the user's country.
class AppStoreUpdateService implements UpdateService {
  /// [appStoreId] (`APP_STORE_ID`) opens the page when the lookup fails;
  /// a lookup gives the id itself.
  AppStoreUpdateService({required this.appStoreId, InAppUpdateFlutter? plugin})
    : _plugin = plugin ?? InAppUpdateFlutter();

  final String appStoreId;
  final InAppUpdateFlutter _plugin;

  /// From the last lookup, else [appStoreId].
  String? _lookedUpId;

  String get _storeId => _lookedUpId ?? appStoreId;

  @override
  bool get checksByItself => false;

  @override
  Future<UpdateCheck> check({bool automatic = false}) async {
    try {
      final info = await _plugin.checkUpdateIos().timeout(_checkTimeout);
      _lookedUpId = info.appStoreId;
      return switch (info.updateAvailability) {
        UpdateAvailabilityIos.updateAvailable => UpdateCheck.available,
        // A TestFlight or Xcode build newer than the store, or a version
        // this iOS cannot run: nothing to update to.
        UpdateAvailabilityIos.updateNotAvailable ||
        UpdateAvailabilityIos.installedNewer ||
        UpdateAvailabilityIos.updateIncompatible => UpdateCheck.upToDate,
      };
    } on PlatformException catch (error) {
      // Not on the App Store yet, or not in this country: TestFlight
      // updates its own builds.
      if (error.code == 'APP_NOT_FOUND') {
        return UpdateCheck.upToDate;
      }
      debugPrint('Update check failed: $error');
      return UpdateCheck.failed;
    } on Object catch (error) {
      debugPrint('Update check failed: $error');
      return UpdateCheck.failed;
    }
  }

  @override
  Future<UpdateStart> update({bool background = false}) async {
    if (_storeId.isEmpty) {
      await check();
    }
    final id = _storeId;
    if (id.isEmpty) {
      return UpdateStart.failed;
    }
    try {
      // Loads the product first, then returns once the page shows.
      await _plugin.showUpdateForIos(appStoreId: id).timeout(_checkTimeout * 4);
      return UpdateStart.started;
    } on Object catch (error) {
      debugPrint('App Store page failed: $error');
      return UpdateStart.failed;
    }
  }

  @override
  Stream<void> get downloaded => const Stream.empty();

  @override
  Future<bool> install() async => false;
}
