import 'package:flutter_app_template/src/data/account/keychain_session_storage.dart';
import 'package:flutter_app_template/src/data/account/supabase_auth_service.dart';
import 'package:flutter_app_template/src/domain/account/auth_service.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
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
}
