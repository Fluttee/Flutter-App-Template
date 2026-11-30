import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

/// Starts Firebase on Android and iOS from the native config files
/// (`android/app/google-services.json`, `ios/Runner/GoogleService-Info.plist`).
/// False on other platforms and when it cannot start, for example without
/// those files: the app then runs with every Firebase feature off.
Future<bool> startFirebase() async {
  if (kIsWeb ||
      (defaultTargetPlatform != TargetPlatform.android &&
          defaultTargetPlatform != TargetPlatform.iOS)) {
    return false;
  }
  try {
    if (Firebase.apps.isEmpty) {
      // Bounded: a stuck start must not hold the splash forever.
      await Firebase.initializeApp().timeout(const Duration(seconds: 10));
    }
    return true;
  } on Object catch (error) {
    // A broken config file looks like a build without Firebase: say why.
    debugPrint('Firebase did not start: $error');
    return false;
  }
}
