import 'dart:ui';

import 'package:flutter/services.dart';
import 'package:flutter_app_template/src/core/env/app_env.dart';
import 'package:flutter_app_template/src/core/share/share_link.dart';
import 'package:flutter_app_template/src/presentation/l10n.dart';
import 'package:flutter_app_template/src/presentation/router/app_router.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/test_app.dart';

const _shareChannel = MethodChannel('dev.fluttercommunity.plus/share');

Future<void> _openSheet(WidgetTester tester) async {
  await pumpTestApp(
    tester,
    location: AppRoutes.settings,
    services: testServices(
      env: const AppEnv(shareUrl: 'https://example.com/app?lang=en'),
    ),
  );
  await tester.scrollUntilVisible(find.text('Share app'), 100);
  await tester.tap(find.text('Share app'));
  await tester.pumpAndSettle();
}

void main() {
  group('share links', () {
    test('add the source and keep the page query', () {
      final page = Uri.parse('https://example.com/app?lang=en');
      expect(
        '${shareLinkOf(page, ShareSource.qr)}',
        'https://example.com/app?lang=en&utm_source=app_qr',
      );
      expect(
        shortLinkOf(shareLinkOf(page, ShareSource.link)),
        'example.com/app',
      );
      expect(
        '${shareLinkOf(Uri.parse('https://example.com/app?a=1&a=2'), ShareSource.link)}',
        'https://example.com/app?a=1&a=2&utm_source=app_share',
      );
      expect(
        shortLinkOf(Uri.parse('http://localhost:8080/app')),
        'localhost:8080/app',
      );
    });

    test('need an http(s) page with a host', () {
      expect(sharePageOf('https://example.com/app'), isNotNull);
      expect(sharePageOf(''), isNull);
      expect(sharePageOf('example.com/app'), isNull);
      expect(sharePageOf('mailto:email@example.com'), isNull);
      expect(sharePageOf('https://example.com/${'a' * 500}'), isNull);
    });
  });

  testWidgets('no Share app row without SHARE_URL', (tester) async {
    await pumpTestApp(tester, location: AppRoutes.settings);
    expect(find.text('Share app'), findsNothing);
  });

  testWidgets('the sheet copies the shared link', (tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String?;
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await _openSheet(tester);
    expect(find.text('example.com/app'), findsOneWidget);
    expect(find.bySemanticsLabel('QR code to get the app'), findsOneWidget);

    await tester.tap(find.text('Copy link'));
    await tester.pump();
    expect(copied, 'https://example.com/app?lang=en&utm_source=app_share');
    expect(find.text('Link copied'), findsOneWidget);

    await tester.pump(const Duration(seconds: 2));
    expect(find.text('Copy link'), findsOneWidget);
  });

  testWidgets('the sheet says when copying fails', (tester) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async => call.method == 'Clipboard.setData'
          ? throw PlatformException(code: 'error')
          : null,
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await _openSheet(tester);
    await tester.tap(find.text('Copy link'));
    await tester.pump();
    expect(find.text("Couldn't copy the link."), findsOneWidget);
    expect(find.text('Copy link'), findsOneWidget);
  });

  testWidgets('Share sends the link, and says when it fails', (tester) async {
    final sent = <String>[];
    var fail = false;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      _shareChannel,
      (call) async {
        if (fail) {
          throw PlatformException(code: 'error');
        }
        final arguments = call.arguments as Map;
        // The iPad and macOS popover's anchor.
        expect(arguments['originWidth'], greaterThan(0));
        sent.add(arguments['text'] as String);
        return 'dev.fluttercommunity.plus/share/unavailable';
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        _shareChannel,
        null,
      ),
    );
    await _openSheet(tester);

    await tester.tap(find.text('Share'));
    await tester.pumpAndSettle();
    const link = 'https://example.com/app?lang=en&utm_source=app_share';
    final title = lookupAppLocalizations(const Locale('en')).appTitle;
    expect(sent, ['Get $title: $link']);

    fail = true;
    await tester.tap(find.text('Share'));
    await tester.pumpAndSettle();
    expect(find.text("Couldn't open sharing."), findsOneWidget);
  });
}
