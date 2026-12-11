import 'package:flutter_app_template/src/domain/ads/ad_service.dart';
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
  Future<AdView?> loadBanner() async => _next('banner', const Size(320, 50));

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
      const Size(320, 50),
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
    expect(slot(), AdBannerSlot.height, reason: 'no fill, room kept');

    ads.setRemoved(removed: true);
    await tester.pumpAndSettle();
    expect(slot(), 0);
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
}
