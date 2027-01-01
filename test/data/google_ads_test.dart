import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_app_template/src/core/ads/ad_mob_ids.dart';
import 'package:flutter_app_template/src/data/ads/google_ads.dart';
import 'package:flutter_app_template/src/domain/ads/ad_service.dart';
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

  late bool allowed;
  late List<int> loaded;
  late List<int> disposed;
  Completer<void>? initialize;

  setUp(() {
    allowed = true;
    loaded = [];
    disposed = [];
    initialize = null;
    messenger
      ..setMockMethodCallHandler(umpChannel, (call) async {
        return switch (call.method) {
          'ConsentInformation#canRequestAds' => allowed,
          // Required.
          'ConsentInformation#getPrivacyOptionsRequirementStatus' => 1,
          _ => null,
        };
      })
      ..setMockMethodCallHandler(adsChannel, (call) async {
        final arguments = call.arguments;
        switch (call.method) {
          case 'MobileAds#initialize':
            await initialize?.future;
            return InitializationStatus({});
          case 'loadRewardedAd':
            final adId = (arguments as Map)['adId'] as int;
            loaded.add(adId);
            scheduleMicrotask(
              () => unawaited(
                messenger.handlePlatformMessage(
                  adsChannel.name,
                  adsChannel.codec.encodeMethodCall(
                    MethodCall('onAdEvent', {
                      'adId': adId,
                      'eventName': 'onAdLoaded',
                    }),
                  ),
                  (_) {},
                ),
              ),
            );
          case 'disposeAd':
            disposed.add((arguments as Map)['adId'] as int);
        }
        return null;
      });
  });

  tearDown(() {
    messenger
      ..setMockMethodCallHandler(umpChannel, null)
      ..setMockMethodCallHandler(adsChannel, null);
  });

  GoogleAds create() => GoogleAds(
    ids: AdMobIds.androidSamples,
    interstitialGap: const Duration(minutes: 3),
  );

  test('consent withdrawn drops the rewarded ad kept ready', () async {
    final ads = create();
    addTearDown(ads.dispose);
    await ads.start();
    await pumpEventQueue();
    expect(ads.status, AdStatus.ready);
    expect(loaded, hasLength(1));

    allowed = false;
    await ads.showPrivacyOptions();
    await pumpEventQueue();

    expect(ads.status, AdStatus.unavailable);
    expect(disposed, contains(loaded.single));
    expect(await ads.showRewarded(), RewardResult.unavailable);
    expect(loaded, hasLength(1));
  });

  test('disposed while starting, it asks for no ad', () async {
    initialize = Completer();
    final ads = create();
    final started = ads.start();
    await pumpEventQueue();
    ads.dispose();
    initialize!.complete();
    await started;
    await pumpEventQueue();

    expect(loaded, isEmpty);
  });
}
