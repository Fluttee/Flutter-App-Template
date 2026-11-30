import 'dart:async';

/// Whether the device has a network: Wi-Fi, mobile data, Ethernet or a VPN.
/// A network does not prove the internet answers.
abstract interface class ConnectionService {
  /// The state now, then each change. Never errors.
  Stream<bool> get online;
}

/// Always online: the feature off.
class NoConnectionCheck implements ConnectionService {
  const NoConnectionCheck();

  @override
  Stream<bool> get online => const Stream.empty();
}

/// A set state: tests and the sample data build.
class MemoryConnection implements ConnectionService {
  final _online = StreamController<bool>.broadcast();

  @override
  Stream<bool> get online => _online.stream;

  /// The network came or went.
  void set({required bool online}) => _online.add(online);
}
