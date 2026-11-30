/// Where a link to the app's download page was picked up, sent as its
/// `utm_source`, so the page (and Play's install referrer) can tell a
/// scanned QR from a shared link. Values stay `[a-z0-9_]`.
enum ShareSource {
  /// Copied or sent from the share sheet.
  link('app_share'),

  /// Scanned from the QR.
  qr('app_qr');

  const ShareSource(this.utmSource);

  final String utmSource;
}

/// [page] with [source] as its `utm_source`, other query values kept.
Uri shareLinkOf(Uri page, ShareSource source) => page.replace(
  queryParameters: {
    ...page.queryParametersAll,
    'utm_source': [source.utmSource],
  },
);

/// [link] without its query, as the sheet shows it: `example.com/app`.
String shortLinkOf(Uri link) =>
    '${link.host}${link.hasPort ? ':${link.port}' : ''}${link.path}';

/// Longer links make a dense QR that phones scan badly, and past about 2 KB
/// one the QR cannot hold.
const maxShareUrlLength = 500;

/// The download page from `SHARE_URL`, or null when it is not an http(s)
/// link with a host, or longer than [maxShareUrlLength].
Uri? sharePageOf(String value) {
  final page = value.length > maxShareUrlLength ? null : Uri.tryParse(value);
  return page != null &&
          (page.scheme == 'https' || page.scheme == 'http') &&
          page.host.isNotEmpty
      ? page
      : null;
}
