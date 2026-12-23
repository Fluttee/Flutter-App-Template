import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../domain/push/push_registration.dart';
import '../../app_scope.dart';
import '../../l10n.dart';

/// The Notifications switch in Settings: on when the system allows them and
/// the user did not turn them off here.
class PushTile extends StatefulWidget {
  const PushTile({super.key});

  @override
  State<PushTile> createState() => _PushTileState();
}

class _PushTileState extends State<PushTile> {
  late final PushRegistration _pushes;
  late final AppLifecycleListener _lifecycle;

  /// Null until read.
  bool? _on;
  bool _busy = false;

  /// Counts the reads, so an older one that ends last is dropped.
  int _reads = 0;

  @override
  void initState() {
    super.initState();
    _pushes = AppScope.read(context).services.pushRegistration;
    // Back from the system settings, where notifications may have changed.
    _lifecycle = AppLifecycleListener(onResume: _resumed);
    unawaited(_read());
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  void _resumed() {
    // The system's own prompt closing resumes the app too: [_set] goes on.
    if (!_busy) {
      unawaited(_read());
    }
  }

  Future<void> _read() async {
    final read = ++_reads;
    final on = await _pushes.isOn();
    if (mounted && read == _reads) {
      setState(() => _on = on);
    }
  }

  Future<void> _set(bool on) async {
    final push = AppScope.read(context).services.push;
    setState(() {
      _on = on;
      _busy = true;
    });
    var refused = false;
    try {
      if (on) {
        refused = !await _pushes.turnOn();
      } else {
        await _pushes.turnOff();
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        unawaited(_read());
      }
    }
    if (!refused || !mounted) {
      return;
    }
    final l10n = context.l10n;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(l10n.pushNotAllowed),
          persist: false,
          // Android stops asking after two refusals, iOS after one: only
          // the system settings can allow it then.
          action: SnackBarAction(
            label: l10n.reminderSettings,
            onPressed: () => unawaited(push.openSettings()),
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) => SwitchListTile(
    secondary: const Icon(Icons.notifications_outlined),
    title: Text(context.l10n.settingsPush),
    value: _on ?? false,
    onChanged: _on == null || _busy ? null : (on) => unawaited(_set(on)),
  );
}
