import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../../domain/account/auth_service.dart';

/// A Google ID token from the system's account sheet (Android, iOS), for
/// Supabase's `signInWithIdToken`.
///
/// Google gets the SHA-256 of a random nonce and puts it in the token;
/// Supabase gets the nonce itself and checks the two match, so a token
/// taken from elsewhere does not sign in. `google_sign_in` takes the nonce
/// once, in `initialize`, which may run once per [GoogleSignIn] (a
/// singleton), so every source shares that call's nonce for the app's run.
class GoogleIdTokenSource {
  GoogleIdTokenSource({
    required this.webClientId,
    this.iosClientId,
    GoogleSignIn? googleSignIn,
  }) : _google = googleSignIn ?? GoogleSignIn.instance;

  /// The Web client: the token's audience on Android, which Supabase lists.
  final String webClientId;

  /// The iOS client: the token's audience on iOS. Null on Android.
  final String? iosClientId;

  final GoogleSignIn _google;

  /// The one `initialize` of each [GoogleSignIn], and its nonce.
  static final _setUps = Expando<({Future<void> done, String nonce})>();

  /// The ID token and the nonce to send with it, or null when the sheet
  /// was closed. Throws [AuthFailure].
  Future<({String idToken, String nonce})?> signIn() async {
    try {
      final setUp = _setUps[_google] ??= _initialize();
      await setUp.done;
      final account = await _google.authenticate();
      final idToken = account.authentication.idToken;
      if (idToken == null) {
        throw const AuthFailure(AuthFailureKind.failed, 'no Google ID token');
      }
      return (idToken: idToken, nonce: setUp.nonce);
    } on GoogleSignInException catch (e) {
      return switch (e.code) {
        // A wrong SHA-1 or client can also come back as canceled.
        GoogleSignInExceptionCode.canceled ||
        GoogleSignInExceptionCode.interrupted => null,
        GoogleSignInExceptionCode.clientConfigurationError ||
        GoogleSignInExceptionCode.providerConfigurationError =>
          throw AuthFailure(AuthFailureKind.notSetUp, '${e.description}'),
        _ => throw AuthFailure(
          AuthFailureKind.failed,
          '${e.code.name}: ${e.description}',
        ),
      };
    }
  }

  /// Only preselects the account in the next sheet. Never throws.
  Future<void> signOut() async {
    if (_setUps[_google] == null) {
      return;
    }
    try {
      await _google.signOut();
    } on Object {
      // Nothing to undo.
    }
  }

  ({Future<void> done, String nonce}) _initialize() {
    final nonce = randomNonce();
    Future<void> run() async {
      try {
        await _google.initialize(
          clientId: iosClientId,
          serverClientId: webClientId,
          nonce: sha256.convert(utf8.encode(nonce)).toString(),
        );
      } on Object catch (error) {
        // Tried again on the next tap.
        _setUps[_google] = null;
        throw AuthFailure(AuthFailureKind.notSetUp, 'initialize: $error');
      }
    }

    return (done: run(), nonce: nonce);
  }
}

/// 32 random bytes, base64url without padding.
String randomNonce() {
  final random = Random.secure();
  return base64UrlEncode(List<int>.generate(32, (_) => random.nextInt(256)))
      .replaceAll('=', '');
}
