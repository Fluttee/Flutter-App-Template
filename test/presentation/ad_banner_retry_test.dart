import 'dart:async';

import 'package:flutter_app_template/src/domain/ads/ad_service.dart';
import 'package:flutter_app_template/src/domain/ads/ads_config.dart';
import 'package:flutter_app_template/src/domain/settings/settings_store.dart';
import 'package:flutter_app_template/src/presentation/ads/ad_banner_slot.dart';
import 'package:flutter_app_template/src/presentation/ads/ad_views.dart';
import 'package:flutter_app_template/src/presentation/app_scope.dart';
import 'package:flutter_app_template/src/presentation/settings/settings_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/test_app.dart';

/// Banners that fill or not, or wait for [hold].
class _Views extends NoAdViews {
  bool fill = false;
  Completer<void>? hold;
  final List<int> widths = [];

  @override
  Future<AdView?> loadBanner(int width) async {
    widths.add(width);
    await hold?.future;
    return fill
        ? (
            child: const SizedBox(key: Key('banner')),
            size: Size(width.toDouble(), 50),
            dispose: () {},
          )
        : null;
  }
}

void main() {
  late MemoryAds ads;
  late _Views views;

  setUp(() {
    ads = MemoryAds();
    views = _Views();
  });

  Future<void> pumpSlot(WidgetTester tester) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(340, 900);
    addTearDown(tester.view.reset);
    await ads.start();
    final settings = await SettingsController.load(
      MemorySettingsStore(),
      usageDataAvailable: false,
      usageCollectors: const [],
    );
    await tester.pumpWidget(
      AppScope(
        services: testServices(ads: ads),
        settings: settings,
        adViews: views,
        child: const MaterialApp(
          home: Scaffold(bottomNavigationBar: AdBannerSlot(AdSpot.home)),
        ),
      ),
    );
    await tester.pump();
  }

  void go(WidgetTester tester, List<AppLifecycleState> states) =>
      states.forEach(tester.binding.handleAppLifecycleStateChanged);

  void leave(WidgetTester tester) => go(tester, [
    AppLifecycleState.inactive,
    AppLifecycleState.hidden,
    AppLifecycleState.paused,
  ]);

  void comeBack(WidgetTester tester) => go(tester, [
    AppLifecycleState.hidden,
    AppLifecycleState.inactive,
    AppLifecycleState.resumed,
  ]);

  double height(WidgetTester tester) =>
      tester.getSize(find.byType(AdBannerSlot)).height;

  testWidgets('a banner that did not fill is asked for once more', (
    tester,
  ) async {
    await pumpSlot(tester);
    final room = height(tester);
    await tester.pump(const Duration(seconds: 4));
    expect(views.widths, hasLength(1));

    views.fill = true;
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(views.widths, [340, 340]);
    expect(find.byKey(const Key('banner')), findsOneWidget);
    expect(height(tester), room, reason: 'the screen does not jump');
  });

  testWidgets('only once', (tester) async {
    await pumpSlot(tester);
    await tester.pump(const Duration(seconds: 5));
    await tester.pump(const Duration(minutes: 5));
    expect(views.widths, hasLength(2));
  });

  testWidgets('a filled banner is not asked for again', (tester) async {
    views.fill = true;
    await pumpSlot(tester);
    await tester.pump(const Duration(minutes: 1));
    expect(views.widths, hasLength(1));
  });

  testWidgets('not in the background, but at once when back', (tester) async {
    await pumpSlot(tester);
    leave(tester);
    await tester.pump(const Duration(seconds: 10));
    expect(views.widths, hasLength(1));
    comeBack(tester);
    await tester.pump();
    expect(views.widths, hasLength(2));
  });

  testWidgets('nor when the load fails after the app left', (tester) async {
    final hold = views.hold = Completer();
    await pumpSlot(tester);
    leave(tester);
    hold.complete();
    await tester.pump(const Duration(seconds: 10));
    expect(views.widths, hasLength(1));
    comeBack(tester);
    await tester.pump();
    expect(views.widths, hasLength(2));
  });

  testWidgets('not once ads are removed or the screen is gone', (tester) async {
    await pumpSlot(tester);
    ads.setRemoved(removed: true);
    await tester.pump(const Duration(seconds: 10));
    expect(views.widths, hasLength(1));

    ads.setRemoved(removed: false);
    await tester.pump();
    expect(views.widths, hasLength(2));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
    expect(views.widths, hasLength(2));
  });

  testWidgets('a new width takes the place of the retry', (tester) async {
    await pumpSlot(tester);
    await tester.pump(const Duration(seconds: 2));
    tester.view.physicalSize = const Size(330, 900);
    await tester.pump();
    expect(views.widths, [340, 330]);
    await tester.pump(const Duration(seconds: 4));
    expect(views.widths, hasLength(2), reason: 'the old retry is gone');
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(minutes: 1));
    expect(views.widths, [340, 330, 330]);
  });
}
