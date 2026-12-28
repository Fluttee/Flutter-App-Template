import 'dart:async';
import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:purchases_flutter/purchases_flutter.dart' as rc;

import '../../domain/purchases/one_store_call.dart';
import '../../domain/purchases/purchase_service.dart';
import '../../domain/settings/settings_store.dart';

/// Pro through RevenueCat. Until RevenueCat answers (offline, or at start)
/// Pro comes from the last answer saved on the device, with its expiry, so
/// a Pro user sees no ads in that time and a lapsed one does not stay Pro.
///
/// Consumables come from the customer's non-subscription transactions. One
/// is handed out once, and only for a Buy started on this install: a
/// restore or a purchase on another device can bring that device's
/// purchases into this customer, and they are never handed out here.
class RevenueCatPurchases implements PurchaseService {
  RevenueCatPurchases._(
    this._store,
    this._deliveries,
    this._entitlement,
    this._isPro,
  );

  /// Reads the saved Pro state, then starts RevenueCat without waiting for
  /// it. [apiKey] is the platform's public SDK key. [deliveries] keeps the
  /// consumables handed out: a store that Reset settings leaves alone.
  static Future<RevenueCatPurchases> start({
    required String apiKey,
    required String entitlement,
    required SettingsStore store,
    required SettingsStore deliveries,
  }) async {
    final purchases = RevenueCatPurchases._(
      store,
      deliveries,
      entitlement,
      await readSavedPro(store),
    );
    purchases._configuring = purchases._configure(apiKey);
    unawaited(purchases._readCustomer());
    return purchases;
  }

  /// Saved as `lifetime` or the expiry in ISO 8601.
  static const savedProKey = 'pro_until';
  static const _lifetime = 'lifetime';

  final SettingsStore _store;
  final SettingsStore _deliveries;
  final String _entitlement;
  final _changes = StreamController<bool>.broadcast();
  final Map<String, rc.Package> _packages = {};
  final _storeCall = OneStoreCall();
  bool _isPro;
  late final Future<void> _configuring;
  bool _configured = false;
  bool _disposed = false;

  final Map<String, rc.Package> _consumables = {};
  Set<String> _deliverable = const {};
  DeliverConsumable? _deliver;
  rc.CustomerInfo? _lastInfo;

  /// Deliveries run one after another, so none is handed out twice.
  Future<void> _deliveryQueue = Future.value();

  @override
  bool get isPro => _isPro;

  @override
  Stream<bool> get proChanges => _changes.stream;

  /// Whether the saved state says Pro now. An expiry that does not parse
  /// counts as expired, never as lifetime.
  @visibleForTesting
  static Future<bool> readSavedPro(SettingsStore store) async {
    try {
      final saved = await store.read(savedProKey);
      if (saved == null) {
        return false;
      }
      if (saved == _lifetime) {
        return true;
      }
      final until = DateTime.tryParse(saved);
      return until != null && until.isAfter(clock.now());
    } on Object catch (_) {
      return false;
    }
  }

  Future<void> _configure(String apiKey) async {
    try {
      if (!await rc.Purchases.isConfigured) {
        await rc.Purchases.configure(rc.PurchasesConfiguration(apiKey));
      }
      _configured = true;
    } on Object catch (error) {
      debugPrint('RevenueCat did not start: $error');
    }
  }

  Future<void> _readCustomer() async {
    await _configuring;
    if (!_configured || _disposed) {
      return;
    }
    try {
      rc.Purchases.addCustomerInfoUpdateListener(_customerInfoChanged);
      _customerInfoChanged(await rc.Purchases.getCustomerInfo());
    } on Object catch (error) {
      // Offline with nothing cached: the saved state holds meanwhile.
      debugPrint('RevenueCat customer not read: $error');
    }
  }

  @override
  Future<void> linkAnalytics(String appInstanceId) => _tellCustomer(
    'Firebase link',
    appInstanceId,
    rc.Purchases.setFirebaseAppInstanceId,
  );

  @override
  Future<void> setEmail(String email) =>
      _tellCustomer('email', email, rc.Purchases.setEmail);

  /// Saves [value] on the RevenueCat customer. The SDK keeps it and sends it
  /// when it can. An empty one is left out: it would erase the saved one.
  Future<void> _tellCustomer(
    String what,
    String value,
    Future<void> Function(String value) send,
  ) async {
    await _configuring;
    if (value.isEmpty || !_configured || _disposed) {
      return;
    }
    try {
      await send(value);
    } on Object catch (error) {
      debugPrint('RevenueCat $what not saved: $error');
    }
  }

  /// Returns whether Pro is on, and saves it with its expiry.
  bool _customerInfoChanged(rc.CustomerInfo info) {
    if (_disposed) {
      return false;
    }
    _lastInfo = info;
    _queueDelivery(info);
    final entitlement = info.entitlements.active[_entitlement];
    final pro = entitlement?.isActive ?? false;
    final String? saved;
    if (!pro) {
      saved = null;
    } else {
      final expiry = entitlement?.expirationDate;
      saved = expiry == null
          ? _lifetime
          : (DateTime.tryParse(expiry) ?? clock.now()).toIso8601String();
    }
    unawaited(
      _store.write(savedProKey, saved).catchError((Object error) {
        debugPrint('Pro state not saved: $error');
      }),
    );
    if (pro != _isPro) {
      _isPro = pro;
      _changes.add(pro);
    }
    return pro;
  }

  @override
  Future<List<Plan>> loadPlans() async {
    if (!_configured || _disposed) {
      return const [];
    }
    try {
      final offering = (await rc.Purchases.getOfferings()).current;
      _packages.clear();
      if (offering == null) {
        return const [];
      }
      return [
        for (final package in offering.availablePackages) _planOf(package),
      ];
    } on Object catch (error) {
      debugPrint('Plans not loaded: $error');
      return const [];
    }
  }

  Plan _planOf(rc.Package package) {
    final product = package.storeProduct;
    // The package id, unique in the offering. Not the product id: on
    // Google Play a monthly and a yearly plan can be base plans of one
    // product (`pro:monthly`, `pro:yearly`).
    _packages[package.identifier] = package;
    return Plan(
      id: package.identifier,
      kind: switch (package.packageType) {
        rc.PackageType.lifetime => PlanKind.lifetime,
        rc.PackageType.annual => PlanKind.yearly,
        rc.PackageType.sixMonth => PlanKind.sixMonths,
        rc.PackageType.threeMonth => PlanKind.threeMonths,
        rc.PackageType.twoMonth => PlanKind.twoMonths,
        rc.PackageType.monthly => PlanKind.monthly,
        rc.PackageType.weekly => PlanKind.weekly,
        rc.PackageType.custom || rc.PackageType.unknown => PlanKind.other,
      },
      price: product.priceString,
      title: product.title,
    );
  }

  @override
  Future<PurchaseResult> buy(Plan plan) => _storeCall.run(() => _buy(plan));

  Future<PurchaseResult> _buy(Plan plan) async {
    final package = _packages[plan.id];
    if (!_configured || _disposed || package == null) {
      return PurchaseResult.unavailable;
    }
    try {
      // The package as RevenueCat sent it, not a rebuilt product.
      final result = await rc.Purchases.purchase(
        rc.PurchaseParams.package(package),
      );
      return _customerInfoChanged(result.customerInfo)
          ? PurchaseResult.purchased
          : PurchaseResult.entitlementPending;
    } on PlatformException catch (error) {
      return resultOf(rc.PurchasesErrorHelper.getErrorCode(error));
    } on Object catch (error) {
      debugPrint('Purchase failed: $error');
      return PurchaseResult.failed;
    }
  }

  @override
  Future<PurchaseResult> restore() => _storeCall.run(_restore);

  Future<PurchaseResult> _restore() async {
    if (!_configured || _disposed) {
      return PurchaseResult.unavailable;
    }
    try {
      final info = await rc.Purchases.restorePurchases();
      return _customerInfoChanged(info)
          ? PurchaseResult.restored
          : PurchaseResult.nothingToRestore;
    } on PlatformException catch (error) {
      return resultOf(rc.PurchasesErrorHelper.getErrorCode(error));
    } on Object catch (error) {
      debugPrint('Restore failed: $error');
      return PurchaseResult.failed;
    }
  }

  @override
  Future<List<Consumable>> loadConsumables(String offering) async {
    if (!_configured || _disposed) {
      return const [];
    }
    try {
      final found = (await rc.Purchases.getOfferings()).getOffering(offering);
      return [
        for (final package in found?.availablePackages ?? const <rc.Package>[])
          _consumableOf(package),
      ];
    } on Object catch (error) {
      debugPrint('Consumables not loaded: $error');
      return const [];
    }
  }

  Consumable _consumableOf(rc.Package package) {
    _consumables[package.identifier] = package;
    return Consumable(
      id: package.identifier,
      productId: package.storeProduct.identifier,
      price: package.storeProduct.priceString,
    );
  }

  @override
  Future<PurchaseResult> buyConsumable(Consumable consumable) =>
      _storeCall.run(() => _buyConsumable(consumable));

  Future<PurchaseResult> _buyConsumable(Consumable consumable) async {
    final package = _consumables[consumable.id];
    if (!_configured || _disposed || package == null) {
      return PurchaseResult.unavailable;
    }
    final productId = consumable.productId;
    // The line between old and new purchases comes before the first one.
    if (!await _hasDeliveryLine()) {
      return PurchaseResult.network;
    }
    final int before;
    try {
      // Saved before paying: a purchase this install did not start is
      // never handed out.
      before = await _locked(() async {
        final delivered = (await _readDelivered())!;
        await _saveDelivered(delivered.started(productId));
        return delivered.waiting(productId);
      });
    } on Object catch (error) {
      debugPrint('Purchase not started: $error');
      return PurchaseResult.failed;
    }
    final PurchaseResult result;
    try {
      final bought = await rc.Purchases.purchase(
        rc.PurchaseParams.package(package),
      );
      _customerInfoChanged(bought.customerInfo);
      // Handed out before Buy answers, so the screen shows it at once.
      final left = await _locked(_readDelivered);
      return (left?.waiting(productId) ?? 0) > before
          ? PurchaseResult.entitlementPending
          : PurchaseResult.purchased;
    } on PlatformException catch (error) {
      result = resultOf(rc.PurchasesErrorHelper.getErrorCode(error));
    } on Object catch (error) {
      debugPrint('Purchase failed: $error');
      result = PurchaseResult.failed;
    }
    // Not paid for sure: no longer waited for. Pending, a network error or
    // an unknown failure may still be paid, so they keep waiting.
    if (result
        case PurchaseResult.cancelled ||
            PurchaseResult.notAllowed ||
            PurchaseResult.unavailable) {
      await _locked(() async {
        if (await _readDelivered() case final delivered?) {
          await _saveDelivered(delivered.stopped(productId));
        }
      }).catchError((Object _) {});
    }
    return result;
  }

  @override
  void deliverConsumables(Set<String> productIds, DeliverConsumable deliver) {
    _deliverable = productIds;
    _deliver = deliver;
    if (_lastInfo case final info?) {
      _queueDelivery(info);
    }
  }

  /// The consumables handed out on this install, saved as JSON.
  static const deliveredKey = 'consumables.delivered';

  Future<bool> _hasDeliveryLine() async {
    if (await _readDelivered() != null) {
      return true;
    }
    try {
      _customerInfoChanged(await rc.Purchases.getCustomerInfo());
      return await _locked(_readDelivered) != null;
    } on Object catch (error) {
      debugPrint('No customer info: $error');
      return false;
    }
  }

  /// Runs [action] after the reads and writes of the deliveries before it.
  Future<T> _locked<T>(Future<T> Function() action) {
    final result = _deliveryQueue.then((_) => action());
    _deliveryQueue = result.then(
      (_) {},
      onError: (Object error) {
        debugPrint('Consumables: $error');
      },
    );
    return result;
  }

  // One that fails is tried again with the next customer info.
  void _queueDelivery(rc.CustomerInfo info) => unawaited(
    _locked(() => _deliverNow(info)).then((_) {}, onError: (Object _) {}),
  );

  Future<void> _deliverNow(rc.CustomerInfo info) async {
    if (_disposed) {
      return;
    }
    final transactions = info.nonSubscriptionTransactions;
    var delivered = await _readDelivered();
    if (delivered == null) {
      // The first answer on this install: what was bought before stays out.
      await _saveDelivered(
        DeliveredConsumables(
          since: DateTime.tryParse(info.requestDate) ?? clock.now(),
          ids: {for (final t in transactions) t.transactionIdentifier},
        ),
      );
      return;
    }
    final deliver = _deliver;
    if (deliver == null) {
      return;
    }
    for (final transaction in delivered.owed(transactions, _deliverable)) {
      await deliver(transaction.productIdentifier);
      delivered = delivered!.handedOut(transaction);
      await _saveDelivered(delivered);
    }
  }

  Future<DeliveredConsumables?> _readDelivered() async {
    final text = await _deliveries.read(deliveredKey);
    return text == null ? null : DeliveredConsumables.parse(text);
  }

  Future<void> _saveDelivered(DeliveredConsumables delivered) =>
      _deliveries.write(deliveredKey, delivered.toText());

  /// Google Play reports a declined payment as BILLING_UNAVAILABLE, which
  /// RevenueCat maps to purchaseNotAllowedError: [PurchaseResult.notAllowed]
  /// covers both.
  @visibleForTesting
  static PurchaseResult resultOf(rc.PurchasesErrorCode code) => switch (code) {
    rc.PurchasesErrorCode.purchaseCancelledError => PurchaseResult.cancelled,
    rc.PurchasesErrorCode.paymentPendingError => PurchaseResult.pending,
    rc.PurchasesErrorCode.purchaseNotAllowedError => PurchaseResult.notAllowed,
    rc.PurchasesErrorCode.networkError ||
    rc.PurchasesErrorCode.offlineConnectionError => PurchaseResult.network,
    rc.PurchasesErrorCode.productNotAvailableForPurchaseError =>
      PurchaseResult.unavailable,
    _ => PurchaseResult.failed,
  };

  @override
  void dispose() {
    if (_disposed) {
      return;
    }
    _disposed = true;
    if (_configured) {
      rc.Purchases.removeCustomerInfoUpdateListener(_customerInfoChanged);
    }
    unawaited(_changes.close());
  }
}

/// The consumables of this install: the transactions handed out (or
/// left out), the purchases started and not handed out yet, and the time of
/// the install's first answer. Transactions before it, or with no purchase
/// started here, came from another install and are never handed out.
@visibleForTesting
class DeliveredConsumables {
  const DeliveredConsumables({
    required this.since,
    required this.ids,
    this.waits = const [],
  });

  /// Null when [text] is not a saved one.
  static DeliveredConsumables? parse(String text) {
    try {
      final json = jsonDecode(text) as Map<String, Object?>;
      return DeliveredConsumables(
        since: DateTime.parse(json['since']! as String),
        ids: {...(json['ids']! as List<Object?>).cast<String>()},
        waits: [...(json['waits'] as List<Object?>? ?? []).cast<String>()],
      );
    } on Object {
      return null;
    }
  }

  final DateTime since;
  final Set<String> ids;

  /// A product id for each purchase started and not handed out yet.
  final List<String> waits;

  /// How many purchases of [productId] wait.
  int waiting(String productId) => waits.where((id) => id == productId).length;

  DeliveredConsumables started(String productId) => DeliveredConsumables(
    since: since,
    ids: ids,
    waits: [...waits, productId],
  );

  /// One purchase of [productId] that will not come (cancelled).
  DeliveredConsumables stopped(String productId) {
    final left = [...waits]..remove(productId);
    return DeliveredConsumables(since: since, ids: ids, waits: left);
  }

  /// The ones in [transactions] to hand out now: of [productIds], not
  /// handed out, from this install's time on, and at most as many of a
  /// product as wait. One with a date that does not parse counts as new.
  List<rc.StoreTransaction> owed(
    List<rc.StoreTransaction> transactions,
    Set<String> productIds,
  ) {
    final left = [...waits];
    return [
      for (final transaction in transactions)
        if (productIds.contains(transaction.productIdentifier) &&
            !ids.contains(transaction.transactionIdentifier) &&
            !(DateTime.tryParse(transaction.purchaseDate)?.isBefore(since) ??
                false) &&
            left.remove(transaction.productIdentifier))
          transaction,
    ];
  }

  DeliveredConsumables handedOut(rc.StoreTransaction transaction) =>
      DeliveredConsumables(
        since: since,
        ids: {...ids, transaction.transactionIdentifier},
        waits: [...waits]..remove(transaction.productIdentifier),
      );

  String toText() => jsonEncode({
    'since': since.toUtc().toIso8601String(),
    'ids': [...ids],
    'waits': waits,
  });
}
