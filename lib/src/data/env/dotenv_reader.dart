import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

/// Reads the bundled `.env`. A missing or unreadable file gives no values,
/// which turns off every feature that needs one, instead of stopping the app.
Future<Map<String, String>> readDotEnv() async {
  try {
    await dotenv.load();
    return Map.of(dotenv.env);
  } on Object catch (error) {
    debugPrint('.env not read, features that need it are off: $error');
    return const {};
  }
}
