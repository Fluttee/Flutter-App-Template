import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'src/app/start_app.dart';
import 'src/presentation/bootstrap/app_bootstrap.dart';
import 'src/presentation/bootstrap/phone_portrait_lock.dart';

void main() {
  final binding = WidgetsFlutterBinding.ensureInitialized();
  // iPhones lock in SceneDelegate and Info.plist.
  if (defaultTargetPlatform == TargetPlatform.android) {
    PhonePortraitLock(binding).start();
  }
  runApp(const AppBootstrap(bootstrap: startApp));
}
