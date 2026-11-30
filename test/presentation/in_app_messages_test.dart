import 'dart:io';

import 'package:firebase_in_app_messaging/firebase_in_app_messaging.dart';
import 'package:flutter_app_template/src/data/messages/firebase_in_app_messages.dart';
import 'package:flutter_app_template/src/domain/messages/in_app_message_service.dart';
import 'package:flutter_app_template/src/domain/settings/settings_store.dart';
import 'package:flutter_app_template/src/presentation/features/home/home_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/test_app.dart';

void main() {
  group('HomeMessages', () {
    test('none on the first start, then every start', () async {
      final store = MemorySettingsStore();
      final home = HomeMessages(MemoryInAppMessages(), store);
      expect(await home.onStart(), isFalse);
      expect(await home.onStart(), isTrue);
      expect(await home.onStart(), isTrue);
      // It stops counting once past the first start.
      expect(await store.read(HomeMessages.startsKey), '2');
    });

    test('shows the Home campaigns only when started on', () async {
      final messages = MemoryInAppMessages();
      final home = HomeMessages(messages, MemorySettingsStore());
      await messages.start(on: false);
      await home.show();
      expect(messages.triggered, isEmpty);

      await messages.start(on: true);
      expect(messages.suppressed, isTrue);
      await home.show();
      expect(messages.suppressed, isFalse);
      expect(messages.triggered, [HomeMessages.homeEvent]);
    });
  });

  test('the Firebase adapter starts suppressed and never throws', () async {
    final firebase = _FakeMessaging();
    final messages = FirebaseInAppMessages(firebase);
    await messages.start(on: true);
    expect(firebase.calls, ['suppressed true', 'collection true']);

    firebase.fail = true;
    await messages.start(on: false);
    await messages.trigger(HomeMessages.homeEvent);
    expect(firebase.calls, hasLength(2));
  });

  test('no message is fetched before the app starts them', () {
    expect(
      File('android/app/src/main/AndroidManifest.xml').readAsStringSync(),
      matches(
        RegExp(
          r'firebase_inapp_messaging_auto_data_collection_enabled"\s*'
          'android:value="false"',
        ),
      ),
    );
    expect(
      File('ios/Runner/Info.plist').readAsStringSync(),
      matches(
        RegExp(
          '<key>FirebaseInAppMessagingAutomaticDataCollectionEnabled</key>'
          r'\s*<false/>',
        ),
      ),
    );
  });

  group('Home', () {
    Future<MemoryInAppMessages> pumpHome(
      WidgetTester tester, {
      required int starts,
    }) async {
      final messages = MemoryInAppMessages();
      await messages.start(on: true);
      await pumpTestApp(
        tester,
        services: testServices(
          inAppMessages: messages,
          settingsStore: MemorySettingsStore({
            HomeMessages.startsKey: '$starts',
          }),
        ),
      );
      return messages;
    }

    testWidgets('no popup on the first start', (tester) async {
      final messages = await pumpHome(tester, starts: 0);
      await tester.pump(HomeScreen.messagesDelay * 2);
      expect(messages.triggered, isEmpty);
    });

    testWidgets('a popup once Home is on top for a while', (tester) async {
      final messages = await pumpHome(tester, starts: 1);
      await tester.pump(HomeScreen.messagesDelay * 2);
      expect(messages.triggered, [HomeMessages.homeEvent]);
    });

    testWidgets('waits while a screen is open above Home', (tester) async {
      final messages = await pumpHome(tester, starts: 1);
      // Settings opens before the delay ends.
      await tester.tap(find.byIcon(Icons.settings_outlined));
      await tester.pumpAndSettle();
      await tester.pump(HomeScreen.messagesDelay * 2);
      expect(messages.triggered, isEmpty);

      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.pump(HomeScreen.messagesDelay * 2);
      expect(messages.triggered, [HomeMessages.homeEvent]);
    });
  });
}

class _FakeMessaging implements FirebaseInAppMessaging {
  final calls = <String>[];
  bool fail = false;

  Future<void> _call(String call) async {
    if (fail) {
      throw StateError('no Firebase');
    }
    calls.add(call);
  }

  @override
  Future<void> setMessagesSuppressed(bool suppress) =>
      _call('suppressed $suppress');

  @override
  Future<void> setAutomaticDataCollectionEnabled(bool enabled) =>
      _call('collection $enabled');

  @override
  Future<void> triggerEvent(String eventName) => _call('trigger $eventName');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
