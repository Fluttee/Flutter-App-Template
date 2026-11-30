import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/features/feature.dart';
import '../../../domain/reminders/reminder_service.dart';
import '../../ads/ad_banner_slot.dart';
import '../../app_scope.dart';
import '../../l10n.dart';
import '../../router/app_router.dart';
import '../reminders/reminder_tile.dart';

/// The first screen. Replace it with the app's own, keeping the ads start
/// and the banner if the app shows ads.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  StreamSubscription<void>? _updateDownloads;

  /// The words the reminder was last scheduled with.
  ReminderText? _reminderText;

  @override
  void initState() {
    super.initState();
    final services = AppScope.read(context).services;
    // Consent and the tracking prompt once this screen shows, not over the
    // splash. Nothing happens when ads are off or already started.
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => unawaited(services.ads.start()),
    );
    if (services.features.isOn(Feature.update)) {
      _updateDownloads = services.update.downloaded.listen(
        (_) => _offerRestart(),
      );
      // Play only: once a day, an update downloads while the app runs.
      unawaited(services.dailyUpdateCheck.run());
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final services = AppScope.read(context).services;
    if (!services.features.isOn(Feature.reminders)) {
      return;
    }
    // On start and when the language changes.
    final text = reminderTextOf(context.l10n);
    if (text != _reminderText) {
      _reminderText = text;
      unawaited(services.dailyReminder.restore(text));
    }
  }

  @override
  void dispose() {
    unawaited(_updateDownloads?.cancel());
    super.dispose();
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
      bottomNavigationBar: const AdBannerSlot(),
    );
  }
}
