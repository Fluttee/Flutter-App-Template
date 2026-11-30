/// The store's rating prompt and its review page.
abstract interface class ReviewService {
  /// Asks for a rating in the app. The store decides whether it shows (Apple
  /// at most three times a year), and never says whether it did. False when
  /// it could not ask: no Play Store, the app in the background.
  Future<bool> requestReview();

  /// Whether [openStorePage] has a page to open: iOS needs `APP_STORE_ID`.
  bool get canOpenStorePage;

  /// Opens the app's store page to write a review.
  Future<void> openStorePage();
}

/// No store: web, desktop, the feature off.
class NoReview implements ReviewService {
  const NoReview();

  @override
  Future<bool> requestReview() async => false;

  @override
  bool get canOpenStorePage => false;

  @override
  Future<void> openStorePage() async {}
}

/// Counts the calls: tests and the sample data build.
class MemoryReview implements ReviewService {
  MemoryReview({this.canOpenStorePage = true});

  int requests = 0;

  /// What [requestReview] answers.
  bool canAsk = true;
  int storeOpens = 0;

  @override
  final bool canOpenStorePage;

  @override
  Future<bool> requestReview() async {
    requests++;
    return canAsk;
  }

  @override
  Future<void> openStorePage() async => storeOpens++;
}
