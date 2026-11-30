import '../settings/settings_store.dart';
import 'reminder_service.dart';

/// How turning the reminder on went.
enum ReminderStart {
  on,

  /// The user did not allow notifications: it stays off.
  notAllowed,
  failed,
}

/// The daily reminder's switch and time, saved in settings.
class DailyReminder {
  DailyReminder(this._reminders, this._store);

  final ReminderService _reminders;
  final SettingsStore _store;

  /// `HH:mm` while the reminder is on, absent while it is off.
  static const timeKey = 'reminder.time';

  /// The time offered when it is turned on.
  static const defaultTime = ReminderTime(20, 0);

  /// The time while it is on, null while it is off.
  Future<ReminderTime?> load() async =>
      ReminderTime.tryParse(await _store.read(timeKey));

  /// Asks for permission first, then schedules and saves [time].
  Future<ReminderStart> turnOn(ReminderTime time, ReminderText text) async {
    if (!await _reminders.requestPermission()) {
      return ReminderStart.notAllowed;
    }
    // After the ask: Android picks exact alarms if they were just allowed.
    if (!await _reminders.scheduleDaily(time, text)) {
      return ReminderStart.failed;
    }
    await _store.write(timeKey, '$time');
    return ReminderStart.on;
  }

  Future<void> turnOff() async {
    await _reminders.cancel();
    await _store.write(timeKey, null);
  }

  /// On every start, schedules the saved reminder again: the time zone or
  /// language may have changed, exact alarms may have been allowed, and
  /// Android drops a reminder when exact alarms are taken away.
  Future<void> restore(ReminderText text) async {
    final time = await load();
    if (time != null) {
      await _reminders.scheduleDaily(time, text);
    }
  }
}
