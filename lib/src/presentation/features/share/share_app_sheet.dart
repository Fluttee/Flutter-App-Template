import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pretty_qr_code/pretty_qr_code.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/share/share_link.dart';
import '../../l10n.dart';
import '../../theme/app_colors.dart';

/// Opens the Share app sheet for the download [page] (`SHARE_URL`).
Future<void> showShareAppSheet(BuildContext context, Uri page) =>
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => ShareAppSheet(page: page),
    );

/// A QR of the download page, the link under it, Copy link and Share. The
/// QR and the shared link carry different `utm_source` values
/// ([ShareSource]).
class ShareAppSheet extends StatefulWidget {
  const ShareAppSheet({required this.page, super.key});

  final Uri page;

  @override
  State<ShareAppSheet> createState() => _ShareAppSheetState();
}

class _ShareAppSheetState extends State<ShareAppSheet> {
  late final _link = shareLinkOf(widget.page, ShareSource.link);
  late final _qrLink = shareLinkOf(widget.page, ShareSource.qr);
  bool _copied = false;
  bool _sharing = false;
  Timer? _copiedTimer;

  /// Shown in the sheet: a snackbar would sit behind its barrier.
  String? _error;

  @override
  void dispose() {
    _copiedTimer?.cancel();
    super.dispose();
  }

  Future<void> _copy() async {
    final l10n = context.l10n;
    try {
      await Clipboard.setData(ClipboardData(text: '$_link'));
    } on PlatformException catch (error) {
      debugPrint('Copy failed: $error');
      if (mounted) {
        setState(() => _error = l10n.shareCopyFailed);
      }
      return;
    }
    if (!mounted) {
      return;
    }
    _copiedTimer?.cancel();
    setState(() {
      _copied = true;
      _error = null;
    });
    _copiedTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) {
        setState(() => _copied = false);
      }
    });
  }

  Future<void> _share() async {
    if (_sharing) {
      return;
    }
    final l10n = context.l10n;
    // iPad and macOS open the share popover here: the sheet's top edge, so
    // it opens above the sheet and leaves the QR in sight.
    final box = context.findRenderObject();
    final origin = box is RenderBox && box.hasSize
        ? box.localToGlobal(Offset.zero) & Size(box.size.width, 1)
        : null;
    setState(() {
      _error = null;
      _sharing = true;
    });
    try {
      await SharePlus.instance.share(
        ShareParams(
          text: l10n.shareText(l10n.appTitle, '$_link'),
          sharePositionOrigin: origin,
        ),
      );
    } on Object catch (error) {
      debugPrint('Share failed: $error');
      if (mounted) {
        setState(() => _error = l10n.shareFailed);
      }
    } finally {
      if (mounted) {
        setState(() => _sharing = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final error = _error;
    // Edge-to-edge Android: keeps the buttons above the navigation bar.
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(l10n.settingsShare, style: theme.textTheme.titleLarge),
            const SizedBox(height: 4),
            Text(l10n.shareScan, style: muted, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            Semantics(
              image: true,
              label: l10n.shareQr,
              child: ExcludeSemantics(
                // Dark on white in both themes: scanners read it best.
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: SizedBox.square(
                      dimension: 200,
                      child: PrettyQrView.data(
                        data: '$_qrLink',
                        errorCorrectLevel: QrErrorCorrectLevel.M,
                        decoration: const PrettyQrDecoration(
                          shape: PrettyQrSmoothSymbol(color: Colors.black),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            // What Copy link copies, without the tracking value.
            Text(shortLinkOf(_link), style: muted),
            if (error != null) ...[
              const SizedBox(height: 12),
              Semantics(
                liveRegion: true,
                child: Text(
                  error,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
            ],
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _copy,
                    icon: _copied
                        ? Icon(
                            Icons.check,
                            color: AppColors.of(context).success,
                          )
                        : const Icon(Icons.copy),
                    label: Text(_copied ? l10n.shareCopied : l10n.shareCopy),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _sharing ? null : _share,
                    icon: const Icon(Icons.share_outlined),
                    label: Text(l10n.shareSend),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
