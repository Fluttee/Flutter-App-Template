import 'dart:async';

import 'package:firebase_performance/firebase_performance.dart';
import 'package:flutter/foundation.dart';

import '../../domain/usage/performance_tracer.dart';

/// Firebase Performance custom traces. No automatic network traces: they
/// need the Performance Gradle plugin, which the app does not apply.
class FirebasePerformanceTracer implements PerformanceTracer {
  FirebasePerformanceTracer({Trace Function(String name)? newTrace})
    : _newTrace = newTrace ?? _firebaseTrace;

  static Trace _firebaseTrace(String name) =>
      FirebasePerformance.instance.newTrace(name);

  final Trace Function(String name) _newTrace;

  @override
  Future<void> setEnabled({required bool enabled}) async {
    try {
      await FirebasePerformance.instance.setPerformanceCollectionEnabled(
        enabled,
      );
    } on Object catch (error) {
      debugPrint('Performance switch failed: $error');
    }
  }

  @override
  Future<T> trace<T>(String name, Future<T> Function() run) async {
    Trace? trace;
    Future<void>? started;
    try {
      trace = _newTrace(name);
      started = trace.start();
    } on Object catch (_) {
      trace = null;
    }
    // Now, not after `start` (a platform call): waiting for it would delay
    // the work by a turn on phones only.
    final result = Future<T>.sync(run);
    // Its error is passed on below, not reported as uncaught meanwhile.
    unawaited(result.then<void>((_) {}, onError: (Object _) {}));
    try {
      // Bounded: a stuck platform call must not hold the work's result.
      await started?.timeout(const Duration(seconds: 5));
    } on Object catch (_) {
      trace = null;
    }
    try {
      return await result;
    } finally {
      try {
        await trace?.stop();
      } on Object catch (_) {
        // Timing must never break the work.
      }
    }
  }
}
