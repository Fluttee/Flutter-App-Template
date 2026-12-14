import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/env/build_flags.dart';
import '../../../core/features/feature.dart';
import '../../../core/share/share_link.dart';
import '../../../domain/account/auth_service.dart';
import '../../../domain/update/update_service.dart';
import '../../app_scope.dart';
import '../../l10n.dart';
import '../../open_link.dart';
import '../../router/app_router.dart';
import '../../stream_listenable.dart';
import '../push/push_tile.dart';
import '../reminders/reminder_tile.dart';
import '../share/share_app_sheet.dart';
import 'send_feedback.dart';

/// Account, Pro, theme, language, usage data, ad privacy, links and the app's
/// version. A link row shows only when its `.env` value is set.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scope = AppScope.of(context);
    final services = scope.services;
    final settings = scope.settings;
    final env = services.env;
    final ads = services.ads;
    final purchases = services.purchases;
    final auth = services.auth;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.settingsTitle)),
      body: ListenableBuilder(
        listenable: Listenable.merge([
          settings,
          StreamListenable(ads.changes),
          StreamListenable(purchases.proChanges),
          StreamListenable(auth.userChanges),
        ]),
        builder: (context, _) => ListView(
          children: [
            if (services.features.isOn(Feature.account))
              _AccountTile(user: auth.currentUser),
            if (services.features.isOn(Feature.purchases))
              ListTile(
                leading: const Icon(Icons.workspace_premium_outlined),
                title: Text(l10n.settingsPro),
                subtitle: purchases.isPro ? Text(l10n.settingsProOn) : null,
                onTap: () => context.push(AppRoutes.pro),
              ),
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
            if (services.features.isOn(Feature.reminders)) const ReminderTile(),
            if (services.features.isOn(Feature.push)) const PushTile(),
            if (settings.usageDataAvailable)
              SwitchListTile(
                secondary: const Icon(Icons.insights_outlined),
                title: Text(l10n.settingsUsageData),
                subtitle: Text(l10n.settingsUsageDataHint),
                value: settings.shareUsageData,
                onChanged: (share) => settings.setShareUsageData(share: share),
              ),
            if (ads.privacyOptionsRequired)
              ListTile(
                leading: const Icon(Icons.shield_outlined),
                title: Text(l10n.settingsAdPrivacy),
                onTap: () => unawaited(ads.showPrivacyOptions()),
              ),
            const Divider(),
            if (services.features.isOn(Feature.feedback))
              ListTile(
                leading: const Icon(Icons.feedback_outlined),
                title: Text(l10n.settingsFeedback),
                onTap: () => unawaited(sendFeedback(context)),
              ),
            if (services.features.isOn(Feature.shareApp))
              if (sharePageOf(env.shareUrl) case final page?)
                ListTile(
                  leading: const Icon(Icons.share_outlined),
                  title: Text(l10n.settingsShare),
                  onTap: () => showShareAppSheet(context, page),
                ),
            if (services.features.isOn(Feature.review) &&
                services.review.canOpenStorePage)
              ListTile(
                leading: const Icon(Icons.star_outline),
                title: Text(l10n.settingsRate),
                onTap: () => unawaited(services.review.openStorePage()),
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
            // Not in the sample data build: it makes the store screenshots.
            if (!kReleaseMode && !sampleDataBuild)
              ListTile(
                leading: const Icon(Icons.build_outlined),
                title: Text(l10n.settingsDevTools),
                onTap: () => context.push(AppRoutes.devTools),
              ),
            if (services.features.isOn(Feature.update))
              ListTile(
                leading: const Icon(Icons.system_update_outlined),
                title: Text(l10n.settingsUpdate),
                onTap: () => _checkForUpdate(context),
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

/// Checks, then starts the update when there is one, else says why not.
Future<void> _checkForUpdate(BuildContext context) async {
  final messenger = ScaffoldMessenger.of(context);
  final l10n = context.l10n;
  final update = AppScope.read(context).services.update;
  void show(String text) => messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
  switch (await update.check()) {
    case UpdateCheck.available:
      if (await update.update() == UpdateStart.failed) {
        show(l10n.updateFailed);
      }
    case UpdateCheck.downloaded || UpdateCheck.inProgress:
      // Home offers the restart; Play shows the progress.
      break;
    case UpdateCheck.postponed:
      // Only the automatic check waits.
      break;
    case UpdateCheck.upToDate:
      show(l10n.updateLatest);
    case UpdateCheck.failed:
      show(l10n.updateCheckFailed);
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

/// Sign in, or the signed-in user's email, which opens the account.
class _AccountTile extends StatelessWidget {
  const _AccountTile({required this.user});

  final AppUser? user;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final user = this.user;
    return user == null
        ? ListTile(
            leading: const Icon(Icons.login),
            title: Text(l10n.settingsSignIn),
            onTap: () => context.push(AppRoutes.signIn),
          )
        : ListTile(
            leading: const Icon(Icons.account_circle_outlined),
            title: Text(l10n.settingsAccount),
            subtitle: user.email.isEmpty ? null : Text(user.email),
            onTap: () => context.push(AppRoutes.account),
          );
  }
}
