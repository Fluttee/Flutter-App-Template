import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';

import '../../domain/network/connection_service.dart';

/// The network state through connectivity_plus.
class PluginConnection implements ConnectionService {
  PluginConnection([Connectivity? plugin]) : _plugin = plugin ?? Connectivity();

  final Connectivity _plugin;

  @override
  Stream<bool> get online async* {
    try {
      yield isOnlineOf(await _plugin.checkConnectivity());
    } on Object catch (error) {
      debugPrint('Connection not read: $error');
    }
    yield* _plugin.onConnectivityChanged
        .map(isOnlineOf)
        .handleError(
          (Object error) => debugPrint('Connection not read: $error'),
        );
  }
}

/// Online unless every result is none. An empty list is unknown: online,
/// so the app never warns for nothing.
@visibleForTesting
bool isOnlineOf(List<ConnectivityResult> results) =>
    results.isEmpty ||
    results.any((result) => result != ConnectivityResult.none);
