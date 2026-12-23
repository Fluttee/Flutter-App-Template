import 'dart:async';
import 'dart:convert';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../../domain/push/push_service.dart';
import '../notifications/local_notifications.dart';

/// Pushes with firebase_messaging. FCM starts on the first [token] call
/// (auto-init is off in AndroidManifest.xml and Info.plist), so an app with
/// the feature off makes no token.
///
/// Shown in the foreground too: iOS by the system, Android through the
/// shared local notifications plugin, since FCM shows nothing while the app
/// is open there.
class FirebasePushService implements PushService {
  /// One a process: Try again at start makes the services again, and a
  /// second one would show each push twice.
  factory FirebasePushService({required bool ios}) =>
      _instance ??= FirebasePushService._(ios);

  FirebasePushService._(this._ios) {
    if (_ios) {
      unawaited(
        _guard(
          'presentation',
          () => _messaging.setForegroundNotificationPresentationOptions(
            alert: true,
            badge: true,
            sound: true,
          ),
        ),
      );
    } else {
      FirebaseMessaging.onMessage.listen(_showInApp);
      LocalNotifications.taps.listen((tap) {
        if (_messageOf(tap.payload) case final message?) {
          _open(message);
        }
      });
    }
    FirebaseMessaging.onMessageOpenedApp.listen(
      (remote) => _open(_fromRemote(remote)),
    );
  }

  static FirebasePushService? _instance;

  final bool _ios;
  final _opened = StreamController<PushMessage>.broadcast();

  /// Ids already opened: the same tap can come twice on a cold start.
  final _seen = <String>{};

  static const _channelId = 'push';
  static const _payloadPrefix = 'push:';

  /// A token on an iOS simulator without APNs never comes.
  static const _tokenWait = Duration(seconds: 15);

  FirebaseMessaging get _messaging => FirebaseMessaging.instance;

  AndroidFlutterLocalNotificationsPlugin? get _android => LocalNotifications
      .plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  @override
  String get platform => _ios ? 'ios' : 'android';

  Future<void>? _autoInit;

  @override
  Future<String?> token() async {
    try {
      await (_autoInit ??= _messaging.setAutoInitEnabled(true));
      // The Installation ID API that replaces it needs send-push to target
      // `fid` instead; both move together.
      // ignore: deprecated_member_use
      return await _messaging.getToken().timeout(_tokenWait);
    } on Object catch (error) {
      _autoInit = null;
      debugPrint('Push token failed: $error');
      return null;
    }
  }

  @override
  Future<bool> stop() async {
    try {
      // iOS gives its APNs token, which deleteToken needs, only with
      // auto-init on.
      await (_autoInit ??= _messaging.setAutoInitEnabled(true));
      final waited = Stopwatch()..start();
      while (_ios && await _messaging.getAPNSToken() == null) {
        if (waited.elapsed > _tokenWait) {
          throw TimeoutException('no APNs token');
        }
        await Future<void>.delayed(const Duration(milliseconds: 500));
      }
      // See [token].
      // ignore: deprecated_member_use
      await _messaging.deleteToken().timeout(_tokenWait);
      // Last: a failed delete is tried again on the next start.
      await _messaging.setAutoInitEnabled(false);
      return true;
    } on Object catch (error) {
      debugPrint('Push not stopped: $error');
      return false;
    } finally {
      _autoInit = null;
    }
  }

  @override
  // See [token].
  // ignore: deprecated_member_use
  Stream<String> get tokenChanges => _messaging.onTokenRefresh;

  @override
  Future<bool> isAllowed() async {
    try {
      final settings = await _messaging.getNotificationSettings();
      return _allows(settings.authorizationStatus);
    } on Object catch (error) {
      debugPrint('Push permission check failed: $error');
      return true;
    }
  }

  @override
  Future<bool> requestPermission() async {
    try {
      final settings = await _messaging.requestPermission();
      return _allows(settings.authorizationStatus);
    } on Object catch (error) {
      debugPrint('Push permission request failed: $error');
      return false;
    }
  }

  static bool _allows(AuthorizationStatus status) =>
      status == AuthorizationStatus.authorized ||
      status == AuthorizationStatus.provisional;

  @override
  Future<void> openSettings() => _guard('settings', () async {
    await LocalNotifications.ready();
    await (_android?.openAppNotificationSettings() ??
        LocalNotifications.plugin
            .resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin
            >()
            ?.openAppNotificationSettings());
  });

  @override
  Future<void> setChannelName(String name) => _guard('channel', () async {
    await LocalNotifications.ready();
    // Pushes in the background land on it too (AndroidManifest.xml);
    // creating it again only renames it.
    await _android?.createNotificationChannel(
      AndroidNotificationChannel(_channelId, name, importance: Importance.high),
    );
  });

  @override
  Future<PushMessage?> initialMessage() async {
    try {
      if (await _messaging.getInitialMessage() case final remote?) {
        return _firstOpen(_fromRemote(remote));
      }
      if (_ios) {
        return null;
      }
      // A push shown in the foreground, tapped after the app closed.
      await LocalNotifications.ready();
      final launch = await LocalNotifications.plugin
          .getNotificationAppLaunchDetails();
      if (launch?.didNotificationLaunchApp ?? false) {
        if (_messageOf(launch?.notificationResponse?.payload)
            case final message?) {
          return _firstOpen(message);
        }
      }
    } on Object catch (error) {
      debugPrint('Push launch check failed: $error');
    }
    return null;
  }

  @override
  Stream<PushMessage> get opened => _opened.stream;

  void _open(PushMessage message) {
    if (_firstOpen(message) case final message?) {
      _opened.add(message);
    }
  }

  /// [message], or null when its id was opened already.
  PushMessage? _firstOpen(PushMessage message) {
    final id = message.id;
    return id == null || _seen.add(id) ? message : null;
  }

  Future<void> _showInApp(RemoteMessage remote) => _guard('show', () async {
    final notification = remote.notification;
    if (notification == null) {
      return;
    }
    await LocalNotifications.ready();
    final message = _fromRemote(remote);
    await LocalNotifications.plugin.show(
      id: (remote.messageId ?? '${DateTime.now()}').hashCode,
      title: notification.title,
      body: notification.body,
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          _channelId,
          'Push',
          importance: Importance.high,
          priority: Priority.high,
        ),
      ),
      payload:
          '$_payloadPrefix${jsonEncode({'id': message.id, 'data': message.data})}',
    );
  });

  static PushMessage _fromRemote(RemoteMessage remote) => PushMessage(
    id: remote.messageId,
    data: {
      for (final MapEntry(:key, :value) in remote.data.entries)
        if (value != null) key: '$value',
    },
  );

  /// The push in a local notification's payload; null for another
  /// feature's notification.
  static PushMessage? _messageOf(String? payload) {
    if (payload == null || !payload.startsWith(_payloadPrefix)) {
      return null;
    }
    try {
      final map = jsonDecode(
        payload.substring(_payloadPrefix.length),
      ) as Map<String, Object?>;
      return PushMessage(
        id: map['id'] as String?,
        data: {
          for (final MapEntry(:key, :value)
              in (map['data']! as Map<String, Object?>).entries)
            key: '$value',
        },
      );
    } on Object {
      return null;
    }
  }

  static Future<void> _guard(String what, Future<void> Function() task) async {
    try {
      await task();
    } on Object catch (error) {
      debugPrint('Push $what failed: $error');
    }
  }
}
