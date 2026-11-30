import 'package:meta/meta.dart';

/// A time of day in the device's time zone.
@immutable
class ReminderTime {
  const ReminderTime(this.hour, this.minute)
    : assert(hour >= 0 && hour < 24, 'hour'),
      assert(minute >= 0 && minute < 60, 'minute');

  /// `HH:mm`, as [toString] writes it; null for anything else.
  static ReminderTime? tryParse(String? value) {
    final match = RegExp(r'^(\d{2}):(\d{2})$').firstMatch(value ?? '');
    if (match == null) {
      return null;
    }
    final hour = int.parse(match[1]!);
    final minute = int.parse(match[2]!);
    return hour < 24 && minute < 60 ? ReminderTime(hour, minute) : null;
  }

  final int hour;
  final int minute;

  @override
  String toString() =>
      '${'$hour'.padLeft(2, '0')}:${'$minute'.padLeft(2, '0')}';

  @override
  bool operator ==(Object other) =>
      other is ReminderTime && other.hour == hour && other.minute == minute;

  @override
  int get hashCode => Object.hash(hour, minute);
}

/// What the reminder says, in the user's language.
typedef ReminderText = ({String title, String body, String channel});

/// Local notifications on a schedule: Android and iOS.
abstract interface class ReminderService {
  /// Whether the system lets the app notify. Never asks; true when unknown,
  /// so the app never warns by mistake.
  Future<bool> isAllowed();

  /// Asks to notify (Android 13+, iOS) and, on Android, for exact alarms
  /// (at most once a launch). True when notifications are allowed.
  Future<bool> requestPermission();

  /// Replaces the daily reminder. False when it could not be set.
  Future<bool> scheduleDaily(ReminderTime time, ReminderText text);

  Future<void> cancel();

  /// The system's notification settings for the app.
  Future<void> openSettings();
}

/// No reminders: web, desktop, the feature off.
class NoReminders implements ReminderService {
  const NoReminders();

  @override
  Future<bool> isAllowed() async => false;

  @override
  Future<bool> requestPermission() async => false;

  @override
  Future<bool> scheduleDaily(ReminderTime time, ReminderText text) async =>
      false;

  @override
  Future<void> cancel() async {}

  @override
  Future<void> openSettings() async {}
}

/// Reminders in memory: tests and the sample data build.
class MemoryReminders implements ReminderService {
  MemoryReminders({this.allowed = true, this.grants = true});

  /// What [isAllowed] answers.
  bool allowed;

  /// Whether [requestPermission] allows.
  bool grants;

  /// Whether [scheduleDaily] works.
  bool schedules = true;

  int requests = 0;
  int settingsOpens = 0;

  /// The scheduled reminder, null when none.
  ({ReminderTime time, ReminderText text})? scheduled;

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
  Future<bool> scheduleDaily(ReminderTime time, ReminderText text) async {
    if (schedules) {
      scheduled = (time: time, text: text);
    }
    return schedules;
  }

  @override
  Future<void> cancel() async => scheduled = null;

  @override
  Future<void> openSettings() async => settingsOpens++;
}
