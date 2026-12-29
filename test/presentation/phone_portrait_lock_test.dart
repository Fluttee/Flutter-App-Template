import 'package:flutter/services.dart';
import 'package:flutter_app_template/src/presentation/bootstrap/phone_portrait_lock.dart';
import 'package:flutter_test/flutter_test.dart';

const _portrait = ['DeviceOrientation.portraitUp'];
const _any = <Object?>[];

void main() {
  late List<Object?> requests;

  setUp(() {
    requests = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'SystemChrome.setPreferredOrientations') {
            requests.add(call.arguments);
          }
          return null;
        });
  });

  tearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null),
  );

  /// Starts the lock on a screen of [size] logical pixels, drawn at 3 physical
  /// pixels each, in a window of the same size.
  void startOnScreen(WidgetTester tester, Size size) {
    addTearDown(tester.view.reset);
    addTearDown(tester.view.display.reset);
    setScreen(tester, size);
    final lock = PhonePortraitLock(tester.binding)..start();
    addTearDown(lock.stop);
  }

  testWidgets('keeps a phone in portrait', (tester) async {
    startOnScreen(tester, const Size(390, 844));

    expect(requests, [_portrait]);
  });

  testWidgets('lets a tablet rotate', (tester) async {
    startOnScreen(tester, const Size(1024, 1366));

    expect(requests, [_any]);
  });

  testWidgets('treats a screen as a tablet from 600 on', (tester) async {
    startOnScreen(tester, const Size(599, 900));
    setScreen(tester, const Size(600, 900));

    expect(requests, [_portrait, _any]);
  });

  testWidgets('lets a tablet in split screen rotate', (tester) async {
    startOnScreen(tester, const Size(1024, 1366));
    // A third of the screen, narrower than a phone.
    tester.view.physicalSize = const Size(320, 1366) * 3;

    expect(requests, [_any]);
  });

  testWidgets('unlocks a foldable when it opens and locks it again', (
    tester,
  ) async {
    // The cover screen.
    startOnScreen(tester, const Size(370, 900));
    // The inner screen.
    setScreen(tester, const Size(750, 830));
    // Folded again.
    setScreen(tester, const Size(370, 900));

    expect(requests, [_portrait, _any, _portrait]);
  });

  testWidgets('follows a screen change that comes before the window change', (
    tester,
  ) async {
    startOnScreen(tester, const Size(370, 900));
    tester.view.display.size = const Size(750, 830) * 3;

    expect(requests, [_portrait, _any]);
  });
}

void setScreen(WidgetTester tester, Size size) {
  tester.view.devicePixelRatio = 3;
  tester.view.display.devicePixelRatio = 3;
  tester.view.display.size = size * 3;
  tester.view.physicalSize = size * 3;
}
