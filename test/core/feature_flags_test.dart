import 'package:flutter_app_template/src/core/env/app_env.dart';
import 'package:flutter_app_template/src/core/features/feature.dart';
import 'package:flutter_app_template/src/core/features/feature_flags.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('FeatureFlags', () {
    test('on only when enabled, configured and not off remotely', () {
      const all = {Feature.feedback};
      expect(
        const FeatureFlags(
          enabled: all,
          configured: all,
        ).isOn(Feature.feedback),
        isTrue,
      );
      expect(
        const FeatureFlags(
          enabled: {},
          configured: all,
        ).stateOf(Feature.feedback),
        FeatureState.offInCode,
      );
      expect(
        const FeatureFlags(
          enabled: all,
          configured: {},
        ).stateOf(Feature.feedback),
        FeatureState.missingConfig,
      );
      expect(
        const FeatureFlags(
          enabled: all,
          configured: all,
          remoteOff: all,
        ).stateOf(Feature.feedback),
        FeatureState.offRemotely,
      );
    });

    test('off in code wins over the other reasons', () {
      expect(
        const FeatureFlags(
          enabled: {},
          configured: {},
          remoteOff: {Feature.feedback},
        ).stateOf(Feature.feedback),
        FeatureState.offInCode,
      );
    });
  });

  group('AppEnv', () {
    test('reads trimmed values and leaves missing ones empty', () {
      final env = AppEnv.fromMap({
        'FEEDBACK_URL': '  mailto:email@example.com ',
      });
      expect(env.feedbackUrl, 'mailto:email@example.com');
      expect(env.privacyUrl, isEmpty);
      expect(env.configuredFeatures, contains(Feature.feedback));
    });

    test('an empty env configures only features with no .env keys', () {
      // Ads run on Google's sample ids until the real ones are set.
      expect(AppEnv.empty.configuredFeatures, {
        Feature.usageData,
        Feature.remoteConfig,
        Feature.ads,
        Feature.account,
        Feature.review,
        Feature.update,
        Feature.reminders,
        Feature.push,
        Feature.shortcuts,
        Feature.appLinks,
        Feature.inAppMessages,
        Feature.connectionBar,
        Feature.onboarding,
      });
    });

    test('reads the Supabase keys and the iOS Google client id', () {
      final env = AppEnv.fromMap(const {
        'SUPABASE_URL': 'https://x.supabase.co',
        'SUPABASE_PUBLISHABLE_KEY': 'sb_publishable_x',
        'GOOGLE_IOS_REVERSED_CLIENT_ID': 'com.googleusercontent.apps.123-abc',
      });
      expect(env.hasSupabase, isTrue);
      expect(env.googleIosClientId, '123-abc.apps.googleusercontent.com');
      expect(AppEnv.empty.hasSupabase, isFalse);
      expect(AppEnv.empty.googleIosClientId, isEmpty);
      expect(
        AppEnv.fromMap(const {
          'GOOGLE_IOS_REVERSED_CLIENT_ID': '123.apps.googleusercontent.com',
        }).googleIosClientId,
        isEmpty,
      );
    });

    test('reads the AdMob and RevenueCat keys', () {
      final env = AppEnv.fromMap(const {
        'ADMOB_IOS_APP_ID': ' ca-app-pub-1234567890123456~1234567890 ',
        'REVENUECAT_IOS_KEY': 'appl_x',
        'REVENUECAT_ENTITLEMENT': '',
      });
      expect(env.configuredFeatures, isNot(contains(Feature.purchases)));
      final withLinks = AppEnv.fromMap(const {
        'REVENUECAT_IOS_KEY': 'appl_x',
        'PRIVACY_URL': 'https://example.com/privacy',
        'TERMS_URL': 'https://example.com/terms',
      });
      expect(withLinks.configuredFeatures, contains(Feature.purchases));
      expect(
        env.adMobValue('ADMOB_IOS_APP_ID'),
        'ca-app-pub-1234567890123456~1234567890',
      );
      expect(env.adMobValue('ADMOB_IOS_BANNER_ID'), isEmpty);
      expect(env.proEntitlement, 'pro');
    });
  });
}
