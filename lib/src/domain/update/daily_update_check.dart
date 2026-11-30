import '../settings/settings_store.dart';
import 'update_service.dart';

/// Checks for an update at most once a day, on stores that allow checking
/// by themselves (Play), and downloads one in the background.
class DailyUpdateCheck {
  DailyUpdateCheck(this._updates, this._store, {DateTime Function()? now})
    : _now = now ?? DateTime.now;

  final UpdateService _updates;
  final SettingsStore _store;
  final DateTime Function() _now;

  static const lastCheckKey = 'update.last_check';

  /// True when a download started.
  Future<bool> run() async {
    if (!_updates.checksByItself) {
      return false;
    }
    final now = _now().toUtc();
    final last = DateTime.tryParse(await _store.read(lastCheckKey) ?? '');
    if (last != null &&
        now.difference(last) < const Duration(days: 1) &&
        !now.isBefore(last)) {
      return false;
    }
    final found = await _updates.check();
    if (found == UpdateCheck.failed) {
      // Try again on the next launch.
      return false;
    }
    await _store.write(lastCheckKey, now.toIso8601String());
    return found == UpdateCheck.available &&
        await _updates.update(background: true) == UpdateStart.started;
  }
}
