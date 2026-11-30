/// The store's rating prompt and its review page.
abstract interface class ReviewService {
  /// Asks for a rating in the app. The store decides whether it shows (Apple
  /// at most three times a year), and never says whether it did.
  Future<void> requestReview();

  /// Whether [openStorePage] has a page to open: iOS needs `APP_STORE_ID`.
  bool get canOpenStorePage;

  /// Opens the app's store page to write a review.
  Future<void> openStorePage();
}

/// No store: web, desktop, the feature off.
class NoReview implements ReviewService {
  const NoReview();

  @override
  Future<void> requestReview() async {}

  @override
  bool get canOpenStorePage => false;

  @override
  Future<void> openStorePage() async {}
}

/// Counts the calls: tests and the sample data build.
class MemoryReview implements ReviewService {
  MemoryReview({this.canOpenStorePage = true});

  int requests = 0;
  int storeOpens = 0;

  @override
  final bool canOpenStorePage;

  @override
  Future<void> requestReview() async => requests++;

  @override
  Future<void> openStorePage() async => storeOpens++;
}
