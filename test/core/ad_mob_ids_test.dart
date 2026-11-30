import 'package:flutter_app_template/src/core/ads/ad_mob_ids.dart';
import 'package:flutter_test/flutter_test.dart';

const _appId = 'ca-app-pub-1234567890123456~1234567890';
const _banner = 'ca-app-pub-1234567890123456/1111111111';

void main() {
  String Function(String) envOf(Map<String, String> values) =>
      (key) => values[key] ?? '';

  test('debug and profile builds always use the samples', () {
    final ids = AdMobIds.forPlatform(
      ios: false,
      release: false,
      env: envOf({
        'ADMOB_ANDROID_APP_ID': _appId,
        'ADMOB_ANDROID_BANNER_ID': _banner,
      }),
    );
    expect(ids, same(AdMobIds.androidSamples));
  });

  test('a release build uses the real ids, a sample for each missing', () {
    final ids = AdMobIds.forPlatform(
      ios: true,
      release: true,
      env: envOf({
        'ADMOB_IOS_APP_ID': ' $_appId ',
        'ADMOB_IOS_BANNER_ID': _banner,
        'ADMOB_IOS_REWARDED_ID': 'not an id',
      }),
    );
    expect(ids.appId, _appId);
    expect(ids.banner, _banner);
    expect(ids.interstitial, AdMobIds.iosSamples.interstitial);
    expect(ids.rewarded, AdMobIds.iosSamples.rewarded);
    expect(ids.native, AdMobIds.iosSamples.native);
  });

  test('real units need the real app id of the platform', () {
    final ids = AdMobIds.forPlatform(
      ios: false,
      release: true,
      env: envOf({
        'ADMOB_IOS_APP_ID': _appId,
        'ADMOB_ANDROID_BANNER_ID': _banner,
      }),
    );
    expect(ids, same(AdMobIds.androidSamples));
  });

  test("Google's sample app id is not a real one", () {
    final ids = AdMobIds.forPlatform(
      ios: false,
      release: true,
      env: envOf({
        'ADMOB_ANDROID_APP_ID': AdMobIds.androidSamples.appId,
        'ADMOB_ANDROID_BANNER_ID': _banner,
      }),
    );
    expect(ids, same(AdMobIds.androidSamples));
    expect(AdMobIds.isAppId(AdMobIds.androidSamples.appId), isTrue);
    expect(AdMobIds.isAppId(_banner), isFalse);
  });
}
