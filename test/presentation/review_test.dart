import 'dart:async';

import 'package:flutter_app_template/src/domain/review/review_prompter.dart';
import 'package:flutter_app_template/src/domain/review/review_service.dart';
import 'package:flutter_app_template/src/domain/settings/settings_store.dart';
import 'package:flutter_app_template/src/presentation/router/app_router.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/test_app.dart';

void main() {
  group('ReviewPrompter', () {
    late MemoryReview review;
    late MemorySettingsStore store;
    late DateTime now;
    ReviewPrompter prompter() => ReviewPrompter(review, store, now: () => now);

    setUp(() {
      review = MemoryReview();
      store = MemorySettingsStore();
      now = DateTime(2026, 11, 30);
    });

    test('asks after enough moments over enough days', () async {
      expect(await prompter().moment(), isFalse);
      expect(await prompter().moment(), isFalse);
      // Three moments, but on the first day.
      expect(await prompter().moment(), isFalse);
      now = now.add(const Duration(days: 3));
      expect(await prompter().moment(), isTrue);
      expect(review.requests, 1);
    });

    test('waits the gap and new moments before asking again', () async {
      for (var i = 0; i < 3; i++) {
        await prompter().moment();
      }
      now = now.add(const Duration(days: 3));
      expect(await prompter().moment(), isTrue);

      for (var i = 0; i < 5; i++) {
        expect(await prompter().moment(), isFalse);
      }
      now = now.add(const Duration(days: 120));
      expect(await prompter().moment(), isTrue);
      expect(review.requests, 2);

      now = now.add(const Duration(days: 200));
      // A long time, but no new moments yet.
      expect(await prompter().moment(), isFalse);
    });

    test('asks again at the next moment when it could not ask', () async {
      for (var i = 0; i < 3; i++) {
        await prompter().moment();
      }
      now = now.add(const Duration(days: 3));
      review.canAsk = false;
      expect(await prompter().moment(), isFalse);
      review.canAsk = true;
      expect(await prompter().moment(), isTrue);
      expect(review.requests, 2);
    });

    test('moments at once count each one', () async {
      await Future.wait([for (var i = 0; i < 3; i++) prompter().moment()]);
      expect(await store.read(ReviewPrompter.momentsKey), '3');
    });

    test('a stuck store does not hold up another store', () async {
      // Never finishes, as a test that ends with a moment still running.
      unawaited(ReviewPrompter(review, _StuckStore()).moment());
      expect(await prompter().moment(), isFalse);
      expect(await store.read(ReviewPrompter.momentsKey), '1');
    });
  });

  testWidgets('Rate app opens the store page', (tester) async {
    final review = MemoryReview();
    await pumpTestApp(
      tester,
      location: AppRoutes.settings,
      services: testServices(review: review),
    );
    await tester.scrollUntilVisible(find.text('Rate app'), 100);
    await tester.tap(find.text('Rate app'));
    expect(review.storeOpens, 1);
  });

  testWidgets('no Rate app row without a store page', (tester) async {
    await pumpTestApp(
      tester,
      location: AppRoutes.settings,
      services: testServices(review: MemoryReview(canOpenStorePage: false)),
    );
    expect(find.text('Rate app'), findsNothing);
  });
}

class _StuckStore extends MemorySettingsStore {
  @override
  Future<String?> read(String key) => Completer<String?>().future;
}
