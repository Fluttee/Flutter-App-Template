import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../domain/account/auth_service.dart';
import 'apple_id_token_source.dart';
import 'google_id_token_source.dart';

/// Accounts on Supabase Auth. Email accounts sign in with a one-time code
/// (the email templates in supabase/templates show `{{ .Token }}`); Google
/// and Apple hand their ID token from the system sheet to
/// `signInWithIdToken`. `delete-account` (supabase/functions) deletes the
/// account.
class SupabaseAuthService implements AuthService {
  SupabaseAuthService(
    this._client, {
    required this.methods,
    this._google,
    this._apple,
  }) {
    _last = currentUser;
    _subscription = _auth.onAuthStateChange.listen(
      // The event's own user can be stale: Supabase replays old events to
      // new listeners. The current one never is.
      (_) => _emit(currentUser),
      // A refresh that failed offline: the session stays until Supabase
      // signs out, which comes as an event.
      onError: (Object error) => debugPrint('Auth state error: $error'),
    );
  }

  final SupabaseClient _client;
  final GoogleIdTokenSource? _google;
  final AppleIdTokenSource? _apple;

  @override
  final List<SignInMethod> methods;

  final _changes = StreamController<AppUser?>.broadcast();
  late final StreamSubscription<AuthState> _subscription;
  AppUser? _last;

  GoTrueClient get _auth => _client.auth;

  @override
  AppUser? get currentUser => _toAppUser(_auth.currentUser);

  @override
  Stream<AppUser?> get userChanges => _changes.stream;

  void _emit(AppUser? user) {
    if (user != _last) {
      _last = user;
      _changes.add(user);
    }
  }

  @override
  Future<void> sendCode(String email) => _guard(
    () => _auth.signInWithOtp(email: email.trim(), shouldCreateUser: true),
  );

  @override
  Future<void> verifyCode({required String email, required String code}) =>
      _guard(
        () => _auth.verifyOTP(
          type: OtpType.email,
          email: email.trim(),
          token: code.trim(),
        ),
      );

  @override
  Future<bool> signInWithGoogle() => _guard(() async {
    final google = _google;
    if (google == null) {
      throw const AuthFailure(AuthFailureKind.notSetUp, 'no Google ids');
    }
    final token = await google.signIn();
    if (token == null) {
      return false;
    }
    await _auth.signInWithIdToken(
      provider: OAuthProvider.google,
      idToken: token.idToken,
      nonce: token.nonce,
    );
    return true;
  });

  @override
  Future<bool> signInWithApple() => _guard(() async {
    final apple = _apple;
    if (apple == null) {
      throw const AuthFailure(AuthFailureKind.notSetUp, 'not on iOS');
    }
    final token = await apple.signIn();
    if (token == null) {
      return false;
    }
    await _auth.signInWithIdToken(
      provider: OAuthProvider.apple,
      idToken: token.idToken,
      nonce: token.nonce,
    );
    return true;
  });

  /// Supabase clears the session on the device first, then tells the
  /// server, which may fail offline.
  @override
  Future<void> signOut() async {
    try {
      await _auth.signOut();
    } on Object catch (error) {
      debugPrint('Server sign-out failed: $error');
      await _signOutHere();
    } finally {
      _apple?.signOut();
      await _google?.signOut();
    }
  }

  Future<void> _signOutHere() async {
    if (_auth.currentSession == null) {
      return;
    }
    try {
      await _auth.signOut(scope: SignOutScope.local);
    } on Object catch (error) {
      debugPrint('Local sign-out failed: $error');
    }
  }

  /// Whether [user] has an Apple ID linked, whose tokens are revoked when
  /// the account is deleted (App Store guideline 5.1.1(v)).
  @visibleForTesting
  static bool hasApple(User? user) {
    if (user == null) {
      return false;
    }
    final providers = user.appMetadata['providers'];
    return (user.identities ?? const []).any((i) => i.provider == 'apple') ||
        (providers is List && providers.contains('apple'));
  }

  @override
  Future<bool> deleteAccount() async {
    // On iOS, a fresh code from Apple's sheet lets the function revoke the
    // Apple tokens. It also counts as signing in again.
    final apple = _apple;
    String? appleCode;
    if (apple != null && hasApple(_auth.currentUser)) {
      try {
        appleCode = await apple.authorizationCode();
        if (appleCode == null) {
          return false;
        }
      } on AuthFailure catch (e) {
        // The account can still go: the function then asks for a recent
        // sign-in, and the Apple tokens stay (TN3194: delete anyway).
        debugPrint('No Apple code, tokens not revoked: $e');
      }
    }
    try {
      await _client.functions.invoke(
        'delete-account',
        body: {'action': 'delete_account', 'apple_code': ?appleCode},
      );
    } on FunctionException catch (e) {
      final details = e.details;
      final error = details is Map ? details['error'] : null;
      throw AuthFailure(
        e.status == 403 && error == 'reauth_required'
            ? AuthFailureKind.reauthRequired
            : AuthFailureKind.failed,
        'delete-account ${e.status}: $details',
      );
    } on Exception catch (e) {
      throw AuthFailure(AuthFailureKind.network, '$e');
    }
    // The user is gone on the server: only this device's session is left.
    await _signOutHere();
    await _google?.signOut();
    _emit(currentUser);
    return true;
  }

  /// Turns SDK errors into [AuthFailure].
  static Future<T> _guard<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on AuthFailure {
      rethrow;
    } on AuthRetryableFetchException catch (e) {
      throw AuthFailure(AuthFailureKind.network, e.message);
    } on AuthException catch (e) {
      throw AuthFailure(failureKindOf(e), '${e.code}: ${e.message}');
    } on Exception catch (e) {
      // No connection (ClientException, SocketException).
      throw AuthFailure(AuthFailureKind.network, '$e');
    }
  }

  @visibleForTesting
  static AuthFailureKind failureKindOf(AuthException e) => switch (e.code) {
    'otp_expired' => AuthFailureKind.invalidCode,
    'email_address_invalid' ||
    'validation_failed' => AuthFailureKind.invalidEmail,
    'over_email_send_rate_limit' ||
    'over_request_rate_limit' => AuthFailureKind.rateLimited,
    'provider_disabled' ||
    'email_provider_disabled' ||
    'otp_disabled' => AuthFailureKind.notSetUp,
    _ =>
      e.statusCode == '429'
          ? AuthFailureKind.rateLimited
          : AuthFailureKind.failed,
  };

  static AppUser? _toAppUser(User? user) =>
      user == null ? null : AppUser(id: user.id, email: user.email ?? '');

  @override
  void dispose() {
    unawaited(_subscription.cancel());
    unawaited(_changes.close());
  }
}
