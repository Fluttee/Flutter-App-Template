import 'dart:io';

import 'package:flutter_app_template/src/presentation/theme/app_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// The native splash and the Android window must use the surface the
/// Flutter splash paints, or the start flashes another color. An app with
/// one theme on every device drops `color_dark` from the yaml, the night
/// resources and the dark `theme-color` in `web/index.html`: the dark checks
/// then make sure none is left.
void main() {
  String surface(Brightness brightness) {
    final rgb = appTheme(brightness).colorScheme.surface.toARGB32() & 0xFFFFFF;
    return '#${rgb.toRadixString(16).padLeft(6, '0').toUpperCase()}';
  }

  List<String> values(String path, String pattern) => [
    for (final match in RegExp(
      pattern,
      multiLine: true,
    ).allMatches(File(path).readAsStringSync()))
      match[1]!.toUpperCase(),
  ];

  /// Whether the native splash has a dark variant.
  final dark = values(
    'flutter_native_splash.yaml',
    r'^\s*color_dark: "(#\w+)"',
  ).isNotEmpty;
  const res = 'android/app/src/main/res';

  test('flutter_native_splash.yaml uses the theme surface', () {
    const path = 'flutter_native_splash.yaml';
    expect(values(path, r'^\s*color: "(#\w+)"'), [
      surface(Brightness.light),
      surface(Brightness.light),
    ]);
    expect(
      values(path, r'^\s*color_dark: "(#\w+)"'),
      dark ? [surface(Brightness.dark), surface(Brightness.dark)] : isEmpty,
    );
  });

  test('the Android window uses the theme surface', () {
    const pattern = r'name="window_background">(#\w+)<';
    expect(values('$res/values/colors.xml', pattern), [
      surface(Brightness.light),
    ]);
    if (dark) {
      expect(values('$res/values-night/colors.xml', pattern), [
        surface(Brightness.dark),
      ]);
    }
  });

  test('tool/branding.sh ran after the last color change', () {
    const pattern = r'windowSplashScreenBackground">(#\w+)<';
    expect(values('$res/values-v31/styles.xml', pattern), [
      surface(Brightness.light),
    ]);
    if (dark) {
      expect(values('$res/values-night-v31/styles.xml', pattern), [
        surface(Brightness.dark),
      ]);
    }
  });

  test('web uses the theme surface', () {
    expect(
      values('web/manifest.json', r'"(?:background|theme)_color": "(#\w+)"'),
      [surface(Brightness.light), surface(Brightness.light)],
    );
    const meta = r'name="theme-color" content="(#\w+)" media';
    expect(values('web/index.html', meta), [
      surface(Brightness.light),
      if (dark) surface(Brightness.dark),
    ]);
  });

  test('no dark splash: no night resources either', () {
    final night = Directory(res)
        .listSync()
        .where((dir) => dir.path.contains('night'));
    expect(night, isEmpty);
  }, skip: dark ? 'the splash has a dark variant' : null);
}
