import '../features/feature.dart';

/// Public client config, read from the bundled `.env` (`.env.example` lists
/// the keys). Every value ships inside the app, so none may be a secret. An
/// empty value turns off the feature that needs it.
class AppEnv {
  const AppEnv({
    this.feedbackUrl = '',
    this.privacyUrl = '',
    this.termsUrl = '',
    this.adMob = const {},
    this.revenueCatAndroidKey = '',
    this.revenueCatIosKey = '',
    this.proEntitlement = defaultProEntitlement,
  });

  /// Reads the keys listed in `.env.example`. Missing keys are empty.
  factory AppEnv.fromMap(Map<String, String> env) {
    String read(String key) => env[key]?.trim() ?? '';
    final entitlement = read('REVENUECAT_ENTITLEMENT');
    return AppEnv(
      feedbackUrl: read('FEEDBACK_URL'),
      privacyUrl: read('PRIVACY_URL'),
      termsUrl: read('TERMS_URL'),
      adMob: {
        for (final MapEntry(:key, :value) in env.entries)
          if (key.startsWith('ADMOB_')) key: value.trim(),
      },
      revenueCatAndroidKey: read('REVENUECAT_ANDROID_KEY'),
      revenueCatIosKey: read('REVENUECAT_IOS_KEY'),
      proEntitlement: entitlement.isEmpty ? defaultProEntitlement : entitlement,
    );
  }

  /// Every value empty: the sample data build and tests.
  static const empty = AppEnv();

  static const defaultProEntitlement = 'pro';

  /// A `mailto:` link or a form link (Google Form) for Send feedback.
  final String feedbackUrl;

  /// The privacy policy page. Empty hides its row in Settings.
  final String privacyUrl;

  /// The terms of use page. Empty hides its row in Settings.
  final String termsUrl;

  /// The `ADMOB_*` values, read by `AdMobIds.forPlatform`.
  final Map<String, String> adMob;

  /// RevenueCat's public SDK keys (`goog_...`, `appl_...`).
  final String revenueCatAndroidKey;
  final String revenueCatIosKey;

  /// The RevenueCat entitlement that turns Pro on.
  final String proEntitlement;

  /// The value of an `ADMOB_*` key, empty when missing.
  String adMobValue(String key) => adMob[key] ?? '';

  /// The features whose `.env` values are all set. Features that need
  /// Firebase also need it to start (`createAppServices`).
  Set<Feature> get configuredFeatures => {
    for (final feature in Feature.values)
      if (_hasConfigFor(feature)) feature,
  };

  bool _hasConfigFor(Feature feature) => switch (feature) {
    Feature.feedback => feedbackUrl.isNotEmpty,
    // Config from Firebase's own files, not `.env`.
    Feature.usageData || Feature.remoteConfig => true,
    // Google's sample ids until the real ones are set (AdMobIds).
    Feature.ads => true,
    // The stores reject a paywall without the privacy and terms links.
    Feature.purchases =>
      (revenueCatAndroidKey.isNotEmpty || revenueCatIosKey.isNotEmpty) &&
          privacyUrl.isNotEmpty &&
          termsUrl.isNotEmpty,
  };
}
