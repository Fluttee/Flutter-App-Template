import '../features/feature.dart';
import '../share/share_link.dart';

/// Public client config, read from the bundled `.env` (`.env.example` lists
/// the keys). Every value ships inside the app, so none may be a secret. An
/// empty value turns off the feature that needs it.
class AppEnv {
  const AppEnv({
    this.feedbackUrl = '',
    this.feedbackDetailsField = '',
    this.privacyUrl = '',
    this.termsUrl = '',
    this.adMob = const {},
    this.revenueCatAndroidKey = '',
    this.revenueCatIosKey = '',
    this.proEntitlement = defaultProEntitlement,
    this.supabaseUrl = '',
    this.supabaseKey = '',
    this.googleWebClientId = '',
    this.googleIosReversedClientId = '',
    this.shareUrl = '',
    this.appStoreId = '',
    this.appLinkHost = '',
  });

  /// Reads the keys listed in `.env.example`. Missing keys are empty.
  factory AppEnv.fromMap(Map<String, String> env) {
    String read(String key) => env[key]?.trim() ?? '';
    final entitlement = read('REVENUECAT_ENTITLEMENT');
    return AppEnv(
      feedbackUrl: read('FEEDBACK_URL'),
      feedbackDetailsField: read('FEEDBACK_DETAILS_FIELD'),
      privacyUrl: read('PRIVACY_URL'),
      termsUrl: read('TERMS_URL'),
      adMob: {
        for (final MapEntry(:key, :value) in env.entries)
          if (key.startsWith('ADMOB_')) key: value.trim(),
      },
      revenueCatAndroidKey: read('REVENUECAT_ANDROID_KEY'),
      revenueCatIosKey: read('REVENUECAT_IOS_KEY'),
      proEntitlement: entitlement.isEmpty ? defaultProEntitlement : entitlement,
      supabaseUrl: read('SUPABASE_URL'),
      supabaseKey: read('SUPABASE_PUBLISHABLE_KEY'),
      googleWebClientId: read('GOOGLE_WEB_CLIENT_ID'),
      googleIosReversedClientId: read('GOOGLE_IOS_REVERSED_CLIENT_ID'),
      shareUrl: read('SHARE_URL'),
      appStoreId: read('APP_STORE_ID'),
      appLinkHost: read('APP_LINK_HOST').toLowerCase(),
    );
  }

  /// Every value empty: the sample data build and tests.
  static const empty = AppEnv();

  static const defaultProEntitlement = 'pro';

  /// A `mailto:` link or a form link (Google Form) for Send feedback.
  final String feedbackUrl;

  /// A form's field for the app and device details, like `entry.123` in a
  /// prefilled Google Form link. A mail gets them in its body.
  final String feedbackDetailsField;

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

  /// The Supabase project's URL and its publishable (or legacy anon) key.
  final String supabaseUrl;
  final String supabaseKey;

  /// Google sign-in's Web client id: the ID token's audience, which
  /// Supabase's Google provider lists.
  final String googleWebClientId;

  /// The iOS client's reversed id (`com.googleusercontent.apps.<id>`): the
  /// app's URL scheme (Info.plist) and, turned around, the iOS client id.
  final String googleIosReversedClientId;

  /// The app's download page, which sends each platform to its store, for
  /// Share app (`https://example.com/app`).
  final String shareUrl;

  /// The App Store's number for the app (App Store Connect, App
  /// Information, Apple ID), like `1234567890`. Opens its store page on iOS.
  final String appStoreId;

  /// The domain whose links open the app, like `example.com`: no scheme,
  /// no path. Android and iOS read the same key at build time. Empty:
  /// only the app's own scheme opens it (`appLinkScheme`).
  final String appLinkHost;

  bool get hasSupabase => supabaseUrl.isNotEmpty && supabaseKey.isNotEmpty;

  /// The iOS client id, from [googleIosReversedClientId]. Empty when that
  /// is not set or not a reversed id.
  String get googleIosClientId {
    const prefix = 'com.googleusercontent.apps.';
    final reversed = googleIosReversedClientId;
    return reversed.startsWith(prefix) && reversed.length > prefix.length
        ? '${reversed.substring(prefix.length)}.apps.googleusercontent.com'
        : '';
  }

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
    // Supabase, or in-memory accounts until it is set: createAppServices
    // allows those in debug builds only.
    Feature.account => true,
    Feature.shareApp => sharePageOf(shareUrl) != null,
    // The prompt needs nothing; the Rate app row on iOS needs appStoreId.
    Feature.review => true,
    // The stores find the app by its package name or bundle id.
    Feature.update => true,
    // Local notifications need no account.
    Feature.reminders => true,
    // Firebase's own files; Supabase only to reach users by id.
    Feature.push => true,
    // The items are in the app (Info.plist and app_shortcuts.dart).
    Feature.shortcuts => true,
    // The app's own scheme needs nothing; links on a domain need
    // appLinkHost.
    Feature.appLinks => true,
    // Firebase's own files; the campaigns are in its console.
    Feature.inAppMessages => true,
    Feature.connectionBar => true,
    Feature.onboarding => true,
  };
}
