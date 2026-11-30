import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// The one notifications plugin of the app's isolate. `initialize` keeps only
/// the last tap callback, so every feature that notifies (reminders, pushes)
/// shares this one and its [ready].
abstract final class LocalNotifications {
  static final plugin = FlutterLocalNotificationsPlugin();

  /// `res/drawable/ic_notification.xml`, kept in release builds by
  /// `res/raw/keep.xml`: a name used only from Dart is shrunk away.
  static const androidIcon = 'ic_notification';

  static Future<void>? _ready;

  /// Starts the plugin once; a failed start is tried again on the next call.
  static Future<void> ready() => _ready ??= _start().then(
    (_) {},
    onError: (Object error, StackTrace stackTrace) {
      _ready = null;
      Error.throwWithStackTrace(error, stackTrace);
    },
  );

  static Future<void> _start() => plugin.initialize(
    settings: const InitializationSettings(
      android: AndroidInitializationSettings(androidIcon),
      // Asked when a feature needs it, not at start.
      iOS: DarwinInitializationSettings(
        requestAlertPermission: false,
        requestSoundPermission: false,
        requestBadgePermission: false,
      ),
    ),
  );
}
