import 'dart:async';

import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:flutter/foundation.dart';

import '../../domain/remote/remote_values.dart';

/// Remote Config. [start] uses the values the last launch fetched and
/// fetches new ones for the next launch, so start-up never waits for the
/// network and values never change while the app runs.
class FirebaseRemoteValues implements RemoteValues {
  FirebaseRemoteValues._(this._config);

  final FirebaseRemoteConfig _config;

  /// [NoRemoteValues] when Remote Config cannot start.
  static Future<RemoteValues> start() async {
    try {
      final config = FirebaseRemoteConfig.instance;
      await config.setConfigSettings(
        RemoteConfigSettings(
          fetchTimeout: const Duration(seconds: 10),
          minimumFetchInterval: kReleaseMode
              ? const Duration(hours: 12)
              : const Duration(minutes: 1),
        ),
      );
      try {
        await config.activate().timeout(const Duration(seconds: 3));
      } on Object catch (error) {
        // Defaults for this run; still fetch for the next one.
        debugPrint('Remote Config not activated: $error');
      }
      unawaited(
        config.fetch().catchError((Object error) {
          debugPrint('Remote Config not fetched: $error');
        }),
      );
      return FirebaseRemoteValues._(config);
    } on Object catch (error) {
      debugPrint('Remote Config did not start: $error');
      return const NoRemoteValues();
    }
  }

  @override
  bool? boolOf(String key) => _fetched(key)?.asBool();

  @override
  int? intOf(String key) {
    final value = _fetched(key);
    return value == null ? null : int.tryParse(value.asString().trim());
  }

  @override
  String? stringOf(String key) => _fetched(key)?.asString();

  /// Null for a key the console does not set.
  RemoteConfigValue? _fetched(String key) {
    try {
      final value = _config.getValue(key);
      return value.source == ValueSource.valueRemote ? value : null;
    } on Object catch (_) {
      return null;
    }
  }
}
