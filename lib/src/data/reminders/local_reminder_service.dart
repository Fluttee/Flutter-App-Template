import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../../domain/reminders/reminder_service.dart';
import '../notifications/local_notifications.dart';

/// Reminders with flutter_local_notifications. Android picks exact alarms
/// when the user allows them, else inexact ones that Doze may hold back.
class LocalReminderService implements ReminderService {
  static const _dailyId = 1;
  static const _channelId = 'reminders';

  static bool _zonesLoaded = false;

  /// Exact alarms open a system page: once a launch, so changing the time
  /// does not open it again.
  bool _exactAsked = false;

  FlutterLocalNotificationsPlugin get _plugin => LocalNotifications.plugin;

  AndroidFlutterLocalNotificationsPlugin? get _android => _plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  IOSFlutterLocalNotificationsPlugin? get _ios => _plugin
      .resolvePlatformSpecificImplementation<
        IOSFlutterLocalNotificationsPlugin
      >();

  @override
  Future<bool> isAllowed() async {
    try {
      await LocalNotifications.ready();
      if (_android case final android?) {
        return await android.areNotificationsEnabled() ?? true;
      }
      // False while never asked; only read for a reminder that is on.
      return (await _ios?.checkPermissions())?.isEnabled ?? true;
    } on Object catch (error) {
      debugPrint('Notification check failed: $error');
      return true;
    }
  }

  @override
  Future<bool> requestPermission() async {
    try {
      await LocalNotifications.ready();
      if (_android case final android?) {
        final allowed = await android.requestNotificationsPermission() ?? true;
        if (allowed && !_exactAsked) {
          _exactAsked = true;
          // Returns at once when allowed. Saying no keeps the reminder,
          // just less punctual.
          await android.requestExactAlarmsPermission();
        }
        return allowed;
      }
      return await _ios?.requestPermissions(
            alert: true,
            sound: true,
            badge: true,
          ) ??
          false;
    } on Object catch (error) {
      // Another permission request still open, for one.
      debugPrint('Notification request failed: $error');
      return false;
    }
  }

  @override
  Future<bool> scheduleDaily(ReminderTime time, ReminderText text) async {
    try {
      await LocalNotifications.ready();
      await _setLocalZone();
      // Exact mode throws without the access.
      final exact = await _android?.canScheduleExactNotifications() ?? false;
      await _plugin.zonedSchedule(
        id: _dailyId,
        scheduledDate: nextReminderAt(tz.TZDateTime.now(tz.local), time),
        title: text.title,
        body: text.body,
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(_channelId, text.channel),
          iOS: const DarwinNotificationDetails(),
        ),
        androidScheduleMode: exact
            ? AndroidScheduleMode.exactAllowWhileIdle
            : AndroidScheduleMode.inexactAllowWhileIdle,
        matchDateTimeComponents: DateTimeComponents.time,
      );
      return true;
    } on Object catch (error) {
      debugPrint('Reminder failed: $error');
      return false;
    }
  }

  @override
  Future<void> cancel() async {
    try {
      await LocalNotifications.ready();
      await _plugin.cancel(id: _dailyId);
    } on Object catch (error) {
      debugPrint('Reminder cancel failed: $error');
    }
  }

  @override
  Future<void> openSettings() async {
    try {
      await LocalNotifications.ready();
      await (_android?.openAppNotificationSettings() ??
          _ios?.openAppNotificationSettings());
    } on Object catch (error) {
      debugPrint('Notification settings failed: $error');
    }
  }

  /// Read on every schedule: the user may have moved.
  static Future<void> _setLocalZone() async {
    if (!_zonesLoaded) {
      tz_data.initializeTimeZones();
      _zonesLoaded = true;
    }
    try {
      final zone = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(zone.identifier));
    } on Object catch (error) {
      // A name the database lacks: the device's offset now, which drifts
      // by an hour across daylight saving.
      debugPrint('Time zone failed: $error');
      final hours = DateTime.now().timeZoneOffset.inHours;
      final minutes = DateTime.now().timeZoneOffset.inMinutes;
      // Etc/GMT names flip the sign: Etc/GMT-7 is UTC+7.
      tz.setLocalLocation(
        minutes == hours * 60 && hours != 0
            ? tz.getLocation('Etc/GMT${hours > 0 ? '-' : '+'}${hours.abs()}')
            : tz.UTC,
      );
    }
  }
}

/// The first [time] after [now], in [now]'s zone.
@visibleForTesting
tz.TZDateTime nextReminderAt(tz.TZDateTime now, ReminderTime time) {
  final today = tz.TZDateTime(
    now.location,
    now.year,
    now.month,
    now.day,
    time.hour,
    time.minute,
  );
  return today.isAfter(now)
      ? today
      : tz.TZDateTime(
          now.location,
          now.year,
          now.month,
          now.day + 1,
          time.hour,
          time.minute,
        );
}
