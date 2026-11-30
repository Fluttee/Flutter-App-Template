import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../domain/reminders/daily_reminder.dart';
import '../../../domain/reminders/reminder_service.dart';
import '../../app_scope.dart';
import '../../l10n.dart';

/// The reminder's words in the user's language.
ReminderText reminderTextOf(AppLocalizations l10n) => (
  title: l10n.appTitle,
  body: l10n.reminderBody,
  channel: l10n.reminderChannel,
);

/// The Daily reminder row in Settings: a switch, the time (tap to change),
/// or, when the system's notifications are off, a tap to their settings.
class ReminderTile extends StatefulWidget {
  const ReminderTile({super.key});

  @override
  State<ReminderTile> createState() => _ReminderTileState();
}

class _ReminderTileState extends State<ReminderTile> {
  late final DailyReminder _daily;
  late final ReminderService _reminders;
  late final AppLifecycleListener _lifecycle;
  ReminderTime? _time;
  bool _loaded = false;
  bool _allowed = true;
  bool _busy = false;

  /// Counts the reads, so an older one that ends last is dropped.
  int _reads = 0;

  @override
  void initState() {
    super.initState();
    final services = AppScope.read(context).services;
    _daily = services.dailyReminder;
    _reminders = services.reminders;
    // Back from the system settings, where notifications may have changed.
    _lifecycle = AppLifecycleListener(
      onResume: () => unawaited(_readAllowed()),
    );
    unawaited(_load());
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final time = await _daily.load();
    if (!mounted) {
      return;
    }
    setState(() {
      _time = time;
      _loaded = true;
    });
    await _readAllowed();
  }

  Future<void> _readAllowed() async {
    final read = ++_reads;
    final allowed = await _reminders.isAllowed();
    if (mounted && read == _reads) {
      setState(() => _allowed = allowed);
    }
  }

  Future<void> _turnOn(ReminderTime time) async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    final result = await _daily.turnOn(time, reminderTextOf(l10n));
    if (!mounted) {
      return;
    }
    setState(() {
      _busy = false;
      if (result == ReminderStart.on) {
        _time = time;
        _allowed = true;
      }
    });
    if (result == ReminderStart.on) {
      return;
    }
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        result == ReminderStart.notAllowed
            ? SnackBar(
                content: Text(l10n.reminderNotAllowed),
                // Android stops asking after two refusals: only the
                // system settings can allow it then.
                action: SnackBarAction(
                  label: l10n.reminderSettings,
                  onPressed: () => unawaited(_reminders.openSettings()),
                ),
              )
            : SnackBar(content: Text(l10n.reminderFailed)),
      );
  }

  Future<void> _turnOff() async {
    setState(() => _busy = true);
    await _daily.turnOff();
    if (mounted) {
      setState(() {
        _busy = false;
        _time = null;
      });
    }
  }

  Future<void> _pickTime(ReminderTime time) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: time.hour, minute: time.minute),
    );
    if (picked != null && mounted) {
      await _turnOn(ReminderTime(picked.hour, picked.minute));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final time = _time;
    final blocked = time != null && !_allowed;
    final ready = _loaded && !_busy;
    return MergeSemantics(
      child: ListTile(
        leading: Icon(
          blocked
              ? Icons.notifications_off_outlined
              : Icons.notifications_outlined,
        ),
        title: Text(l10n.settingsReminder),
        subtitle: time == null
            ? null
            : Text(
                blocked
                    ? l10n.reminderBlocked
                    : MaterialLocalizations.of(context).formatTimeOfDay(
                        TimeOfDay(hour: time.hour, minute: time.minute),
                        alwaysUse24HourFormat:
                            MediaQuery.alwaysUse24HourFormatOf(context),
                      ),
              ),
        enabled: ready,
        onTap: time == null
            ? () => _turnOn(DailyReminder.defaultTime)
            : blocked
            ? _reminders.openSettings
            : () => _pickTime(time),
        trailing: Switch(
          value: time != null,
          onChanged: ready
              ? (on) => on ? _turnOn(DailyReminder.defaultTime) : _turnOff()
              : null,
        ),
      ),
    );
  }
}
