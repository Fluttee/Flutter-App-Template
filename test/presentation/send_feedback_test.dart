import 'package:flutter_app_template/src/core/env/app_env.dart';
import 'package:flutter_app_template/src/domain/feedback/device_info_reader.dart';
import 'package:flutter_app_template/src/domain/remote/remote_values.dart';
import 'package:flutter_app_template/src/presentation/features/settings/send_feedback.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/test_app.dart';

void main() {
  const device = MemoryDeviceInfo(
    DeviceInfo(os: 'Android 16 (SDK 36)', model: 'Google Pixel 9'),
  );

  test('a mail carries the app version, OS and device', () async {
    final link = await feedbackLinkFor(
      testServices(
        env: const AppEnv(feedbackUrl: 'mailto:email@example.com'),
        appVersion: '1.2.0 (12)',
        deviceInfo: device,
      ),
    );
    expect(
      Uri.decodeComponent(link.split('body=').last),
      '\n\n---\nApp: 1.2.0 (12)\nOS: Android 16 (SDK 36)\n'
      'Device: Google Pixel 9',
    );
  });

  test('a form gets them in its field', () async {
    final link = await feedbackLinkFor(
      testServices(
        env: const AppEnv(
          feedbackUrl: 'https://docs.google.com/forms/d/e/x/viewform',
          feedbackDetailsField: 'entry.42',
        ),
        appVersion: '1.2.0 (12)',
        deviceInfo: device,
      ),
    );
    expect(
      Uri.parse(link).queryParameters['entry.42'],
      startsWith('App: 1.2.0 (12)\nOS: Android'),
    );
  });

  test('Remote Config changes the address of a mail', () async {
    final link = await feedbackLinkFor(
      testServices(
        env: const AppEnv(
          feedbackUrl: 'mailto:email@example.com?subject=Feedback',
        ),
        remoteValues: const MemoryRemoteValues({
          'feedback_email': 'new@example.com',
        }),
        deviceInfo: device,
      ),
    );
    expect(link, startsWith('mailto:new@example.com?subject=Feedback&body='));
  });
}
