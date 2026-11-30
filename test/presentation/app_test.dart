import 'package:flutter_app_template/src/core/env/app_env.dart';
import 'package:flutter_app_template/src/core/features/feature.dart';
import 'package:flutter_app_template/src/core/features/feature_flags.dart';
import 'package:flutter_app_template/src/domain/usage/analytics.dart';
import 'package:flutter_app_template/src/presentation/router/app_router.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/test_app.dart';

void main() {
  testWidgets('home opens Settings', (tester) async {
    await pumpTestApp(tester);
    expect(find.text('Ready to build'), findsOneWidget);

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Theme'), findsOneWidget);
    expect(find.text('1.0.0 (1)'), findsOneWidget);
  });

  testWidgets('picking dark and Vietnamese changes the app at once', (
    tester,
  ) async {
    final settings = await pumpTestApp(tester, location: AppRoutes.settings);

    await tester.tap(find.text('Theme'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();
    expect(settings.themeMode, ThemeMode.dark);
    expect(
      Theme.of(tester.element(find.text('Theme'))).brightness,
      Brightness.dark,
    );

    await tester.tap(find.text('Language'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tiếng Việt'));
    await tester.pumpAndSettle();
    expect(find.text('Cài đặt'), findsOneWidget);
  });

  testWidgets('link rows show only with their .env value', (tester) async {
    await pumpTestApp(tester, location: AppRoutes.settings);
    expect(find.text('Send feedback'), findsNothing);
    expect(find.text('Privacy policy'), findsNothing);

    final env = AppEnv.fromMap(const {
      'FEEDBACK_URL': 'mailto:email@example.com',
      'PRIVACY_URL': 'https://example.com/privacy',
    });
    await pumpTestApp(
      tester,
      location: AppRoutes.settings,
      services: testServices(env: env),
    );
    expect(find.text('Send feedback'), findsOneWidget);
    expect(find.text('Privacy policy'), findsOneWidget);
    expect(find.text('Terms of use'), findsNothing);
  });

  testWidgets('logs each screen by its route pattern', (tester) async {
    final analytics = MemoryAnalytics();
    await pumpTestApp(tester, services: testServices(analytics: analytics));

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(analytics.screens, ['/', '/settings', '/']);
  });

  testWidgets('the usage data switch saves the choice', (tester) async {
    final settings = await pumpTestApp(tester, location: AppRoutes.settings);
    expect(settings.shareUsageData, isTrue);

    await tester.tap(find.text('Share usage data'));
    await tester.pumpAndSettle();
    expect(settings.shareUsageData, isFalse);
  });

  testWidgets('Dev tools lists the features and why they are off', (
    tester,
  ) async {
    // Tall enough for every feature row: the list builds only what shows.
    tester.view
      ..physicalSize = const Size(800, 3000)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pumpTestApp(
      tester,
      location: AppRoutes.devTools,
      services: testServices(
        features: const FeatureFlags(enabled: {}, configured: {}),
      ),
    );
    expect(find.text('feedback'), findsOneWidget);
    expect(
      find.text('Off in appFeatures'),
      findsNWidgets(Feature.values.length),
    );
  });
}
