import 'dart:async';

/// A push the user tapped.
class PushMessage {
  const PushMessage({this.id, this.data = const {}});

  /// FCM's message id, when it gives one.
  final String? id;

  /// The message's data, as send-push sent it.
  final Map<String, String> data;

  /// The app screen to open, as send-push's `route`; the app checks it
  /// against its own list before going there.
  String? get route => data['route'];
}

/// Pushes through FCM: this device's token, the permission, and taps.
abstract interface class PushService {
  /// `android` or `ios`, as the push_tokens table takes it.
  String get platform;

  /// This device's FCM token; null when there is none yet (no network,
  /// an iOS simulator without APNs). Starts FCM on the first call.
  Future<String?> token();

  /// Deletes this device's token, so no push comes. False when it failed
  /// (no network); never throws.
  Future<bool> stop();

  /// A new token for this device, after FCM replaced the old one.
  Stream<String> get tokenChanges;

  /// Whether the system lets the app notify. Never asks; true when unknown.
  Future<bool> isAllowed();

  /// Asks to notify (Android 13+, iOS). True when allowed.
  Future<bool> requestPermission();

  /// The system's notification settings for the app.
  Future<void> openSettings();

  /// The Android channel pushes show on, named in the user's language.
  /// Call on start and when the language changes.
  Future<void> setChannelName(String name);

  /// The push whose tap opened the app, once; null for any other start.
  Future<PushMessage?> initialMessage();

  /// Taps on a push while the app runs.
  Stream<PushMessage> get opened;
}

/// No pushes: web, desktop, the feature off.
class NoPush implements PushService {
  const NoPush();

  @override
  String get platform => '';

  @override
  Future<String?> token() async => null;

  @override
  Future<bool> stop() async => true;

  @override
  Stream<String> get tokenChanges => const Stream.empty();

  @override
  Future<bool> isAllowed() async => false;

  @override
  Future<bool> requestPermission() async => false;

  @override
  Future<void> openSettings() async {}

  @override
  Future<void> setChannelName(String name) async {}

  @override
  Future<PushMessage?> initialMessage() async => null;

  @override
  Stream<PushMessage> get opened => const Stream.empty();
}

/// Pushes in memory: tests and the sample data build.
class MemoryPush implements PushService {
  MemoryPush({this.currentToken, this.allowed = false, this.grants = true});

  String? currentToken;
  bool allowed;

  /// Whether [requestPermission] allows.
  bool grants;

  /// Whether [stop] works.
  bool online = true;
  int stops = 0;
  bool _stopped = false;
  int requests = 0;
  int settingsOpens = 0;
  String? channelName;
  PushMessage? launch;

  final _tokens = StreamController<String>.broadcast();
  final _opened = StreamController<PushMessage>.broadcast();

  @override
  String get platform => 'android';

  @override
  Future<String?> token() async {
    // Like FCM: asking after a delete makes a new one.
    if (_stopped) {
      _stopped = false;
      currentToken ??= 'new-token';
    }
    return currentToken;
  }

  @override
  Future<bool> stop() async {
    if (online) {
      stops++;
      _stopped = true;
      currentToken = null;
    }
    return online;
  }

  @override
  Stream<String> get tokenChanges => _tokens.stream;

  /// FCM replaced the token.
  void changeToken(String token) {
    currentToken = token;
    _tokens.add(token);
  }

  @override
  Future<bool> isAllowed() async => allowed;

  @override
  Future<bool> requestPermission() async {
    requests++;
    if (grants) {
      allowed = true;
    }
    return allowed;
  }

  @override
  Future<void> openSettings() async => settingsOpens++;

  @override
  Future<void> setChannelName(String name) async => channelName = name;

  @override
  Future<PushMessage?> initialMessage() async {
    final message = launch;
    launch = null;
    return message;
  }

  @override
  Stream<PushMessage> get opened => _opened.stream;

  /// The user tapped [message].
  void tap(PushMessage message) => _opened.add(message);
}

/// Where the app keeps the signed-in user's tokens, for send-push.
abstract interface class PushTokenStore {
  /// Saves [token] for the signed-in user. Throws when it could not.
  Future<void> register(String token, String platform);

  /// Forgets [token], signed in or not. Throws when it could not.
  Future<void> unregister(String token);
}

/// No server: Supabase off.
class NoPushTokens implements PushTokenStore {
  const NoPushTokens();

  @override
  Future<void> register(String token, String platform) async {}

  @override
  Future<void> unregister(String token) async {}
}

/// Tokens in memory: tests.
class MemoryPushTokens implements PushTokenStore {
  final Set<String> tokens = {};

  /// Whether the calls work.
  bool online = true;

  @override
  Future<void> register(String token, String platform) async {
    _check();
    tokens.add(token);
  }

  @override
  Future<void> unregister(String token) async {
    _check();
    tokens.remove(token);
  }

  void _check() {
    if (!online) {
      throw StateError('offline');
    }
  }
}
