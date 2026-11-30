import 'package:flutter/foundation.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/features/feature.dart';
import '../../app_scope.dart';
import '../../l10n.dart';
import '../../open_link.dart';
import '../../router/app_router.dart';

/// Theme, language, usage data, links and the app's version. A link row
/// shows only when its `.env` value is set.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scope = AppScope.of(context);
    final services = scope.services;
    final settings = scope.settings;
    final env = services.env;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.settingsTitle)),
      body: ListenableBuilder(
        listenable: settings,
        builder: (context, _) => ListView(
          children: [
            ListTile(
              leading: const Icon(Icons.brightness_6_outlined),
              title: Text(l10n.settingsTheme),
              subtitle: Text(_themeName(l10n, settings.themeMode)),
              onTap: () async {
                final picked = await _pick(
                  context,
                  title: l10n.settingsTheme,
                  current: settings.themeMode,
                  options: {
                    for (final mode in ThemeMode.values)
                      mode: _themeName(l10n, mode),
                  },
                );
                if (picked != null) {
                  await settings.setThemeMode(picked.value);
                }
              },
            ),
            ListTile(
              leading: const Icon(Icons.language),
              title: Text(l10n.settingsLanguage),
              subtitle: Text(_languageName(l10n, settings.locale)),
              onTap: () async {
                final picked = await _pick<Locale?>(
                  context,
                  title: l10n.settingsLanguage,
                  current: settings.locale,
                  options: {
                    null: l10n.languageSystem,
                    for (final language in appLanguages)
                      Locale(language.code): language.name,
                  },
                );
                if (picked != null) {
                  await settings.setLocale(picked.value);
                }
              },
            ),
            if (settings.usageDataAvailable)
              SwitchListTile(
                secondary: const Icon(Icons.insights_outlined),
                title: Text(l10n.settingsUsageData),
                subtitle: Text(l10n.settingsUsageDataHint),
                value: settings.shareUsageData,
                onChanged: (share) => settings.setShareUsageData(share: share),
              ),
            const Divider(),
            if (services.features.isOn(Feature.feedback))
              ListTile(
                leading: const Icon(Icons.feedback_outlined),
                title: Text(l10n.settingsFeedback),
                onTap: () => openLink(context, env.feedbackUrl),
              ),
            if (env.privacyUrl.isNotEmpty)
              ListTile(
                leading: const Icon(Icons.privacy_tip_outlined),
                title: Text(l10n.settingsPrivacy),
                onTap: () => openLink(context, env.privacyUrl),
              ),
            if (env.termsUrl.isNotEmpty)
              ListTile(
                leading: const Icon(Icons.description_outlined),
                title: Text(l10n.settingsTerms),
                onTap: () => openLink(context, env.termsUrl),
              ),
            if (!kReleaseMode)
              ListTile(
                leading: const Icon(Icons.build_outlined),
                title: Text(l10n.settingsDevTools),
                onTap: () => context.push(AppRoutes.devTools),
              ),
            if (services.appVersion.isNotEmpty)
              ListTile(
                leading: const Icon(Icons.info_outline),
                title: Text(l10n.settingsVersion),
                subtitle: Text(services.appVersion),
              ),
          ],
        ),
      ),
    );
  }
}

String _themeName(AppLocalizations l10n, ThemeMode mode) => switch (mode) {
  ThemeMode.system => l10n.themeSystem,
  ThemeMode.light => l10n.themeLight,
  ThemeMode.dark => l10n.themeDark,
};

String _languageName(AppLocalizations l10n, Locale? locale) {
  for (final language in appLanguages) {
    if (language.code == locale?.languageCode) {
      return language.name;
    }
  }
  return l10n.languageSystem;
}

/// A dialog listing [options], the [current] one checked. Null when it is
/// closed without a pick; a record, since a picked value may be null.
Future<({T value})?> _pick<T>(
  BuildContext context, {
  required String title,
  required T current,
  required Map<T, String> options,
}) => showDialog<({T value})>(
  context: context,
  builder: (context) => SimpleDialog(
    title: Text(title),
    children: [
      for (final MapEntry(:key, :value) in options.entries)
        ListTile(
          title: Text(value),
          trailing: key == current ? const Icon(Icons.check) : null,
          onTap: () => Navigator.pop(context, (value: key)),
        ),
    ],
  ),
);
