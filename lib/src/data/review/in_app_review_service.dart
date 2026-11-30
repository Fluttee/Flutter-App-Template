import 'package:flutter/foundation.dart';
import 'package:in_app_review/in_app_review.dart';

import '../../domain/review/review_service.dart';

/// Play's In-App Review and Apple's rating prompt, through in_app_review.
/// Android and iOS only.
class InAppReviewService implements ReviewService {
  /// [appStoreId] is the App Store's number for the app (`APP_STORE_ID`),
  /// which iOS needs to open the store page. Android finds the Play page by
  /// the package name.
  InAppReviewService({required this.appStoreId, required this.ios});

  final String appStoreId;
  final bool ios;
  final _review = InAppReview.instance;

  @override
  Future<bool> requestReview() async {
    try {
      // On Android isAvailable() runs a whole review flow request of its
      // own, so ask straight away: it throws without Play.
      if (ios && !await _review.isAvailable()) {
        return false;
      }
      await _review.requestReview();
      return true;
    } on Object catch (error) {
      debugPrint('Review prompt failed: $error');
      return false;
    }
  }

  @override
  bool get canOpenStorePage => !ios || appStoreId.isNotEmpty;

  @override
  Future<void> openStorePage() async {
    try {
      await _review.openStoreListing(
        appStoreId: appStoreId.isEmpty ? null : appStoreId,
      );
    } on Object catch (error) {
      debugPrint('Store page failed: $error');
    }
  }
}
