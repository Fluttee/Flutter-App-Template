import 'scrubbed_error.dart';
import 'usage_collector.dart';

/// Sends errors the app did not handle. Reports hold the error type and
/// stack, never its message unless that is safe ([ScrubbedError]).
abstract interface class CrashReporter implements UsageCollector {
  /// [reason] is a fixed text such as the library name. Never throws.
  Future<void> recordError(
    Object error,
    StackTrace? stack, {
    String? reason,
    bool fatal = false,
  });
}

/// Sends nothing: Firebase off, desktop, tests.
class NoCrashReporter implements CrashReporter {
  const NoCrashReporter();

  @override
  Future<void> setEnabled({required bool enabled}) async {}

  @override
  Future<void> recordError(
    Object error,
    StackTrace? stack, {
    String? reason,
    bool fatal = false,
  }) async {}
}

/// Keeps what it is given, for tests.
class MemoryCrashReporter implements CrashReporter {
  bool? enabled;
  final errors = <({Object error, String? reason, bool fatal})>[];

  @override
  Future<void> setEnabled({required bool enabled}) async {
    this.enabled = enabled;
  }

  @override
  Future<void> recordError(
    Object error,
    StackTrace? stack, {
    String? reason,
    bool fatal = false,
  }) async => errors.add((error: error, reason: reason, fatal: fatal));
}
