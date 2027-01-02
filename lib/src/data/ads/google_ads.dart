import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import '../../core/ads/ad_mob_ids.dart';
import '../../domain/ads/ad_service.dart';
import 'rewarded_slot.dart';

/// A loaded banner or native ad: `child` goes in the tree once, at `size`
/// for a banner. The caller disposes it after taking it out of the tree.
typedef LoadedAd = ({Widget child, Size size, VoidCallback dispose});

/// What a failed load's `AdError.code` means: the two SDKs number them
/// differently (`AdRequest` on Android, `GADErrorCode` on iOS).
NoAdReason noAdReasonOf(int code, {required bool ios}) => switch (code) {
  2 => NoAdReason.offline,
  1 when ios => NoAdReason.noFill,
  3 || 9 when !ios => NoAdReason.noFill,
  5 when ios => NoAdReason.timeout,
  _ => NoAdReason.error,
};

enum _Consent {
  completed,
  failed,
  timedOut,

  /// Timed out with the form on screen: the user is still reading it.
  formOpen,
}

/// `google_mobile_ads` on Android and iOS. Google's order: consent first,
/// the iOS tracking prompt second, the SDK last. Nothing is requested
/// before consent allows it.
class GoogleAds implements AdService {
  GoogleAds({
    required this.ids,
    required this.interstitialGap,
    this.interstitials = true,
    this.testDeviceIds = const [],
  });

  final AdMobIds ids;

  /// The least time between two interstitials.
  final Duration interstitialGap;

  /// False when off in `AdsConfig`: none is loaded or shown.
  final bool interstitials;

  /// Devices that get test ads from the real units: the hashed ids the SDK
  /// logs on the first request.
  final List<String> testDeviceIds;

  /// The tracking prompt in `AppDelegate.swift`: no ATT package builds with
  /// Swift Package Manager.
  static const attChannel = MethodChannel('app/att');
  static const _consentTimeout = Duration(seconds: 10);
  static const _loadTimeout = Duration(seconds: 30);

  /// The most a user who picked a rewarded ad waits for it.
  static const _rewardedWait = Duration(seconds: 15);

  /// A rewarded ad that comes after the wait still serves the next tap.
  static const _rewardedLoadTimeout = Duration(minutes: 1);
  static const _retryInterval = Duration(minutes: 1);

  /// Ads loaded before a longer break in the background are replaced.
  static const _backgroundLimit = Duration(seconds: 30);

  /// Google drops a loaded ad after one hour.
  static const _interstitialMaxAge = Duration(minutes: 55);

  final _changes = StreamController<void>.broadcast();
  AdStatus _status = AdStatus.off;
  bool _privacyOptionsRequired = false;
  bool _removed = false;

  bool _starting = false;

  bool _consentPending = false;
  bool _retryAfterConsent = false;
  int _nextConsentId = 0;
  int? _activeConsentId;
  bool _disposed = false;
  DateTime? _lastRetryAt;
  DateTime? _backgroundedAt;
  AppLifecycleListener? _lifecycle;
  Completer<void>? _appActive;

  InterstitialAd? _interstitial;
  DateTime? _interstitialLoadedAt;
  Future<void>? _interstitialLoad;
  DateTime? _lastInterstitialAt;
  late final _rewarded = RewardedSlot(_loadRewarded);

  /// Why the last rewarded load failed.
  NoAdReason _loadError = NoAdReason.error;

  @override
  NoAdReason get noAdReason =>
      _ready ? _rewarded.missed ?? _loadError : NoAdReason.notReady;

  @override
  bool get enabled => true;

  @override
  AdStatus get status => _status;

  @override
  bool get privacyOptionsRequired => _privacyOptionsRequired;

  @override
  bool get removed => _removed;

  @override
  Stream<void> get changes => _changes.stream;

  bool get _ready => !_disposed && status == AdStatus.ready;

  void _setStatus(AdStatus value) {
    if (_disposed || value == _status) {
      return;
    }
    _status = value;
    _changes.add(null);
  }

  @override
  void setRemoved({required bool removed}) {
    if (_disposed || removed == _removed) {
      return;
    }
    _removed = removed;
    if (removed) {
      // Rewarded ads stay: the user still picks them for a reward.
      unawaited(_interstitial?.dispose());
      _interstitial = null;
    } else if (_status == AdStatus.ready) {
      _preload();
    }
    _changes.add(null);
  }

  @override
  Future<void> start() async {
    if (_disposed ||
        _starting ||
        _consentPending ||
        _status == AdStatus.ready) {
      return;
    }
    _starting = true;
    _setStatus(AdStatus.starting);
    _lifecycle ??= AppLifecycleListener(
      onPause: () => _backgroundedAt ??= clock.now(),
      onResume: _resumed,
    );
    try {
      await _waitUntilAppIsActive();
      if (_disposed) {
        return;
      }
      final consent = await _requestConsent();
      if (_disposed) {
        return;
      }
      switch (consent) {
        case _Consent.formOpen:
          // Still starting: when the form closes, the start runs again.
          return;
        case _Consent.timedOut:
          _setStatus(AdStatus.unavailable);
          return;
        case _Consent.completed || _Consent.failed:
          break;
      }
      // Also when consent does not allow ads: the user can change it then.
      await _readPrivacyOptionsRequirement();
      // Something may have covered the app while the form was up.
      await _waitUntilAppIsActive();
      if (_disposed) {
        return;
      }
      // Also when consent failed (no privacy message set up in AdMob):
      // otherwise iOS never shows the prompt.
      await _requestTracking();
      if (_disposed) {
        return;
      }
      if (!await ConsentInformation.instance.canRequestAds()) {
        _setStatus(AdStatus.unavailable);
        return;
      }
      if (testDeviceIds.isNotEmpty) {
        await MobileAds.instance.updateRequestConfiguration(
          RequestConfiguration(testDeviceIds: testDeviceIds),
        );
      }
      await MobileAds.instance.initialize();
      _setStatus(AdStatus.ready);
      _preload();
    } on Object catch (error) {
      debugPrint('Ads did not start: $error');
      _setStatus(AdStatus.unavailable);
    } finally {
      _starting = false;
      if (_retryAfterConsent) {
        _retryAfterConsent = false;
        unawaited(start());
      }
    }
  }

  /// iOS drops the tracking prompt and UMP cannot show its form while the
  /// app is inactive, for example under a call or the control center.
  Future<void> _waitUntilAppIsActive() {
    final state = WidgetsBinding.instance.lifecycleState;
    if (state == null || state == AppLifecycleState.resumed) {
      return Future.value();
    }
    return (_appActive ??= Completer<void>()).future;
  }

  void _resumed() {
    final appActive = _appActive;
    _appActive = null;
    appActive?.complete();
    _replaceAdsKeptInBackground();
    if (_dropOldInterstitial()) {
      unawaited(_loadInterstitial());
    }
    unawaited(_retryIfUnavailable());
    _rewarded.resumed();
  }

  /// Android can kill the WebView process of a loaded ad while the app is in
  /// the background. Such an ad shows as a black screen that does not close,
  /// and nothing reports it, so ads from before a longer break are replaced.
  void _replaceAdsKeptInBackground() {
    final backgroundedAt = _backgroundedAt;
    _backgroundedAt = null;
    if (backgroundedAt == null ||
        defaultTargetPlatform != TargetPlatform.android) {
      return;
    }
    final away = clock.now().difference(backgroundedAt);
    // Negative: the device clock was moved back.
    if (!away.isNegative && away < _backgroundLimit) {
      return;
    }
    final interstitial = _interstitial;
    if (interstitial != null) {
      _interstitial = null;
      unawaited(interstitial.dispose());
      unawaited(_loadInterstitial());
    }
    _rewarded.replace();
  }

  /// A start without network ends unavailable: try again when the app
  /// comes back, at most once a minute.
  Future<void> _retryIfUnavailable() async {
    if (_status != AdStatus.unavailable || _starting || _consentPending) {
      return;
    }
    final now = clock.now();
    final last = _lastRetryAt;
    if (last != null && now.difference(last) < _retryInterval) {
      return;
    }
    _lastRetryAt = now;
    await start();
  }

  /// UMP: updates the consent info, then shows the form when the user's
  /// region needs one. Gives up after [_consentTimeout]; a form still on
  /// screen then starts the ads again once it closes.
  Future<_Consent> _requestConsent() {
    final completer = Completer<_Consent>();
    final id = ++_nextConsentId;
    _activeConsentId = id;
    _consentPending = true;
    var callbackActive = true;
    var formStarted = false;
    var timedOut = false;

    bool current() => _activeConsentId == id;

    void clear() {
      if (current()) {
        _consentPending = false;
        _activeConsentId = null;
      }
    }

    void finish() {
      if (!current()) {
        return;
      }
      clear();
      if (timedOut && !_disposed) {
        if (_starting) {
          _retryAfterConsent = true;
        } else {
          unawaited(start());
        }
      }
    }

    void completeWith(_Consent result) {
      finish();
      if (!completer.isCompleted) {
        completer.complete(result);
      }
    }

    try {
      ConsentInformation.instance.requestConsentInfoUpdate(
        ConsentRequestParameters(),
        () async {
          if (!callbackActive || _disposed) {
            return;
          }
          formStarted = true;
          try {
            await ConsentForm.loadAndShowConsentFormIfRequired((_) {});
            if (callbackActive && !_disposed && !completer.isCompleted) {
              completer.complete(_Consent.completed);
            }
          } on Object {
            if (callbackActive && !completer.isCompleted) {
              completer.complete(_Consent.failed);
            }
          } finally {
            finish();
          }
        },
        (_) {
          if (!callbackActive) {
            if (!formStarted) {
              clear();
            }
            return;
          }
          completeWith(_Consent.failed);
        },
      );
    } on Object {
      completeWith(_Consent.failed);
    }
    return completer.future.timeout(
      _consentTimeout,
      onTimeout: () {
        timedOut = true;
        callbackActive = false;
        if (!formStarted) {
          clear();
          return _Consent.timedOut;
        }
        return _Consent.formOpen;
      },
    );
  }

  Future<void> _requestTracking() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.iOS) {
      return;
    }
    try {
      await attChannel.invokeMethod<int>('requestTrackingAuthorization');
    } on MissingPluginException {
      // Ads still start without it, with non-personalized ads.
    } on PlatformException {
      // The same.
    }
  }

  Future<void> _readPrivacyOptionsRequirement() async {
    bool required;
    try {
      required =
          await ConsentInformation.instance
              .getPrivacyOptionsRequirementStatus() ==
          PrivacyOptionsRequirementStatus.required;
    } on Object {
      required = false;
    }
    if (!_disposed && required != _privacyOptionsRequired) {
      _privacyOptionsRequired = required;
      _changes.add(null);
    }
  }

  @override
  Future<void> showPrivacyOptions() async {
    if (_disposed || !_privacyOptionsRequired) {
      return;
    }
    try {
      await ConsentForm.showPrivacyOptionsForm((_) {});
      if (_disposed) {
        return;
      }
      await _readPrivacyOptionsRequirement();
      final allowed = await ConsentInformation.instance.canRequestAds();
      if (_disposed) {
        return;
      }
      if (!allowed && _status == AdStatus.ready) {
        // Consent withdrawn: no more requests, and no ad loaded before.
        _dropFullScreenAds();
        _setStatus(AdStatus.unavailable);
      } else if (allowed && _status == AdStatus.unavailable) {
        // Consent given now: the ads can start.
        unawaited(start());
      }
    } on Object catch (error) {
      debugPrint('Ad privacy options failed: $error');
    }
  }

  /// The anchored adaptive banner for [width], as tall as Google's standard
  /// one: 50 at 320, 56 at 360. The large one takes up to a fifth of the
  /// screen.
  Future<AdSize> _bannerSize(int width) async {
    try {
      final size =
          // Deprecated for the large one, which is too tall under content.
          // ignore: deprecated_member_use
          await AdSize.getCurrentOrientationAnchoredAdaptiveBannerAdSize(width);
      return size ?? AdSize.banner;
    } on Object {
      return AdSize.banner;
    }
  }

  /// A banner at most [width] wide, or null while not ready, when narrower
  /// than the smallest banner (320) or when none fills. Never throws.
  Future<LoadedAd?> loadBanner(int width) async {
    if (!_ready || width < AdSize.banner.width) {
      return null;
    }
    final size = await _bannerSize(width);
    // Consent can go while the size is asked for.
    if (!_ready) {
      return null;
    }
    final loaded = Completer<bool>();
    final ad = BannerAd(
      size: size,
      adUnitId: ids.banner,
      request: const AdRequest(),
      listener: BannerAdListener(
        onAdLoaded: (_) => _complete(loaded, value: true),
        onAdFailedToLoad: (_, error) {
          debugPrint('Banner did not load: ${error.message}');
          _complete(loaded, value: false);
        },
      ),
    );
    return _finishLoad(
      ad,
      loaded,
      () => AdWidget(ad: ad),
      Size(size.width.toDouble(), size.height.toDouble()),
    );
  }

  /// A native ad in Google's small template, in the given colors, or null
  /// as [loadBanner]. Its size is the slot's to pick. Never throws.
  Future<LoadedAd?> loadNative({
    required Color background,
    required Color text,
    required Color secondaryText,
    required Color accent,
    required Color onAccent,
    double cornerRadius = 0,
  }) async {
    if (!_ready) {
      return null;
    }
    final loaded = Completer<bool>();
    final ad = NativeAd(
      adUnitId: ids.native,
      request: const AdRequest(),
      nativeTemplateStyle: NativeTemplateStyle(
        templateType: TemplateType.small,
        mainBackgroundColor: background,
        cornerRadius: cornerRadius,
        callToActionTextStyle: NativeTemplateTextStyle(
          textColor: onAccent,
          backgroundColor: accent,
          style: NativeTemplateFontStyle.bold,
        ),
        primaryTextStyle: NativeTemplateTextStyle(
          textColor: text,
          backgroundColor: background,
          style: NativeTemplateFontStyle.bold,
        ),
        secondaryTextStyle: NativeTemplateTextStyle(
          textColor: secondaryText,
          backgroundColor: background,
        ),
        tertiaryTextStyle: NativeTemplateTextStyle(
          textColor: secondaryText,
          backgroundColor: background,
        ),
      ),
      listener: NativeAdListener(
        onAdLoaded: (_) => _complete(loaded, value: true),
        onAdFailedToLoad: (_, error) {
          debugPrint('Native ad did not load: ${error.message}');
          _complete(loaded, value: false);
        },
      ),
    );
    // A global key moves the view when its parents change instead of
    // mounting the same ad twice.
    return _finishLoad(
      ad,
      loaded,
      () => AdWidget(key: GlobalKey(), ad: ad),
      Size.zero,
    );
  }

  Future<LoadedAd?> _finishLoad(
    AdWithView ad,
    Completer<bool> loaded,
    Widget Function() view,
    Size size,
  ) async {
    try {
      await ad.load();
      final filled = await loaded.future.timeout(
        _loadTimeout,
        onTimeout: () => false,
      );
      if (!filled || !_ready) {
        unawaited(ad.dispose());
        return null;
      }
      return (
        child: view(),
        size: size,
        dispose: () => unawaited(ad.dispose()),
      );
    } on Object catch (error) {
      debugPrint('Ad did not load: $error');
      unawaited(ad.dispose());
      return null;
    }
  }

  static void _complete(Completer<bool> completer, {required bool value}) {
    if (!completer.isCompleted) {
      completer.complete(value);
    }
  }

  void _preload() {
    if (!_removed) {
      unawaited(_loadInterstitial());
    }
    if (_ready) {
      _rewarded.start();
    }
  }

  @override
  Future<bool> showInterstitial() async {
    if (!interstitials || _removed || !_ready) {
      return false;
    }
    final last = _lastInterstitialAt;
    if (last != null && clock.now().difference(last) < interstitialGap) {
      return false;
    }
    _dropOldInterstitial();
    final ad = _interstitial;
    if (ad == null) {
      // None now: one is ready for the next time.
      unawaited(_loadInterstitial());
      return false;
    }
    _interstitial = null;
    var done = false;
    void finish() {
      if (done) {
        return;
      }
      done = true;
      unawaited(ad.dispose());
      unawaited(_loadInterstitial());
    }

    ad.fullScreenContentCallback = FullScreenContentCallback<InterstitialAd>(
      // The gap starts once one was seen: a failed show does not count.
      onAdShowedFullScreenContent: (_) => _lastInterstitialAt = clock.now(),
      onAdDismissedFullScreenContent: (_) => finish(),
      onAdFailedToShowFullScreenContent: (_, _) => finish(),
    );
    try {
      await ad.show();
      return true;
    } on Object {
      finish();
      return false;
    }
  }

  @override
  Future<RewardResult> showRewarded() async {
    final end = clock.now().add(_rewardedWait);
    if (!_ready) {
      // Not started yet, still starting, or failed before: the user asked
      // for an ad, so try now, whatever the last retry was.
      await start().timeout(_rewardedWait, onTimeout: () {});
      // Consent on a slow network: that start ended, the next one follows.
      if (_status == AdStatus.starting) {
        await _changes.stream
            .firstWhere((_) => _status != AdStatus.starting, orElse: () {})
            .timeout(end.difference(clock.now()), onTimeout: () {});
      }
    }
    if (!_ready) {
      return RewardResult.unavailable;
    }
    return _rewarded.show(limit: end.difference(clock.now()));
  }

  /// `load` returns once the request is sent; the ad comes in a callback.
  /// One that comes after the time limit is disposed (it would leak).
  Future<RewardedHandle?> _loadRewarded() async {
    final arrived = Completer<RewardedAd?>();
    var late = false;
    try {
      await RewardedAd.load(
        adUnitId: ids.rewarded,
        request: const AdRequest(),
        rewardedAdLoadCallback: RewardedAdLoadCallback(
          onAdLoaded: (ad) {
            if (late) {
              unawaited(ad.dispose());
            } else {
              arrived.complete(ad);
            }
          },
          onAdFailedToLoad: (error) {
            debugPrint('Rewarded ad did not load: ${error.message}');
            if (!late) {
              _loadError = noAdReasonOf(
                error.code,
                ios: defaultTargetPlatform == TargetPlatform.iOS,
              );
              arrived.complete(null);
            }
          },
        ),
      );
      final ad = await arrived.future.timeout(
        _rewardedLoadTimeout,
        onTimeout: () {
          late = true;
          _loadError = NoAdReason.timeout;
          return null;
        },
      );
      return ad == null ? null : _GoogleRewarded(ad);
    } on Object catch (error) {
      late = true;
      _loadError = NoAdReason.error;
      debugPrint('Rewarded ad did not load: $error');
      return null;
    }
  }

  Future<void> _loadInterstitial() {
    if (!interstitials || _removed || !_ready || _interstitial != null) {
      return Future.value();
    }
    return _interstitialLoad ??= _loadFullScreen(
      (callback) => InterstitialAd.load(
        adUnitId: ids.interstitial,
        request: const AdRequest(),
        adLoadCallback: InterstitialAdLoadCallback(
          onAdLoaded: (ad) => callback(ad, () {
            _interstitial = ad;
            _interstitialLoadedAt = clock.now();
          }),
          onAdFailedToLoad: (_) => callback(null, null),
        ),
      ),
      keep: () => !_removed && _interstitial == null,
    ).whenComplete(() => _interstitialLoad = null);
  }

  /// `load` returns once the request is sent; the ad comes in a callback.
  /// One that comes after the time limit, after a newer one or once ads
  /// are off is disposed, not kept (it would leak).
  Future<void> _loadFullScreen(
    Future<void> Function(
      void Function(AdWithoutView? ad, VoidCallback? store) callback,
    )
    request, {
    required bool Function() keep,
  }) async {
    final arrived = Completer<void>();
    void callback(AdWithoutView? ad, VoidCallback? store) {
      if (ad != null) {
        if (_ready && keep()) {
          store!();
        } else {
          unawaited(ad.dispose());
        }
      }
      if (!arrived.isCompleted) {
        arrived.complete();
      }
    }

    try {
      await request(callback);
      await arrived.future.timeout(_loadTimeout, onTimeout: () {});
    } on Object catch (error) {
      debugPrint('Full-screen ad did not load: $error');
    }
  }

  /// Drops the loaded interstitial once it is too old to show. True when it
  /// did.
  bool _dropOldInterstitial() {
    final ad = _interstitial;
    final loadedAt = _interstitialLoadedAt;
    if (ad == null ||
        loadedAt == null ||
        clock.now().difference(loadedAt) < _interstitialMaxAge) {
      return false;
    }
    _interstitial = null;
    unawaited(ad.dispose());
    return true;
  }

  void _dropFullScreenAds() {
    unawaited(_interstitial?.dispose());
    _interstitial = null;
    _rewarded.stop();
  }

  @override
  void dispose() {
    if (_disposed) {
      return;
    }
    _disposed = true;
    _lifecycle?.dispose();
    _lifecycle = null;
    // Lets a start that waits for the app to be active finish.
    final appActive = _appActive;
    _appActive = null;
    appActive?.complete();
    _dropFullScreenAds();
    unawaited(_changes.close());
  }
}

class _GoogleRewarded implements RewardedHandle {
  _GoogleRewarded(this._ad);

  final RewardedAd _ad;

  @override
  Future<void> show({
    required void Function() onEarned,
    required void Function() onDismissed,
    required void Function() onFailed,
  }) {
    _ad.fullScreenContentCallback = FullScreenContentCallback<RewardedAd>(
      onAdDismissedFullScreenContent: (_) => onDismissed(),
      onAdFailedToShowFullScreenContent: (_, error) {
        debugPrint('Rewarded ad did not show: ${error.message}');
        onFailed();
      },
    );
    return _ad.show(onUserEarnedReward: (_, _) => onEarned());
  }

  @override
  void dispose() => unawaited(_ad.dispose());
}
