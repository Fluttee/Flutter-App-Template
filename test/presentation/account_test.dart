import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_app_template/src/domain/account/auth_service.dart';
import 'package:flutter_app_template/src/domain/account/profile_service.dart';
import 'package:flutter_app_template/src/presentation/router/app_router.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/test_app.dart';

const _me = AppUser(id: 'email:email@example.com', email: 'email@example.com');

Future<void> _openAccount(
  WidgetTester tester, {
  required MemoryAuth auth,
  MemoryProfiles? profiles,
}) async {
  await pumpTestApp(
    tester,
    location: AppRoutes.settings,
    services: testServices(auth: auth, profiles: profiles ?? MemoryProfiles()),
  );
  await tester.tap(find.text('Account'));
  await tester.pumpAndSettle();
}

/// Signs in on the open sign-in screen with an emailed [code].
Future<void> _signInWithCode(
  WidgetTester tester, {
  String email = 'email@example.com',
  String code = '123456',
}) async {
  await tester.enterText(find.byKey(const Key('sign-in-email')), email);
  await tester.tap(find.text('Send code'));
  await tester.pumpAndSettle();
  expect(find.text('Enter the code sent to $email.'), findsOneWidget);
  await tester.enterText(find.byKey(const Key('sign-in-code')), code);
  await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Settings signs in with an emailed code', (tester) async {
    final auth = MemoryAuth();
    await pumpTestApp(
      tester,
      location: AppRoutes.settings,
      services: testServices(auth: auth, profiles: MemoryProfiles()),
    );
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();
    expect(find.text('Continue with Apple'), findsOneWidget);
    expect(find.text('Continue with Google'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('sign-in-email')), 'nope');
    await tester.tap(find.text('Send code'));
    await tester.pumpAndSettle();
    expect(find.text('Check the email address.'), findsOneWidget);

    await _signInWithCode(tester, code: MemoryAuth.wrongCode);
    expect(find.text('Wrong or expired code.'), findsOneWidget);
    expect(auth.currentUser, isNull);

    await tester.enterText(find.byKey(const Key('sign-in-code')), '123456');
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.pumpAndSettle();
    expect(auth.currentUser, _me);
    expect(find.text('Account'), findsOneWidget);
    expect(find.text('email@example.com'), findsOneWidget);
  });

  testWidgets('a provider button signs in', (tester) async {
    final auth = MemoryAuth(methods: const [SignInMethod.google]);
    await pumpTestApp(
      tester,
      location: '${AppRoutes.signIn}?again=true',
      services: testServices(auth: auth),
    );
    expect(find.text('Sign in again'), findsOneWidget);
    expect(find.byKey(const Key('sign-in-email')), findsNothing);
    expect(find.text('or'), findsNothing);
    await tester.tap(find.byKey(const Key('sign-in-google')));
    await tester.pumpAndSettle();
    expect(auth.currentUser?.id, 'google');
  });

  testWidgets('the account screen edits the name and removes the photo', (
    tester,
  ) async {
    final profiles = MemoryProfiles(
      Profile(
        avatarUrl: Uri.dataFromBytes(_png, mimeType: 'image/png').toString(),
      ),
    );
    await _openAccount(
      tester,
      auth: MemoryAuth(user: _me),
      profiles: profiles,
    );
    expect(find.text('Not set'), findsOneWidget);

    await tester.tap(find.text('Name'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('account-name')), ' Alex ');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(profiles.profile.name, 'Alex');
    expect(find.text('Alex'), findsOneWidget);

    await tester.tap(find.byKey(const Key('account-photo')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove photo'));
    await tester.pumpAndSettle();
    expect(profiles.profile.avatarUrl, isNull);
    expect(profiles.profile.name, 'Alex');
  });

  testWidgets('a sign-out elsewhere closes the dialog and the screen', (
    tester,
  ) async {
    final auth = MemoryAuth(user: _me);
    await _openAccount(tester, auth: auth);
    await tester.tap(find.text('Name'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('account-name')), findsOneWidget);

    await auth.signOut();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('account-name')), findsNothing);
    expect(find.text('Sign out'), findsNothing);
    expect(find.text('Sign in'), findsOneWidget);
  });

  testWidgets('signing out closes the account screen', (tester) async {
    final auth = MemoryAuth(user: _me);
    await _openAccount(tester, auth: auth);
    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();
    expect(auth.currentUser, isNull);
    expect(find.text('Sign in'), findsOneWidget);
    expect(find.text('Sign out'), findsNothing);
  });

  testWidgets('delete asks to sign in again, then deletes', (tester) async {
    final auth = MemoryAuth(user: _me)..needsReauth = true;
    await _openAccount(tester, auth: auth);
    await tester.tap(find.text('Delete account'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm-delete')));
    await tester.pumpAndSettle();
    expect(
      find.text('To delete your account, sign in again first.'),
      findsOneWidget,
    );
    await tester.tap(find.widgetWithText(TextButton, 'Sign in'));
    await tester.pumpAndSettle();

    await _signInWithCode(tester);
    expect(auth.deleted, isTrue);
    expect(auth.currentUser, isNull);
    expect(find.text('Account deleted.'), findsOneWidget);
    expect(find.text('Sign in'), findsOneWidget);
  });

  testWidgets('signing in again as someone else deletes nothing', (
    tester,
  ) async {
    final auth = MemoryAuth(user: _me)..needsReauth = true;
    await _openAccount(tester, auth: auth);
    await tester.tap(find.text('Delete account'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm-delete')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Sign in'));
    await tester.pumpAndSettle();

    // The code goes to this account's email only.
    final email = tester.widget<TextField>(
      find.byKey(const Key('sign-in-email')),
    );
    expect(email.controller?.text, 'email@example.com');
    expect(email.readOnly, isTrue);

    await tester.tap(find.byKey(const Key('sign-in-google')));
    await tester.pumpAndSettle();
    expect(auth.deleted, isFalse);
    expect(
      find.text("That's another account. Nothing was deleted."),
      findsOneWidget,
    );
    expect(find.text('Account'), findsWidgets);
  });

  testWidgets('closing the Apple sheet deletes nothing', (tester) async {
    final auth = MemoryAuth(user: _me)..closeAppleSheet = true;
    await _openAccount(tester, auth: auth);
    await tester.tap(find.text('Delete account'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm-delete')));
    await tester.pumpAndSettle();
    expect(auth.deleted, isFalse);
    expect(auth.currentUser, isNotNull);
    expect(find.byType(SnackBar), findsNothing);

    // The button works again.
    await tester.tap(find.text('Delete account'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm-delete')));
    await tester.pumpAndSettle();
    expect(auth.deleted, isTrue);
  });
}

/// A 1x1 PNG.
final _png = Uint8List.fromList(
  base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
  ),
);
