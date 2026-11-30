import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../domain/account/profile_service.dart';

/// `public.profiles` and the public `avatars` bucket
/// (supabase/migrations). The user uploads to `avatars/{user}/{file}`,
/// then `set_avatar` points the profile at it: clients cannot write
/// `avatar_path` themselves. The public URL is built here from the path.
class SupabaseProfileService implements ProfileService {
  SupabaseProfileService(this._client, {Random? random})
    : _random = random ?? Random.secure();

  final SupabaseClient _client;
  final Random _random;

  static const _avatars = 'avatars';

  String get _me {
    final id = _client.auth.currentUser?.id;
    if (id == null) {
      throw const ProfileFailure('signed out');
    }
    return id;
  }

  @override
  Future<Profile> load() => _guard('load', () async {
    final row = await _client
        .from('profiles')
        .select('display_name, avatar_path')
        .eq('id', _me)
        .maybeSingle();
    if (row == null) {
      return const Profile();
    }
    final path = row['avatar_path'] as String?;
    return Profile(
      name: row['display_name'] as String? ?? '',
      avatarUrl: path == null
          ? null
          : _client.storage.from(_avatars).getPublicUrl(path),
    );
  });

  @override
  Future<void> setName(String name) => _guard('setName', () async {
    // No row back means nothing was saved (no profile row, or RLS).
    final rows = await _client
        .from('profiles')
        .update({'display_name': name.trim()})
        .eq('id', _me)
        .select('id');
    if (rows.isEmpty) {
      throw const ProfileFailure('no profile row');
    }
  });

  /// A new file name each time: a public URL may stay cached.
  @override
  Future<String> setAvatar(Uint8List image) => _guard('setAvatar', () async {
    final type = imageTypeOf(image);
    if (type == null || image.length > maxAvatarBytes) {
      throw const ProfileFailure('not a JPEG or PNG under 1 MB');
    }
    final me = _me;
    final name =
        '${DateTime.now().millisecondsSinceEpoch}'
        '-${_random.nextInt(1 << 32).toRadixString(36)}'
        '.${type == 'image/png' ? 'png' : 'jpg'}';
    final bucket = _client.storage.from(_avatars);
    await bucket.uploadBinary(
      '$me/$name',
      image,
      fileOptions: FileOptions(contentType: type, cacheControl: '31536000'),
    );
    await _client.rpc<void>('set_avatar', params: {'p_path': '$me/$name'});
    await _removeOldAvatars(me, keep: name);
    return bucket.getPublicUrl('$me/$name');
  });

  @override
  Future<void> removeAvatar() => _guard('removeAvatar', () async {
    final me = _me;
    await _client.rpc<void>('set_avatar', params: {'p_path': null});
    await _removeOldAvatars(me);
  });

  /// Old photos are only clutter: a failure is logged, not shown.
  Future<void> _removeOldAvatars(String me, {String? keep}) async {
    try {
      final bucket = _client.storage.from(_avatars);
      final old = [
        for (final file in await bucket.list(path: me))
          if (file.name != keep) '$me/${file.name}',
      ];
      if (old.isNotEmpty) {
        await bucket.remove(old);
      }
    } on Object catch (error) {
      debugPrint('Old photos not removed: $error');
    }
  }

  static Future<T> _guard<T>(String what, Future<T> Function() call) async {
    try {
      return await call();
    } on ProfileFailure {
      rethrow;
    } on Object catch (error) {
      debugPrint('Profile $what failed: $error');
      throw ProfileFailure('$what: $error');
    }
  }
}
