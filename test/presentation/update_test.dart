import 'package:flutter_app_template/src/core/update/minimum_build.dart';
import 'package:flutter_app_template/src/domain/remote/remote_values.dart';
import 'package:flutter_app_template/src/domain/settings/settings_store.dart';
import 'package:flutter_app_template/src/domain/update/startup_update_check.dart';
import 'package:flutter_app_template/src/domain/update/update_service.dart';
import 'package:flutter_app_template/src/domain/update/update_wait.dart';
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

class _BrokenStore implements SettingsStore {
  @override
  Future<String?> read(String key) async => throw StateError('disk');

  @override
  Future<void> write(String key, String? value) async =>
      throw StateError('disk');

  @override
  Future<void> clear() async {}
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

  group('StartupUpdateCheck', () {
    test('downloads in the background when Play asks', () async {
      final updates = MemoryUpdates(result: UpdateCheck.available);
      expect(await StartupUpdateCheck(updates).run(), isTrue);
      expect(updates.updates, [true]);
      expect(updates.automaticChecks, [true]);
    });

    test('a postponed check shows and starts nothing', () async {
      final updates = MemoryUpdates(result: UpdateCheck.postponed);
      expect(await StartupUpdateCheck(updates).run(), isFalse);
      expect(updates.updates, isEmpty);
    });

    test('a failed check tries again on the next run', () async {
      final updates = MemoryUpdates(result: UpdateCheck.failed);
      expect(await StartupUpdateCheck(updates).run(), isFalse);
      updates.result = UpdateCheck.available;
      expect(await StartupUpdateCheck(updates).run(), isTrue);
    });

    test('an update downloaded earlier is not downloaded again', () async {
      final updates = MemoryUpdates(result: UpdateCheck.downloaded);
      var offers = 0;
      updates.downloaded.listen((_) => offers++);
      expect(await StartupUpdateCheck(updates).run(), isFalse);
      await Future<void>.delayed(Duration.zero);
      expect(offers, 1);
      expect(updates.updates, isEmpty);
    });

    test('never checks by itself on iOS', () async {
      final updates = MemoryUpdates(
        result: UpdateCheck.available,
        checksByItself: false,
      );
      expect(await StartupUpdateCheck(updates).run(), isFalse);
      expect(updates.checks, 0);
    });
  });

  group('UpdateWait', () {
    final now = DateTime.utc(2026, 12, 14);

    test('remote values in range are used', () {
      final wait = UpdateWait.fromRemote(
        MemorySettingsStore(),
        const MemoryRemoteValues({
          UpdateWait.askAfterDaysKey: 0,
          UpdateWait.pauseDaysKey: 90,
        }),
      );
      expect(wait.askAfterDays, 0);
      expect(wait.pauseDays, 90);
    });

    test('a bad remote value falls back to the default', () {
      for (final bad in <Object>[-1, 366, 'x']) {
        final wait = UpdateWait.fromRemote(
          MemorySettingsStore(),
          MemoryRemoteValues({
            UpdateWait.askAfterDaysKey: bad,
            UpdateWait.pauseDaysKey: bad,
          }),
        );
        expect(wait.askAfterDays, 7);
        expect(wait.pauseDays, 7);
      }
      final missing = UpdateWait.fromRemote(
        MemorySettingsStore(),
        const NoRemoteValues(),
      );
      expect(missing.askAfterDays, 7);
      expect(missing.pauseDays, 7);
      // 90 is the top of the pause range.
      final pause = UpdateWait.fromRemote(
        MemorySettingsStore(),
        const MemoryRemoteValues({UpdateWait.pauseDaysKey: 91}),
      );
      expect(pause.pauseDays, 7);
    });

    test('the pause ends after the set days', () async {
      var clock = now;
      final store = MemorySettingsStore();
      final wait = UpdateWait(store, pauseDays: 7, now: () => clock);
      expect(await wait.isPaused(), isFalse);
      await wait.rememberDecline();
      clock = now.add(const Duration(days: 6, hours: 23));
      expect(await wait.isPaused(), isTrue);
      clock = now.add(const Duration(days: 7));
      expect(await wait.isPaused(), isFalse);
    });

    test('0 days never pauses', () async {
      final wait = UpdateWait(
        MemorySettingsStore(),
        pauseDays: 0,
        now: () => now,
      );
      await wait.rememberDecline();
      expect(await wait.isPaused(), isFalse);
    });

    test('a saved time in the future never pauses', () async {
      final store = MemorySettingsStore({
        UpdateWait.declinedAtKey: now
            .add(const Duration(days: 1))
            .toIso8601String(),
      });
      final wait = UpdateWait(store, now: () => now);
      expect(await wait.isPaused(), isFalse);
    });

    test('a failed save does not throw', () async {
      final wait = UpdateWait(_BrokenStore(), now: () => now);
      await wait.rememberDecline();
      expect(await wait.isPaused(), isFalse);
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
    // Home's automatic check downloads in the background first.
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
    // The start check found nothing.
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
