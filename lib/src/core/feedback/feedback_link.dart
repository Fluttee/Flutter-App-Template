/// The lines a feedback carries about the app and the device, skipping
/// unknown values.
String feedbackDetailsOf({
  required String appVersion,
  required String os,
  required String model,
}) => [
  if (appVersion.isNotEmpty) 'App: $appVersion',
  if (os.isNotEmpty) 'OS: $os',
  if (model.isNotEmpty) 'Device: $model',
].join('\n');

/// The Remote Config key of the address that gets the feedback.
const feedbackEmailKey = 'feedback_email';

final _email = RegExp(r'^[A-Za-z0-9._+-]+@[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+$');

/// The mail link [url] sent to [email] instead, its subject kept. [url] as
/// is when it is not a mail link, or [email] is missing or not an address.
String feedbackUrlTo(String url, String? email) {
  final address = email?.trim() ?? '';
  final uri = Uri.tryParse(url);
  return uri != null && uri.scheme == 'mailto' && _email.hasMatch(address)
      ? uri.replace(path: address).toString()
      : url;
}

final _formField = RegExp(r'^entry\.\d+$');

/// The Send feedback link ([url], `FEEDBACK_URL`) with [details]: at the end
/// of a mail's body, or in a form's [formField] (`entry.<number>` of a
/// prefilled Google Form link). [url] as is otherwise.
String feedbackLinkOf(
  String url, {
  required String details,
  String formField = '',
}) {
  final uri = Uri.tryParse(url);
  if (uri == null || details.isEmpty) {
    return url;
  }
  // Uri.encodeComponent, not queryParameters: a mail app shows the `+` that
  // queryParameters puts for a space.
  String add(String key, String value) {
    final pair = '$key=${Uri.encodeComponent(value)}';
    return uri
        .replace(query: uri.query.isEmpty ? pair : '${uri.query}&$pair')
        .toString();
  }

  if (uri.scheme == 'mailto') {
    // A body set in FEEDBACK_URL wins.
    return uri.queryParametersAll.containsKey('body')
        ? url
        : add('body', '\n\n---\n$details');
  }
  if ((uri.scheme == 'https' || uri.scheme == 'http') &&
      _formField.hasMatch(formField) &&
      !uri.queryParametersAll.containsKey(formField)) {
    return add(formField, details);
  }
  return url;
}
