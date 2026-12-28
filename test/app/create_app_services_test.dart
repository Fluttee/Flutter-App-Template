import 'package:flutter_app_template/src/app/create_app_services.dart';
import 'package:flutter_app_template/src/core/env/app_env.dart';
import 'package:flutter_app_template/src/core/features/feature.dart';
import 'package:flutter_app_template/src/domain/account/auth_service.dart';
import 'package:flutter_app_template/src/domain/ads/ad_service.dart';
import 'package:flutter_app_template/src/domain/purchases/purchase_service.dart';
import 'package:flutter_app_template/src/domain/remote/remote_values.dart';
import 'package:flutter_app_template/src/domain/usage/analytics.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Remote Config switches off only features that allow it', () {
    final off = remoteOffFeatures(
      const MemoryRemoteValues({
        'off_feedback': true,
        'off_usageData': false,
        'off_remoteConfig': true,
        'off_purchases': true,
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
      'SHARE_URL': 'https://example.com/app',
      'APP_LINK_HOST': 'example.com',
    });

    test('mobile only features are off on web and desktop', () {
      expect(
        configuredFeatures(
          env,
          firebase: false,
          mobile: false,
          revenueCatKey: '',
          accounts: false,
        ),
        {
          Feature.feedback,
          Feature.shareApp,
          Feature.connectionBar,
          Feature.onboarding,
        },
      );
    });

    test('purchases need the platform key, Firebase ones need it', () {
      expect(
        configuredFeatures(
          env,
          firebase: false,
          mobile: true,
          revenueCatKey: '',
          accounts: false,
        ),
        {
          Feature.feedback,
          Feature.ads,
          Feature.shareApp,
          Feature.review,
          Feature.update,
          Feature.reminders,
          Feature.shortcuts,
          Feature.appLinks,
          Feature.connectionBar,
          Feature.onboarding,
        },
      );
      expect(
        configuredFeatures(
          env,
          firebase: true,
          mobile: true,
          revenueCatKey: 'appl_x',
          accounts: true,
        ),
        Feature.values.toSet(),
      );
    });
  });

  group('signInMethodsOf', () {
    final google = AppEnv.fromMap(const {
      'GOOGLE_WEB_CLIENT_ID': 'web.apps.googleusercontent.com',
      'GOOGLE_IOS_REVERSED_CLIENT_ID': 'com.googleusercontent.apps.ios',
    });
    final webOnly = AppEnv.fromMap(const {
      'GOOGLE_WEB_CLIENT_ID': 'web.apps.googleusercontent.com',
    });

    List<SignInMethod> methods(
      AppEnv env, {
      bool ios = false,
      bool android = false,
      bool memory = false,
    }) => signInMethodsOf(env, ios: ios, android: android, memory: memory);

    test('Apple on iOS only, Google with its client ids', () {
      expect(methods(google, ios: true), SignInMethod.values);
      expect(methods(google, android: true), [
        SignInMethod.google,
        SignInMethod.emailCode,
      ]);
      expect(methods(webOnly, ios: true), [
        SignInMethod.apple,
        SignInMethod.emailCode,
      ]);
      expect(methods(AppEnv.empty, android: true), [SignInMethod.emailCode]);
    });

    test('memory accounts show Google on mobile, not on web', () {
      expect(methods(AppEnv.empty, android: true, memory: true), [
        SignInMethod.google,
        SignInMethod.emailCode,
      ]);
      expect(methods(google, memory: true), [SignInMethod.emailCode]);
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

  test('removed ads keep rewarded ads: the reward needs the ad', () async {
    final ads = MemoryAds()..setRemoved(removed: true);
    await ads.start();
    expect(ads.status, AdStatus.ready);
    expect(await ads.showInterstitial(), isFalse);
    expect(await ads.showRewarded(), RewardResult.earned);
    expect(ads.rewarded, 1);

    ads.nextReward = RewardResult.notEarned;
    expect(await ads.showRewarded(), RewardResult.notEarned);
  });

  test('analytics knows who has Pro, after a purchase too', () async {
    final analytics = MemoryAnalytics();
    final purchases = MemoryPurchases();
    countPro(analytics, purchases);
    expect(analytics.pro, isFalse);
    await purchases.buy(purchases.plans.first);
    await Future<void>.delayed(Duration.zero);
    expect(analytics.pro, isTrue);
  });

  test('the store gets the analytics id, and nothing without one', () async {
    final analytics = MemoryAnalytics();
    final purchases = MemoryPurchases();
    await linkPurchasesToAnalytics(analytics, purchases);
    expect(purchases.analyticsId, isNull);

    analytics.instanceId = 'instance-1';
    await linkPurchasesToAnalytics(analytics, purchases);
    expect(purchases.analyticsId, 'instance-1');
  });

  test(
    'the store gets the email of the account, kept after sign-out',
    () async {
      final signedIn = MemoryPurchases();
      nameBuyer(
        MemoryAuth(
          user: const AppUser(id: '1', email: 'email@example.com'),
        ),
        signedIn,
      );
      expect(signedIn.email, 'email@example.com');

      final auth = MemoryAuth();
      final purchases = MemoryPurchases();
      nameBuyer(auth, purchases);
      expect(purchases.email, isNull);

      await auth.signInWithGoogle();
      await pumpEventQueue();
      expect(purchases.email, 'email@example.com');

      await auth.signOut();
      await pumpEventQueue();
      expect(purchases.email, 'email@example.com');
    },
  );

  test('an account without an email tells the store nothing', () {
    final purchases = MemoryPurchases();
    nameBuyer(MemoryAuth(user: const AppUser(id: '1')), purchases);
    expect(purchases.email, isNull);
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
