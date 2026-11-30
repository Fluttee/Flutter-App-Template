import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';

import '../../domain/account/auth_service.dart';
import 'google_id_token_source.dart';

/// Asks Apple for a credential: `SignInWithApple.getAppleIDCredential`,
/// replaced in tests.
typedef AppleCredentialRequest =
    Future<AuthorizationCredentialAppleID> Function({
      required List<AppleIDAuthorizationScopes> scopes,
      String? nonce,
    });

/// Sign in with Apple's system sheet (iOS), for Supabase's
/// `signInWithIdToken`.
///
/// As for Google, Apple gets the SHA-256 of a random nonce and Supabase the
/// nonce itself. A new nonce each time: the sheet takes one per request.
class AppleIdTokenSource {
  AppleIdTokenSource({
    AppleCredentialRequest? request,
    String Function()? nonce,
    DateTime Function()? now,
  }) : _request = request ?? _appleRequest,
       _newNonce = nonce ?? randomNonce,
       _now = now ?? DateTime.now;

  final AppleCredentialRequest _request;
  final String Function() _newNonce;
  final DateTime Function() _now;

  /// How long the code from a sign-in is kept for [authorizationCode].
  /// Apple's code is valid five minutes; this leaves time for the call.
  static const codeReuse = Duration(minutes: 4);

  /// The code from the last sign-in, single use, while [codeReuse] lasts.
  ({String code, DateTime at})? _signInCode;

  static Future<AuthorizationCredentialAppleID> _appleRequest({
    required List<AppleIDAuthorizationScopes> scopes,
    String? nonce,
  }) => SignInWithApple.getAppleIDCredential(scopes: scopes, nonce: nonce);

  /// The ID token and the nonce to send with it, or null when the sheet was
  /// closed. Throws [AuthFailure].
  Future<({String idToken, String nonce})?> signIn() async {
    _signInCode = null;
    final nonce = _newNonce();
    final credential = await _credential(
      // The email only: Apple sends it and the name on the first sign-in
      // alone, and asking for the name adds a step to the sheet. Ask for
      // `fullName` too and save it then, if the app shows names.
      scopes: const [AppleIDAuthorizationScopes.email],
      nonce: sha256.convert(utf8.encode(nonce)).toString(),
    );
    if (credential == null) {
      return null;
    }
    final idToken = credential.identityToken;
    if (idToken == null) {
      throw const AuthFailure(AuthFailureKind.failed, 'no Apple ID token');
    }
    final code = credential.authorizationCode;
    _signInCode = code.isEmpty ? null : (code: code, at: _now());
    return (idToken: idToken, nonce: nonce);
  }

  /// A fresh authorization code, for `delete-account` to revoke the user's
  /// Apple tokens; null when the sheet was closed. Single use and valid
  /// five minutes, so asked for right before the call. The code from a
  /// sign-in in the last [codeReuse] is used first, so signing in again to
  /// delete does not open the sheet twice. Throws [AuthFailure].
  Future<String?> authorizationCode() async {
    final kept = _signInCode;
    _signInCode = null;
    if (kept != null && _now().difference(kept.at) < codeReuse) {
      return kept.code;
    }
    final credential = await _credential(scopes: const []);
    return credential?.authorizationCode;
  }

  /// Drops the kept sign-in code, so another user signing in next does not
  /// get it.
  void signOut() => _signInCode = null;

  /// Null when the sheet was closed.
  Future<AuthorizationCredentialAppleID?> _credential({
    required List<AppleIDAuthorizationScopes> scopes,
    String? nonce,
  }) async {
    try {
      return await _request(scopes: scopes, nonce: nonce);
    } on SignInWithAppleAuthorizationException catch (e) {
      return switch (e.code) {
        AuthorizationErrorCode.canceled => null,
        _ => throw AuthFailure(
          AuthFailureKind.failed,
          '${e.code.name}: ${e.message}',
        ),
      };
    } on SignInWithAppleNotSupportedException catch (e) {
      throw AuthFailure(AuthFailureKind.notSetUp, e.message);
    } on SignInWithAppleException catch (e) {
      throw AuthFailure(AuthFailureKind.failed, '$e');
    }
  }
}
