import '../../../domain/account/auth_service.dart';
import '../../l10n.dart';

/// What to tell the user about [kind].
String authMessage(AppLocalizations l10n, AuthFailureKind kind) =>
    switch (kind) {
      AuthFailureKind.invalidEmail => l10n.authInvalidEmail,
      AuthFailureKind.invalidCode => l10n.authInvalidCode,
      AuthFailureKind.rateLimited => l10n.authRateLimited,
      AuthFailureKind.network => l10n.authNetwork,
      AuthFailureKind.notSetUp => l10n.authNotSetUp,
      AuthFailureKind.reauthRequired => l10n.accountReauthBody,
      AuthFailureKind.failed => l10n.authFailed,
    };
