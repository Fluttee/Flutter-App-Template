import 'dart:io';

import 'package:flutter_app_template/src/presentation/theme/app_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// The native splash and the Android window must use the surface the
/// Flutter splash paints, or the start flashes another color.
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

  test('flutter_native_splash.yaml uses the theme surface', () {
    const path = 'flutter_native_splash.yaml';
    expect(values(path, r'^\s*color: "(#\w+)"'), [
      surface(Brightness.light),
      surface(Brightness.light),
    ]);
    expect(values(path, r'^\s*color_dark: "(#\w+)"'), [
      surface(Brightness.dark),
      surface(Brightness.dark),
    ]);
  });

  test('the Android window uses the theme surface', () {
    const pattern = r'name="window_background">(#\w+)<';
    const res = 'android/app/src/main/res';
    expect(values('$res/values/colors.xml', pattern), [
      surface(Brightness.light),
    ]);
    expect(values('$res/values-night/colors.xml', pattern), [
      surface(Brightness.dark),
    ]);
  });

  test('tool/branding.sh ran after the last color change', () {
    const pattern = r'windowSplashScreenBackground">(#\w+)<';
    const res = 'android/app/src/main/res';
    expect(values('$res/values-v31/styles.xml', pattern), [
      surface(Brightness.light),
    ]);
    expect(values('$res/values-night-v31/styles.xml', pattern), [
      surface(Brightness.dark),
    ]);
  });
}
