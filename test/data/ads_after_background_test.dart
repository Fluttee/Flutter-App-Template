import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_app_template/src/core/ads/ad_mob_ids.dart';
import 'package:flutter_app_template/src/data/ads/google_ads.dart';
import 'package:flutter_test/flutter_test.dart';
// The plugin channel codecs are not exported; the test needs them to fake
// the Mobile Ads SDK and UMP.
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:google_mobile_ads/src/ad_instance_manager.dart';
import 'package:google_mobile_ads/src/ump/user_messaging_codec.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final umpChannel = MethodChannel(
    'plugins.flutter.io/google_mobile_ads/ump',
    StandardMethodCodec(UserMessagingCodec()),
  );
  final adsChannel = MethodChannel(
    'plugins.flutter.io/google_mobile_ads',
    StandardMethodCodec(AdMessageCodec()),
  );
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  /// The ids of the ads asked for, by kind.
  late List<int> interstitials;
  late List<int> rewarded;
  late List<int> disposed;

  /// False: a request stays without an answer.
  late bool answers;
  late GoogleAds ads;
  late DateTime now;

  setUp(() {
    interstitials = [];
    rewarded = [];
    disposed = [];
    answers = true;
    now = DateTime(2027);
    Future<void> load(int adId) async {
      if (!answers) {
        return;
      }
      await messenger.handlePlatformMessage(
        adsChannel.name,
        adsChannel.codec.encodeMethodCall(
          MethodCall('onAdEvent', {'adId': adId, 'eventName': 'onAdLoaded'}),
        ),
        (_) {},
      );
    }

    messenger
      ..setMockMethodCallHandler(umpChannel, (call) async {
        return switch (call.method) {
          'ConsentInformation#canRequestAds' => true,
          // Not required.
          'ConsentInformation#getPrivacyOptionsRequirementStatus' => 0,
          _ => null,
        };
      })
      ..setMockMethodCallHandler(adsChannel, (call) async {
        final arguments = call.arguments;
        switch (call.method) {
          case 'MobileAds#initialize':
            return InitializationStatus({});
          case 'loadInterstitialAd':
            final adId = (arguments as Map)['adId'] as int;
            interstitials.add(adId);
            scheduleMicrotask(() => unawaited(load(adId)));
          case 'loadRewardedAd':
            final adId = (arguments as Map)['adId'] as int;
            rewarded.add(adId);
            scheduleMicrotask(() => unawaited(load(adId)));
          case 'disposeAd':
            disposed.add((arguments as Map)['adId'] as int);
        }
        return null;
      });
  });

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    messenger
      ..setMockMethodCallHandler(umpChannel, null)
      ..setMockMethodCallHandler(adsChannel, null);
  });

  void go(List<AppLifecycleState> states) => states.forEach(
    TestWidgetsFlutterBinding.instance.handleAppLifecycleStateChanged,
  );

  const short = Duration(seconds: 29);
  const long = Duration(seconds: 30);

  Future<void> run(Future<void> Function() body) =>
      withClock(Clock(() => now), body);

  Future<void> start() async {
    ads = GoogleAds(
      ids: AdMobIds.androidSamples,
      interstitialGap: const Duration(minutes: 3),
    );
    addTearDown(ads.dispose);
    await ads.start();
    await pumpEventQueue();
  }

  Future<void> leave(Duration away) async {
    go([
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]);
    now = now.add(away);
    go([
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]);
    await pumpEventQueue();
  }

  test(
    'a long break replaces the loaded ads',
    () => run(() async {
      await start();
      final old = [...interstitials, ...rewarded];
      expect(old, hasLength(2));
      await leave(long);
      expect(disposed, unorderedEquals(old));
      expect(interstitials, hasLength(2));
      expect(rewarded, hasLength(2));
    }),
  );

  test(
    'a short break keeps them',
    () => run(() async {
      await start();
      await leave(short);
      expect(disposed, isEmpty);
      expect(interstitials, hasLength(1));
      expect(rewarded, hasLength(1));
    }),
  );

  test(
    'covered but not in the background keeps them',
    () => run(() async {
      await start();
      go([AppLifecycleState.inactive]);
      now = now.add(long);
      go([AppLifecycleState.resumed]);
      await pumpEventQueue();
      expect(disposed, isEmpty);
      expect(interstitials, hasLength(1));
    }),
  );

  test(
    'iOS keeps them',
    () => run(() async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      await start();
      await leave(long);
      expect(disposed, isEmpty);
      expect(interstitials, hasLength(1));
    }),
  );

  test(
    'a load under way is not asked for twice',
    () => run(() async {
      answers = false;
      await start();
      await leave(long);
      expect(disposed, isEmpty);
      expect(interstitials, hasLength(1));
      expect(rewarded, hasLength(1));
    }),
  );

  test(
    'the ad on screen is left alone',
    () => run(() async {
      await start();
      unawaited(ads.showInterstitial());
      await pumpEventQueue();
      await leave(long);
      expect(disposed, isNot(contains(interstitials.first)));
    }),
  );

  test(
    'an interstitial too old to show is replaced when asked for',
    () => run(() async {
      await start();
      now = now.add(const Duration(minutes: 54));
      await leave(short);
      expect(interstitials, hasLength(1));

      now = now.add(const Duration(minutes: 1));
      expect(await ads.showInterstitial(), isFalse);
      await pumpEventQueue();
      expect(disposed, contains(interstitials.first));
      expect(interstitials, hasLength(2));
      expect(await ads.showInterstitial(), isTrue);
    }),
  );

  test(
    'and when the app is back, on iOS too',
    () => run(() async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      await start();
      await leave(const Duration(minutes: 55));
      expect(disposed, contains(interstitials.first));
      expect(interstitials, hasLength(2));
    }),
  );
}
