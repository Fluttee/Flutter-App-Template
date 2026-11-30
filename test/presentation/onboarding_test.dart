import 'package:flutter_app_template/src/app/start_app.dart';
import 'package:flutter_app_template/src/core/env/app_env.dart';
import 'package:flutter_app_template/src/core/features/feature.dart';
import 'package:flutter_app_template/src/core/features/feature_flags.dart';
import 'package:flutter_app_template/src/domain/links/app_link_service.dart';
import 'package:flutter_app_template/src/domain/onboarding/onboarding.dart';
import 'package:flutter_app_template/src/domain/settings/settings_store.dart';
import 'package:flutter_app_template/src/presentation/router/app_router.dart';
import 'package:flutter_app_template/src/presentation/settings/settings_controller.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/test_app.dart';

class _BrokenStore extends MemorySettingsStore {
  @override
  Future<String?> read(String key) => throw StateError('no disk');

  @override
  Future<void> write(String key, String? value) => throw StateError('no disk');
}

void main() {
  test('due until finished, seen when it cannot be read', () async {
    final store = MemorySettingsStore();
    final onboarding = Onboarding(store);
    expect(await onboarding.isDue(), isTrue);
    await onboarding.finish();
    expect(await onboarding.isDue(), isFalse);
    expect(await store.read(Onboarding.doneKey), 'true');

    final broken = Onboarding(_BrokenStore());
    expect(await broken.isDue(), isFalse);
    await broken.finish();
  });

  testWidgets('Next to the last page, then Get started opens Home', (
    tester,
  ) async {
    final store = MemorySettingsStore();
    await pumpTestApp(
      tester,
      services: testServices(settingsStore: store),
      onboardingDue: true,
    );
    expect(find.text('Welcome'), findsOneWidget);
    expect(find.text('Ready to build'), findsNothing);

    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('Stay on track'), findsOneWidget);
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('Get started'), findsOneWidget);

    await tester.tap(find.text('Get started'));
    await tester.pumpAndSettle();
    expect(find.text('Ready to build'), findsOneWidget);
    expect(await store.read(Onboarding.doneKey), 'true');
  });

  testWidgets('Skip opens Home, even when started on another path', (
    tester,
  ) async {
    await pumpTestApp(
      tester,
      onboardingDue: true,
      location: AppRoutes.settings,
    );
    expect(find.text('Welcome'), findsOneWidget);

    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();
    expect(find.text('Ready to build'), findsOneWidget);
  });

  testWidgets('not due: no welcome pages', (tester) async {
    await pumpTestApp(tester, location: AppRoutes.welcome);
    expect(find.text('Welcome'), findsNothing);
    expect(find.text('Ready to build'), findsOneWidget);
  });

  test('due only while the feature is on', () async {
    expect(await onboardingDueFor(testServices()), isTrue);
    final off = testServices(
      features: FeatureFlags(
        enabled: Feature.values.toSet()..remove(Feature.onboarding),
        configured: Feature.values.toSet(),
      ),
    );
    expect(await onboardingDueFor(off), isFalse);
  });

  test('Reset settings makes the pages due again', () async {
    final store = MemorySettingsStore({Onboarding.doneKey: 'true'});
    final settings = await SettingsController.load(store);
    await settings.reset();
    expect(await Onboarding(store).isDue(), isTrue);
  });

  testWidgets('the link that started the app opens after the pages', (
    tester,
  ) async {
    final links = MemoryAppLinks();
    await pumpTestApp(
      tester,
      services: testServices(
        env: const AppEnv(appLinkHost: 'example.com'),
        appLinks: links,
      ),
      onboardingDue: true,
    );
    links.open(Uri.parse('https://example.com/open?screen=settings'));
    await tester.pumpAndSettle();
    expect(find.text('Welcome'), findsOneWidget);
    expect(find.text('Theme'), findsNothing);

    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();
    expect(find.text('Theme'), findsOneWidget);
  });
}
