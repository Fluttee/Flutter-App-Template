import 'package:clock/clock.dart';
import 'package:flutter/services.dart';
import 'package:flutter_app_template/src/data/purchases/revenuecat_purchases.dart';
import 'package:flutter_app_template/src/domain/purchases/purchase_service.dart';
import 'package:flutter_app_template/src/domain/settings/settings_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:purchases_flutter/purchases_flutter.dart'
    show PurchasesErrorCode, StoreTransaction;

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

  group('what RevenueCat is told about the customer', () {
    final messenger =
        TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
    const channel = MethodChannel('purchases_flutter');
    late List<MethodCall> calls;
    String? failing;

    setUp(() {
      calls = [];
      failing = null;
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        // Offline: what is told must not wait for the customer's answer.
        if (call.method == failing || call.method == 'getCustomerInfo') {
          throw PlatformException(code: '0');
        }
        return call.method == 'isConfigured' ? false : null;
      });
    });
    tearDown(() => messenger.setMockMethodCallHandler(channel, null));

    Future<RevenueCatPurchases> start() => RevenueCatPurchases.start(
      apiKey: 'goog_x',
      entitlement: 'pro',
      store: MemorySettingsStore(),
      deliveries: MemorySettingsStore(),
    );
    List<String> told() => [
      for (final call in calls)
        if (call.method.startsWith('set')) call.method,
    ];

    test('the Firebase id goes once the SDK is set up, even offline', () async {
      final purchases = await start();
      await purchases.linkAnalytics('instance-1');
      expect(told(), ['setupPurchases', 'setFirebaseAppInstanceID']);
      expect(calls.last.arguments, {'firebaseAppInstanceID': 'instance-1'});
    });

    test("the account's email goes too", () async {
      final purchases = await start();
      await purchases.setEmail('email@example.com');
      expect(calls.last.method, 'setEmail');
      expect(calls.last.arguments, {'email': 'email@example.com'});
    });

    test('an empty value would erase the saved one: not sent', () async {
      final purchases = await start();
      await purchases.linkAnalytics('');
      await purchases.setEmail('');
      expect(told(), ['setupPurchases']);
    });

    test('nothing goes when the SDK did not start or refuses', () async {
      failing = 'setupPurchases';
      await (await start()).linkAnalytics('instance-1');
      expect(told(), ['setupPurchases']);

      failing = 'setFirebaseAppInstanceID';
      await expectLater((await start()).linkAnalytics('instance-1'), completes);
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

  group('consumables handed out', () {
    final since = DateTime.utc(2026, 12, 11, 8);
    const packs = {'pack'};

    StoreTransaction bought(
      String id,
      String date, [
      String product = 'pack',
    ]) => StoreTransaction(id, product, date);

    test('a purchase started here is owed once', () {
      final delivered = DeliveredConsumables(
        since: since,
        ids: {'t1'},
      ).started('pack');
      final purchase = bought('t2', '2026-12-11T09:00:00Z');
      expect(delivered.owed([purchase], packs), [purchase]);

      final after = delivered.handedOut(purchase);
      expect(after.owed([purchase], packs), isEmpty);
      expect(after.waiting('pack'), 0);
    });

    test("another device's purchases are left out", () {
      final delivered = DeliveredConsumables(
        since: since,
        ids: const {},
      ).started('pack');
      final mine = bought('t3', '2026-12-11T10:00:00Z');
      final theirs = [
        bought('t1', '2026-12-10T09:00:00Z'), // before this install
        bought('t2', '2026-12-11T09:00:00Z'),
      ];
      expect(delivered.owed([...theirs, mine], packs), hasLength(1));
      expect(
        DeliveredConsumables(since: since, ids: const {}).owed(theirs, packs),
        isEmpty,
        reason: 'no purchase started here',
      );
    });

    test('not a pack, handed out, or cancelled is never owed', () {
      final delivered = DeliveredConsumables(
        since: since,
        ids: {'t1'},
      ).started('pack').started('pack');
      expect(
        delivered.owed([
          bought('t1', '2026-12-11T09:00:00Z'),
          bought('t2', '2026-12-11T09:00:00Z', 'remove_ads'),
        ], packs),
        isEmpty,
      );
      expect(delivered.stopped('pack').waiting('pack'), 1);
    });

    test('a date that does not parse counts as new', () {
      final delivered = DeliveredConsumables(
        since: since,
        ids: const {},
      ).started('pack');
      expect(delivered.owed([bought('t5', 'soon')], packs), hasLength(1));
    });

    test('saved and read back; a broken save reads as none', () {
      final saved = DeliveredConsumables(
        since: since,
        ids: {'t1'},
      ).started('pack');
      final again = DeliveredConsumables.parse(saved.toText())!;
      expect(again.since, since);
      expect(again.ids, {'t1'});
      expect(again.waits, ['pack']);
      expect(DeliveredConsumables.parse('{"ids": 3}'), isNull);
    });
  });
}
