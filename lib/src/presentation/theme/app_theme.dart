import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'app_colors.dart';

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
    extensions: [
      if (brightness == Brightness.light) AppColors.light else AppColors.dark,
    ],
    scaffoldBackgroundColor: colors.surface,
    appBarTheme: AppBarTheme(
      backgroundColor: colors.surface,
      foregroundColor: colors.onSurface,
      centerTitle: false,
    ),
  );
}

/// The system bars on a page of [theme]. The Android navigation bar takes
/// the page color with no scrim: from Android 15 the color is ignored and
/// the 3-button bar is dimmed otherwise. Status bar icons read on a page
/// with no app bar; an app bar sets its own.
SystemUiOverlayStyle systemBarsStyle(ThemeData theme) {
  final icons = theme.brightness == Brightness.light
      ? Brightness.dark
      : Brightness.light;
  final page = theme.scaffoldBackgroundColor;
  return SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: icons,
    // iOS names the bar's background brightness instead.
    statusBarBrightness: theme.brightness,
    systemNavigationBarColor: page,
    systemNavigationBarDividerColor: page,
    systemNavigationBarIconBrightness: icons,
    systemNavigationBarContrastEnforced: false,
  );
}

/// [systemBarsStyle] for everything below, in the surrounding theme.
class SystemBarsRegion extends StatelessWidget {
  const SystemBarsRegion({required this.child, this.theme, super.key});

  /// The page's theme when [child] is not under a MaterialApp.
  final ThemeData? theme;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: systemBarsStyle(theme ?? Theme.of(context)),
    child: child,
  );
}
