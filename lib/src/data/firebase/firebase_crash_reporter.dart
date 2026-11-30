import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';

import '../../domain/usage/crash_reporter.dart';
import '../../domain/usage/scrubbed_error.dart';

/// Crashlytics. Collection starts off (AndroidManifest.xml, Info.plist)
/// until [setEnabled]; Crashlytics keeps the last choice on the device.
class FirebaseCrashReporter implements CrashReporter {
  @override
  Future<void> setEnabled({required bool enabled}) async {
    try {
      final crashlytics = FirebaseCrashlytics.instance;
      await crashlytics.setCrashlyticsCollectionEnabled(enabled);
      if (!enabled) {
        await crashlytics.deleteUnsentReports();
      }
    } on Object catch (error) {
      debugPrint('Crashlytics switch failed: $error');
    }
  }

  @override
  Future<void> recordError(
    Object error,
    StackTrace? stack, {
    String? reason,
    bool fatal = false,
  }) async {
    try {
      await FirebaseCrashlytics.instance.recordError(
        ScrubbedError(error),
        stack,
        reason: reason,
        fatal: fatal,
        // The app's own error hooks print it already.
        printDetails: false,
      );
    } on Object catch (_) {
      // Reporting must never throw from an error hook.
    }
  }
}
