import '../features/feature.dart';

/// Public client config, read from the bundled `.env` (`.env.example` lists
/// the keys). Every value ships inside the app, so none may be a secret. An
/// empty value turns off the feature that needs it.
class AppEnv {
  const AppEnv({
    this.feedbackUrl = '',
    this.privacyUrl = '',
    this.termsUrl = '',
  });

  /// Reads the keys listed in `.env.example`. Missing keys are empty.
  factory AppEnv.fromMap(Map<String, String> env) {
    String read(String key) => env[key]?.trim() ?? '';
    return AppEnv(
      feedbackUrl: read('FEEDBACK_URL'),
      privacyUrl: read('PRIVACY_URL'),
      termsUrl: read('TERMS_URL'),
    );
  }

  /// Every value empty: the sample data build and tests.
  static const empty = AppEnv();

  /// A `mailto:` link or a form link (Google Form) for Send feedback.
  final String feedbackUrl;

  /// The privacy policy page. Empty hides its row in Settings.
  final String privacyUrl;

  /// The terms of use page. Empty hides its row in Settings.
  final String termsUrl;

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
  };
}
