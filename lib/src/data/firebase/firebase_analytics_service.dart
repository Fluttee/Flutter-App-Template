import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:flutter/foundation.dart';

import '../../domain/usage/analytics.dart';

/// Firebase Analytics with no advertising signals. Collection starts off
/// (AndroidManifest.xml, Info.plist) until [setEnabled].
class FirebaseAnalyticsService implements Analytics {
  @override
  Future<void> setEnabled({required bool enabled}) async {
    await _try('collection', (analytics) async {
      await analytics.setAnalyticsCollectionEnabled(enabled);
      await analytics.setConsent(
        analyticsStorageConsentGranted: enabled,
        adStorageConsentGranted: false,
        adUserDataConsentGranted: false,
        adPersonalizationSignalsConsentGranted: false,
      );
    });
  }

  @override
  Future<void> logScreen(String name) => _try(
    'screen',
    // Without screen_class, Firebase sends the native class for every
    // screen.
    (analytics) => analytics.logScreenView(screenName: name, screenClass: name),
  );

  @override
  Future<void> logEvent(String name, [Map<String, Object> params = const {}]) =>
      _try(
        'event',
        (analytics) => analytics.logEvent(name: name, parameters: params),
      );

  Future<void> _try(
    String what,
    Future<void> Function(FirebaseAnalytics analytics) run,
  ) async {
    try {
      await run(FirebaseAnalytics.instance);
    } on Object catch (error) {
      debugPrint('Analytics $what failed: $error');
    }
  }
}
