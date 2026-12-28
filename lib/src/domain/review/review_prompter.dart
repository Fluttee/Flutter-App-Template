import 'dart:async';

import '../settings/settings_store.dart';
import '../usage/analytics.dart';
import '../usage/app_events.dart';
import 'review_result.dart';
import 'review_service.dart';

/// Asks for a rating after the user has had a few good moments over a few
/// days, and not again for a while. Call [moment] right after one (a task
/// done, a goal hit), never at launch or in the middle of a task.
class ReviewPrompter {
  ReviewPrompter(
    this._review,
    this._store, {
    this._events = const AppEvents(NoAnalytics()),
    DateTime Function()? now,
    this.minMoments = 3,
    this.minDays = 3,
    this.gap = const Duration(days: 120),
  }) : _now = now ?? DateTime.now;

  final ReviewService _review;
  final SettingsStore _store;
  final AppEvents _events;
  final DateTime Function() _now;

  /// Good moments before the first ask, and between two asks.
  final int minMoments;

  /// Days from the first moment to the first ask.
  final int minDays;

  /// The least time between two asks.
  final Duration gap;

  static const firstMomentKey = 'review.first_moment';
  static const momentsKey = 'review.moments';
  static const askedKey = 'review.asked';

  /// The running [moment] per store, across instances: two at once would
  /// both read the old counts. Keyed by store, not static, so a test's
  /// unfinished run never holds up the next test.
  static final _last = Expando<Future<void>>();

  /// Counts a good moment, asks for a rating once the counts allow it, and
  /// logs `review_prompt` with what happened. [source] says what the moment
  /// was: a value of the app's own enum, listed in docs/ANALYTICS.md.
  Future<ReviewPromptResult> moment(Enum source) {
    final run = (_last[_store] ?? Future<void>.value()).then(
      (_) => _moment(source),
    );
    _last[_store] = run.then((_) {}, onError: (_) {});
    return run;
  }

  Future<ReviewPromptResult> _moment(Enum source) async {
    final now = _now().toUtc();
    final first = _dateOf(await _store.read(firstMomentKey));
    if (first == null) {
      await _store.write(firstMomentKey, now.toIso8601String());
    }
    final moments =
        (int.tryParse(await _store.read(momentsKey) ?? '') ?? 0) + 1;
    final asked = _dateOf(await _store.read(askedKey));
    final ReviewPromptResult result;
    if (asked != null && now.difference(asked) < gap) {
      result = ReviewPromptResult.cooldown;
    } else if (moments < minMoments) {
      result = ReviewPromptResult.fewMoments;
    } else if (first == null ||
        now.difference(first) < Duration(days: minDays)) {
      result = ReviewPromptResult.tooSoon;
    } else if (!await _review.requestReview()) {
      // Not asked: try again at the next moment.
      result = ReviewPromptResult.unavailable;
    } else {
      result = ReviewPromptResult.requested;
    }
    if (result == ReviewPromptResult.requested) {
      await _store.write(momentsKey, '0');
      await _store.write(askedKey, now.toIso8601String());
    } else {
      await _store.write(momentsKey, '$moments');
    }
    unawaited(_events.reviewPrompt(source, result, moments: moments));
    return result;
  }
}

DateTime? _dateOf(String? value) =>
    value == null ? null : DateTime.tryParse(value);
