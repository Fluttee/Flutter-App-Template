import 'package:flutter_app_template/src/core/update/minimum_build.dart';
import 'package:flutter_app_template/src/domain/settings/settings_store.dart';
import 'package:flutter_app_template/src/domain/update/daily_update_check.dart';
import 'package:flutter_app_template/src/domain/update/update_service.dart';
import 'package:flutter_app_template/src/presentation/router/app_router.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/test_app.dart';

Future<void> _tapCheck(WidgetTester tester, MemoryUpdates updates) async {
  await pumpTestApp(
    tester,
    location: AppRoutes.settings,
    services: testServices(update: updates),
  );
  await tester.scrollUntilVisible(find.text('Check for updates'), 100);
  await tester.tap(find.text('Check for updates'));
  await tester.pump();
}

void main() {
  test('a build below the minimum must update', () {
    expect(isBelowMinimumBuild(5, 6), isTrue);
    expect(isBelowMinimumBuild(6, 6), isFalse);
    expect(isBelowMinimumBuild(5, null), isFalse);
    expect(isBelowMinimumBuild(5, 0), isFalse);
    // An unknown build never blocks.
    expect(isBelowMinimumBuild(0, 6), isFalse);
    expect(minimumBuildKey(ios: true), 'min_build_ios');
    expect(minimumBuildKey(ios: false), 'min_build_android');
    // iOS needs APP_STORE_ID, else Update may have no page to open.
    expect(
      mustUpdate(build: 5, minimum: 6, ios: true, appStoreId: ''),
      isFalse,
    );
    expect(
      mustUpdate(build: 5, minimum: 6, ios: true, appStoreId: '123'),
      isTrue,
    );
    expect(
      mustUpdate(build: 5, minimum: 6, ios: false, appStoreId: ''),
      isTrue,
    );
  });

  group('DailyUpdateCheck', () {
    late MemoryUpdates updates;
    late MemorySettingsStore store;
    late DateTime now;
    DailyUpdateCheck daily() =>
        DailyUpdateCheck(updates, store, now: () => now);

    setUp(() {
      updates = MemoryUpdates(result: UpdateCheck.available);
      store = MemorySettingsStore();
      now = DateTime.utc(2026, 11, 30);
    });

    test('checks every run, downloads once a day', () async {
      expect(await daily().run(), isTrue);
      expect(updates.updates, [true]);
      now = now.add(const Duration(hours: 23));
      expect(await daily().run(), isFalse);
      expect(updates.checks, 2);
      expect(updates.updates, [true]);
      now = now.add(const Duration(hours: 1));
      expect(await daily().run(), isTrue);
      expect(updates.updates, [true, true]);
    });

    test('a failed check tries again on the next run', () async {
      updates.result = UpdateCheck.failed;
      expect(await daily().run(), isFalse);
      updates.result = UpdateCheck.available;
      expect(await daily().run(), isTrue);
    });

    test('an update downloaded earlier is not downloaded again', () async {
      updates.result = UpdateCheck.downloaded;
      var offers = 0;
      updates.downloaded.listen((_) => offers++);
      expect(await daily().run(), isFalse);
      await Future<void>.delayed(Duration.zero);
      expect(offers, 1);
      expect(updates.updates, isEmpty);
    });

    test('never checks by itself on iOS', () async {
      updates = MemoryUpdates(
        result: UpdateCheck.available,
        checksByItself: false,
      );
      expect(await daily().run(), isFalse);
      expect(updates.checks, 0);
    });
  });

  testWidgets('Check for updates says when it is up to date', (tester) async {
    final updates = MemoryUpdates();
    await _tapCheck(tester, updates);
    expect(find.text("You're on the latest version."), findsOneWidget);
    expect(updates.updates, isEmpty);
  });

  testWidgets('Check for updates starts the update', (tester) async {
    final updates = MemoryUpdates(result: UpdateCheck.available)
      ..start = UpdateStart.declined;
    await _tapCheck(tester, updates);
    // Home's daily check downloads in the background first.
    expect(updates.updates, [true, false]);
    // Saying no to the store is not an error.
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('Check for updates says when it failed', (tester) async {
    await _tapCheck(tester, MemoryUpdates(result: UpdateCheck.failed));
    expect(find.text("Couldn't check for updates."), findsOneWidget);
  });

  testWidgets('a build below the minimum shows only Update', (tester) async {
    final updates = MemoryUpdates()..start = UpdateStart.failed;
    await pumpTestApp(
      tester,
      services: testServices(update: updates, updateRequired: true),
    );
    expect(find.text('Update needed'), findsOneWidget);
    expect(find.byTooltip('Settings'), findsNothing);

    await tester.tap(find.text('Update'));
    await tester.pump();
    expect(updates.updates, [false]);
    expect(find.text("Couldn't open the update. Try again."), findsOneWidget);
  });

  testWidgets('a downloaded update offers a restart', (tester) async {
    final updates = MemoryUpdates();
    await pumpTestApp(tester, services: testServices(update: updates));
    // The daily check found nothing.
    expect(updates.checks, 1);

    updates.finishDownload();
    await tester.pumpAndSettle();
    expect(find.text('Update downloaded.'), findsOneWidget);
    await tester.tap(find.text('Restart'));
    expect(updates.installs, 1);
  });

  testWidgets('a download from an earlier run offers a restart once', (
    tester,
  ) async {
    final updates = MemoryUpdates(result: UpdateCheck.downloaded)
      ..installWorks = false;
    await pumpTestApp(tester, services: testServices(update: updates));
    // A second offer replaces the first.
    updates.finishDownload();
    await tester.pumpAndSettle();
    expect(find.text('Update downloaded.'), findsOneWidget);
    expect(updates.updates, isEmpty);

    await tester.tap(find.text('Restart'));
    await tester.pumpAndSettle();
    expect(find.text("Couldn't open the update. Try again."), findsOneWidget);
  });
}
