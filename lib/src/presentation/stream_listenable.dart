import 'dart:async';

import 'package:material_ui/material_ui.dart';

/// Tells listeners each time [stream] fires, for a `ListenableBuilder`.
/// Listens only while it has a listener.
class StreamListenable extends ChangeNotifier {
  StreamListenable(this.stream);

  final Stream<Object?> stream;
  StreamSubscription<Object?>? _subscription;

  @override
  void addListener(VoidCallback listener) {
    super.addListener(listener);
    _subscription ??= stream.listen((_) => notifyListeners());
  }

  @override
  void removeListener(VoidCallback listener) {
    super.removeListener(listener);
    if (!hasListeners) {
      unawaited(_subscription?.cancel());
      _subscription = null;
    }
  }
}
