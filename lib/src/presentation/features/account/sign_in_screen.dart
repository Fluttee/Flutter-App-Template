import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../domain/account/auth_service.dart';
import '../../app_scope.dart';
import '../../l10n.dart';
import 'auth_message.dart';

/// Apple, Google, then an email code: the email gets a one-time code, and
/// the code signs in (and makes the account the first time). Closes with
/// `true` once signed in.
class SignInScreen extends StatefulWidget {
  const SignInScreen({this.again = false, super.key});

  /// Signing in again before deleting the account.
  final bool again;

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  final _email = TextEditingController();
  final _code = TextEditingController();

  /// The email the code went to. Null while asking for the email.
  String? _sentTo;
  bool _busy = false;

  late final AuthService _auth = AppScope.read(context).services.auth;

  /// Signing in again keeps the account's email, so the code cannot sign
  /// in, or make, another account.
  bool _emailFixed = false;

  @override
  void initState() {
    super.initState();
    final email = widget.again ? _auth.currentUser?.email ?? '' : '';
    _email.text = email;
    _emailFixed = email.isNotEmpty;
  }

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    super.dispose();
  }

  /// Runs [action], which says whether the user is now signed in.
  Future<void> _run(Future<bool> Function() action) async {
    if (_busy) {
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    final l10n = context.l10n;
    void show(AuthFailureKind kind) => messenger
      // The newest error replaces an older one still on screen.
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(authMessage(l10n, kind))));
    setState(() => _busy = true);
    try {
      if (await action() && mounted) {
        context.pop(true);
      }
    } on AuthFailure catch (failure) {
      debugPrint('Sign-in failed: $failure');
      show(failure.kind);
    } on Object catch (error) {
      debugPrint('Sign-in failed: $error');
      show(AuthFailureKind.failed);
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _sendCode({bool again = false}) {
    final email = again ? _sentTo! : _email.text.trim();
    final messenger = ScaffoldMessenger.of(context);
    final l10n = context.l10n;
    return _run(() async {
      if (!_looksLikeEmail(email)) {
        throw const AuthFailure(AuthFailureKind.invalidEmail);
      }
      await _auth.sendCode(email);
      if (again) {
        messenger.showSnackBar(SnackBar(content: Text(l10n.signInCodeResent)));
      } else if (mounted) {
        setState(() {
          _sentTo = email;
          _code.clear();
        });
      }
      return false;
    });
  }

  Future<void> _verify() => _run(() async {
    await _auth.verifyCode(email: _sentTo!, code: _code.text);
    return true;
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final sentTo = _sentTo;
    final methods = _auth.methods;
    final providers = methods.where((m) => m != SignInMethod.emailCode);
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.again ? l10n.signInAgainTitle : l10n.signInTitle),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.all(24),
              children: [
                if (sentTo == null) ...[
                  for (final method in providers) ...[
                    _ProviderButton(
                      method: method,
                      onPressed: _busy
                          ? null
                          : () => _run(
                              method == SignInMethod.apple
                                  ? _auth.signInWithApple
                                  : _auth.signInWithGoogle,
                            ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (methods.contains(SignInMethod.emailCode)) ...[
                    if (providers.isNotEmpty) _OrDivider(text: l10n.signInOr),
                    TextField(
                      key: const Key('sign-in-email'),
                      controller: _email,
                      enabled: !_busy,
                      readOnly: _emailFixed,
                      decoration: InputDecoration(
                        labelText: l10n.signInEmail,
                        hintText: 'email@example.com',
                      ),
                      keyboardType: TextInputType.emailAddress,
                      autofillHints: const [AutofillHints.email],
                      autocorrect: false,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _sendCode(),
                    ),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: _busy ? null : _sendCode,
                      child: Text(l10n.signInSendCode),
                    ),
                  ],
                ] else ...[
                  Text(l10n.signInCodeSent(sentTo)),
                  const SizedBox(height: 16),
                  TextField(
                    key: const Key('sign-in-code'),
                    controller: _code,
                    enabled: !_busy,
                    autofocus: true,
                    decoration: InputDecoration(labelText: l10n.signInCode),
                    keyboardType: TextInputType.number,
                    autofillHints: const [AutofillHints.oneTimeCode],
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      // Supabase's code length is set per project (6 to 10).
                      LengthLimitingTextInputFormatter(10),
                    ],
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _verify(),
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: _busy ? null : _verify,
                    child: Text(l10n.signInConfirm),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    alignment: WrapAlignment.center,
                    children: [
                      TextButton(
                        onPressed: _busy ? null : () => _sendCode(again: true),
                        child: Text(l10n.signInResend),
                      ),
                      TextButton(
                        onPressed: _busy
                            ? null
                            : () => setState(() => _sentTo = null),
                        child: Text(l10n.signInOtherEmail),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

bool _looksLikeEmail(String text) =>
    RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(text);

/// "Continue with Apple" or "Continue with Google", with the provider's
/// own mark, as their branding asks.
class _ProviderButton extends StatelessWidget {
  const _ProviderButton({required this.method, required this.onPressed});

  final SignInMethod method;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final apple = method == SignInMethod.apple;
    return OutlinedButton.icon(
      key: Key('sign-in-${method.name}'),
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
      icon: apple
          ? const Icon(Icons.apple, size: 22)
          : const Image(
              image: AssetImage('assets/images/google_g.png'),
              width: 20,
              height: 20,
              excludeFromSemantics: true,
            ),
      label: Text(apple ? l10n.signInApple : l10n.signInGoogle),
    );
  }
}

class _OrDivider extends StatelessWidget {
  const _OrDivider({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Row(
      children: [
        const Expanded(child: Divider()),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Text(text, style: Theme.of(context).textTheme.bodySmall),
        ),
        const Expanded(child: Divider()),
      ],
    ),
  );
}
