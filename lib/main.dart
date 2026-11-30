import 'package:material_ui/material_ui.dart';

import 'src/app/start_app.dart';
import 'src/presentation/bootstrap/app_bootstrap.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const AppBootstrap(bootstrap: startApp));
}
