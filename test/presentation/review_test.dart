import 'dart:async';

import 'package:flutter_app_template/src/domain/review/review_prompter.dart';
import 'package:flutter_app_template/src/domain/review/review_result.dart';
import 'package:flutter_app_template/src/domain/review/review_service.dart';
import 'package:flutter_app_template/src/domain/settings/settings_store.dart';
import 'package:flutter_app_template/src/domain/usage/analytics.dart';
import 'package:flutter_app_template/src/domain/usage/app_events.dart';
import 'package:flutter_app_template/src/presentation/router/app_router.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/test_app.dart';

void main() {
  group('ReviewPrompter', () {
    late MemoryReview review;
    late MemorySettingsStore store;
    late DateTime now;
    late MemoryAnalytics analytics;
    // A new one each time, as AppServices makes them.
    Future<ReviewPromptResult> moment([_Moment source = _Moment.saved]) =>
        ReviewPrompter(
          review,
          store,
          events: AppEvents(analytics),
          now: () => now,
        ).moment(source);

    setUp(() {
      review = MemoryReview();
      store = MemorySettingsStore();
      analytics = MemoryAnalytics();
      now = DateTime(2026, 11, 30);
    });

    test('asks after enough moments over enough days', () async {
      expect(await moment(), ReviewPromptResult.fewMoments);
      expect(await moment(), ReviewPromptResult.fewMoments);
      // Three moments, but on the first day.
      expect(await moment(), ReviewPromptResult.tooSoon);
      now = now.add(const Duration(days: 3));
      expect(await moment(), ReviewPromptResult.requested);
      expect(review.requests, 1);
    });

    test('waits the gap and new moments before asking again', () async {
      for (var i = 0; i < 3; i++) {
        await moment();
      }
      now = now.add(const Duration(days: 3));
      expect(await moment(), ReviewPromptResult.requested);

      for (var i = 0; i < 5; i++) {
        expect(await moment(), ReviewPromptResult.cooldown);
      }
      now = now.add(const Duration(days: 120));
      expect(await moment(), ReviewPromptResult.requested);
      expect(review.requests, 2);

      now = now.add(const Duration(days: 200));
      // A long time, but no new moments yet.
      expect(await moment(), ReviewPromptResult.fewMoments);
    });

    test('asks again at the next moment when it could not ask', () async {
      for (var i = 0; i < 3; i++) {
        await moment();
      }
      now = now.add(const Duration(days: 3));
      review.canAsk = false;
      expect(await moment(), ReviewPromptResult.unavailable);
      review.canAsk = true;
      expect(await moment(), ReviewPromptResult.requested);
      expect(review.requests, 2);
    });

    test('moments at once count each one', () async {
      await Future.wait([for (var i = 0; i < 3; i++) moment()]);
      expect(await store.read(ReviewPrompter.momentsKey), '3');
    });

    test('a stuck store does not hold up another store', () async {
      // Never finishes, as a test that ends with a moment still running.
      unawaited(ReviewPrompter(review, _StuckStore()).moment(_Moment.saved));
      expect(await moment(), ReviewPromptResult.fewMoments);
      expect(await store.read(ReviewPrompter.momentsKey), '1');
    });

    test('logs each moment with its source and result', () async {
      await moment();
      await moment(_Moment.shared);
      await moment();
      now = now.add(const Duration(days: 3));
      review.canAsk = false;
      await moment();
      review.canAsk = true;
      await moment();
      await moment();
      expect(analytics.events.map((e) => e.name).toSet(), {'review_prompt'});
      expect(analytics.events.map((e) => e.params).toList(), [
        {'source': 'saved', 'result': 'few_moments', 'moments': 1},
        {'source': 'shared', 'result': 'few_moments', 'moments': 2},
        {'source': 'saved', 'result': 'too_soon', 'moments': 3},
        {'source': 'saved', 'result': 'unavailable', 'moments': 4},
        {'source': 'saved', 'result': 'requested', 'moments': 5},
        {'source': 'saved', 'result': 'cooldown', 'moments': 1},
      ]);
    });

    test("the app's prompter logs to its analytics", () async {
      final services = testServices(review: review, analytics: analytics);
      await services.reviewPrompter.moment(_Moment.saved);
      expect(analytics.events.single.name, 'review_prompt');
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

/// What an app would call its good moments.
enum _Moment { saved, shared }

class _StuckStore extends MemorySettingsStore {
  @override
  Future<String?> read(String key) => Completer<String?>().future;
}
