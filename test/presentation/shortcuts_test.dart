import 'dart:io';

import 'package:flutter_app_template/src/data/shortcuts/quick_actions_shortcuts.dart';
import 'package:flutter_app_template/src/domain/shortcuts/shortcut_service.dart';
import 'package:flutter_app_template/src/presentation/features/home/app_shortcuts.dart';
import 'package:flutter_app_template/src/presentation/l10n.dart';
import 'package:flutter_app_template/src/presentation/router/link_routes.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quick_actions/quick_actions.dart';

import '../helpers/test_app.dart';

/// The `UIApplicationShortcutItems` of Info.plist: type to title.
Map<String, String> _iosItems() {
  final plist = File('ios/Runner/Info.plist').readAsStringSync();
  final items = RegExp(
    r'<key>UIApplicationShortcutItems</key>\s*<array>(.*?)</array>',
    dotAll: true,
  ).firstMatch(plist)!.group(1)!;
  String? valueOf(String dict, String key) =>
      RegExp('<key>$key</key>\\s*<string>([^<]*)</string>')
          .firstMatch(dict)
          ?.group(1);
  return {
    for (final dict in RegExp(
      '<dict>(.*?)</dict>',
      dotAll: true,
    ).allMatches(items).map((m) => m.group(1)!))
      valueOf(dict, 'UIApplicationShortcutItemType')!: valueOf(
        dict,
        'UIApplicationShortcutItemTitle',
      )!,
  };
}

class _FakePlugin implements QuickActions {
  QuickActionHandler? handler;
  List<ShortcutItem>? items;

  @override
  Future<void> initialize(QuickActionHandler handler) async =>
      this.handler = handler;

  @override
  Future<void> setShortcutItems(List<ShortcutItem> items) async =>
      this.items = items;

  @override
  Future<void> clearShortcutItems() async => items = null;
}

void main() {
  group('the items', () {
    final en = lookupAppLocalizations(const Locale('en'));
    final vi = lookupAppLocalizations(const Locale('vi'));

    test('iOS and Android list the same types and titles', () {
      expect(_iosItems(), {
        for (final item in appShortcutsOf(en)) item.type: item.title,
      });
      expect(shortcutRoutes.keys.toSet(), _iosItems().keys.toSet());
    });

    test('each opens a screen a link may open', () {
      expect(linkRoutes, containsAll(shortcutRoutes.values));
    });

    test('iOS has the Vietnamese titles', () {
      final strings = File('ios/Runner/vi.lproj/InfoPlist.strings')
          .readAsStringSync();
      for (final (index, item) in appShortcutsOf(en).indexed) {
        expect(
          strings,
          contains('"${item.title}" = "${appShortcutsOf(vi)[index].title}";'),
        );
      }
    });

    test('each Android icon exists and survives the shrinker', () {
      final keep = File('android/app/src/main/res/raw/shortcuts_keep.xml')
          .readAsStringSync();
      for (final item in appShortcutsOf(en)) {
        final name = item.androidIcon;
        expect(
          File('android/app/src/main/res/drawable/$name.xml').existsSync(),
          isTrue,
          reason: name,
        );
        expect(keep, contains('@drawable/$name'));
      }
    });
  });

  group('QuickActionsShortcuts', () {
    test('starts on the first listen and drops a quick repeat', () async {
      final plugin = _FakePlugin();
      var now = DateTime(2026, 11, 30);
      final shortcuts = QuickActionsShortcuts(
        android: true,
        plugin: plugin,
        now: () => now,
      );
      expect(plugin.handler, isNull);
      final picked = <String>[];
      shortcuts.opened.listen(picked.add);
      await pumpEventQueue();

      plugin.handler!('settings');
      plugin.handler!('settings');
      now = now.add(QuickActionsShortcuts.repeatGap);
      plugin.handler!('settings');
      await pumpEventQueue();
      expect(picked, ['settings', 'settings']);
    });

    test('sets the items on Android only', () async {
      const item = AppShortcut(type: 't', title: 'T', androidIcon: 'ic');
      final android = _FakePlugin();
      await QuickActionsShortcuts(
        android: true,
        plugin: android,
      ).setItems(const [item]);
      expect(android.items!.single.localizedTitle, 'T');
      expect(android.items!.single.icon, 'ic');

      final ios = _FakePlugin();
      await QuickActionsShortcuts(
        android: false,
        plugin: ios,
      ).setItems(const [item]);
      expect(ios.items, isNull);
    });
  });

  testWidgets('a shortcut opens its screen, in the user language', (
    tester,
  ) async {
    final shortcuts = MemoryShortcuts();
    await pumpTestApp(tester, services: testServices(shortcuts: shortcuts));
    expect(shortcuts.items.map((item) => item.title), ['Settings']);

    shortcuts.pick('unknown');
    await tester.pumpAndSettle();
    expect(find.text('Theme'), findsNothing);

    shortcuts.pick('settings');
    await tester.pumpAndSettle();
    expect(find.text('Theme'), findsOneWidget);
  });
}
