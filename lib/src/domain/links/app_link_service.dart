import 'dart:async';

/// Links that open the app: its own scheme, and its domain (Android App
/// Links, iOS universal links).
abstract interface class AppLinkService {
  /// Each link that opened the app, the one that started it included.
  /// Listen once.
  Stream<Uri> get opened;
}

/// No links: web, desktop, the feature off.
class NoAppLinks implements AppLinkService {
  const NoAppLinks();

  @override
  Stream<Uri> get opened => const Stream.empty();
}

/// Links in memory: tests.
class MemoryAppLinks implements AppLinkService {
  final _opened = StreamController<Uri>();

  @override
  Stream<Uri> get opened => _opened.stream;

  /// The user opened [uri].
  void open(Uri uri) => _opened.add(uri);
}
