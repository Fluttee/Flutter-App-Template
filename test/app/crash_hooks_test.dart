import 'package:flutter/foundation.dart';
import 'package:flutter_app_template/src/app/crash_hooks.dart';
import 'package:flutter_app_template/src/domain/usage/crash_reporter.dart';
import 'package:flutter_test/flutter_test.dart';

class _FailingReporter implements CrashReporter {
  @override
  Future<void> setEnabled({required bool enabled}) async {}

  @override
  Future<void> recordError(
    Object error,
    StackTrace? stack, {
    String? reason,
    bool fatal = false,
  }) => throw StateError('reporter broke');
}

void main() {
  test('reports errors and still calls the previous handlers', () {
    final originalFlutter = FlutterError.onError;
    final originalPlatform = PlatformDispatcher.instance.onError;
    addTearDown(() {
      FlutterError.onError = originalFlutter;
      PlatformDispatcher.instance.onError = originalPlatform;
    });
    final seen = <Object>[];
    FlutterError.onError = (details) => seen.add(details.exception);
    PlatformDispatcher.instance.onError = (error, _) {
      seen.add(error);
      return true;
    };

    installCrashHooks(_FailingReporter());
    final reporter = MemoryCrashReporter();
    // A start-up retry: the same hooks, the new reporter.
    installCrashHooks(reporter);

    final flutterError = StateError('build');
    FlutterError.onError!(
      FlutterErrorDetails(exception: flutterError, library: 'widgets'),
    );
    final asyncError = StateError('async');
    final handled = PlatformDispatcher.instance.onError!(
      asyncError,
      StackTrace.empty,
    );

    expect(handled, isTrue);
    expect(seen, [flutterError, asyncError]);
    expect(reporter.errors.map((e) => e.error), [flutterError, asyncError]);
    expect(reporter.errors.first.reason, 'widgets');
    // A Flutter error leaves the app running; an uncaught async one is fatal.
    expect(reporter.errors.map((e) => e.fatal), [false, true]);

    // A reporter that throws must not stop the previous handler.
    installCrashHooks(_FailingReporter());
    FlutterError.onError!(FlutterErrorDetails(exception: flutterError));
    expect(seen, hasLength(3));
  });
}
