/// The AdMob app and ad unit ids of one platform.
class AdMobIds {
  const AdMobIds({
    required this.appId,
    required this.banner,
    required this.interstitial,
    required this.rewarded,
    required this.native,
  });

  /// The ids this build uses. Debug and profile builds use Google's sample
  /// units, so a developer never sees or clicks a real ad. A release build
  /// uses the real ids from `.env` (`ADMOB_ANDROID_*`, `ADMOB_IOS_*`) and a
  /// sample for each one missing: test ads until the owner sets them. A real
  /// unit needs the real app id too, so without one all are samples. The
  /// native side reads the same app id keys (`build.gradle.kts`,
  /// `ios/Flutter/Release.xcconfig`); a profile build gets the real app id
  /// there, and the sample units still give it test ads.
  factory AdMobIds.forPlatform({
    required bool ios,
    required bool release,
    required String Function(String key) env,
  }) {
    final samples = ios ? iosSamples : androidSamples;
    final prefix = ios ? 'ADMOB_IOS' : 'ADMOB_ANDROID';
    final appId = env('${prefix}_APP_ID').trim();
    if (!release || !_isRealAppId(appId)) {
      return samples;
    }
    String unit(String key, String sample) {
      final value = env('${prefix}_$key').trim();
      return _isRealUnitId(value) ? value : sample;
    }

    return AdMobIds(
      appId: appId,
      banner: unit('BANNER_ID', samples.banner),
      interstitial: unit('INTERSTITIAL_ID', samples.interstitial),
      rewarded: unit('REWARDED_ID', samples.rewarded),
      native: unit('NATIVE_ID', samples.native),
    );
  }

  final String appId;
  final String banner;
  final String interstitial;
  final String rewarded;
  final String native;

  /// Google's sample ids: they always fill with test ads and earn nothing.
  static const androidSamples = AdMobIds(
    appId: 'ca-app-pub-3940256099942544~3347511713',
    banner: 'ca-app-pub-3940256099942544/9214589741',
    interstitial: 'ca-app-pub-3940256099942544/1033173712',
    rewarded: 'ca-app-pub-3940256099942544/5224354917',
    native: 'ca-app-pub-3940256099942544/2247696110',
  );

  static const iosSamples = AdMobIds(
    appId: 'ca-app-pub-3940256099942544~1458002511',
    banner: 'ca-app-pub-3940256099942544/2435281174',
    interstitial: 'ca-app-pub-3940256099942544/4411468910',
    rewarded: 'ca-app-pub-3940256099942544/1712485313',
    native: 'ca-app-pub-3940256099942544/3986624511',
  );

  static const _samplePublisher = 'ca-app-pub-3940256099942544';

  /// Whether [value] has the form of an AdMob app id, a sample one too.
  static bool isAppId(String value) =>
      RegExp(r'^ca-app-pub-\d{16}~\d{10}$').hasMatch(value);

  static bool _isRealAppId(String value) =>
      isAppId(value) && !value.startsWith(_samplePublisher);

  static bool _isRealUnitId(String value) =>
      RegExp(r'^ca-app-pub-\d{16}/\d{10}$').hasMatch(value) &&
      !value.startsWith(_samplePublisher);
}
