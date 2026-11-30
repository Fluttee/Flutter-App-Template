/// Saves the user's app settings (theme, language) on this device.
abstract interface class SettingsStore {
  Future<String?> read(String key);

  /// Removes [key] when [value] is null.
  Future<void> write(String key, String? value);

  /// Removes every saved setting.
  Future<void> clear();
}

/// Keeps settings in memory only: for tests and the sample data build.
class MemorySettingsStore implements SettingsStore {
  MemorySettingsStore([Map<String, String>? values]) : _values = {...?values};

  final Map<String, String> _values;

  @override
  Future<String?> read(String key) async => _values[key];

  @override
  Future<void> write(String key, String? value) async {
    if (value == null) {
      _values.remove(key);
    } else {
      _values[key] = value;
    }
  }

  @override
  Future<void> clear() async => _values.clear();
}
