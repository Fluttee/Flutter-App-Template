import 'dart:convert';

/// Where a banner or a native ad shows, with its name in `ads_config`.
/// Each app lists its own places: one per screen with an ad slot.
enum AdSpot {
  /// Under Home.
  home('home');

  const AdSpot(this.key);

  final String key;
}

/// Which ads show where: the JSON `ads_config` of Remote Config.
///
/// ```json
/// {
///   "global_enabled": true,
///   "banner": {"enabled": true, "placements": {"home": true}},
///   "native": {"enabled": true, "placements": {"home": true}},
///   "interstitial": {"enabled": true}
/// }
/// ```
///
/// A field that is missing, or not a bool, is on, and so is all of a text
/// that is not a JSON object.
class AdsConfig {
  const AdsConfig._(this._values);

  factory AdsConfig.parse(String? text) {
    if (text == null) {
      return const AdsConfig._({});
    }
    try {
      return AdsConfig._(_map(jsonDecode(text)));
    } on FormatException {
      return const AdsConfig._({});
    }
  }

  /// Its key in Remote Config.
  static const key = 'ads_config';

  final Map<String, Object?> _values;

  /// Ads of any kind, rewarded ones too.
  bool get enabled => _isOn(_values, 'global_enabled');

  bool banner(AdSpot placement) => _shows('banner', placement);

  bool native(AdSpot placement) => _shows('native', placement);

  /// The full-screen ad between two screens.
  bool get interstitial =>
      enabled && _isOn(_map(_values['interstitial']), 'enabled');

  bool _shows(String format, AdSpot placement) {
    final group = _map(_values[format]);
    return enabled &&
        _isOn(group, 'enabled') &&
        _isOn(_map(group['placements']), placement.key);
  }

  static bool _isOn(Map<String, Object?> map, String key) => map[key] != false;

  static Map<String, Object?> _map(Object? value) =>
      value is Map<String, Object?> ? value : const {};
}
