import 'dart:async';

import 'package:firebase_performance/firebase_performance.dart';
import 'package:flutter_app_template/src/data/firebase/firebase_performance_tracer.dart';
import 'package:flutter_test/flutter_test.dart';

/// A trace whose start waits for [started], as a slow platform call does.
class _SlowTrace implements Trace {
  final started = Completer<void>();
  bool stopped = false;

  @override
  Future<void> start() => started.future;

  @override
  Future<void> stop() async => stopped = true;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('runs the work before the trace has started', () async {
    final trace = _SlowTrace();
    final tracer = FirebasePerformanceTracer(newTrace: (_) => trace);
    var ran = false;

    final result = tracer.trace('load', () async {
      ran = true;
      return 42;
    });
    expect(ran, isTrue);

    trace.started.complete();
    expect(await result, 42);
    expect(trace.stopped, isTrue);
  });

  test('passes the work error on and still stops the trace', () async {
    final trace = _SlowTrace()..started.complete();
    final tracer = FirebasePerformanceTracer(newTrace: (_) => trace);

    await expectLater(
      tracer.trace<void>('load', () async => throw StateError('failed')),
      throwsStateError,
    );
    expect(trace.stopped, isTrue);
  });

  test('a trace that cannot start does not stop the work', () async {
    final tracer = FirebasePerformanceTracer(
      newTrace: (_) => throw StateError('no Firebase'),
    );
    expect(await tracer.trace('load', () async => 'done'), 'done');
  });
}
