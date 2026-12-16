// Store screenshots: tool/screenshots.sh runs this on a device with the
// sample data build, and test_driver/integration_test.dart saves each one
// as screenshots/<platform>/<language>/<name>.png.
import 'package:flutter/foundation.dart';
import 'package:flutter_app_template/main.dart' as app;
import 'package:flutter_app_template/src/presentation/app_scope.dart';
import 'package:flutter_app_template/src/presentation/bootstrap/splash_screen.dart';
import 'package:flutter_app_template/src/presentation/l10n.dart';
import 'package:flutter_app_template/src/presentation/router/app_router.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';

/// The screens to shoot, in store order. Edit for the app.
const _shots = {
  '01-home': AppRoutes.home,
  '02-settings': AppRoutes.settings,
  '03-pro': AppRoutes.pro,
  '04-account': AppRoutes.account,
};

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('store screenshots', (tester) async {
    app.main();
    await _waitUntil(
      tester,
      () =>
          find.byType(SplashScreen).evaluate().isEmpty &&
          find.byType(Scaffold).evaluate().isNotEmpty,
    );
    if (defaultTargetPlatform == TargetPlatform.android) {
      // Android draws Flutter on a surface a screenshot cannot read.
      await binding.convertFlutterSurfaceToImage();
    }

    for (final locale in AppLocalizations.supportedLocales) {
      final context = tester.element(find.byType(Scaffold).first);
      await AppScope.read(context).settings.setLocale(locale);
      for (final MapEntry(key: name, value: route) in _shots.entries) {
        final router = GoRouter.of(tester.element(find.byType(Scaffold).last))
          ..go(route);
        await tester.pumpAndSettle();
        // A redirect would save another screen under this name.
        expect(router.state.uri.path, route);
        await binding.takeScreenshot(
          '${defaultTargetPlatform.name.toLowerCase()}/${locale.toLanguageTag()}/$name',
        );
      }
    }
  });
}

/// Pumps until [done], for start-up work that runs on the real clock.
Future<void> _waitUntil(WidgetTester tester, bool Function() done) async {
  for (var i = 0; i < 300 && !done(); i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  expect(done(), isTrue, reason: 'The app did not start in 30 s.');
  await tester.pumpAndSettle();
}
