import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:quick_actions/quick_actions.dart';

import '../../domain/shortcuts/shortcut_service.dart';

/// App icon shortcuts through the quick_actions plugin.
class QuickActionsShortcuts implements ShortcutService {
  QuickActionsShortcuts({
    required this.android,
    this._plugin = const QuickActions(),
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  /// Android sets its items from Dart; iOS reads `Info.plist`.
  final bool android;
  final QuickActions _plugin;
  final DateTime Function() _now;

  /// An Android cold start can hand over the same item twice: once when
  /// the plugin attaches, once when [QuickActions.initialize] asks.
  static const repeatGap = Duration(seconds: 2);

  late final _opened = StreamController<String>(onListen: _start);
  ({String type, DateTime at})? _last;

  @override
  Stream<String> get opened => _opened.stream;

  Future<void> _start() async {
    try {
      // The iOS launch item waits in the platform channel until this sets
      // the handler.
      await _plugin.initialize(_picked);
    } on Object catch (error) {
      debugPrint('Shortcuts not started: $error');
    }
  }

  void _picked(String type) {
    final now = _now();
    final last = _last;
    _last = (type: type, at: now);
    if (last != null &&
        last.type == type &&
        now.difference(last.at) < repeatGap) {
      return;
    }
    _opened.add(type);
  }

  @override
  Future<void> setItems(List<AppShortcut> items) async {
    if (!android) {
      return;
    }
    try {
      await _plugin.setShortcutItems([
        for (final item in items)
          ShortcutItem(
            type: item.type,
            localizedTitle: item.title,
            icon: item.androidIcon,
          ),
      ]);
    } on Object catch (error) {
      debugPrint('Shortcuts not set: $error');
    }
  }
}
