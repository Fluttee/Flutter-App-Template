import 'dart:async';

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import 'splash_screen.dart';
import 'startup_error_app.dart';

/// Shows [SplashScreen] on the first frame while [bootstrap] starts the app
/// behind it, then fades the splash out over the app. When [bootstrap]
/// throws, shows [StartupErrorApp], whose Try again runs it again, so each
/// start-up step must be safe to run twice.
class AppBootstrap extends StatefulWidget {
  const AppBootstrap({
    required this.bootstrap,
    this.minimumSplashDuration = const Duration(milliseconds: 600),
    super.key,
  });

  /// Starts the services and returns the app.
  final Future<Widget> Function() bootstrap;

  /// How long the splash stays at least, so a fast start does not flash it.
  final Duration minimumSplashDuration;

  @override
  State<AppBootstrap> createState() => _AppBootstrapState();
}

class _AppBootstrapState extends State<AppBootstrap> {
  final _splashTime = Stopwatch()..start();
  Widget? _app;
  Object? _error;
  bool _fadingSplash = false;
  bool _splashGone = false;

  @override
  void initState() {
    super.initState();
    // Plugin calls made during start-up run on the Android main thread and
    // can hold back the first frame, so they wait until the splash shows.
    unawaited(SchedulerBinding.instance.endOfFrame.then((_) => _run()));
  }

  Future<void> _run() async {
    final Widget app;
    try {
      app = await widget.bootstrap();
    } on Object catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'app bootstrap',
          context: ErrorDescription('while starting the app'),
        ),
      );
      if (mounted) {
        setState(() => _error = error);
      }
      return;
    }
    final remaining = widget.minimumSplashDuration - _splashTime.elapsed;
    if (remaining > Duration.zero) {
      await Future<void>.delayed(remaining);
    }
    if (!mounted) {
      return;
    }
    setState(() => _app = app);
    // The app builds its first, slowest frame under the splash, where a
    // stall does not show, and the splash fades only after it.
    await SchedulerBinding.instance.endOfFrame;
    if (mounted) {
      setState(() => _fadingSplash = true);
    }
  }

  void _retry() {
    // A second tap before the rebuild would start the app twice.
    if (_error == null) {
      return;
    }
    setState(() => _error = null);
    unawaited(_run());
  }

  @override
  Widget build(BuildContext context) {
    final app = _app;
    final error = _error;
    // The splash fades out over the app instead of the two crossfading,
    // which would let the empty window show through half way.
    return Stack(
      textDirection: TextDirection.ltr,
      fit: StackFit.expand,
      children: [
        if (app != null)
          KeyedSubtree(
            key: const ValueKey('app'),
            // Hidden from screen readers while the splash still covers it.
            child: ExcludeSemantics(excluding: !_fadingSplash, child: app),
          ),
        if (!_splashGone)
          IgnorePointer(
            key: const ValueKey('splash'),
            ignoring: _fadingSplash,
            child: AnimatedOpacity(
              opacity: _fadingSplash ? 0 : 1,
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeInOut,
              onEnd: () {
                if (_fadingSplash) {
                  setState(() => _splashGone = true);
                }
              },
              child: error == null
                  ? const SplashScreen()
                  : StartupErrorApp(error: error, onRetry: _retry),
            ),
          ),
      ],
    );
  }
}
