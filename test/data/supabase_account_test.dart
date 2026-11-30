import 'package:flutter_app_template/src/data/account/apple_id_token_source.dart';
import 'package:flutter_app_template/src/data/account/keychain_session_storage.dart';
import 'package:flutter_app_template/src/data/account/supabase_auth_service.dart';
import 'package:flutter_app_template/src/domain/account/auth_service.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Supabase auth errors map to what the user can do', () {
    AuthFailureKind kind(String? code, [String? status]) =>
        SupabaseAuthService.failureKindOf(
          AuthException('x', code: code, statusCode: status),
        );
    expect(kind('otp_expired'), AuthFailureKind.invalidCode);
    expect(kind('email_address_invalid'), AuthFailureKind.invalidEmail);
    expect(kind('over_email_send_rate_limit'), AuthFailureKind.rateLimited);
    expect(kind(null, '429'), AuthFailureKind.rateLimited);
    expect(kind('provider_disabled'), AuthFailureKind.notSetUp);
    expect(kind('unexpected_failure', '500'), AuthFailureKind.failed);
  });

  group('KeychainSessionStorage', () {
    const key = 'sb-abc-auth-token';
    KeychainSessionStorage storage() =>
        KeychainSessionStorage(persistSessionKey: key);

    test('builds the SDK key from the project URL', () {
      expect(KeychainSessionStorage.keyFor('https://abc.supabase.co'), key);
    });

    test('a fresh install drops an earlier install session', () async {
      FlutterSecureStorage.setMockInitialValues({key: 'old'});
      SharedPreferences.setMockInitialValues({});
      final s = storage();
      await s.initialize();
      expect(await s.hasAccessToken(), isFalse);

      await s.persistSession('new');
      await storage().initialize();
      expect(await storage().accessToken(), 'new');
    });

    test('moves an older build session out of SharedPreferences', () async {
      FlutterSecureStorage.setMockInitialValues({});
      SharedPreferences.setMockInitialValues({key: 'legacy'});
      final s = storage();
      await s.initialize();
      expect(await s.accessToken(), 'legacy');
      final preferences = await SharedPreferences.getInstance();
      expect(preferences.getString(key), isNull);

      await s.removePersistedSession();
      expect(await s.hasAccessToken(), isFalse);
    });
  });
  test('an Apple ID is linked when an identity or the providers say so', () {
    User user(Map<String, dynamic> extra) => User.fromJson({
      'id': 'u1',
      'app_metadata': <String, dynamic>{},
      'user_metadata': <String, dynamic>{},
      'aud': 'authenticated',
      'created_at': '2026-11-30T00:00:00Z',
      ...extra,
    })!;
    Map<String, dynamic> identity(String provider) => {
      'id': '$provider-1',
      'user_id': 'u1',
      'identity_id': '$provider-identity',
      'provider': provider,
      'identity_data': <String, dynamic>{},
    };

    expect(SupabaseAuthService.hasApple(null), isFalse);
    expect(SupabaseAuthService.hasApple(user({})), isFalse);
    expect(
      SupabaseAuthService.hasApple(
        user({
          'identities': [identity('google')],
        }),
      ),
      isFalse,
    );
    expect(
      SupabaseAuthService.hasApple(
        user({
          'identities': [identity('email'), identity('apple')],
        }),
      ),
      isTrue,
    );
    expect(
      SupabaseAuthService.hasApple(
        user({
          'app_metadata': {
            'providers': ['email', 'apple'],
          },
        }),
      ),
      isTrue,
    );
  });

  group('AppleIdTokenSource.authorizationCode', () {
    const credential = AuthorizationCredentialAppleID(
      userIdentifier: null,
      givenName: null,
      familyName: null,
      authorizationCode: 'code-1',
      email: null,
      identityToken: 'id-token',
      state: null,
    );

    test('asks for no scope and no nonce', () async {
      List<AppleIDAuthorizationScopes>? asked;
      String? askedNonce = 'unset';
      final source = AppleIdTokenSource(
        request: ({required scopes, nonce}) async {
          asked = scopes;
          askedNonce = nonce;
          return credential;
        },
      );
      expect(await source.authorizationCode(), 'code-1');
      expect(asked, isEmpty);
      expect(askedNonce, isNull);
    });

    test('a closed sheet is null, other errors fail', () async {
      AppleIdTokenSource failing(AuthorizationErrorCode code) =>
          AppleIdTokenSource(
            request: ({required scopes, nonce}) async =>
                throw SignInWithAppleAuthorizationException(
                  code: code,
                  message: 'x',
                ),
          );
      expect(
        await failing(AuthorizationErrorCode.canceled).authorizationCode(),
        isNull,
      );
      await expectLater(
        failing(AuthorizationErrorCode.failed).authorizationCode(),
        throwsA(
          isA<AuthFailure>().having(
            (f) => f.kind,
            'kind',
            AuthFailureKind.failed,
          ),
        ),
      );
    });

    test('reuses the code from a recent sign-in once', () async {
      var sheets = 0;
      var now = DateTime(2026, 11, 30, 12);
      final source = AppleIdTokenSource(
        request: ({required scopes, nonce}) async {
          sheets++;
          return credential;
        },
        now: () => now,
      );
      await source.signIn();
      now = now.add(const Duration(minutes: 3));
      expect(await source.authorizationCode(), 'code-1');
      expect(sheets, 1);
      // Used: the next one opens the sheet.
      await source.authorizationCode();
      expect(sheets, 2);
      // Too old: the sheet again.
      await source.signIn();
      now = now.add(AppleIdTokenSource.codeReuse);
      await source.authorizationCode();
      expect(sheets, 4);
      // Signed out: dropped.
      await source.signIn();
      source.signOut();
      await source.authorizationCode();
      expect(sheets, 6);
    });
  });
}
