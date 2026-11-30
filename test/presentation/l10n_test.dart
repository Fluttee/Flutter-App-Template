import 'package:flutter_app_template/src/presentation/l10n.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('every app language has translations', () {
    for (final language in appLanguages) {
      expect(
        AppLocalizations.supportedLocales,
        contains(Locale(language.code)),
      );
    }
  });

  test('resolves by language, falls back to English', () {
    expect(resolveLocale(const [Locale('vi', 'VN')]), const Locale('vi'));
    expect(
      resolveLocale(const [Locale('ja'), Locale('vi')]),
      const Locale('vi'),
    );
    expect(resolveLocale(const [Locale('ja')]), const Locale('en'));
    expect(resolveLocale(null), const Locale('en'));
  });

  test('a saved code gives its locale, an unknown one follows the system', () {
    expect(localeOfCode('vi'), const Locale('vi'));
    expect(localeOfCode('xx'), isNull);
    expect(localeOfCode(null), isNull);
  });
}
