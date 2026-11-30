import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n.dart';
import '../theme/app_theme.dart';

/// Shown instead of the app when it could not start (a config, a backend
/// or a database that did not open), with Try again. Without it the screen
/// stays blank.
class StartupErrorApp extends StatelessWidget {
  const StartupErrorApp({
    required this.error,
    required this.onRetry,
    super.key,
  });

  /// Shown in debug builds only: users get the short hint.
  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: appTheme(Brightness.light),
      darkTheme: appTheme(Brightness.dark),
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      localeListResolutionCallback: (locales, _) => resolveLocale(locales),
      // Its own app: the system bars need the main app's style.
      builder: (context, child) => SystemBarsRegion(child: child!),
      home: Builder(
        builder: (context) {
          final theme = Theme.of(context);
          final l10n = context.l10n;
          return Scaffold(
            body: SafeArea(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 480),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.error_outline,
                          size: 48,
                          color: theme.colorScheme.error,
                        ),
                        const SizedBox(height: 16),
                        Text(
                          l10n.startupErrorTitle,
                          style: theme.textTheme.titleLarge,
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          l10n.startupErrorHint,
                          style: theme.textTheme.bodyMedium,
                          textAlign: TextAlign.center,
                        ),
                        if (kDebugMode) ...[
                          const SizedBox(height: 12),
                          SelectableText(
                            '$error',
                            style: theme.textTheme.bodySmall,
                            textAlign: TextAlign.center,
                          ),
                        ],
                        const SizedBox(height: 24),
                        FilledButton(
                          onPressed: onRetry,
                          child: Text(l10n.actionTryAgain),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
