import 'package:supabase_flutter/supabase_flutter.dart';

import '../../domain/push/push_service.dart';

/// The push_tokens table, through its two functions
/// (supabase/migrations/20261130140000_push_tokens.sql).
class SupabasePushTokenStore implements PushTokenStore {
  SupabasePushTokenStore(this._client);

  final SupabaseClient _client;

  @override
  Future<void> register(String token, String platform) => _client.rpc<void>(
    'register_push_token',
    params: {'p_token': token, 'p_platform': platform},
  );

  @override
  Future<void> unregister(String token) =>
      _client.rpc<void>('unregister_push_token', params: {'p_token': token});
}
