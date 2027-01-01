import 'package:flutter_app_template/src/app/create_app_services.dart';
import 'package:flutter_app_template/src/core/features/feature.dart';
import 'package:flutter_app_template/src/domain/ads/ads_config.dart';
import 'package:flutter_app_template/src/domain/remote/remote_values.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  void allOn(String? text) {
    final config = AdsConfig.parse(text);
    expect(config.enabled, isTrue, reason: text);
    expect(config.interstitial, isTrue, reason: text);
    for (final placement in AdSpot.values) {
      expect(config.banner(placement), isTrue, reason: text);
      expect(config.native(placement), isTrue, reason: text);
    }
  }

  test('all on when not set, or not readable', () {
    [
      null,
      '',
      '{not-json',
      '[]',
      'null',
      '{}',
      '{"native": true}',
      '{"global_enabled": "false"}',
      '{"native": {"placements": [], "enabled": 0}}',
      '{"native": {"placements": {"elsewhere": false}}}',
    ].forEach(allOn);
  });

  test('one placement, one kind, or all of them', () {
    final one = AdsConfig.parse('{"native": {"placements": {"home": false}}}');
    expect(one.native(AdSpot.home), isFalse);
    expect(one.banner(AdSpot.home), isTrue);

    final kind = AdsConfig.parse(
      '{"banner": {"enabled": false, "placements": {"home": true}}}',
    );
    expect(kind.banner(AdSpot.home), isFalse);
    expect(kind.native(AdSpot.home), isTrue);

    final fullScreen = AdsConfig.parse('{"interstitial": {"enabled": false}}');
    expect(fullScreen.interstitial, isFalse);
    expect(fullScreen.banner(AdSpot.home), isTrue);

    final all = AdsConfig.parse('{"global_enabled": false}');
    expect(all.enabled, isFalse);
    expect(all.native(AdSpot.home), isFalse);
    expect(all.interstitial, isFalse);
  });

  test('global_enabled false switches the ads feature off', () {
    Set<Feature> off(String config) =>
        remoteOffFeatures(MemoryRemoteValues({AdsConfig.key: config}));
    expect(off('{"global_enabled": false}'), {Feature.ads});
    expect(off('{"native": {"enabled": false}}'), isEmpty);
  });
}
