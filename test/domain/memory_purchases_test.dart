import 'package:flutter_app_template/src/domain/purchases/purchase_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'each consumable bought is handed out once, only if asked for',
    () async {
      final purchases = MemoryPurchases(
        consumables: const [
          Consumable(
            id: 'small',
            productId: 'app.coins_small',
            price: r'$0.99',
          ),
          Consumable(id: 'other', productId: 'app.other', price: r'$1.99'),
        ],
      );
      final handedOut = <String>[];
      purchases.deliverConsumables({'app.coins_small'}, (productId) async {
        handedOut.add(productId);
      });

      final [small, other] = await purchases.loadConsumables('coins');
      expect(await purchases.buyConsumable(small), PurchaseResult.purchased);
      await purchases.buyConsumable(other);
      expect(handedOut, ['app.coins_small']);
      expect(await purchases.buyConsumable(small), PurchaseResult.purchased);
      expect(handedOut, ['app.coins_small', 'app.coins_small']);

      purchases.nextResult = PurchaseResult.cancelled;
      expect(await purchases.buyConsumable(small), PurchaseResult.cancelled);
      expect(handedOut, hasLength(2));
      expect(purchases.isPro, isFalse, reason: 'a consumable is not Pro');
    },
  );
}
