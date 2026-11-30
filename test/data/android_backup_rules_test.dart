import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Android Auto Backup must leave out the Supabase session, which the SDK
/// keeps in the legacy shared_preferences file, so a new phone starts
/// signed out. Settings stay in the backup.
void main() {
  const res = 'android/app/src/main/res/xml';
  const session =
      '<exclude domain="sharedpref" path="FlutterSharedPreferences.xml"/>';

  test('the manifest uses both rule files', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync();
    expect(
      manifest,
      contains('android:dataExtractionRules="@xml/data_extraction_rules"'),
    );
    expect(manifest, contains('android:fullBackupContent="@xml/backup_rules"'));
  });

  test('Android 12+ leaves the session out of cloud and transfer', () {
    final rules = File('$res/data_extraction_rules.xml').readAsStringSync();
    for (final part in ['cloud-backup', 'device-transfer']) {
      final body = RegExp(
        '<$part>(.*?)</$part>',
        dotAll: true,
      ).firstMatch(rules)![1]!;
      expect(body, contains(session), reason: part);
    }
  });

  test('Android 11 and below leave the session out', () {
    final rules = File('$res/backup_rules.xml').readAsStringSync();
    final body = RegExp(
      '<full-backup-content>(.*?)</full-backup-content>',
      dotAll: true,
    ).firstMatch(rules)![1]!;
    expect(body, contains(session));
  });
}
