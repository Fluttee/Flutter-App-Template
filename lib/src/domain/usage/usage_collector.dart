/// A service that sends usage data (crash reports, analytics, traces). The
/// "Share usage data" switch turns every collector on or off together.
abstract interface class UsageCollector {
  /// Never throws. The choice may persist on the device (Firebase keeps it).
  Future<void> setEnabled({required bool enabled});
}
