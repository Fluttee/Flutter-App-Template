import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../../domain/account/auth_service.dart';
import '../../../domain/account/profile_service.dart';
import '../../app_scope.dart';
import '../../l10n.dart';
import '../../router/app_router.dart';
import 'auth_message.dart';
import 'avatar.dart';

/// The signed-in user's photo, name and email, Sign out and Delete account.
/// Closes once signed out.
class AccountScreen extends StatefulWidget {
  const AccountScreen({super.key});

  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  late final AuthService _auth;
  late final ProfileService _profiles;
  late final StreamSubscription<AppUser?> _userChanges;
  Profile? _profile;
  bool _loadFailed = false;
  bool _busy = false;
  bool _closing = false;

  /// The user [_profile] belongs to.
  String? _userId;

  /// Counts the loads, so only the latest one sets [_profile].
  int _loads = 0;

  @override
  void initState() {
    super.initState();
    final services = AppScope.read(context).services;
    _auth = services.auth;
    _profiles = services.profiles;
    _userChanges = _auth.userChanges.listen((user) {
      if (user == null) {
        _close();
      } else {
        if (user.id != _userId) {
          // Another account: never show the last one's profile.
          setState(() => _profile = null);
        }
        _userId = user.id;
        unawaited(_load());
      }
    });
    _userId = _auth.currentUser?.id;
    if (_userId == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _close());
    } else {
      unawaited(_load());
    }
  }

  @override
  void dispose() {
    unawaited(_userChanges.cancel());
    super.dispose();
  }

  void _close() {
    if (_closing || !mounted) {
      return;
    }
    _closing = true;
    // A dialog, a sheet or the sign-in screen may be on top: they go too.
    final route = ModalRoute.of(context);
    Navigator.of(context).popUntil((r) => r == route || r.isFirst);
    context.pop();
  }

  Future<void> _load() async {
    final load = ++_loads;
    setState(() => _loadFailed = false);
    try {
      final profile = await _profiles.load();
      if (mounted && load == _loads) {
        setState(() => _profile = profile);
      }
    } on ProfileFailure catch (failure) {
      debugPrint('$failure');
      if (mounted && load == _loads) {
        setState(() => _loadFailed = true);
      }
    }
  }

  /// Runs [action] with the buttons off, then reloads; a failed [action]
  /// shows a snackbar, a failed reload keeps what the screen shows.
  Future<void> _save(Future<void> Function() action) async {
    if (_busy || !mounted) {
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    final failed = context.l10n.accountSaveFailed;
    setState(() => _busy = true);
    try {
      await action();
    } on ProfileFailure catch (failure) {
      debugPrint('$failure');
      messenger.showSnackBar(SnackBar(content: Text(failed)));
    }
    if (!mounted) {
      return;
    }
    setState(() => _busy = false);
    await _load();
  }

  Future<void> _editName(Profile profile) async {
    final name = await showDialog<String>(
      context: context,
      builder: (context) => _NameDialog(name: profile.name),
    );
    if (name != null && name != profile.name) {
      await _save(() => _profiles.setName(name));
    }
  }

  Future<void> _editPhoto(Profile profile) async {
    final l10n = context.l10n;
    final remove = await showModalBottomSheet<bool>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: Text(l10n.accountPhotoChoose),
              onTap: () => Navigator.pop(context, false),
            ),
            if (profile.avatarUrl != null)
              ListTile(
                leading: const Icon(Icons.delete_outline),
                title: Text(l10n.accountPhotoRemove),
                onTap: () => Navigator.pop(context, true),
              ),
          ],
        ),
      ),
    );
    if (remove == null || !mounted) {
      return;
    }
    if (remove) {
      await _save(_profiles.removeAvatar);
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    // Small enough for the bucket's 1 MB limit; JPEG unless it was a PNG.
    final file = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 512,
      maxHeight: 512,
      imageQuality: 85,
    );
    if (file == null) {
      return;
    }
    final bytes = await file.readAsBytes();
    if (imageTypeOf(bytes) == null || bytes.length > maxAvatarBytes) {
      messenger.showSnackBar(SnackBar(content: Text(l10n.accountPhotoTooBig)));
      return;
    }
    await _save(() => _profiles.setAvatar(bytes));
  }

  Future<void> _signOut() async {
    setState(() => _busy = true);
    await _auth.signOut();
    // userChanges closes the screen.
  }

  Future<void> _delete() async {
    final l10n = context.l10n;
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.accountDelete),
        content: Text(l10n.accountDeleteBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.actionCancel),
          ),
          TextButton(
            key: const Key('confirm-delete'),
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.actionDelete),
          ),
        ],
      ),
    );
    if (sure ?? false) {
      await _deleteNow(signInAgain: true);
    }
  }

  /// Deletes the account. When it needs a fresh sign-in, asks for one once
  /// ([signInAgain]) and tries again, if it is the same account.
  Future<void> _deleteNow({required bool signInAgain}) async {
    final messenger = ScaffoldMessenger.of(context);
    final l10n = context.l10n;
    final userId = _auth.currentUser?.id;
    setState(() => _busy = true);
    try {
      if (!await _auth.deleteAccount()) {
        // The Apple sheet was closed.
        if (mounted) {
          setState(() => _busy = false);
        }
        return;
      }
      messenger.showSnackBar(SnackBar(content: Text(l10n.accountDeleted)));
      // userChanges closes the screen.
      return;
    } on AuthFailure catch (failure) {
      debugPrint('Delete failed: $failure');
      if (!mounted) {
        return;
      }
      setState(() => _busy = false);
      if (failure.kind != AuthFailureKind.reauthRequired || !signInAgain) {
        messenger.showSnackBar(
          SnackBar(content: Text(authMessage(l10n, failure.kind))),
        );
        return;
      }
    }
    final signedIn = await _askSignInAgain();
    if (!signedIn || !mounted) {
      return;
    }
    if (_auth.currentUser?.id != userId) {
      messenger.showSnackBar(SnackBar(content: Text(l10n.accountReauthOther)));
      return;
    }
    await _deleteNow(signInAgain: false);
  }

  Future<bool> _askSignInAgain() async {
    final l10n = context.l10n;
    final go = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.signInAgainTitle),
        content: Text(l10n.accountReauthBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.actionCancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.signInConfirm),
          ),
        ],
      ),
    );
    if (!(go ?? false) || !mounted) {
      return false;
    }
    final signedIn = await context.push<bool>('${AppRoutes.signIn}?again=true');
    return signedIn ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final user = _auth.currentUser;
    final profile = _profile;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.accountTitle)),
      body: user == null
          ? const SizedBox.shrink()
          : profile == null
          ? Center(
              child: _loadFailed
                  ? Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(l10n.accountLoadFailed),
                        const SizedBox(height: 8),
                        TextButton(
                          onPressed: _load,
                          child: Text(l10n.actionTryAgain),
                        ),
                      ],
                    )
                  : const CircularProgressIndicator(),
            )
          : ListView(
              children: [
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: Center(
                    child: Semantics(
                      button: true,
                      label: l10n.accountPhoto,
                      child: InkWell(
                        key: const Key('account-photo'),
                        customBorder: const CircleBorder(),
                        onTap: _busy ? null : () => _editPhoto(profile),
                        child: Avatar(
                          url: profile.avatarUrl,
                          fallback: profile.name.isEmpty
                              ? user.email
                              : profile.name,
                          radius: 48,
                        ),
                      ),
                    ),
                  ),
                ),
                ListTile(
                  leading: const Icon(Icons.person_outline),
                  title: Text(l10n.accountName),
                  subtitle: Text(
                    profile.name.isEmpty
                        ? l10n.accountNameNotSet
                        : profile.name,
                  ),
                  enabled: !_busy,
                  onTap: () => _editName(profile),
                ),
                if (user.email.isNotEmpty)
                  ListTile(
                    leading: const Icon(Icons.email_outlined),
                    title: Text(l10n.accountEmail),
                    subtitle: Text(user.email),
                  ),
                const Divider(),
                ListTile(
                  leading: const Icon(Icons.logout),
                  title: Text(l10n.accountSignOut),
                  enabled: !_busy,
                  onTap: _signOut,
                ),
                ListTile(
                  leading: Icon(
                    Icons.delete_forever_outlined,
                    color: theme.colorScheme.error,
                  ),
                  title: Text(
                    l10n.accountDelete,
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                  enabled: !_busy,
                  onTap: _delete,
                ),
              ],
            ),
    );
  }
}

class _NameDialog extends StatefulWidget {
  const _NameDialog({required this.name});

  final String name;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final _name = TextEditingController(text: widget.name);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    void save() => Navigator.pop(context, _name.text.trim());
    return AlertDialog(
      title: Text(l10n.accountName),
      content: TextField(
        key: const Key('account-name'),
        controller: _name,
        autofocus: true,
        maxLength: Profile.maxNameLength,
        textCapitalization: TextCapitalization.words,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => save(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.actionCancel),
        ),
        TextButton(onPressed: save, child: Text(l10n.actionSave)),
      ],
    );
  }
}
