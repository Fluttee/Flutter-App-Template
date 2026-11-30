import '../settings/settings_store.dart';

/// Whether the welcome pages were seen on this device.
class Onboarding {
  const Onboarding(this._store);

  final SettingsStore _store;

  static const doneKey = 'onboarding.done';

  /// True until [finish]. A mark that cannot be read counts as seen: the
  /// pages must never keep the user out of the app.
  Future<bool> isDue() async {
    try {
      return await _store.read(doneKey) == null;
    } on Object {
      return false;
    }
  }

  /// Marks the pages seen. A failed save only shows them again next start.
  Future<void> finish() async {
    try {
      await _store.write(doneKey, 'true');
    } on Object {
      // Seen for this run anyway.
    }
  }
}
