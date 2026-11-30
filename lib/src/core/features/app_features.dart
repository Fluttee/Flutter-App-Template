import 'feature.dart';

/// The features this app uses. A feature left out stays off whatever `.env`
/// and Remote Config say.
///
/// Remove what the app does not use, then remove its packages and native
/// parts before the first release (FEATURES.md).
const appFeatures = <Feature>{
  Feature.feedback,
  Feature.usageData,
  Feature.remoteConfig,
  Feature.ads,
  Feature.purchases,
  Feature.account,
  Feature.shareApp,
  Feature.review,
  Feature.update,
  Feature.reminders,
  Feature.push,
  Feature.shortcuts,
  Feature.appLinks,
  Feature.inAppMessages,
  Feature.connectionBar,
  Feature.onboarding,
};

/// The least time between two interstitial ads.
const interstitialGap = Duration(minutes: 3);

/// "Share usage data" before the user picks. On is a legal choice in many
/// places, but the EEA, the UK and similar places usually need opt-in: the
/// app owner decides, and the privacy policy says which.
const usageDataOnByDefault = true;
