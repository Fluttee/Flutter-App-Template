import 'dart:async';

import 'package:meta/meta.dart';

/// The signed-in user.
@immutable
class AppUser {
  const AppUser({required this.id, this.email = ''});

  final String id;

  /// Empty when the provider gave none.
  final String email;

  @override
  bool operator ==(Object other) =>
      other is AppUser && other.id == id && other.email == email;

  @override
  int get hashCode => Object.hash(id, email);
}

/// A way to sign in, in the order the sign-in screen shows them.
enum SignInMethod { apple, google, emailCode }

enum AuthFailureKind {
  invalidEmail,

  /// A wrong or expired code.
  invalidCode,

  /// Too many emails or tries: wait a minute.
  rateLimited,

  network,

  /// The provider is not set up (client ids, Supabase's provider, Apple's
  /// capability).
  notSetUp,

  /// Deleting the account needs a sign-in from the last few minutes.
  reauthRequired,

  failed,
}

/// Why a sign-in or an account call failed. [detail] is for logs only.
class AuthFailure implements Exception {
  const AuthFailure(this.kind, [this.detail = '']);

  final AuthFailureKind kind;
  final String detail;

  @override
  String toString() => 'AuthFailure(${kind.name}) $detail';
}

/// Sign-in and the account itself.
abstract interface class AuthService {
  /// The ways to sign in on this platform, in the order shown.
  List<SignInMethod> get methods;

  /// Null when signed out.
  AppUser? get currentUser;

  /// Fires with [currentUser] each time it changes, not on a token refresh.
  Stream<AppUser?> get userChanges;

  /// Emails a one-time code. Throws [AuthFailure].
  Future<void> sendCode(String email);

  /// Signs in with the code [sendCode] emailed. Throws [AuthFailure].
  Future<void> verifyCode({required String email, required String code});

  /// False when the user closed the sheet. Throws [AuthFailure].
  Future<bool> signInWithGoogle();

  /// False when the user closed the sheet. Throws [AuthFailure].
  Future<bool> signInWithApple();

  /// Signs out on this device, even offline. Never throws.
  Future<void> signOut();

  /// Deletes the account and its files, then signs out. False when the user
  /// closed the Apple sheet that comes first for an Apple account. Throws
  /// [AuthFailure]: [AuthFailureKind.reauthRequired] when the last sign-in
  /// is older than a few minutes, so a phone left signed in is not enough.
  Future<bool> deleteAccount();

  void dispose();
}

/// Accounts off: `Feature.account` off, or a release build without
/// Supabase.
class NoAuth implements AuthService {
  const NoAuth();

  static const _off = AuthFailure(AuthFailureKind.notSetUp, 'accounts off');

  @override
  List<SignInMethod> get methods => const [];

  @override
  AppUser? get currentUser => null;

  @override
  Stream<AppUser?> get userChanges => const Stream.empty();

  @override
  Future<void> sendCode(String email) async => throw _off;

  @override
  Future<void> verifyCode({
    required String email,
    required String code,
  }) async => throw _off;

  @override
  Future<bool> signInWithGoogle() async => throw _off;

  @override
  Future<bool> signInWithApple() async => throw _off;

  @override
  Future<void> signOut() async {}

  @override
  Future<bool> deleteAccount() async => throw _off;

  @override
  void dispose() {}
}

/// In memory, for tests, the sample data build and debug builds before
/// Supabase is set up. Any code signs in, but [wrongCode].
class MemoryAuth implements AuthService {
  MemoryAuth({this.methods = SignInMethod.values, this._user});

  /// The code [verifyCode] refuses.
  static const wrongCode = '000000';

  @override
  final List<SignInMethod> methods;

  /// Whether the next [deleteAccount] asks to sign in again first.
  bool needsReauth = false;

  /// Whether the next [deleteAccount] acts as if the Apple sheet was closed.
  bool closeAppleSheet = false;

  /// Whether [deleteAccount] ran.
  bool deleted = false;

  final _changes = StreamController<AppUser?>.broadcast();
  AppUser? _user;

  @override
  AppUser? get currentUser => _user;

  @override
  Stream<AppUser?> get userChanges => _changes.stream;

  @override
  Future<void> sendCode(String email) async {
    if (!email.contains('@')) {
      throw const AuthFailure(AuthFailureKind.invalidEmail);
    }
  }

  @override
  Future<void> verifyCode({required String email, required String code}) async {
    if (code == wrongCode) {
      throw const AuthFailure(AuthFailureKind.invalidCode);
    }
    _set(AppUser(id: 'email:$email', email: email));
  }

  @override
  Future<bool> signInWithGoogle() async {
    _set(const AppUser(id: 'google', email: 'email@example.com'));
    return true;
  }

  @override
  Future<bool> signInWithApple() async {
    _set(const AppUser(id: 'apple', email: 'email@example.com'));
    return true;
  }

  @override
  Future<void> signOut() async => _set(null);

  @override
  Future<bool> deleteAccount() async {
    if (closeAppleSheet) {
      closeAppleSheet = false;
      return false;
    }
    if (needsReauth) {
      needsReauth = false;
      throw const AuthFailure(AuthFailureKind.reauthRequired);
    }
    deleted = true;
    _set(null);
    return true;
  }

  void _set(AppUser? user) {
    if (user != _user) {
      _user = user;
      _changes.add(user);
    }
  }

  @override
  void dispose() => unawaited(_changes.close());
}
