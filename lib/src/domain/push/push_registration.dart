import 'dart:async';

import '../account/auth_service.dart';
import '../settings/settings_store.dart';
import 'push_service.dart';

/// Keeps this device's token saved for the signed-in user, so send-push
/// reaches them, and forgets it on a sign-out, so a shared device does not
/// get the last user's pushes.
class PushRegistration {
  PushRegistration(this._push, this._tokens, this._auth, this._store);

  final PushService _push;
  final PushTokenStore _tokens;
  final AuthService _auth;
  final SettingsStore _store;

  /// A token a sign-out did not get to forget (offline): tried again on
  /// the next start.
  static const pendingKey = 'push.unregister';

  /// The token last saved for a user: a sign-out forgets it even when FCM
  /// cannot give the token then (offline, APNs not ready).
  static const savedKey = 'push.token';

  final _subscriptions = <StreamSubscription<Object?>>[];
  Future<void> _last = Future.value();

  /// The signed-in user's id, as last seen.
  String? _userId;

  /// Starts FCM (its token also serves the Firebase console's campaigns),
  /// registers when signed in, then on each sign-in and new token, and
  /// forgets the token on a sign-out. Never throws: a failed call is tried
  /// again on the next start.
  void start() {
    _userId = _auth.currentUser?.id;
    _queue(_retryPending);
    _queue(_register);
    _subscriptions
      ..add(_auth.userChanges.listen(_userChanged))
      ..add(_push.tokenChanges.listen((_) => _queue(_register)));
  }

  /// Waits for the calls already started; for tests.
  Future<void> get idle => _last;

  Future<void> dispose() async {
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
    _subscriptions.clear();
  }

  void _userChanged(AppUser? user) {
    final before = _userId;
    _userId = user?.id;
    if (user != null && user.id != before) {
      _queue(_register);
    } else if (user == null && before != null) {
      _queue(_unregister);
    }
  }

  /// One call at a time, in order: a sign-out right after a sign-in must
  /// not be overtaken by the sign-in's register.
  void _queue(Future<void> Function() task) {
    _last = _last.then((_) => task()).then((_) {}, onError: (Object _) {});
  }

  Future<void> _register() async {
    final token = await _push.token();
    if (token != null && _userId != null) {
      await _tokens.register(token, _push.platform);
      await _store.write(savedKey, token);
    }
  }

  Future<void> _unregister() async {
    final token = await _push.token() ?? await _store.read(savedKey);
    if (token == null) {
      return;
    }
    // Kept until the call works, in case the app closes first.
    await _store.write(pendingKey, token);
    await _forget(token);
  }

  Future<void> _retryPending() async {
    final token = await _store.read(pendingKey);
    if (token != null) {
      await _forget(token);
    }
  }

  Future<void> _forget(String token) async {
    await _tokens.unregister(token);
    await _store.write(pendingKey, null);
    if (_userId == null) {
      await _store.write(savedKey, null);
    }
  }
}

/// Asks to notify once, on the app's second start: a first start already
/// shows the consent and tracking prompts, and an app the user came back
/// to is worth hearing from. Settings has a row to ask again.
class PushPrompt {
  PushPrompt(this._push, this._store);

  final PushService _push;
  final SettingsStore _store;

  static const startsKey = 'push.starts';
  static const askedKey = 'push.asked';

  /// Counts a start and asks on the second one. True when it asked.
  Future<bool> onStart() async {
    if (await _store.read(askedKey) != null) {
      return false;
    }
    final starts = (int.tryParse(await _store.read(startsKey) ?? '') ?? 0) + 1;
    await _store.write(startsKey, '$starts');
    if (starts < 2) {
      return false;
    }
    await _store.write(askedKey, 'true');
    if (await _push.isAllowed()) {
      return false;
    }
    await _push.requestPermission();
    return true;
  }
}
