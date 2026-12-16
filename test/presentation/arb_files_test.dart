import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Every language has the same strings as English. gen-l10n would fall back
/// to English for a missing key without failing the build.
void main() {
  Map<String, String> read(File file) {
    final json = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
    return {
      for (final MapEntry(:key, :value) in json.entries)
        if (!key.startsWith('@')) key: value as String,
    };
  }

  final files = Directory('lib/l10n')
      .listSync()
      .whereType<File>()
      .where((f) => f.path.endsWith('.arb'))
      .toList();
  final english = read(files.singleWhere((f) => f.path.endsWith('app_en.arb')));

  for (final file in files) {
    final name = file.uri.pathSegments.last;
    final strings = read(file);

    test('$name has the same keys as English', () {
      final keys = strings.keys.toSet();
      expect(english.keys.toSet().difference(keys), isEmpty, reason: 'missing');
      expect(keys.difference(english.keys.toSet()), isEmpty, reason: 'extra');
    });

    // gen-l10n maps `=1` and `one` to the same case and keeps only one.
    test('$name has no plural with both =1 and one', () {
      final both = [
        for (final MapEntry(:key, :value) in strings.entries)
          if (value.contains(RegExp(r'=1\s*\{')) &&
              value.contains(RegExp(r'(?<![=\w])one\s*\{')))
            key,
      ];
      expect(both, isEmpty);
    });
  }
}
