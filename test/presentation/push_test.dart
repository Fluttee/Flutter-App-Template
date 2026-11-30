import 'package:flutter_app_template/src/domain/account/auth_service.dart';
import 'package:flutter_app_template/src/domain/push/push_registration.dart';
import 'package:flutter_app_template/src/domain/push/push_service.dart';
import 'package:flutter_app_template/src/domain/settings/settings_store.dart';
import 'package:flutter_app_template/src/presentation/router/app_router.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/test_app.dart';

const _user = AppUser(id: 'u1', email: 'email@example.com');

void main() {
  group('PushRegistration', () {
    late MemoryPush push;
    late MemoryPushTokens tokens;
    late MemorySettingsStore store;

    setUp(() {
      push = MemoryPush(currentToken: 'token-1');
      tokens = MemoryPushTokens();
      store = MemorySettingsStore();
    });

    PushRegistration start(MemoryAuth auth) =>
        PushRegistration(push, tokens, auth, store)..start();

    test('saves the token of a signed-in user on start', () async {
      final registration = start(MemoryAuth(user: _user));
      await registration.idle;
      expect(tokens.tokens, {'token-1'});
    });

    test('saves nothing while signed out', () async {
      final registration = start(MemoryAuth());
      await registration.idle;
      expect(tokens.tokens, isEmpty);
    });

    test('saves on sign-in and forgets on sign-out', () async {
      final auth = MemoryAuth();
      final registration = start(auth);
      await auth.signInWithGoogle();
      await pumpEventQueue();
      await registration.idle;
      expect(tokens.tokens, {'token-1'});

      await auth.signOut();
      await pumpEventQueue();
      await registration.idle;
      expect(tokens.tokens, isEmpty);
      expect(await store.read(PushRegistration.pendingKey), isNull);
    });

    test('saves a new token', () async {
      final registration = start(MemoryAuth(user: _user));
      await registration.idle;
      push.changeToken('token-2');
      await pumpEventQueue();
      await registration.idle;
      expect(tokens.tokens, {'token-1', 'token-2'});
    });

    test('a sign-out forgets the saved token when FCM gives none', () async {
      final auth = MemoryAuth(user: _user);
      final registration = start(auth);
      await registration.idle;
      push.currentToken = null;
      await auth.signOut();
      await pumpEventQueue();
      await registration.idle;
      expect(tokens.tokens, isEmpty);
      expect(await store.read(PushRegistration.savedKey), isNull);
    });

    test('a sign-out offline forgets the token on the next start', () async {
      final auth = MemoryAuth(user: _user);
      final first = start(auth);
      await first.idle;
      tokens.online = false;
      await auth.signOut();
      await pumpEventQueue();
      await first.idle;
      expect(tokens.tokens, {'token-1'});
      expect(await store.read(PushRegistration.pendingKey), 'token-1');
      await first.dispose();

      tokens.online = true;
      await start(MemoryAuth()).idle;
      expect(tokens.tokens, isEmpty);
      expect(await store.read(PushRegistration.pendingKey), isNull);
    });
  });

  group('PushPrompt', () {
    test('asks once, on the second start', () async {
      final push = MemoryPush();
      final store = MemorySettingsStore();
      PushPrompt prompt() => PushPrompt(push, store);

      expect(await prompt().onStart(), isFalse);
      expect(await prompt().onStart(), isTrue);
      push.allowed = false;
      expect(await prompt().onStart(), isFalse);
      expect(push.requests, 1);
    });

    test('does not ask when already allowed', () async {
      final push = MemoryPush(allowed: true);
      final store = MemorySettingsStore();
      await PushPrompt(push, store).onStart();
      expect(await PushPrompt(push, store).onStart(), isFalse);
      expect(push.requests, 0);
    });
  });

  testWidgets('the Notifications row asks, then says it is on', (tester) async {
    final push = MemoryPush();
    await pumpTestApp(
      tester,
      location: AppRoutes.settings,
      services: testServices(push: push),
    );
    expect(find.text('Off. Tap to allow.'), findsOneWidget);
    await tester.tap(find.text('Notifications'));
    await tester.pumpAndSettle();
    expect(push.requests, 1);
    expect(find.text('On'), findsOneWidget);

    await tester.tap(find.text('Notifications'));
    await tester.pumpAndSettle();
    expect(push.settingsOpens, 1);
  });

  testWidgets('a refusal offers the system settings', (tester) async {
    final push = MemoryPush(grants: false);
    await pumpTestApp(
      tester,
      location: AppRoutes.settings,
      services: testServices(push: push),
    );
    await tester.tap(find.text('Notifications'));
    await tester.pumpAndSettle();
    expect(find.text('Notifications are off for this app.'), findsOneWidget);
    await tester.tap(find.widgetWithText(SnackBarAction, 'Settings'));
    expect(push.settingsOpens, 1);
  });

  testWidgets('a tapped push opens its screen, if the app has it', (
    tester,
  ) async {
    final push = MemoryPush(allowed: true);
    await pumpTestApp(tester, services: testServices(push: push));
    expect(push.channelName, 'News');

    push.tap(const PushMessage(data: {'route': '/nowhere'}));
    await tester.pumpAndSettle();
    expect(find.text('Notifications'), findsNothing);

    push.tap(const PushMessage(data: {'route': AppRoutes.settings}));
    await tester.pumpAndSettle();
    expect(find.text('Notifications'), findsOneWidget);

    // Already open: one Back still lands on Home.
    push.tap(const PushMessage(data: {'route': AppRoutes.settings}));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Notifications'), findsNothing);
  });

  testWidgets('the push that opened the app opens its screen', (tester) async {
    final push = MemoryPush(allowed: true)
      ..launch = const PushMessage(data: {'route': AppRoutes.settings});
    await pumpTestApp(tester, services: testServices(push: push));
    await tester.pumpAndSettle();
    expect(find.text('Notifications'), findsOneWidget);
  });
}
