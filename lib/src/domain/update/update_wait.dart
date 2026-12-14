import '../remote/remote_values.dart';
import '../settings/settings_store.dart';

/// When the automatic update check stays quiet, so Play's own auto-update
/// can land first and a "No thanks" is respected. Only the automatic check
/// waits: never a manual check, a download or the forced minimum build.
class UpdateWait {
  UpdateWait(
    this._store, {
    this.askAfterDays = defaultAskAfterDays,
    this.pauseDays = defaultPauseDays,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  /// Reads `update_ask_after_days` and `update_pause_days`. A missing value
  /// or one out of range falls back to the default.
  factory UpdateWait.fromRemote(
    SettingsStore store,
    RemoteValues remote, {
    DateTime Function()? now,
  }) => UpdateWait(
    store,
    askAfterDays: _inRange(
      remote.intOf(askAfterDaysKey),
      maxAskAfterDays,
      defaultAskAfterDays,
    ),
    pauseDays: _inRange(
      remote.intOf(pauseDaysKey),
      maxPauseDays,
      defaultPauseDays,
    ),
    now: now,
  );

  /// Remote Config ints.
  static const askAfterDaysKey = 'update_ask_after_days';
  static const pauseDaysKey = 'update_pause_days';

  static const defaultAskAfterDays = 7;
  static const defaultPauseDays = 7;
  static const maxAskAfterDays = 365;
  static const maxPauseDays = 90;

  /// When the user last said no to Play's prompt.
  static const declinedAtKey = 'update.declined_at';

  /// Ask once Play says the update is this many days old. 0 asks at once.
  final int askAfterDays;

  /// Stay quiet this many days after a "No thanks". 0 never pauses.
  final int pauseDays;

  final SettingsStore _store;
  final DateTime Function() _now;

  static int _inRange(int? value, int max, int fallback) =>
      value != null && value >= 0 && value <= max ? value : fallback;

  /// [stalenessDays] is null when Play does not know yet: counts as 0.
  bool isStaleEnough(int? stalenessDays) =>
      (stalenessDays ?? 0) >= askAfterDays;

  /// True while a recent "No thanks" asks for quiet. A saved time in the
  /// future (the clock moved back) never pauses.
  Future<bool> isPaused() async {
    if (pauseDays == 0) {
      return false;
    }
    try {
      final declined = DateTime.tryParse(
        await _store.read(declinedAtKey) ?? '',
      );
      if (declined == null) {
        return false;
      }
      final since = _now().toUtc().difference(declined);
      return since >= Duration.zero && since < Duration(days: pauseDays);
    } on Object {
      // Unreadable: no pause, the next start asks.
      return false;
    }
  }

  /// A failed save only means the next start asks again.
  Future<void> rememberDecline() async {
    try {
      await _store.write(declinedAtKey, _now().toUtc().toIso8601String());
    } on Object {
      // Without the pause the next start only asks again.
    }
  }
}
