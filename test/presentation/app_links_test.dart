import 'dart:convert';
import 'dart:io';

import 'package:app_links/app_links.dart';
import 'package:flutter_app_template/src/core/env/app_env.dart';
import 'package:flutter_app_template/src/core/features/feature.dart';
import 'package:flutter_app_template/src/core/links/app_link.dart';
import 'package:flutter_app_template/src/data/links/plugin_app_links.dart';
import 'package:flutter_app_template/src/domain/links/app_link_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/test_app.dart';

void main() {
  group('appLinkRouteOf', () {
    String? routeOf(String link) =>
        appLinkRouteOf(Uri.parse(link), host: 'example.com');

    test('reads the screen of a link on the host', () {
      expect(routeOf('https://example.com/open?screen=settings'), '/settings');
      expect(
        routeOf('https://EXAMPLE.com/open?screen=dev-tools'),
        '/dev-tools',
      );
      expect(
        routeOf('https://example.com/open?utm_source=x&screen=pro'),
        '/pro',
      );
    });

    test('ignores other hosts, schemes, paths and screen names', () {
      expect(routeOf('https://other.com/open?screen=settings'), isNull);
      expect(routeOf('https://app.example.com/open?screen=settings'), isNull);
      expect(routeOf('http://example.com/open?screen=settings'), isNull);
      expect(routeOf('https://example.com/opener?screen=settings'), isNull);
      expect(routeOf('https://example.com/open'), isNull);
      expect(routeOf('https://example.com/open?screen='), isNull);
      expect(routeOf('https://example.com/open?screen=a/b'), isNull);
      expect(routeOf('https://example.com/open?screen=..'), isNull);
      expect(routeOf('https://example.com:8443/open?screen=settings'), isNull);
      expect(
        appLinkRouteOf(
          Uri.parse('https://example.com/open?screen=settings'),
          host: '',
        ),
        isNull,
      );
    });
  });

  test('APP_LINK_HOST must be a bare host', () {
    bool configured(String host) =>
        AppEnv.fromMap({'APP_LINK_HOST': host}).configuredFeatures
            .contains(Feature.appLinks);
    expect(configured('example.com'), isTrue);
    expect(configured(' App.Example.com '), isTrue);
    expect(
      AppEnv.fromMap(const {'APP_LINK_HOST': 'App.Example.com'}).appLinkHost,
      'app.example.com',
    );
    expect(configured(''), isFalse);
    expect(configured('https://example.com'), isFalse);
    expect(configured('example.com/open'), isFalse);
    expect(configured('localhost'), isFalse);
  });

  group('native and site files', () {
    String read(String path) => File(path).readAsStringSync();

    test('Android opens the link path on the .env host', () {
      final manifest = read('android/app/src/main/AndroidManifest.xml');
      expect(manifest, contains(r'android:host="${appLinkHost}"'));
      expect(manifest, contains('android:path="$appLinkPath"'));
      expect(
        manifest,
        matches(
          RegExp(r'flutter_deeplinking_enabled"\s*android:value="false"'),
        ),
      );
      expect(
        read('android/app/build.gradle.kts'),
        contains('manifestPlaceholders["appLinkHost"]'),
      );
    });

    test('iOS lists the domain and keeps links out of the router', () {
      expect(
        read('ios/Runner/Runner.entitlements'),
        contains(r'applinks:$(APP_LINK_DOMAIN)'),
      );
      for (final config in ['Debug', 'Release']) {
        expect(
          read('ios/Flutter/$config.xcconfig'),
          contains(r'APP_LINK_DOMAIN = $(APP_LINK_HOST:'),
        );
      }
      expect(
        read('ios/Runner/Info.plist'),
        matches(RegExp(r'<key>FlutterDeepLinkingEnabled</key>\s*<false/>')),
      );
    });

    test('the site files match the link path', () {
      final aasa = jsonDecode(
        read('landing/.well-known/apple-app-site-association'),
      ) as Map<String, dynamic>;
      expect(jsonEncode(aasa), contains('"/":"$appLinkPath"'));
      final assetLinks =
          jsonDecode(read('landing/.well-known/assetlinks.json')) as List;
      expect(assetLinks, hasLength(1));
      // The page without the app.
      expect(File('landing$appLinkPath.html').existsSync(), isTrue);
    });
  });

  testWidgets('a link on the host opens its screen', (tester) async {
    final links = MemoryAppLinks();
    await pumpTestApp(
      tester,
      services: testServices(
        env: const AppEnv(appLinkHost: 'example.com'),
        appLinks: links,
      ),
    );

    links.open(Uri.parse('https://other.com/open?screen=settings'));
    await tester.pumpAndSettle();
    expect(find.text('Theme'), findsNothing);

    // Not one of linkRoutes.
    links.open(Uri.parse('https://example.com/open?screen=dev-tools'));
    await tester.pumpAndSettle();
    expect(find.text('Theme'), findsNothing);

    links.open(Uri.parse('https://example.com/open?screen=settings'));
    await tester.pumpAndSettle();
    expect(find.text('Theme'), findsOneWidget);
  });

  testWidgets('a second link to the open screen adds no page', (tester) async {
    final links = MemoryAppLinks();
    await pumpTestApp(
      tester,
      services: testServices(
        env: const AppEnv(appLinkHost: 'example.com'),
        appLinks: links,
      ),
    );
    const link = 'https://example.com/open?screen=settings';
    links.open(Uri.parse(link));
    await tester.pumpAndSettle();
    links.open(Uri.parse(link));
    await tester.pumpAndSettle();

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Theme'), findsNothing);
  });

  testWidgets('no APP_LINK_HOST: links are not read', (tester) async {
    final links = MemoryAppLinks();
    await pumpTestApp(tester, services: testServices(appLinks: links));
    links.open(Uri.parse('https://example.com/open?screen=settings'));
    await tester.pumpAndSettle();
    expect(find.text('Theme'), findsNothing);
  });

  test('the plugin adapter passes links on and drops errors', () async {
    final link = Uri.parse('https://example.com/open?screen=settings');
    final adapter = PluginAppLinks(
      _FakeAppLinks(
        Stream.fromIterable([0, 1])
            .map((i) => i == 0 ? throw StateError('bad') : link),
      ),
    );
    expect(await adapter.opened.toList(), [link]);
  });
}

class _FakeAppLinks implements AppLinks {
  _FakeAppLinks(this.uriLinkStream);

  @override
  final Stream<Uri> uriLinkStream;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
