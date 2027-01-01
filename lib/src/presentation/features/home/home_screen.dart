import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/features/feature.dart';
import '../../../core/links/app_link.dart';
import '../../../domain/ads/ads_config.dart';
import '../../../domain/push/push_service.dart';
import '../../../domain/reminders/reminder_service.dart';
import '../../ads/ad_banner_slot.dart';
import '../../app_scope.dart';
import '../../l10n.dart';
import '../../router/app_router.dart';
import '../../router/link_routes.dart';
import '../reminders/reminder_tile.dart';
import 'app_shortcuts.dart';

/// The first screen. Replace it with the app's own, keeping the ads start
/// and the banner if the app shows ads.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  /// How long Home stays on top before its popups show.
  static const messagesDelay = Duration(seconds: 1);

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  StreamSubscription<void>? _updateDownloads;
  StreamSubscription<PushMessage>? _pushTaps;
  StreamSubscription<String>? _shortcutPicks;
  StreamSubscription<Uri>? _linkOpens;

  /// This start shows Home's popups, not yet shown.
  bool _messagesDue = false;

  /// Home is the top route: no screen or dialog above it.
  bool _onTop = false;
  Timer? _messagesTimer;

  /// The app icon shortcuts last set, by their titles.
  String? _shortcutTitles;

  /// The name the push channel was last given.
  String? _pushChannel;

  /// The words the reminder was last scheduled with.
  ReminderText? _reminderText;

  @override
  void initState() {
    super.initState();
    final services = AppScope.read(context).services;
    final pushOn = services.features.isOn(Feature.push);
    if (pushOn) {
      _pushTaps = services.push.opened.listen(_openPush);
    }
    if (services.features.isOn(Feature.shortcuts)) {
      _shortcutPicks = services.shortcuts.opened.listen(
        (type) => _open(shortcutRoutes[type]),
      );
    }
    if (services.features.isOn(Feature.appLinks)) {
      final host = services.env.appLinkHost;
      _linkOpens = services.appLinks.opened.listen(
        (uri) => _open(appLinkRouteOf(uri, host: host)),
      );
    }
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (pushOn) {
        if (await services.push.initialMessage() case final message?) {
          _openPush(message);
        }
      }
      // Consent and the tracking prompt once this screen shows, not over
      // the splash. Nothing happens when ads are off or already started.
      await services.ads.start();
      // After those prompts, never with them.
      if (pushOn) {
        await services.pushPrompt.onStart().catchError((Object _) => false);
      }
      // Last: a popup must not cover those prompts.
      if (services.features.isOn(Feature.inAppMessages) &&
          await services.homeMessages.onStart().catchError(
            (Object _) => false,
          ) &&
          mounted) {
        _messagesDue = true;
        _showMessagesWhenOnTop();
      }
    });
    if (services.features.isOn(Feature.update)) {
      _updateDownloads = services.update.downloaded.listen(
        (_) => _offerRestart(),
      );
      // Play only: an old enough update downloads while the app runs.
      unawaited(services.startupUpdateCheck.run());
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final services = AppScope.read(context).services;
    final l10n = context.l10n;
    // Runs again when a screen or a dialog above Home closes.
    _onTop = ModalRoute.isCurrentOf(context) ?? false;
    if (!_onTop) {
      // The wait starts again once Home is back on top.
      _messagesTimer?.cancel();
      _messagesTimer = null;
    }
    _showMessagesWhenOnTop();
    // On start and when the language changes.
    if (services.features.isOn(Feature.reminders)) {
      final text = reminderTextOf(l10n);
      if (text != _reminderText) {
        _reminderText = text;
        unawaited(services.dailyReminder.restore(text));
      }
    }
    if (services.features.isOn(Feature.push) &&
        l10n.pushChannel != _pushChannel) {
      _pushChannel = l10n.pushChannel;
      unawaited(services.push.setChannelName(l10n.pushChannel));
    }
    if (services.features.isOn(Feature.shortcuts)) {
      final items = appShortcutsOf(l10n);
      final titles = items.map((item) => item.title).join('\n');
      if (titles != _shortcutTitles) {
        _shortcutTitles = titles;
        unawaited(services.shortcuts.setItems(items));
      }
    }
  }

  @override
  void dispose() {
    unawaited(_updateDownloads?.cancel());
    unawaited(_pushTaps?.cancel());
    unawaited(_shortcutPicks?.cancel());
    unawaited(_linkOpens?.cancel());
    _messagesTimer?.cancel();
    super.dispose();
  }

  /// Home's popups, once Home has been on top for [HomeScreen.messagesDelay]: never
  /// over a screen a push or a link opened, nor over a dialog.
  void _showMessagesWhenOnTop() {
    if (!_messagesDue || !_onTop || _messagesTimer != null) {
      return;
    }
    _messagesTimer = Timer(HomeScreen.messagesDelay, () {
      _messagesTimer = null;
      if (!mounted || !_onTop) {
        return;
      }
      _messagesDue = false;
      unawaited(AppScope.read(context).services.homeMessages.show());
    });
  }

  void _openPush(PushMessage message) => _open(message.route);

  /// Opens a screen asked for from outside the app (`linkRoutes`).
  void _open(String? route) {
    if (mounted) {
      openLinkRoute(GoRouter.of(context), route);
    }
  }

  void _offerRestart() {
    if (!mounted) {
      return;
    }
    final l10n = context.l10n;
    final update = AppScope.read(context).services.update;
    final messenger = ScaffoldMessenger.of(context)..hideCurrentSnackBar();
    Future<void> restart() async {
      if (!await update.install()) {
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(l10n.updateFailed)));
      }
    }

    messenger.showSnackBar(
      SnackBar(
        content: Text(l10n.updateReady),
        // Stays until the user picks: the update waits for a restart.
        duration: const Duration(days: 1),
        showCloseIcon: true,
        action: SnackBarAction(
          label: l10n.updateRestart,
          onPressed: () => unawaited(restart()),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.appTitle),
        actions: [
          IconButton(
            tooltip: l10n.settingsTitle,
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => context.push(AppRoutes.settings),
          ),
        ],
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(l10n.homeTitle, style: theme.textTheme.headlineSmall),
              const SizedBox(height: 8),
              Text(
                l10n.homeBody,
                style: theme.textTheme.bodyMedium,
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: const AdBannerSlot(AdSpot.home),
    );
  }
}
