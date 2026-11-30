// Draws SplashLogo into the images flutter_native_splash uses, so the
// native splash shows the same pixels as the first Flutter frame. Run by
// tool/branding.sh, not by `flutter test` (it only runs test/). Keep
// SplashLogo free of text: tests draw text as boxes.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_app_template/src/presentation/bootstrap/splash_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('render the splash logo', (tester) async {
    // Android below 12 and iOS draw the image at 4x, centered.
    await _render(tester, 'assets/branding/splash_logo.png', splashLogoSize);
    // Android 12+ draws a 288 dp icon canvas.
    await _render(tester, 'assets/branding/splash_logo_android12.png', 288);
  });
}

Future<void> _render(WidgetTester tester, String path, double canvas) async {
  final key = GlobalKey();
  await tester.pumpWidget(
    Directionality(
      textDirection: TextDirection.ltr,
      child: Center(
        child: RepaintBoundary(
          key: key,
          child: SizedBox.square(
            dimension: canvas,
            child: const Center(child: SplashLogo()),
          ),
        ),
      ),
    ),
  );
  final boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 4);
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    File(path).writeAsBytesSync(png!.buffer.asUint8List());
  });
}
