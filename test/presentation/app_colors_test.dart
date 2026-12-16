import 'dart:math';

import 'package:flutter_app_template/src/presentation/theme/app_colors.dart';
import 'package:flutter_app_template/src/presentation/theme/app_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  for (final brightness in Brightness.values) {
    final theme = appTheme(brightness);
    final colors = theme.extension<AppColors>()!;
    final scheme = theme.colorScheme;

    for (final (name, color) in [
      ('success', colors.success),
      ('warning', colors.warning),
    ]) {
      // 4.5 is WCAG AA for text. Sheets sit on surfaceContainerLow.
      test('$name reads as text (${brightness.name})', () {
        expect(_contrast(color, scheme.surface), greaterThanOrEqualTo(4.5));
        expect(
          _contrast(color, scheme.surfaceContainerLow),
          greaterThanOrEqualTo(4.5),
        );
      });
    }
  }
}

double _contrast(Color a, Color b) {
  final (x, y) = (a.computeLuminance(), b.computeLuminance());
  return (max(x, y) + 0.05) / (min(x, y) + 0.05);
}
