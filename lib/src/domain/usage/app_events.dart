import '../purchases/purchase_service.dart';
import '../review/review_result.dart';
import 'analytics.dart';

/// The app's own analytics events, in one place: each name and param is
/// listed in docs/ANALYTICS.md. Only fixed names and numbers, never what
/// the user typed. Firebase limits: names up to 40 characters, 25 params
/// each, and a param shows in reports only once registered as a custom
/// dimension. Screens are logged by `App` (`logScreen`), not here.
class AppEvents {
  const AppEvents(this._analytics);

  final Analytics _analytics;

  /// The paywall opened while not Pro.
  Future<void> proView() => _analytics.logEvent('pro_view');

  /// Buy on the paywall finished.
  Future<void> proBuy(PurchaseResult result) =>
      _analytics.logEvent('pro_buy', {'result': result.name});

  /// Restore on the paywall finished.
  Future<void> proRestore(PurchaseResult result) =>
      _analytics.logEvent('pro_restore', {'result': result.name});

  /// A good moment for the rating prompt and what it led to. [moments]
  /// counts this one with the others since the start or the last ask.
  Future<void> reviewPrompt(
    Enum source,
    ReviewPromptResult result, {
    required int moments,
  }) => _analytics.logEvent('review_prompt', {
    'source': source.name,
    'result': result.key,
    'moments': moments,
  });
}
