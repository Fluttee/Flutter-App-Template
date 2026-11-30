import 'dart:typed_data';

/// What the signed-in user shows of themselves.
class Profile {
  const Profile({this.name = '', this.avatarUrl});

  /// Empty when not set: screens show the email instead.
  final String name;

  /// A public URL, or a `data:` URL in memory. Null when there is no photo.
  final String? avatarUrl;

  /// The longest [name] the database takes.
  static const maxNameLength = 40;
}

/// A profile call that failed. [detail] is for logs only.
class ProfileFailure implements Exception {
  const ProfileFailure([this.detail = '']);

  final String detail;

  @override
  String toString() => 'ProfileFailure $detail';
}

/// The signed-in user's profile and photo.
abstract interface class ProfileService {
  /// Throws [ProfileFailure].
  Future<Profile> load();

  /// At most [Profile.maxNameLength] characters. Throws [ProfileFailure].
  Future<void> setName(String name);

  /// Saves [image], a JPEG or PNG ([imageTypeOf]) of at most
  /// [maxAvatarBytes], and returns its URL. Throws [ProfileFailure].
  Future<String> setAvatar(Uint8List image);

  /// Throws [ProfileFailure].
  Future<void> removeAvatar();
}

/// The avatars bucket's size limit (supabase/migrations).
const maxAvatarBytes = 1024 * 1024;

/// `image/jpeg` or `image/png` from the file's first bytes, else null.
String? imageTypeOf(Uint8List bytes) {
  bool startsWith(List<int> magic) =>
      bytes.length >= magic.length &&
      Iterable<int>.generate(magic.length).every((i) => bytes[i] == magic[i]);
  if (startsWith(const [0xFF, 0xD8, 0xFF])) {
    return 'image/jpeg';
  }
  if (startsWith(const [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])) {
    return 'image/png';
  }
  return null;
}

/// Accounts off.
class NoProfiles implements ProfileService {
  const NoProfiles();

  static const _off = ProfileFailure('accounts off');

  @override
  Future<Profile> load() async => throw _off;

  @override
  Future<void> setName(String name) async => throw _off;

  @override
  Future<String> setAvatar(Uint8List image) async => throw _off;

  @override
  Future<void> removeAvatar() async => throw _off;
}

/// In memory, beside `MemoryAuth`. The photo becomes a `data:` URL.
class MemoryProfiles implements ProfileService {
  MemoryProfiles([this.profile = const Profile()]);

  Profile profile;

  @override
  Future<Profile> load() async => profile;

  @override
  Future<void> setName(String name) async {
    profile = Profile(name: name, avatarUrl: profile.avatarUrl);
  }

  @override
  Future<String> setAvatar(Uint8List image) async {
    final type = imageTypeOf(image);
    if (type == null || image.length > maxAvatarBytes) {
      throw const ProfileFailure('not a JPEG or PNG under 1 MB');
    }
    final url = Uri.dataFromBytes(image, mimeType: type).toString();
    profile = Profile(name: profile.name, avatarUrl: url);
    return url;
  }

  @override
  Future<void> removeAvatar() async {
    profile = Profile(name: profile.name);
  }
}

/// The bytes of a `data:` URL from [MemoryProfiles], else null.
Uint8List? dataUrlBytes(String url) {
  if (!url.startsWith('data:')) {
    return null;
  }
  try {
    return UriData.parse(url).contentAsBytes();
  } on FormatException {
    return null;
  }
}
