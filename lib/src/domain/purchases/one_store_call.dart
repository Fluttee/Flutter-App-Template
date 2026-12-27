import 'purchase_service.dart';

/// Lets one purchase or restore run at a time. A sheet closed while the
/// store works can be opened again, and its Buy button knows nothing of the
/// first one: without this, a consumable could be paid twice.
class OneStoreCall {
  Future<PurchaseResult>? _running;

  /// Runs [call]. While another one runs, waits for it and starts nothing:
  /// [PurchaseResult.cancelled], as the first caller says how it went.
  Future<PurchaseResult> run(Future<PurchaseResult> Function() call) async {
    if (_running case final running?) {
      try {
        await running;
      } on Object catch (_) {
        // The first caller gets the error.
      }
      return PurchaseResult.cancelled;
    }
    final started = _running = call();
    try {
      return await started;
    } finally {
      _running = null;
    }
  }
}
