import 'dart:async';

import 'package:clock/clock.dart';

import '../../domain/ads/ad_service.dart';

/// A loaded rewarded ad, for one show.
abstract interface class RewardedHandle {
  /// Calls [onEarned] once the reward is due, and either [onDismissed] or
  /// [onFailed] when the ad is gone.
  Future<void> show({
    required void Function() onEarned,
    required void Function() onDismissed,
    required void Function() onFailed,
  });

  void dispose();
}

/// Keeps one rewarded ad loaded for the next tap, so a user who picks one
/// gets it: asks again after no fill, and replaces one that got too old.
class RewardedSlot {
  RewardedSlot(this._load);

  /// Null when none came. Never throws, and ends in a limited time.
  final Future<RewardedHandle?> Function() _load;

  /// Google drops a loaded ad after one hour.
  static const maxAge = Duration(minutes: 55);

  /// After no fill or no network. Then only a tap or [resumed] asks again.
  static const retryDelays = [
    Duration(seconds: 30),
    Duration(minutes: 1),
    Duration(minutes: 2),
  ];

  /// The reward can come just after the ad closed.
  static const lateReward = Duration(seconds: 1);

  RewardedHandle? _ad;
  DateTime? _loadedAt;
  Future<void>? _loading;
  Timer? _retry;
  int _failures = 0;
  bool _on = false;
  NoAdReason? _missed;

  /// Why the last [show] had no ad. Null when the load itself failed: only
  /// the loader knows its error.
  NoAdReason? get missed => _missed;

  /// Goes up on [stop]: a load from before it is thrown away.
  int _run = 0;

  /// Ads can load from now on.
  void start() {
    _on = true;
    _failures = 0;
    unawaited(_preload());
  }

  /// No more requests, and no ad loaded before.
  void stop() {
    _on = false;
    _run++;
    _retry?.cancel();
    _loading = null;
    _ad?.dispose();
    _ad = null;
  }

  /// The app is back: the ad may be too old, or the network back.
  void resumed() {
    _failures = 0;
    unawaited(_preload());
  }

  /// Drops the loaded ad, which may no longer work, and loads another.
  void replace() {
    final ad = _ad;
    if (ad == null) {
      return;
    }
    _ad = null;
    ad.dispose();
    unawaited(_preload());
  }

  /// Shows the loaded ad, or waits for one up to [limit]. One that comes
  /// later is kept for the next tap.
  Future<RewardResult> show({required Duration limit}) async {
    final end = clock.now().add(limit);
    _failures = 0;
    // A loaded ad can still fail to show: then one more, a fresh one.
    for (var i = 0; i < 2; i++) {
      final joined = _loading != null;
      await _loadUntil(end);
      if (_ad == null && joined) {
        // That load began before the tap, maybe offline: ask once more.
        await _loadUntil(end);
      }
      final ad = _ad;
      if (ad == null) {
        _missed = !_on
            ? NoAdReason.notReady
            : i > 0
            ? NoAdReason.showFailed
            : _loading != null
            ? NoAdReason.timeout
            : null;
        return RewardResult.unavailable;
      }
      _ad = null;
      final result = await _showOne(ad);
      unawaited(_preload());
      if (result != RewardResult.unavailable) {
        return result;
      }
    }
    _missed = NoAdReason.showFailed;
    return RewardResult.unavailable;
  }

  Future<void> _loadUntil(DateTime end) async {
    final left = end.difference(clock.now());
    if (left > Duration.zero) {
      await _preload().timeout(left, onTimeout: () {});
    }
  }

  Future<RewardResult> _showOne(RewardedHandle ad) {
    final result = Completer<RewardResult>();
    var earned = false;
    var closed = false;
    void finish(RewardResult value) {
      if (!result.isCompleted) {
        ad.dispose();
        result.complete(earned ? RewardResult.earned : value);
      }
    }

    unawaited(
      ad
          .show(
            onEarned: () {
              earned = true;
              if (closed) {
                finish(RewardResult.earned);
              }
            },
            onDismissed: () {
              closed = true;
              if (earned) {
                finish(RewardResult.earned);
              } else {
                Timer(lateReward, () => finish(RewardResult.notEarned));
              }
            },
            onFailed: () => finish(RewardResult.unavailable),
          )
          .catchError((Object _) => finish(RewardResult.unavailable)),
    );
    return result.future;
  }

  Future<void> _preload() {
    if (!_on) {
      return Future.value();
    }
    final loadedAt = _loadedAt;
    if (_ad != null &&
        loadedAt != null &&
        clock.now().difference(loadedAt) >= maxAge) {
      _ad?.dispose();
      _ad = null;
    }
    if (_ad != null) {
      return Future.value();
    }
    _retry?.cancel();
    return _loading ??= _request(_run);
  }

  Future<void> _request(int run) async {
    final ad = await _load();
    if (run != _run) {
      ad?.dispose();
      return;
    }
    _loading = null;
    if (ad != null) {
      _ad = ad;
      _loadedAt = clock.now();
      _failures = 0;
    } else if (_failures < retryDelays.length) {
      _retry = Timer(retryDelays[_failures++], () => unawaited(_preload()));
    }
  }
}
