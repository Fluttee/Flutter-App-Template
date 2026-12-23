import 'dart:async';

import 'push_service.dart';

/// The pushes the user tapped, each one once.
///
/// When the system closed the app in the background, the tap that starts it
/// again can come before a screen listens to [opened]: it waits for [first].
class PushTaps {
  final _opened = StreamController<PushMessage>.broadcast();

  /// Ids already opened: the same tap can come twice on a cold start.
  final _seen = <String>{};
  PushMessage? _waiting;

  Stream<PushMessage> get opened => _opened.stream;

  void add(PushMessage message) {
    if (!_opened.hasListener) {
      _waiting = message;
    } else if (_firstTime(message)) {
      _opened.add(message);
    }
  }

  /// The push that opened the app: the tap that waited, else [launch], the
  /// one the system started the app with. Null when it was opened already.
  PushMessage? first(PushMessage? launch) {
    final message = _waiting ?? launch;
    _waiting = null;
    return message != null && _firstTime(message) ? message : null;
  }

  bool _firstTime(PushMessage message) {
    final id = message.id;
    return id == null || _seen.add(id);
  }
}
