import 'package:flutter_app_template/src/app/create_app_services.dart';
import 'package:flutter_app_template/src/core/env/app_env.dart';
import 'package:flutter_app_template/src/core/features/feature.dart';
import 'package:flutter_app_template/src/domain/ads/ad_service.dart';
import 'package:flutter_app_template/src/domain/purchases/purchase_service.dart';
import 'package:flutter_app_template/src/domain/remote/remote_values.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Remote Config switches off only features that allow it', () {
    final off = remoteOffFeatures(
      const MemoryRemoteValues({
        'off_feedback': true,
        'off_usageData': false,
        'off_remoteConfig': true,
      }),
    );
    expect(off, {Feature.feedback});
  });

  test('no fetched values switch nothing off', () {
    expect(remoteOffFeatures(const NoRemoteValues()), isEmpty);
  });

  group('configuredFeatures', () {
    final env = AppEnv.fromMap(const {
      'FEEDBACK_URL': 'mailto:email@example.com',
      'PRIVACY_URL': 'https://example.com/privacy',
      'TERMS_URL': 'https://example.com/terms',
      'REVENUECAT_IOS_KEY': 'appl_x',
    });

    test('mobile only features are off on web and desktop', () {
      expect(
        configuredFeatures(
          env,
          firebase: false,
          mobile: false,
          revenueCatKey: '',
        ),
        {Feature.feedback},
      );
    });

    test('purchases need the platform key, Firebase ones need it', () {
      expect(
        configuredFeatures(
          env,
          firebase: false,
          mobile: true,
          revenueCatKey: '',
        ),
        {Feature.feedback, Feature.ads},
      );
      expect(
        configuredFeatures(
          env,
          firebase: true,
          mobile: true,
          revenueCatKey: 'appl_x',
        ),
        Feature.values.toSet(),
      );
    });
  });

  group('revenueCatKeyOf', () {
    final env = AppEnv.fromMap(const {
      'REVENUECAT_ANDROID_KEY': 'goog_a',
      'REVENUECAT_IOS_KEY': 'test_i',
    });

    test('picks the platform key', () {
      expect(
        revenueCatKeyOf(env, ios: false, android: true, release: true),
        'goog_a',
      );
      expect(
        revenueCatKeyOf(env, ios: false, android: false, release: false),
        isEmpty,
      );
    });

    test('a Test Store key is for debug builds only', () {
      expect(
        revenueCatKeyOf(env, ios: true, android: false, release: false),
        'test_i',
      );
      expect(
        revenueCatKeyOf(env, ios: true, android: false, release: true),
        isEmpty,
      );
    });
  });

  test('ads start when Pro ends after a start Pro skipped', () async {
    final ads = MemoryAds()..setRemoved(removed: true);
    await ads.start();
    expect(ads.status, AdStatus.off);
    ads.setRemoved(removed: false);
    await Future<void>.delayed(Duration.zero);
    expect(ads.status, AdStatus.ready);
  });

  test('the ads go while Pro and come back after', () async {
    final ads = MemoryAds();
    final purchases = MemoryPurchases(isPro: true, restorable: true);
    removeAdsWhilePro(ads, purchases);
    expect(ads.removed, isTrue);

    final other = MemoryAds();
    final buyer = MemoryPurchases();
    removeAdsWhilePro(other, buyer);
    expect(other.removed, isFalse);
    await buyer.buy(buyer.plans.first);
    await Future<void>.delayed(Duration.zero);
    expect(other.removed, isTrue);
  });
}
