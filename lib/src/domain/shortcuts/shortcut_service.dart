import 'dart:async';

import 'package:meta/meta.dart';

/// An item of the menu a long press on the app icon shows.
@immutable
class AppShortcut {
  const AppShortcut({
    required this.type,
    required this.title,
    required this.androidIcon,
  });

  /// Its id: the same in `Info.plist` (iOS) and in the app's route map.
  final String type;

  /// In the user's language.
  final String title;

  /// An Android drawable name (`res/drawable`).
  final String androidIcon;
}

/// App icon shortcuts: iOS Home Screen quick actions and Android launcher
/// shortcuts.
abstract interface class ShortcutService {
  /// The type of each item the user picked, the one that started the app
  /// included. Listen once: the first listener starts it.
  Stream<String> get opened;

  /// Sets the items, on Android. iOS lists them in `Info.plist`, so they
  /// show before the first start.
  Future<void> setItems(List<AppShortcut> items);
}

/// No shortcuts: web, desktop, the feature off.
class NoShortcuts implements ShortcutService {
  const NoShortcuts();

  @override
  Stream<String> get opened => const Stream.empty();

  @override
  Future<void> setItems(List<AppShortcut> items) async {}
}

/// Shortcuts in memory: tests and the sample data build.
class MemoryShortcuts implements ShortcutService {
  final _opened = StreamController<String>();

  List<AppShortcut> items = const [];

  @override
  Stream<String> get opened => _opened.stream;

  @override
  Future<void> setItems(List<AppShortcut> items) async => this.items = items;

  /// The user picked [type] on the app icon.
  void pick(String type) => _opened.add(type);
}
