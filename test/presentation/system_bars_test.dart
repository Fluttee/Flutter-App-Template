import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_app_template/src/presentation/bootstrap/splash_screen.dart';
import 'package:flutter_app_template/src/presentation/bootstrap/startup_error_app.dart';
import 'package:flutter_app_template/src/presentation/theme/app_theme.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/test_app.dart';

void main() {
  final light = appTheme(Brightness.light);
  final dark = appTheme(Brightness.dark);

  test('the bars follow the page, with no scrim', () {
    final style = systemBarsStyle(light);
    expect(style.systemNavigationBarColor, light.scaffoldBackgroundColor);
    expect(style.systemNavigationBarIconBrightness, Brightness.dark);
    expect(style.systemNavigationBarContrastEnforced, isFalse);
    expect(style.statusBarIconBrightness, Brightness.dark);
    expect(style.statusBarBrightness, Brightness.light);

    final night = systemBarsStyle(dark);
    expect(night.systemNavigationBarColor, dark.scaffoldBackgroundColor);
    expect(night.systemNavigationBarIconBrightness, Brightness.light);
    expect(night.statusBarIconBrightness, Brightness.light);
  });

  for (final brightness in Brightness.values) {
    final page = appTheme(brightness).scaffoldBackgroundColor;

    testWidgets('the app styles the navigation bar ($brightness)', (
      tester,
    ) async {
      tester.platformDispatcher.platformBrightnessTestValue = brightness;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      await pumpTestApp(tester);
      expect(SystemChrome.latestStyle?.systemNavigationBarColor, page);
      expect(
        SystemChrome.latestStyle?.systemNavigationBarContrastEnforced,
        isFalse,
      );
    });

    testWidgets('the splash styles it too ($brightness)', (tester) async {
      tester.platformDispatcher.platformBrightnessTestValue = brightness;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      await tester.pumpWidget(const SplashScreen());
      expect(SystemChrome.latestStyle?.systemNavigationBarColor, page);
    });
  }

  testWidgets('so does the start-up error app', (tester) async {
    await tester.pumpWidget(StartupErrorApp(error: 'x', onRetry: () {}));
    await tester.pumpAndSettle();
    expect(
      SystemChrome.latestStyle?.systemNavigationBarColor,
      light.scaffoldBackgroundColor,
    );
  });

  test('the native window themes match before Flutter draws', () {
    const res = 'android/app/src/main/res';
    for (final (folder, lightBar) in [
      ('values', true),
      ('values-v31', true),
      ('values-night', false),
      ('values-night-v31', false),
    ]) {
      final styles = File('$res/$folder/styles.xml').readAsStringSync();
      final normal = styles.substring(styles.indexOf('name="NormalTheme"'));
      expect(
        normal,
        contains('"android:navigationBarColor">@color/window_background<'),
        reason: folder,
      );
      expect(
        normal,
        contains(
          '"android:windowLightNavigationBar" tools:targetApi="27">'
          '$lightBar<',
        ),
        reason: folder,
      );
      expect(
        normal,
        contains(
          '"android:enforceNavigationBarContrast" '
          'tools:targetApi="29">false<',
        ),
        reason: folder,
      );
    }
  });
}
