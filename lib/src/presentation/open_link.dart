import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'l10n.dart';

/// Opens [url] in the browser or the mail app. Says so in a SnackBar when
/// nothing can open it.
Future<void> openLink(BuildContext context, String url) async {
  final messenger = ScaffoldMessenger.of(context);
  final failed = context.l10n.linkOpenFailed;
  var opened = false;
  try {
    opened = await launchUrl(
      Uri.parse(url),
      mode: LaunchMode.externalApplication,
    );
  } on Object catch (error) {
    debugPrint('Link $url not opened: $error');
  }
  if (!opened) {
    messenger.showSnackBar(SnackBar(content: Text(failed)));
  }
}
