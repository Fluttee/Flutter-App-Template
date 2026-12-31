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

/// The Remote Config keys that replace `FEEDBACK_URL` and
/// `FEEDBACK_DETAILS_FIELD`.
const feedbackUrlKey = 'feedback_url';
const feedbackDetailsFieldKey = 'feedback_details_field';

final _email = RegExp(r'^[A-Za-z0-9._+-]+@[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+$');

/// The feedback link set in Remote Config ([value]), or null when it is
/// missing or not a `mailto:` link to an address or an `https:` link: the
/// app then uses `FEEDBACK_URL`.
String? remoteFeedbackUrlOf(String? value) {
  final uri = Uri.tryParse(value?.trim() ?? '');
  if (uri == null) {
    return null;
  }
  try {
    // Throws on escapes that are not UTF-8 (`%FF`), which tryParse lets in.
    uri.queryParametersAll;
  } on FormatException {
    return null;
  }
  final valid = switch (uri.scheme) {
    'mailto' => _email.hasMatch(uri.path),
    'https' => uri.host.isNotEmpty,
    _ => false,
  };
  return valid ? uri.toString() : null;
}

final _formField = RegExp(r'^entry\.\d+$');

/// The Send feedback link [url] with [details]: at the end of a mail's body,
/// or in a form's [formField] (`entry.<number>` of a prefilled Google Form
/// link). [url] as is otherwise.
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
    // A body set in the link wins.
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
