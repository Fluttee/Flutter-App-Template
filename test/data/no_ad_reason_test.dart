import 'package:flutter_app_template/src/data/ads/google_ads.dart';
import 'package:flutter_app_template/src/domain/ads/ad_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final (code, android, ios) in [
    (1, NoAdReason.error, NoAdReason.noFill),
    (2, NoAdReason.offline, NoAdReason.offline),
    (3, NoAdReason.noFill, NoAdReason.error),
    (5, NoAdReason.error, NoAdReason.timeout),
    (9, NoAdReason.noFill, NoAdReason.error),
    (0, NoAdReason.error, NoAdReason.error),
  ]) {
    test('load error $code on each SDK', () {
      expect(noAdReasonOf(code, ios: false), android);
      expect(noAdReasonOf(code, ios: true), ios);
    });
  }
}
