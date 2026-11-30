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

  /// The last change per service: one at a time, across instances, so a
  /// start's [restore] does not set again a reminder just turned off.
  static final _last = Expando<Future<void>>();

  Future<T> _queue<T>(Future<T> Function() change) {
    final run = (_last[_reminders] ?? Future.value()).then((_) => change());
    _last[_reminders] = run.then((_) {}, onError: (_) {});
    return run;
  }

  /// The time while it is on, null while it is off.
  Future<ReminderTime?> load() async =>
      ReminderTime.tryParse(await _store.read(timeKey));

  /// Asks for permission first, then schedules and saves [time].
  Future<ReminderStart> turnOn(ReminderTime time, ReminderText text) =>
      _queue(() => _turnOn(time, text));

  Future<ReminderStart> _turnOn(ReminderTime time, ReminderText text) async {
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

  Future<void> turnOff() => _queue(() async {
    await _reminders.cancel();
    await _store.write(timeKey, null);
  });

  /// On every start, schedules the saved reminder again: the time zone or
  /// language may have changed, exact alarms may have been allowed, and
  /// Android drops a reminder when exact alarms are taken away.
  Future<void> restore(ReminderText text) => _queue(() async {
    final time = await load();
    if (time != null) {
      await _reminders.scheduleDaily(time, text);
    }
  });
}
