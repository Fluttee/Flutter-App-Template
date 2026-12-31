import 'package:material_ui/material_ui.dart';

import '../../../core/feedback/feedback_link.dart';
import '../../../domain/app_services.dart';
import '../../app_scope.dart';
import '../../open_link.dart';

/// The feedback link with the app version, the OS and the device model.
/// Remote Config's `feedback_url` wins over `FEEDBACK_URL`, and brings its
/// own details field: the one in `.env` belongs to the form in `.env`.
Future<String> feedbackLinkFor(AppServices services) async {
  final AppServices(:env, :remoteValues) = services;
  final remoteUrl = remoteFeedbackUrlOf(remoteValues.stringOf(feedbackUrlKey));
  final device = await services.deviceInfo.read();
  return feedbackLinkOf(
    remoteUrl ?? env.feedbackUrl,
    details: feedbackDetailsOf(
      appVersion: services.appVersion,
      os: device.os,
      model: device.model,
    ),
    formField: remoteUrl == null
        ? env.feedbackDetailsField
        : remoteValues.stringOf(feedbackDetailsFieldKey)?.trim() ?? '',
  );
}

/// Opens the mail app or the form for a feedback.
Future<void> sendFeedback(BuildContext context) async {
  final link = await feedbackLinkFor(AppScope.read(context).services);
  if (context.mounted) {
    await openLink(context, link);
  }
}
