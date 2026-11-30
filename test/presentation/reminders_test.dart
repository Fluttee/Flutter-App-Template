import 'package:flutter_app_template/src/domain/reminders/daily_reminder.dart';
import 'package:flutter_app_template/src/domain/reminders/reminder_service.dart';
import 'package:flutter_app_template/src/domain/settings/settings_store.dart';
import 'package:flutter_app_template/src/presentation/router/app_router.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/test_app.dart';

final _switch = find.descendant(
  of: find.widgetWithText(ListTile, 'Daily reminder'),
  matching: find.byType(Switch),
);

const _text = (title: 'App', body: 'Hi', channel: 'Reminders');

Future<void> _openSettings(
  WidgetTester tester,
  MemoryReminders reminders, {
  SettingsStore? store,
}) async {
  await pumpTestApp(
    tester,
    location: AppRoutes.settings,
    services: testServices(reminders: reminders, settingsStore: store),
  );
}

void main() {
  test('a reminder time reads back what it writes', () {
    expect(ReminderTime.tryParse('07:05'), const ReminderTime(7, 5));
    expect('${const ReminderTime(7, 5)}', '07:05');
    expect(ReminderTime.tryParse('24:00'), isNull);
    expect(ReminderTime.tryParse('7:05'), isNull);
    expect(ReminderTime.tryParse(null), isNull);
  });

  group('DailyReminder', () {
    late MemoryReminders reminders;
    late MemorySettingsStore store;
    DailyReminder daily() => DailyReminder(reminders, store);

    setUp(() {
      reminders = MemoryReminders();
      store = MemorySettingsStore();
    });

    test('asks, schedules and saves, then turns off', () async {
      expect(
        await daily().turnOn(const ReminderTime(9, 30), _text),
        ReminderStart.on,
      );
      expect(reminders.requests, 1);
      expect(reminders.scheduled?.time, const ReminderTime(9, 30));
      expect(await daily().load(), const ReminderTime(9, 30));

      await daily().turnOff();
      expect(reminders.scheduled, isNull);
      expect(await daily().load(), isNull);
    });

    test('stays off when not allowed or not scheduled', () async {
      reminders = MemoryReminders(allowed: false, grants: false);
      expect(
        await daily().turnOn(DailyReminder.defaultTime, _text),
        ReminderStart.notAllowed,
      );
      reminders = MemoryReminders()..schedules = false;
      expect(
        await daily().turnOn(DailyReminder.defaultTime, _text),
        ReminderStart.failed,
      );
      expect(await daily().load(), isNull);
    });

    test('a start does not set again what was just turned off', () async {
      await store.write(DailyReminder.timeKey, '08:00');
      final restoring = daily().restore(_text);
      final off = daily().turnOff();
      await Future.wait([restoring, off]);
      expect(reminders.scheduled, isNull);
      expect(await daily().load(), isNull);
    });

    test('restores only a reminder that is on', () async {
      await daily().restore(_text);
      expect(reminders.scheduled, isNull);
      await store.write(DailyReminder.timeKey, '08:00');
      await daily().restore(_text);
      expect(reminders.scheduled?.time, const ReminderTime(8, 0));
    });
  });

  testWidgets('the switch turns the reminder on and off', (tester) async {
    final reminders = MemoryReminders();
    await _openSettings(tester, reminders);
    expect(find.text('Daily reminder'), findsOneWidget);

    await tester.tap(_switch);
    await tester.pumpAndSettle();
    expect(reminders.scheduled?.time, DailyReminder.defaultTime);
    expect(find.text('8:00 PM'), findsOneWidget);

    await tester.tap(_switch);
    await tester.pumpAndSettle();
    expect(reminders.scheduled, isNull);
    expect(find.text('8:00 PM'), findsNothing);
  });

  testWidgets('a refusal keeps it off and says why', (tester) async {
    final reminders = MemoryReminders(allowed: false, grants: false);
    await _openSettings(tester, reminders);
    await tester.tap(_switch);
    await tester.pumpAndSettle();
    expect(reminders.scheduled, isNull);
    expect(find.text('Allow notifications to get reminders.'), findsOneWidget);
  });

  testWidgets('a refusal offers the system settings', (tester) async {
    final reminders = MemoryReminders(allowed: false, grants: false);
    await _openSettings(tester, reminders);
    await tester.tap(_switch);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(SnackBarAction, 'Settings'));
    expect(reminders.settingsOpens, 1);
  });

  testWidgets('a reminder that could not be set stays off', (tester) async {
    final reminders = MemoryReminders()..schedules = false;
    await _openSettings(tester, reminders);
    await tester.tap(_switch);
    await tester.pumpAndSettle();
    expect(find.text("Couldn't set the reminder."), findsOneWidget);
    expect(tester.widget<Switch>(_switch).value, isFalse);
  });

  testWidgets('notifications off in the system open their settings', (
    tester,
  ) async {
    final store = MemorySettingsStore();
    await store.write(DailyReminder.timeKey, '20:00');
    final reminders = MemoryReminders(allowed: false);
    await _openSettings(tester, reminders, store: store);
    expect(find.text('Notifications are off. Tap to allow.'), findsOneWidget);

    await tester.tap(find.text('Daily reminder'));
    await tester.pumpAndSettle();
    expect(reminders.settingsOpens, 1);

    // Allowed in the system settings, then back in the app.
    reminders.allowed = true;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('8:00 PM'), findsOneWidget);
  });

  testWidgets('tapping the time changes it', (tester) async {
    final store = MemorySettingsStore();
    await store.write(DailyReminder.timeKey, '20:00');
    final reminders = MemoryReminders();
    await _openSettings(tester, reminders, store: store);

    await tester.tap(find.text('Daily reminder'));
    await tester.pumpAndSettle();
    // The picker's dial starts on the hour: pick 9 PM by typing it.
    await tester.tap(find.byIcon(Icons.keyboard_outlined));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, '9');
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(reminders.scheduled?.time, const ReminderTime(21, 0));
    expect(find.text('9:00 PM'), findsOneWidget);
  });

  testWidgets('the app sets a saved reminder again on start', (tester) async {
    final store = MemorySettingsStore();
    await store.write(DailyReminder.timeKey, '07:30');
    final reminders = MemoryReminders();
    await pumpTestApp(
      tester,
      services: testServices(reminders: reminders, settingsStore: store),
    );
    expect(reminders.scheduled?.time, const ReminderTime(7, 30));
    expect(reminders.scheduled?.text.body, "Here's your daily reminder.");
    expect(reminders.requests, 0);
  });
}
