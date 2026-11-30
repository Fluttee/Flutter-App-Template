import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'keychain_session_storage.dart';

/// Starts Supabase with the saved session. False, logged, when it could
/// not: accounts are then off for this run.
Future<bool> startSupabase({required String url, required String key}) async {
  try {
    await Supabase.initialize(
      url: url,
      publishableKey: key,
      authOptions: FlutterAuthClientOptions(
        localStorage: platformSessionStorage(url),
        // Any app or page can open a link to this app: one carrying
        // `#access_token=` would sign it in to another account. Sign-in
        // runs in the app (codes, ID tokens), never through a link.
        detectSessionInUri: false,
      ),
      postgrestOptions: const PostgrestClientOptions(
        requestTimeout: Duration(seconds: 15),
      ),
    );
    return true;
  } on Object catch (error) {
    debugPrint('Supabase did not start: $error');
    // Supabase counts itself started before its auth is, and would skip a
    // second start on Try again.
    try {
      await Supabase.instance.dispose();
    } on Object {
      // Never started.
    }
    return false;
  }
}

/// The started client.
SupabaseClient get supabaseClient => Supabase.instance.client;
