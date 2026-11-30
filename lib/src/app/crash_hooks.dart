import 'dart:async';

import 'package:flutter/foundation.dart';

import '../domain/usage/crash_reporter.dart';

CrashReporter? _reporter;

/// Sends uncaught Flutter and async errors to [reporter], then hands them
/// to the handlers that were there before. Safe to call again (start-up
/// retries): the hooks are installed once and use the last [reporter].
void installCrashHooks(CrashReporter reporter) {
  final installed = _reporter != null;
  _reporter = reporter;
  if (installed) {
    return;
  }
  final previousFlutterHandler = FlutterError.onError;
  FlutterError.onError = (details) {
    // Not fatal: a build or layout error leaves the app running. Never the
    // diagnostics, which can quote widget text.
    _record(details.exception, details.stack, details.library, fatal: false);
    previousFlutterHandler?.call(details);
  };
  final dispatcher = PlatformDispatcher.instance;
  final previousPlatformHandler = dispatcher.onError;
  dispatcher.onError = (error, stack) {
    // Fatal: an uncaught async error, counted in the crash-free rate.
    _record(error, stack, 'platform', fatal: true);
    return previousPlatformHandler?.call(error, stack) ?? false;
  };
}

void _record(
  Object error,
  StackTrace? stack,
  String? reason, {
  required bool fatal,
}) {
  try {
    unawaited(
      _reporter
          ?.recordError(error, stack, reason: reason, fatal: fatal)
          .catchError((Object _) {}),
    );
  } on Object catch (_) {
    // An error hook must never throw.
  }
}
