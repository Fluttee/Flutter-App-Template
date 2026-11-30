import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Keeps the Supabase session in the iOS Keychain, on this device only.
///
/// The SDK's default storage on iOS is `NSUserDefaults`, which iCloud and
/// computer backups carry: a phone restored from one would start signed in
/// with the old phone's session. A `this_device` Keychain item is never
/// restored onto another device.
///
/// Keychain items outlive an uninstall, unlike `NSUserDefaults`. So a
/// session is kept only while [_installedKey] is set in SharedPreferences:
/// on a fresh install it is not, and a session an earlier install left is
/// deleted, so a reinstall starts signed out.
class KeychainSessionStorage extends LocalStorage {
  KeychainSessionStorage({
    required this.persistSessionKey,
    FlutterSecureStorage? storage,
    Future<SharedPreferences> Function()? preferences,
  }) : _storage =
           storage ??
           const FlutterSecureStorage(
             iOptions: IOSOptions(
               accessibility: KeychainAccessibility.first_unlock_this_device,
             ),
           ),
       _preferences = preferences ?? SharedPreferences.getInstance;

  /// The SDK's key, `sb-<project ref>-auth-token`: a session an older build
  /// kept in SharedPreferences is read under it.
  final String persistSessionKey;

  final FlutterSecureStorage _storage;
  final Future<SharedPreferences> Function() _preferences;

  String get _installedKey => '$persistSessionKey-keychain';

  /// The SDK's key for a project [url], as its default storage builds it.
  static String keyFor(String url) =>
      'sb-${Uri.parse(url).host.split('.').first}-auth-token';

  /// Moves an older build's session over, or drops an earlier install's.
  /// A failure is logged, not thrown: the app starts signed out instead of
  /// on the start-up error screen, and the move is tried on the next launch.
  @override
  Future<void> initialize() async {
    try {
      final preferences = await _preferences();
      final legacy = preferences.getString(persistSessionKey);
      if (legacy != null) {
        // A newer session in the Keychain wins.
        if (!await _storage.containsKey(key: persistSessionKey)) {
          await _storage.write(key: persistSessionKey, value: legacy);
        }
        await preferences.remove(persistSessionKey);
      } else if (preferences.getBool(_installedKey) != true) {
        // A fresh install: what the Keychain holds is an earlier install's.
        await _storage.delete(key: persistSessionKey);
      }
      await preferences.setBool(_installedKey, true);
    } on Object catch (error) {
      debugPrint('Session storage did not start: $error');
    }
  }

  @override
  Future<bool> hasAccessToken() async {
    try {
      return await _storage.containsKey(key: persistSessionKey);
    } on Object catch (error) {
      debugPrint('Session could not be read: $error');
      return false;
    }
  }

  @override
  Future<String?> accessToken() async {
    try {
      return await _storage.read(key: persistSessionKey);
    } on Object catch (error) {
      debugPrint('Session could not be read: $error');
      return null;
    }
  }

  @override
  Future<void> removePersistedSession() =>
      _storage.delete(key: persistSessionKey);

  @override
  Future<void> persistSession(String persistSessionString) =>
      _storage.write(key: persistSessionKey, value: persistSessionString);
}

/// The Keychain on iOS and macOS; the SDK's default (null) elsewhere:
/// app data on Android (left out of Auto Backup by res/xml), local storage
/// on the web.
LocalStorage? platformSessionStorage(String url) {
  if (kIsWeb ||
      (defaultTargetPlatform != TargetPlatform.iOS &&
          defaultTargetPlatform != TargetPlatform.macOS)) {
    return null;
  }
  return KeychainSessionStorage(
    persistSessionKey: KeychainSessionStorage.keyFor(url),
  );
}
