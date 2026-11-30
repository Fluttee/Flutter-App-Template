import 'dart:async';

import '../settings/settings_store.dart';

/// Popups whose content is set in campaigns (Firebase In-App Messaging).
abstract interface class InAppMessageService {
  /// Turns the messages on or off, a choice kept on the device. Each start
  /// begins suppressed. Never throws.
  Future<void> start({required bool on});

  /// While suppressed, no message shows. Never throws.
  Future<void> setSuppressed({required bool suppressed});

  /// Shows the campaigns set to the custom trigger [event]. Never throws.
  Future<void> trigger(String event);
}

/// No messages: web, desktop, no Firebase.
class NoInAppMessages implements InAppMessageService {
  const NoInAppMessages();

  @override
  Future<void> start({required bool on}) async {}

  @override
  Future<void> setSuppressed({required bool suppressed}) async {}

  @override
  Future<void> trigger(String event) async {}
}

/// Messages in memory: tests.
class MemoryInAppMessages implements InAppMessageService {
  bool on = false;
  bool suppressed = true;
  final triggered = <String>[];

  @override
  Future<void> start({required bool on}) async {
    this.on = on;
    suppressed = true;
  }

  @override
  Future<void> setSuppressed({required bool suppressed}) async =>
      this.suppressed = suppressed;

  @override
  Future<void> trigger(String event) async {
    if (on && !suppressed) {
      triggered.add(event);
    }
  }
}

/// The popups on Home: campaigns on the [homeEvent] trigger, once a start,
/// never on the first start (the app is new to the user).
class HomeMessages {
  HomeMessages(this._messages, this._store);

  final InAppMessageService _messages;
  final SettingsStore _store;

  /// The custom trigger of Home's campaigns in Firebase Console.
  static const homeEvent = 'home_open';
  static const startsKey = 'messages.starts';

  /// Counts a start. True when this start may show popups. Call once.
  Future<bool> onStart() async {
    final starts = int.tryParse(await _store.read(startsKey) ?? '') ?? 0;
    // Only the first start matters: stop counting after it.
    if (starts < 2) {
      await _store.write(startsKey, '${starts + 1}');
    }
    return starts >= 1;
  }

  /// Shows Home's campaigns now.
  Future<void> show() async {
    await _messages.setSuppressed(suppressed: false);
    await _messages.trigger(homeEvent);
  }
}
