import 'update_service.dart';

/// On stores that allow checking by themselves (Play): checks on every
/// start, so an update downloaded on an earlier run offers a restart, and
/// starts a background download when the store asks for one. The Play
/// service decides when to wait (see `UpdateWait`).
class StartupUpdateCheck {
  StartupUpdateCheck(this._updates);

  final UpdateService _updates;

  /// True when a download started.
  Future<bool> run() async {
    if (!_updates.checksByItself) {
      return false;
    }
    // A local call to Play; a downloaded update fires `downloaded` here.
    if (await _updates.check(automatic: true) != UpdateCheck.available) {
      return false;
    }
    return await _updates.update(background: true) == UpdateStart.started;
  }
}
