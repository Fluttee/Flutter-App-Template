/// What a crash report says about [error]: its type, and its message only
/// for errors whose message cannot quote user content. Many messages quote
/// their input (`FormatException` holds the source text, `ArgumentError`
/// the value, a plugin's `PlatformException` what the plugin said).
final class ScrubbedError {
  const ScrubbedError(this.error);

  final Object error;

  @override
  String toString() {
    final error = this.error;
    final safeMessage = switch (error) {
      // Type names only.
      TypeError() => true,
      // The app's own fixed texts: keep every `StateError(` in lib/
      // without interpolation.
      StateError() => true,
      // An index or a size, not text.
      RangeError(:final invalidValue) => invalidValue is num,
      _ => false,
    };
    final type = error.runtimeType.toString();
    return safeMessage ? '$type: $error' : type;
  }
}
