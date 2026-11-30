import 'package:firebase_in_app_messaging/firebase_in_app_messaging.dart';
import 'package:flutter/foundation.dart';

import '../../domain/messages/in_app_message_service.dart';

/// Firebase In-App Messaging. Made whenever Firebase started, so turning
/// the feature off also stops what an earlier run turned on.
class FirebaseInAppMessages implements InAppMessageService {
  FirebaseInAppMessages([FirebaseInAppMessaging? messaging])
    : _given = messaging;

  final FirebaseInAppMessaging? _given;

  FirebaseInAppMessaging get _messaging =>
      _given ?? FirebaseInAppMessaging.instance;

  @override
  Future<void> start({required bool on}) async {
    await setSuppressed(suppressed: true);
    try {
      // Kept on the device, over the manifest and Info.plist default.
      await _messaging.setAutomaticDataCollectionEnabled(on);
    } on Object catch (error) {
      debugPrint('In-app messages not started: $error');
    }
  }

  @override
  Future<void> setSuppressed({required bool suppressed}) async {
    try {
      await _messaging.setMessagesSuppressed(suppressed);
    } on Object catch (error) {
      debugPrint('In-app messages not suppressed: $error');
    }
  }

  @override
  Future<void> trigger(String event) async {
    try {
      await _messaging.triggerEvent(event);
    } on Object catch (error) {
      debugPrint('In-app message trigger failed: $error');
    }
  }
}
