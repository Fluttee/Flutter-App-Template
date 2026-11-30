import 'usage_collector.dart';

/// Times a piece of work. Trace names are fixed by the app.
abstract interface class PerformanceTracer implements UsageCollector {
  /// Runs [run] at once and returns its result or error unchanged. Tracing
  /// errors are swallowed, and tracing never delays [run].
  Future<T> trace<T>(String name, Future<T> Function() run);
}

/// Times nothing: Firebase off, desktop, tests.
class NoPerformanceTracer implements PerformanceTracer {
  const NoPerformanceTracer();

  @override
  Future<void> setEnabled({required bool enabled}) async {}

  @override
  Future<T> trace<T>(String name, Future<T> Function() run) => run();
}
