import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../domain/push/push_service.dart';
import '../../app_scope.dart';
import '../../l10n.dart';

/// The Notifications row in Settings: on, or off with a tap to allow.
/// When on, a tap opens the system settings, the only place to turn
/// them off.
class PushTile extends StatefulWidget {
  const PushTile({super.key});

  @override
  State<PushTile> createState() => _PushTileState();
}

class _PushTileState extends State<PushTile> {
  late final PushService _push;
  late final AppLifecycleListener _lifecycle;
  bool? _allowed;
  bool _busy = false;

  /// Counts the reads, so an older one that ends last is dropped.
  int _reads = 0;

  @override
  void initState() {
    super.initState();
    _push = AppScope.read(context).services.push;
    // Back from the system settings, where notifications may have changed.
    _lifecycle = AppLifecycleListener(onResume: () => unawaited(_read()));
    unawaited(_read());
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _read() async {
    final read = ++_reads;
    final allowed = await _push.isAllowed();
    if (mounted && read == _reads) {
      setState(() => _allowed = allowed);
    }
  }

  Future<void> _allow() async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    final allowed = await _push.requestPermission();
    _reads++;
    if (!mounted) {
      return;
    }
    setState(() {
      _busy = false;
      _allowed = allowed;
    });
    if (allowed) {
      return;
    }
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(l10n.pushNotAllowed),
          // Android stops asking after two refusals, iOS after one: only
          // the system settings can allow it then.
          action: SnackBarAction(
            label: l10n.reminderSettings,
            onPressed: () => unawaited(_push.openSettings()),
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final allowed = _allowed;
    return ListTile(
      leading: Icon(
        allowed ?? true
            ? Icons.notifications_active_outlined
            : Icons.notifications_off_outlined,
      ),
      title: Text(l10n.settingsPush),
      subtitle: allowed == null
          ? null
          : Text(allowed ? l10n.pushOn : l10n.pushOff),
      enabled: allowed != null && !_busy,
      onTap: allowed ?? false ? _push.openSettings : _allow,
    );
  }
}
