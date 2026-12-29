import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Keeps phones in portrait and lets tablets rotate.
///
/// A phone in landscape leaves most screens too little height. The check uses
/// the screen, not the window, so a tablet in split screen still rotates. It
/// runs again when the screen changes, so a foldable locks on its cover
/// screen and rotates when opened. At startup Android may not know the size
/// yet: the lock then waits for the first change.
///
/// Android only. On the iPhone Duo, Flutter reports the cover screen while
/// the app is on the inner screen, so iOS locks in `SceneDelegate` instead.
class PhonePortraitLock with WidgetsBindingObserver {
  PhonePortraitLock(this._binding);

  /// The shortest screen side, in logical pixels, of a tablet. From this size
  /// on, Android 16 ignores an orientation lock of an app targeting API 36.
  static const double tabletShortestSide = 600;

  final WidgetsBinding _binding;
  bool? _locked;

  /// Applies the lock now, so a phone held sideways at launch does not show
  /// a landscape frame first, and again on every screen change.
  void start() {
    _binding.addObserver(this);
    _update();
  }

  void stop() => _binding.removeObserver(this);

  // Called for a window change and for a screen change, as on a fold.
  @override
  void didChangeMetrics() => _update();

  void _update() {
    final display = _binding.platformDispatcher.implicitView?.display;
    if (display == null || display.size.isEmpty) {
      return;
    }
    final locked =
        display.size.shortestSide / display.devicePixelRatio <
        tabletShortestSide;
    if (locked == _locked) {
      return;
    }
    _locked = locked;
    unawaited(
      SystemChrome.setPreferredOrientations(
        // Empty allows every orientation the app declares.
        locked ? const [DeviceOrientation.portraitUp] : const [],
      ),
    );
  }
}
