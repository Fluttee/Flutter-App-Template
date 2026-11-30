import 'feature.dart';

/// Whether a [Feature] runs, and why not, for Dev tools.
enum FeatureState {
  on,

  /// Left out of `appFeatures`.
  offInCode,

  /// A `.env` value it needs is empty, Firebase did not start, or the
  /// platform has no SDK for it.
  missingConfig,

  /// Switched off by Remote Config.
  offRemotely,
}

/// Which features run: each one must be in [enabled] (`appFeatures`), have
/// its config ([configured]: `.env`, Firebase, the platform), and not be switched off remotely
/// ([remoteOff]). Remote Config can only switch a feature off.
class FeatureFlags {
  const FeatureFlags({
    required this.enabled,
    required this.configured,
    this.remoteOff = const {},
  });

  final Set<Feature> enabled;
  final Set<Feature> configured;
  final Set<Feature> remoteOff;

  FeatureState stateOf(Feature feature) {
    if (!enabled.contains(feature)) {
      return FeatureState.offInCode;
    }
    if (!configured.contains(feature)) {
      return FeatureState.missingConfig;
    }
    if (remoteOff.contains(feature)) {
      return FeatureState.offRemotely;
    }
    return FeatureState.on;
  }

  bool isOn(Feature feature) => stateOf(feature) == FeatureState.on;
}
