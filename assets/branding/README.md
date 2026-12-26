# Branding

Sources for the launcher icons and native splash screens. The app does not
bundle these files; `tool/branding.sh` makes the platform files from them.

| File | What | Made by |
|---|---|---|
| `app_icon.png` | Launcher icon, 1024 px, no transparency (iOS refuses it) | you |
| `splash_logo.png` | Native splash logo, Android below 12 and iOS (96 dp at 4x) | the script, from `SplashLogo` |
| `splash_logo_android12.png` | Android 12+ splash icon canvas (288 dp at 4x) | the script, from `SplashLogo` |

The template uses Flutter's own icon and logo. For an app:

1. Put its icon in `app_icon.png`.
2. Draw its mark in `SplashLogo`
   (`lib/src/presentation/bootstrap/splash_screen.dart`).
3. If the theme's seed color changed, put the new surface colors in
   `flutter_native_splash.yaml` and `android/app/src/main/res/values*/colors.xml`
   (`flutter test test/presentation/native_splash_test.dart` shows them).
4. Run `tool/branding.sh`, then do a full rebuild and delete the app first:
   hot restart does not show launch screens, and iOS caches them.

Settings are in `flutter_launcher_icons.yaml` (add an Android adaptive icon
there) and `flutter_native_splash.yaml`. Copy the new
`web/icons/Icon-192.png` to `landing/icon-192.png`. The script draws
`landing/favicon.png` itself, from `SplashLogo`: do not copy the web one, it
is 16 px and blurry in a browser tab.
