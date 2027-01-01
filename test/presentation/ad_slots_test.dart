import 'package:flutter_app_template/src/domain/ads/ad_service.dart';
import 'package:flutter_app_template/src/domain/ads/ads_config.dart';
import 'package:flutter_app_template/src/domain/remote/remote_values.dart';
import 'package:flutter_app_template/src/domain/settings/settings_store.dart';
import 'package:flutter_app_template/src/presentation/ads/ad_banner_slot.dart';
import 'package:flutter_app_template/src/presentation/ads/ad_native_slot.dart';
import 'package:flutter_app_template/src/presentation/ads/ad_views.dart';
import 'package:flutter_app_template/src/presentation/app_scope.dart';
import 'package:flutter_app_template/src/presentation/settings/settings_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/test_app.dart';

/// Ads that fill with a colored box, counting each one disposed.
class _FakeAdViews implements AdViews {
  bool fill = true;
  int loads = 0;
  int disposed = 0;
  final List<NativeAdColors> nativeColors = [];

  /// The width of each banner asked for.
  final List<int> bannerWidths = [];

  AdView? _next(String key, Size size) {
    loads++;
    if (!fill) {
      return null;
    }
    return (
      child: ColoredBox(key: Key(key), color: const Color(0xFF00FF00)),
      size: size,
      dispose: () => disposed++,
    );
  }

  @override
  Future<AdView?> loadBanner(int width) async {
    bannerWidths.add(width);
    return _next('banner', Size(width.toDouble(), 50));
  }

  @override
  Future<AdView?> loadNative(
    NativeAdColors colors, {
    double cornerRadius = 0,
  }) async {
    nativeColors.add(colors);
    return _next('native', Size.zero);
  }
}

void main() {
  testWidgets('home starts the ads and shows a banner until Pro', (
    tester,
  ) async {
    final ads = MemoryAds();
    final views = _FakeAdViews();
    await pumpTestApp(
      tester,
      services: testServices(ads: ads),
      adViews: views,
    );
    expect(ads.status, AdStatus.ready);
    expect(find.byKey(const Key('banner')), findsOneWidget);
    expect(
      tester.getSize(find.byKey(const Key('banner'))),
      const Size(AdBannerSlot.maxWidth, 50),
    );

    ads.setRemoved(removed: true);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('banner')), findsNothing);
    expect(views.disposed, 1);
  });

  testWidgets('no fill shows no banner and keeps its room until Pro', (
    tester,
  ) async {
    final ads = MemoryAds();
    final views = _FakeAdViews()..fill = false;
    await pumpTestApp(
      tester,
      services: testServices(ads: ads),
      adViews: views,
    );
    expect(views.loads, 1);
    expect(find.byKey(const Key('banner')), findsNothing);
    double slot() => tester.getSize(find.byType(AdBannerSlot)).height;
    expect(
      slot(),
      AdBannerSlot.heightFor(AdBannerSlot.maxWidth),
      reason: 'no fill, room kept',
    );

    ads.setRemoved(removed: true);
    await tester.pumpAndSettle();
    expect(slot(), 0);
  });

  /// A banner at Home, a native ad there and one with no place, with
  /// [config] as the `ads_config` of Remote Config.
  Future<_FakeAdViews> pumpSlots(WidgetTester tester, String config) async {
    final ads = MemoryAds();
    await ads.start();
    final views = _FakeAdViews();
    final settings = await SettingsController.load(
      MemorySettingsStore(),
      usageDataAvailable: false,
      usageCollectors: const [],
    );
    await tester.pumpWidget(
      AppScope(
        services: testServices(
          ads: ads,
          remoteValues: MemoryRemoteValues({AdsConfig.key: config}),
        ),
        settings: settings,
        adViews: views,
        child: const MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                AdNativeSlot(placement: AdSpot.home),
                AdNativeSlot(),
              ],
            ),
            bottomNavigationBar: AdBannerSlot(AdSpot.home),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return views;
  }

  testWidgets('ads_config: a banner off is not asked for and has no room', (
    tester,
  ) async {
    final views = await pumpSlots(
      tester,
      '{"banner": {"placements": {"home": false}}}',
    );
    expect(views.bannerWidths, isEmpty);
    expect(tester.getSize(find.byType(AdBannerSlot)).height, 0);
    expect(views.nativeColors, hasLength(2));
  });

  testWidgets('ads_config: a native ad off is not asked for', (tester) async {
    final views = await pumpSlots(
      tester,
      '{"native": {"placements": {"home": false}}}',
    );
    expect(views.bannerWidths, hasLength(1));
    expect(views.nativeColors, hasLength(1), reason: 'only the one with none');
    expect(tester.getSize(find.byType(AdNativeSlot).first).height, 0);
  });

  testWidgets('a native ad is replaced in the new colors', (tester) async {
    final ads = MemoryAds();
    await ads.start();
    final views = _FakeAdViews();
    final services = testServices(ads: ads);
    final settings = await SettingsController.load(
      MemorySettingsStore(),
      usageDataAvailable: false,
      usageCollectors: const [],
    );

    Widget app(Brightness brightness) => AppScope(
      services: services,
      settings: settings,
      adViews: views,
      child: MaterialApp(
        theme: ThemeData(brightness: brightness),
        home: const Scaffold(body: AdNativeSlot()),
      ),
    );

    await tester.pumpWidget(app(Brightness.light));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('native')), findsOneWidget);

    await tester.pumpWidget(app(Brightness.dark));
    await tester.pumpAndSettle();
    expect(views.nativeColors, hasLength(2));
    expect(views.nativeColors.first, isNot(views.nativeColors.last));
    expect(views.disposed, 1);

    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    expect(views.disposed, 2);
  });

  testWidgets('the banner fits the phone, and its room does not change', (
    tester,
  ) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(412, 900);
    addTearDown(tester.view.reset);
    final ads = MemoryAds();
    await ads.start();
    final views = _FakeAdViews()..fill = false;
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
    double slot() => tester.getSize(find.byType(AdBannerSlot)).height;
    expect(slot(), 56, reason: 'kept from the first frame');
    await tester.pumpAndSettle();
    expect(views.bannerWidths, [360]);
    expect(slot(), 56);

    // Split screen: one that fits the room left.
    views.fill = true;
    tester.view.physicalSize = const Size(340, 900);
    await tester.pumpAndSettle();
    expect(views.bannerWidths, [360, 340]);
    tester.view.physicalSize = const Size(320, 900);
    await tester.pumpAndSettle();
    expect(views.bannerWidths, [360, 340, 320]);
    expect(views.disposed, 1);
    expect(slot(), 50);
  });
}
