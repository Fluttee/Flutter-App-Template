import 'package:clock/clock.dart';
import 'package:flutter_app_template/src/data/purchases/revenuecat_purchases.dart';
import 'package:flutter_app_template/src/domain/purchases/purchase_service.dart';
import 'package:flutter_app_template/src/domain/settings/settings_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:purchases_flutter/purchases_flutter.dart'
    show PurchasesErrorCode;

void main() {
  group('the saved Pro state', () {
    final now = DateTime.utc(2026, 11, 30, 12);

    Future<bool> savedPro(String? value) => withClock(
      Clock.fixed(now),
      () => RevenueCatPurchases.readSavedPro(
        MemorySettingsStore({RevenueCatPurchases.savedProKey: ?value}),
      ),
    );

    test('lifetime and a future expiry are Pro', () async {
      expect(await savedPro('lifetime'), isTrue);
      expect(
        await savedPro(now.add(const Duration(days: 1)).toIso8601String()),
        isTrue,
      );
    });

    test('nothing, a past expiry or garbage are not', () async {
      expect(await savedPro(null), isFalse);
      expect(
        await savedPro(
          now.subtract(const Duration(minutes: 1)).toIso8601String(),
        ),
        isFalse,
      );
      expect(await savedPro('soon'), isFalse);
    });
  });

  test('store errors map to what the paywall says', () {
    expect(
      RevenueCatPurchases.resultOf(PurchasesErrorCode.purchaseCancelledError),
      PurchaseResult.cancelled,
    );
    expect(
      RevenueCatPurchases.resultOf(PurchasesErrorCode.paymentPendingError),
      PurchaseResult.pending,
    );
    expect(
      RevenueCatPurchases.resultOf(PurchasesErrorCode.purchaseNotAllowedError),
      PurchaseResult.notAllowed,
    );
    expect(
      RevenueCatPurchases.resultOf(PurchasesErrorCode.networkError),
      PurchaseResult.network,
    );
    expect(
      RevenueCatPurchases.resultOf(PurchasesErrorCode.storeProblemError),
      PurchaseResult.failed,
    );
  });
}
