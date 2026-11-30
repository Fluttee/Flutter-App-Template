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
  remoteConfig(needsFirebase: true, remoteSwitch: false);

  const Feature({this.needsFirebase = false, this.remoteSwitch = true});

  /// Off when Firebase did not start (its config files are missing).
  final bool needsFirebase;

  /// Remote Config can switch it off with [remoteOffKey].
  final bool remoteSwitch;

  /// The Remote Config bool that switches this feature off when true.
  String get remoteOffKey => 'off_$name';
}
