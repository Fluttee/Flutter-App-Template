import 'dart:async';

/// Where the ads are.
enum AdStatus {
  /// Not started, or ads off.
  off,

  /// Asking for consent, then starting the SDK.
  starting,

  /// Ads can load.
  ready,

  /// The start failed (no network, consent timed out or refused). Tried
  /// again when the app comes back, at most once a minute.
  unavailable,
}

/// How a rewarded ad ended.
enum RewardResult {
  /// Watched to the end: give the reward.
  earned,

  /// Closed early.
  notEarned,

  /// None to show (offline, no fill, ads off). Not the user's fault, so
  /// apps usually give the reward anyway.
  unavailable,
}

/// Why a rewarded ad ended [RewardResult.unavailable], for the usage data. A
/// blocked ad server looks the same as no network.
enum NoAdReason {
  offline('offline'),
  noFill('no_fill'),

  /// Still loading when the wait ended.
  timeout('timeout'),
  showFailed('show_failed'),

  /// The SDK did not start: no consent, or no network at the start.
  notReady('not_ready'),
  error('error');

  const NoAdReason(this.key);

  final String key;
}

/// Full-screen ads and the consent around them. Banners and native ads
/// are widgets, loaded through `AdViews` in presentation.
abstract interface class AdService {
  /// Whether this app runs ads at all: false for [NoAds]. Known from the
  /// first frame, before [start], so a banner can keep its room.
  bool get enabled;

  /// The SDK's state, [removed] or not: rewarded ads need it ready.
  AdStatus get status;

  /// Whether the user can change their ad consent: Settings then shows
  /// Ad privacy. Known once [start] has asked.
  bool get privacyOptionsRequired;

  /// Ads removed for this user (Pro, or Remove Ads bought). Banners, native
  /// ads and interstitials go away; rewarded ads stay, for the user to pick
  /// for a reward.
  bool get removed;

  /// Fires when [status], [privacyOptionsRequired] or [removed] change.
  Stream<void> get changes;

  /// Asks for consent (Google's form), then on iOS for tracking, then
  /// starts the SDK. Call it once the first real screen shows, so no prompt
  /// covers a splash or sign-in. Also while [removed], for rewarded ads.
  /// Does nothing while starting or ready. Never throws.
  Future<void> start();

  /// Google's form to change the ad consent. Never throws.
  Future<void> showPrivacyOptions();

  /// Shows an interstitial if one is loaded, the last one was over
  /// `interstitialGap` ago and ads are not [removed]. True when one showed.
  /// Never throws.
  Future<bool> showInterstitial();

  /// Loads and shows a rewarded ad, [removed] or not: the reward is for
  /// watching it, so a reward never comes without the ad. Never throws.
  Future<RewardResult> showRewarded();

  /// Why the last [showRewarded] ended [RewardResult.unavailable].
  NoAdReason get noAdReason;

  void setRemoved({required bool removed});

  void dispose();
}

/// Ads off: web, desktop, tests, and `Feature.ads` off.
class NoAds implements AdService {
  const NoAds();

  @override
  bool get enabled => false;

  @override
  AdStatus get status => AdStatus.off;

  @override
  bool get privacyOptionsRequired => false;

  @override
  bool get removed => false;

  @override
  Stream<void> get changes => const Stream.empty();

  @override
  Future<void> start() async {}

  @override
  Future<void> showPrivacyOptions() async {}

  @override
  Future<bool> showInterstitial() async => false;

  @override
  Future<RewardResult> showRewarded() async => RewardResult.unavailable;

  @override
  NoAdReason get noAdReason => NoAdReason.notReady;

  @override
  void setRemoved({required bool removed}) {}

  @override
  void dispose() {}
}

/// In memory, for tests and the sample data build: [start] makes it ready
/// at once, and the full-screen ads end with [nextReward].
class MemoryAds implements AdService {
  MemoryAds({
    this.privacyOptionsRequired = false,
    this.nextReward = RewardResult.earned,
  });

  final _changes = StreamController<void>.broadcast();
  AdStatus _status = AdStatus.off;
  bool _removed = false;

  @override
  bool privacyOptionsRequired;

  /// What [showRewarded] returns.
  RewardResult nextReward;

  @override
  NoAdReason noAdReason = NoAdReason.noFill;

  @override
  bool get enabled => true;

  /// How many times each was shown.
  int interstitials = 0;
  int rewarded = 0;
  int privacyFormsShown = 0;

  @override
  AdStatus get status => _status;

  @override
  bool get removed => _removed;

  @override
  Stream<void> get changes => _changes.stream;

  @override
  Future<void> start() async {
    if (_status == AdStatus.ready) {
      return;
    }
    _status = AdStatus.ready;
    _changes.add(null);
  }

  @override
  Future<void> showPrivacyOptions() async {
    privacyFormsShown++;
  }

  @override
  Future<bool> showInterstitial() async {
    if (_removed || status != AdStatus.ready) {
      return false;
    }
    interstitials++;
    return true;
  }

  @override
  Future<RewardResult> showRewarded() async {
    if (status != AdStatus.ready) {
      return RewardResult.unavailable;
    }
    rewarded++;
    return nextReward;
  }

  @override
  void setRemoved({required bool removed}) {
    if (removed == _removed) {
      return;
    }
    _removed = removed;
    _changes.add(null);
  }

  @override
  void dispose() => unawaited(_changes.close());
}
