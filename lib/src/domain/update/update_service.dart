import 'dart:async';

/// What a check for a newer version found.
enum UpdateCheck {
  upToDate,
  available,

  /// Android: a newer version downloaded on an earlier run waits for a
  /// restart. [UpdateService.downloaded] fires too.
  downloaded,

  /// Android: the update is downloading or installing. Nothing to ask.
  inProgress,

  /// Android, automatic check only: a newer version exists but the check
  /// waits (see `UpdateWait`). Nothing is shown.
  postponed,

  /// Offline, the store did not answer, or an install the store does not
  /// know (a debug build on Android).
  failed,
}

/// How starting an update went.
enum UpdateStart {
  started,

  /// The user said no to the store's prompt.
  declined,
  failed,
}

/// Updates from the store: Play's in-app updates on Android, the App
/// Store page over the app on iOS.
abstract interface class UpdateService {
  /// Play checks by itself on each start. The App Store updates apps by
  /// itself, so iOS checks only when asked.
  bool get checksByItself;

  /// [automatic] is the check at start: Play may answer
  /// [UpdateCheck.postponed]. A manual one never waits.
  Future<UpdateCheck> check({bool automatic = false});

  /// Android: Play's full-screen update, or with [background] a download
  /// that keeps the app usable, then [downloaded]. iOS: the App Store page.
  Future<UpdateStart> update({bool background = false});

  /// Android: a download in the background is done; [install] restarts the
  /// app on the new version.
  Stream<void> get downloaded;

  /// False when the restart failed.
  Future<bool> install();
}

/// No store: web, desktop, the feature off.
class NoUpdates implements UpdateService {
  const NoUpdates();

  @override
  bool get checksByItself => false;

  @override
  Future<UpdateCheck> check({bool automatic = false}) async =>
      UpdateCheck.upToDate;

  @override
  Future<UpdateStart> update({bool background = false}) async =>
      UpdateStart.failed;

  @override
  Stream<void> get downloaded => const Stream.empty();

  @override
  Future<bool> install() async => false;
}

/// A store in memory: tests and the sample data build.
class MemoryUpdates implements UpdateService {
  MemoryUpdates({
    this.result = UpdateCheck.upToDate,
    this.checksByItself = true,
  });

  /// What [check] finds.
  UpdateCheck result;

  /// What [update] answers.
  UpdateStart start = UpdateStart.started;

  int checks = 0;

  /// The `automatic` flag of each [check].
  final automaticChecks = <bool>[];
  final updates = <bool>[];
  int installs = 0;

  @override
  final bool checksByItself;

  final _downloaded = StreamController<void>.broadcast();

  @override
  Future<UpdateCheck> check({bool automatic = false}) async {
    checks++;
    automaticChecks.add(automatic);
    if (result == UpdateCheck.downloaded) {
      _downloaded.add(null);
    }
    return result;
  }

  @override
  Future<UpdateStart> update({bool background = false}) async {
    updates.add(background);
    return start;
  }

  /// Ends a download in the background.
  void finishDownload() => _downloaded.add(null);

  @override
  Stream<void> get downloaded => _downloaded.stream;

  /// What [install] answers.
  bool installWorks = true;

  @override
  Future<bool> install() async {
    installs++;
    return installWorks;
  }
}
