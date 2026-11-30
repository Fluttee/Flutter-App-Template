import 'package:flutter_app_template/src/data/reminders/local_reminder_service.dart';
import 'package:flutter_app_template/src/domain/reminders/reminder_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

void main() {
  setUpAll(tz_data.initializeTimeZones);

  test('the next reminder is today, else tomorrow', () {
    final saigon = tz.getLocation('Asia/Ho_Chi_Minh');
    final now = tz.TZDateTime(saigon, 2026, 12, 31, 20);
    expect(
      nextReminderAt(now, const ReminderTime(21, 0)),
      tz.TZDateTime(saigon, 2026, 12, 31, 21),
    );
    // The same minute has passed: next year's first day.
    expect(
      nextReminderAt(now, const ReminderTime(20, 0)),
      tz.TZDateTime(saigon, 2027, 1, 1, 20),
    );
  });

  test('keeps the wall time across daylight saving', () {
    final newYork = tz.getLocation('America/New_York');
    // The clocks go forward on 2026-03-08.
    final now = tz.TZDateTime(newYork, 2026, 3, 7, 21);
    final next = nextReminderAt(now, const ReminderTime(8, 0));
    expect((next.day, next.hour), (8, 8));
    expect(next.timeZoneOffset, const Duration(hours: -4));
  });

  test('the fallback zones exist', () {
    expect(
      tz.getLocation('Etc/GMT-7').currentTimeZone.offset,
      const Duration(hours: 7),
    );
  });
}
