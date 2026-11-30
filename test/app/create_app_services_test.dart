import 'package:flutter_app_template/src/app/create_app_services.dart';
import 'package:flutter_app_template/src/core/features/feature.dart';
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
}
