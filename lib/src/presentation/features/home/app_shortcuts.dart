import '../../../domain/shortcuts/shortcut_service.dart';
import '../../l10n.dart';
import '../../router/app_router.dart';

/// The screen each app icon shortcut opens. The types and the English
/// titles must match `UIApplicationShortcutItems` in `ios/Runner/Info.plist`
/// (a test checks), and each route must be in `linkRoutes`.
const shortcutRoutes = {'settings': AppRoutes.settings};

/// The Android items, in the user's language. Two or three at most: the
/// system adds its own.
List<AppShortcut> appShortcutsOf(AppLocalizations l10n) => [
  AppShortcut(
    type: 'settings',
    title: l10n.settingsTitle,
    androidIcon: 'ic_shortcut_settings',
  ),
];
