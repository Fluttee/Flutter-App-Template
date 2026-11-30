import 'package:material_ui/material_ui.dart';

import '../../l10n/generated/app_localizations.dart';

export '../../l10n/generated/app_localizations.dart';

/// A language the UI is translated into, named in itself.
typedef AppLanguage = ({String code, String name});

/// The UI's languages, in the order Settings lists them. English is the
/// fallback for any other language. Add one: an `app_<code>.arb` file and a
/// row here.
const appLanguages = <AppLanguage>[
  (code: 'en', name: 'English'),
  (code: 'vi', name: 'Tiếng Việt'),
];

const _fallback = Locale('en');

/// The app's strings, then material_ui's Material and Cupertino ones. The
/// generated list only has the SDK's, which material_ui's widgets do not
/// read.
const appLocalizationsDelegates = <LocalizationsDelegate<dynamic>>[
  ...AppLocalizations.localizationsDelegates,
  ...GlobalMaterialLocalizations.delegates,
];

/// The UI's locale for the system's [preferred] languages, best first: the
/// first one translated, by its language alone (`pt_PT` gets `pt`), or
/// English.
Locale resolveLocale(Iterable<Locale>? preferred) {
  for (final locale in preferred ?? const <Locale>[]) {
    for (final language in appLanguages) {
      if (language.code == locale.languageCode) {
        return Locale(language.code);
      }
    }
  }
  return _fallback;
}

/// The locale for a saved language [code], null to follow the system.
Locale? localeOfCode(String? code) {
  for (final language in appLanguages) {
    if (language.code == code) {
      return Locale(language.code);
    }
  }
  return null;
}

extension AppLocalizationsContext on BuildContext {
  /// The UI's strings in the app's language. English where no app above
  /// gives them, as in a test that pumps a bare widget.
  AppLocalizations get l10n =>
      Localizations.of<AppLocalizations>(this, AppLocalizations) ??
      lookupAppLocalizations(_fallback);
}
