import 'package:material_ui/material_ui.dart';

/// The brand color. Material 3 makes every other color from it. Keep the
/// native splash color (flutter_native_splash) in line with the surface it
/// gives.
const brandSeedColor = Color(0xFF3D5AFE);

/// The app's theme for [brightness].
ThemeData appTheme(Brightness brightness) {
  final colors = ColorScheme.fromSeed(
    seedColor: brandSeedColor,
    brightness: brightness,
  );
  return ThemeData(
    colorScheme: colors,
    scaffoldBackgroundColor: colors.surface,
    appBarTheme: AppBarTheme(
      backgroundColor: colors.surface,
      foregroundColor: colors.onSurface,
      centerTitle: false,
    ),
  );
}
