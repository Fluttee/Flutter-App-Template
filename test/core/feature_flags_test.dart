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
      expect(AppEnv.empty.configuredFeatures, {
        Feature.usageData,
        Feature.remoteConfig,
      });
    });
  });
}
