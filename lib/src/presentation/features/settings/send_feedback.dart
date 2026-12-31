import 'package:material_ui/material_ui.dart';

import '../../../core/feedback/feedback_link.dart';
import '../../../domain/app_services.dart';
import '../../app_scope.dart';
import '../../open_link.dart';

/// `FEEDBACK_URL` with the app version, the OS and the device model. Remote
/// Config `feedback_email` changes the address of a mail link.
Future<String> feedbackLinkFor(AppServices services) async {
  final device = await services.deviceInfo.read();
  return feedbackLinkOf(
    feedbackUrlTo(
      services.env.feedbackUrl,
      services.remoteValues.stringOf(feedbackEmailKey),
    ),
    details: feedbackDetailsOf(
      appVersion: services.appVersion,
      os: device.os,
      model: device.model,
    ),
    formField: services.env.feedbackDetailsField,
  );
}

/// Opens the mail app or the form for a feedback.
Future<void> sendFeedback(BuildContext context) async {
  final link = await feedbackLinkFor(AppScope.read(context).services);
  if (context.mounted) {
    await openLink(context, link);
  }
}
