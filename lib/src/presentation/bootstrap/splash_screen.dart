import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// The first frame while the app starts, in the system's theme. It sits
/// above any MaterialApp, so it reads the brightness from the platform.
///
/// Keep it in line with the native splash (flutter_native_splash) so the
/// switch does not show. Replace [FlutterLogo] with the app's mark.
class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final brightness = View.of(context).platformDispatcher.platformBrightness;
    final colors = appTheme(brightness).colorScheme;
    return ColoredBox(
      color: colors.surface,
      child: const Center(child: FlutterLogo(size: 96)),
    );
  }
}
