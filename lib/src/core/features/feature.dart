/// A part of the app that can be switched off. FEATURES.md lists what each
/// one needs and what to remove when an app does not use it.
enum Feature {
  /// The Send feedback row in Settings. Needs `FEEDBACK_URL`.
  feedback,

  /// Crash reports, analytics and performance traces, behind the user's
  /// "Share usage data" switch. Needs Firebase.
  usageData(needsFirebase: true),

  /// Remote Config: switches features off without a release. Needs
  /// Firebase.
  remoteConfig(needsFirebase: true, remoteSwitch: false),

  /// AdMob banner, interstitial, rewarded and native ads, with Google's
  /// consent form and, on iOS, the tracking prompt. Android and iOS only.
  /// Sample ads until the `ADMOB_*` ids are set.
  ads(mobileOnly: true),

  /// Pro through RevenueCat: a paywall, and no ads while Pro. Android and
  /// iOS only. Needs the platform's key (`REVENUECAT_ANDROID_KEY` or
  /// `REVENUECAT_IOS_KEY`), `PRIVACY_URL` and `TERMS_URL`. Remote Config
  /// cannot switch it off: that would take Pro and Restore from people who
  /// paid. To stop selling, remove the product in the store.
  purchases(mobileOnly: true, remoteSwitch: false),

  /// Sign-in (email code, Google, Apple), profile and account deletion on
  /// Supabase. Needs `SUPABASE_URL` and `SUPABASE_PUBLISHABLE_KEY`; until
  /// they are set, debug builds keep accounts in memory and release builds
  /// have it off. Google needs `GOOGLE_*` ids, Apple runs on iOS only.
  account,

  /// The Share app row in Settings: a QR of the download page, Copy link
  /// and Share. Needs `SHARE_URL`.
  shareApp,

  /// The store's rating prompt after a few good moments
  /// (`ReviewPrompter`), and a Rate app row in Settings, which on iOS needs
  /// `APP_STORE_ID`. Android and iOS only.
  review(mobileOnly: true),

  /// Check for updates in Settings, an automatic check on Android (waits
  /// for a stale update and after a "No thanks") with a download in the
  /// background, and a blocking Update screen for builds below
  /// the Remote Config minimum (`min_build_android`, `min_build_ios`).
  /// Android and iOS only.
  update(mobileOnly: true),

  /// A daily reminder (local notification) with its switch and time in
  /// Settings. Android and iOS only.
  reminders(mobileOnly: true),

  /// Pushes through FCM: the token saved for the signed-in user (Supabase)
  /// for the send-push function, taps that open an app screen, and a
  /// Notifications row in Settings. Needs Firebase. Android and iOS only.
  push(needsFirebase: true, mobileOnly: true),

  /// Shortcuts on a long press of the app icon (iOS quick actions, Android
  /// launcher shortcuts), each opening a screen. Android and iOS only.
  shortcuts(mobileOnly: true),

  /// Links that open a screen. The app's own scheme
  /// (`<scheme>://open/settings`) needs no setup; links on its domain
  /// (`https://<host>/open?screen=settings`: Android App Links, iOS
  /// universal links) need `APP_LINK_HOST`. Android and iOS only.
  appLinks(mobileOnly: true),

  /// Popups set in Firebase Console (In-App Messaging) on the `home_open`
  /// trigger, shown on Home from the second start. Needs Firebase. Android
  /// and iOS only.
  inAppMessages(needsFirebase: true, mobileOnly: true),

  /// A "No connection" bar above every screen while the device has no
  /// network.
  connectionBar,

  /// Welcome pages on the first start, before Home. Skip or Get started
  /// marks them seen.
  onboarding;

  const Feature({
    this.needsFirebase = false,
    this.remoteSwitch = true,
    this.mobileOnly = false,
  });

  /// Off when Firebase did not start (its config files are missing).
  final bool needsFirebase;

  /// Off on web and desktop: its SDK runs on Android and iOS only.
  final bool mobileOnly;

  /// Remote Config can switch it off with [remoteOffKey].
  final bool remoteSwitch;

  /// The Remote Config bool that switches this feature off when true.
  String get remoteOffKey => 'off_$name';
}
