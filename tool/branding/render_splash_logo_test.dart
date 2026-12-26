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
    await _renderFavicon(tester, 'assets/branding/splash_logo.png');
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

/// The landing page's tab icon: the logo without its empty border, on a clear
/// 64 px square. The 16 px one from flutter_launcher_icons is blurry on a
/// Retina screen, where a tab draws 32 px.
Future<void> _renderFavicon(WidgetTester tester, String logo) async {
  await tester.runAsync(() async {
    final codec = await ui.instantiateImageCodec(File(logo).readAsBytesSync());
    final image = (await codec.getNextFrame()).image;
    final pixels = (await image.toByteData())!;
    var box = Rect.zero;
    for (var y = 0; y < image.height; y++) {
      for (var x = 0; x < image.width; x++) {
        if (pixels.getUint8((y * image.width + x) * 4 + 3) < 8) {
          continue;
        }
        final pixel = Rect.fromLTWH(x.toDouble(), y.toDouble(), 1, 1);
        box = box.isEmpty ? pixel : box.expandToInclude(pixel);
      }
    }
    const square = Rect.fromLTWH(0, 0, 64, 64);
    final size = applyBoxFit(BoxFit.contain, box.size, square.size).destination;
    final recorder = ui.PictureRecorder();
    Canvas(recorder).drawImageRect(
      image,
      box,
      Alignment.center.inscribe(size, square),
      Paint()..filterQuality = FilterQuality.medium,
    );
    final icon = await recorder.endRecording().toImage(64, 64);
    final png = await icon.toByteData(format: ui.ImageByteFormat.png);
    File('landing/favicon.png').writeAsBytesSync(png!.buffer.asUint8List());
  });
}
