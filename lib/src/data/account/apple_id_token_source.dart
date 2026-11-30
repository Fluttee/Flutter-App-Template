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
  }) : _request = request ?? _appleRequest,
       _newNonce = nonce ?? randomNonce;

  final AppleCredentialRequest _request;
  final String Function() _newNonce;

  static Future<AuthorizationCredentialAppleID> _appleRequest({
    required List<AppleIDAuthorizationScopes> scopes,
    String? nonce,
  }) => SignInWithApple.getAppleIDCredential(scopes: scopes, nonce: nonce);

  /// The ID token and the nonce to send with it, or null when the sheet was
  /// closed. Throws [AuthFailure].
  Future<({String idToken, String nonce})?> signIn() async {
    final nonce = _newNonce();
    try {
      final credential = await _request(
        // The email only: Apple sends it and the name on the first sign-in
        // alone, and asking for the name adds a step to the sheet. Ask for
        // `fullName` too and save it then, if the app shows names.
        scopes: const [AppleIDAuthorizationScopes.email],
        nonce: sha256.convert(utf8.encode(nonce)).toString(),
      );
      final idToken = credential.identityToken;
      if (idToken == null) {
        throw const AuthFailure(AuthFailureKind.failed, 'no Apple ID token');
      }
      return (idToken: idToken, nonce: nonce);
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
