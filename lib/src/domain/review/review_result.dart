/// What a good moment led to: the `result` of `review_prompt`. The checks
/// run in this order, and the first one that holds it back is the result.
enum ReviewPromptResult {
  /// Asked too recently.
  cooldown,

  /// Not enough good moments since the start or the last ask.
  fewMoments,

  /// Not enough days since the first good moment.
  tooSoon,

  /// The store could not ask: no Play Store, the app in the background,
  /// the review feature off.
  unavailable,

  /// Asked. The store may still show nothing.
  requested;

  /// The value sent to analytics.
  String get key => switch (this) {
    cooldown => 'cooldown',
    fewMoments => 'few_moments',
    tooSoon => 'too_soon',
    unavailable => 'unavailable',
    requested => 'requested',
  };
}
