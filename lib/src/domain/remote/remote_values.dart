/// Values set in Remote Config. A launch uses the values the previous
/// launch fetched, so a change reaches most users on their second launch.
///
/// Remote values may only tune or switch off what the reviewed build shows,
/// never turn on something hidden (App Store guideline 2.3.1, skill
/// `app-store-remote-config-review`).
abstract interface class RemoteValues {
  /// Null when the key has no fetched value: the caller's default applies.
  bool? boolOf(String key);

  /// Null when the key has no fetched value or is not a whole number.
  int? intOf(String key);

  /// Null when the key has no fetched value.
  String? stringOf(String key);
}

/// No fetched values: Remote Config off, tests.
class NoRemoteValues implements RemoteValues {
  const NoRemoteValues();

  @override
  bool? boolOf(String key) => null;

  @override
  int? intOf(String key) => null;

  @override
  String? stringOf(String key) => null;
}

/// Values from a map, for tests and the sample data build.
class MemoryRemoteValues implements RemoteValues {
  const MemoryRemoteValues(this.values);

  final Map<String, Object> values;

  @override
  bool? boolOf(String key) => switch (values[key]) {
    final bool value => value,
    _ => null,
  };

  @override
  int? intOf(String key) => switch (values[key]) {
    final int value => value,
    _ => null,
  };

  @override
  String? stringOf(String key) => switch (values[key]) {
    final String value => value,
    _ => null,
  };
}
