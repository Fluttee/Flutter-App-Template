import 'package:flutter_app_template/src/core/feedback/feedback_link.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const details = 'App: 1.0.0 (1)\nOS: iOS 26.1\nDevice: iPhone 17 Pro';

  test('the details skip unknown values', () {
    expect(
      feedbackDetailsOf(appVersion: '1.0.0 (1)', os: 'iOS 26.1', model: ''),
      'App: 1.0.0 (1)\nOS: iOS 26.1',
    );
    expect(feedbackDetailsOf(appVersion: '', os: '', model: ''), isEmpty);
  });

  test('a mail gets the details at the end of its body', () {
    final link = feedbackLinkOf(
      'mailto:email@example.com?subject=Feedback',
      details: details,
    );
    final uri = Uri.parse(link);
    expect(uri.path, 'email@example.com');
    expect(link, isNot(contains('+')));
    expect(link, startsWith('mailto:email@example.com?subject=Feedback&body='));
    expect(Uri.decodeComponent(link.split('body=').last), '\n\n---\n$details');
    expect(
      feedbackLinkOf('mailto:email@example.com', details: details),
      startsWith('mailto:email@example.com?body=%0A%0A---%0AApp%3A%201.0.0'),
    );
  });

  test('a body in FEEDBACK_URL stays as is', () {
    const url = 'mailto:email@example.com?body=Hi';
    expect(feedbackLinkOf(url, details: details), url);
    // Another key that ends in body is not a body.
    expect(
      feedbackLinkOf('mailto:email@example.com?xbody=1', details: details),
      contains('&body='),
    );
  });

  test('a form gets the details in its field', () {
    const form = 'https://docs.google.com/forms/d/e/x/viewform?usp=pp_url';
    final link = feedbackLinkOf(form, details: details, formField: 'entry.123');
    expect(Uri.parse(link).queryParameters['entry.123'], details);
    expect(Uri.parse(link).queryParameters['usp'], 'pp_url');
    // No field, a bad field or one already in the link: as is.
    expect(feedbackLinkOf(form, details: details), form);
    expect(feedbackLinkOf(form, details: details, formField: 'x'), form);
    expect(
      feedbackLinkOf(
        '$form&entry.123=a',
        details: details,
        formField: 'entry.123',
      ),
      '$form&entry.123=a',
    );
  });

  test('no details or a bad link: as is', () {
    expect(
      feedbackLinkOf('mailto:email@example.com', details: ''),
      'mailto:email@example.com',
    );
    expect(feedbackLinkOf('http://[', details: details), 'http://[');
  });

  test('another address keeps the subject', () {
    const url = 'mailto:email@example.com?subject=App%20feedback';
    expect(
      feedbackUrlTo(url, ' new+app@mail.example.com '),
      'mailto:new+app@mail.example.com?subject=App%20feedback',
    );
    // Missing or not an address: as is.
    for (final bad in [
      null,
      '',
      'x',
      'a@b',
      'a@example.com?cc=b@example.com',
    ]) {
      expect(feedbackUrlTo(url, bad), url);
    }
    // A form or no link has no address to change.
    expect(
      feedbackUrlTo('https://example.com/f', 'a@example.com'),
      'https://example.com/f',
    );
    expect(feedbackUrlTo('', 'a@example.com'), isEmpty);
  });
}
