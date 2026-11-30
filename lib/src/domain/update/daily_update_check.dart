import '../settings/settings_store.dart';
import 'update_service.dart';

/// On stores that allow checking by themselves (Play): checks on every
/// start, so an update downloaded on an earlier run offers a restart, and
/// starts a background download at most once a day.
class DailyUpdateCheck {
  DailyUpdateCheck(this._updates, this._store, {DateTime Function()? now})
    : _now = now ?? DateTime.now;

  final UpdateService _updates;
  final SettingsStore _store;
  final DateTime Function() _now;

  /// When a download was last offered.
  static const lastCheckKey = 'update.last_check';

  /// True when a download started.
  Future<bool> run() async {
    if (!_updates.checksByItself) {
      return false;
    }
    // A local call to Play; a downloaded update fires `downloaded` here.
    if (await _updates.check() != UpdateCheck.available) {
      return false;
    }
    final now = _now().toUtc();
    final last = DateTime.tryParse(await _store.read(lastCheckKey) ?? '');
    if (last != null &&
        now.difference(last) < const Duration(days: 1) &&
        !now.isBefore(last)) {
      return false;
    }
    await _store.write(lastCheckKey, now.toIso8601String());
    return await _updates.update(background: true) == UpdateStart.started;
  }
}
