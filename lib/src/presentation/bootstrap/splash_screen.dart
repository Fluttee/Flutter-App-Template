import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// The logo's size on every splash: this one and the native ones.
const splashLogoSize = 96.0;

/// The first frame while the app starts, in the system's theme. It sits
/// above any MaterialApp, so it reads the brightness from the platform.
class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final brightness = View.of(context).platformDispatcher.platformBrightness;
    final theme = appTheme(brightness);
    return SystemBarsRegion(
      theme: theme,
      child: ColoredBox(
        color: theme.colorScheme.surface,
        child: const Center(child: SplashLogo()),
      ),
    );
  }
}

/// The app's mark, [splashLogoSize] square. `tool/branding.sh` draws this
/// widget into the native splash images, so the switch from the native
/// splash does not show. After changing it, run that script.
class SplashLogo extends StatelessWidget {
  const SplashLogo({super.key});

  @override
  Widget build(BuildContext context) {
    return const FlutterLogo(size: splashLogoSize);
  }
}
