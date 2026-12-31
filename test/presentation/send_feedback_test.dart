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

  group('Remote Config', () {
    Future<String> linkWith(Map<String, Object> remote) => feedbackLinkFor(
      testServices(
        env: const AppEnv(
          feedbackUrl: 'https://example.com/form',
          feedbackDetailsField: 'entry.1',
        ),
        remoteValues: MemoryRemoteValues(remote),
        deviceInfo: device,
      ),
    );

    test('replaces the link with a mail', () async {
      expect(
        await linkWith({'feedback_url': 'mailto:new@example.com?subject=Hi'}),
        startsWith('mailto:new@example.com?subject=Hi&body='),
      );
    });

    test('replaces the link with a form and its own field', () async {
      const form = 'https://example.com/new';
      expect(await linkWith({'feedback_url': form}), form);
      final link = await linkWith({
        'feedback_url': form,
        'feedback_details_field': 'entry.2',
      });
      expect(Uri.parse(link).queryParameters.keys, ['entry.2']);
    });

    test('a bad link keeps the one in .env and its field', () async {
      final link = await linkWith({
        'feedback_url': 'new@example.com',
        'feedback_details_field': 'entry.2',
      });
      expect(link, startsWith('https://example.com/form?entry.1='));
    });
  });
}
