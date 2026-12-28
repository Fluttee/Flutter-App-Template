import 'dart:async';

/// How long a plan lasts, for its name on the paywall.
enum PlanKind {
  lifetime,
  yearly,
  sixMonths,
  threeMonths,
  twoMonths,
  monthly,
  weekly,

  /// A custom plan: the paywall shows [Plan.title].
  other;

  bool get renews => this != lifetime;
}

/// One plan of the store's current offering.
class Plan {
  const Plan({
    required this.id,
    required this.kind,
    required this.price,
    this.title = '',
  });

  /// Unique in the offering (RevenueCat's package id, like `$rc_monthly`).
  final String id;
  final PlanKind kind;

  /// The store's price with its currency, like `$4.99`. Never set in code.
  final String price;

  /// The store's name for it, for [PlanKind.other].
  final String title;
}

/// A product bought again and again, like a pack of coins or credits.
class Consumable {
  const Consumable({
    required this.id,
    required this.productId,
    required this.price,
  });

  /// Unique in its offering (RevenueCat's package id).
  final String id;

  /// The store's product id: it says what the purchase gives.
  final String productId;

  /// The store's price with its currency. Never set in code.
  final String price;
}

/// Hands out what one consumable gives. Completes once it is saved.
typedef DeliverConsumable = Future<void> Function(String productId);

/// How a purchase or a restore ended.
enum PurchaseResult {
  /// Paid: Pro is on, or a consumable was bought.
  purchased,

  /// Restored, Pro is on.
  restored,

  /// Restored, but there was nothing that turns Pro on.
  nothingToRestore,

  /// The user closed the store's sheet.
  cancelled,

  /// The store waits for the payment (a cash or slow method).
  pending,

  /// Paid, but Pro is not on yet: reopen the app or restore later.
  entitlementPending,

  /// The store refused: a declined payment, or purchases not allowed.
  notAllowed,

  /// No connection to the store.
  network,

  /// Not ready, or the plan is gone.
  unavailable,

  failed,
}

/// Pro, sold through the store. One entitlement turns it on.
abstract interface class PurchaseService {
  bool get isPro;

  /// Fires with [isPro] each time it changes.
  Stream<bool> get proChanges;

  /// The current offering's plans, best first. Empty when the store has
  /// none or cannot be reached. Never throws.
  Future<List<Plan>> loadPlans();

  /// Never throws.
  Future<PurchaseResult> buy(Plan plan);

  /// Never throws.
  Future<PurchaseResult> restore();

  /// The consumables in the store's [offering]. Empty when it has none or
  /// the store cannot be reached. Never throws.
  Future<List<Consumable>> loadConsumables(String offering);

  /// [PurchaseResult.purchased] once paid. What it gives comes through
  /// [deliverConsumables], not from here. Never throws.
  Future<PurchaseResult> buyConsumable(Consumable consumable);

  /// Gives each purchase of [productIds] to [deliver] once: after Buy, and
  /// at a later start for one paid while the app was closed (a pending
  /// payment) or before [deliver] finished. One that throws is tried
  /// again later. Purchases not started on this install (before it, or on
  /// another device of the same store account) are never given. One the
  /// app was closed on, after [deliver] and before its save, is given
  /// again at the next start.
  void deliverConsumables(Set<String> productIds, DeliverConsumable deliver);

  /// Ties this customer's purchases to the analytics' [appInstanceId].
  /// Never throws.
  Future<void> linkAnalytics(String appInstanceId);

  /// Names this customer by the [email] of their account. Never throws.
  Future<void> setEmail(String email);

  void dispose();
}

/// Purchases off: web, desktop, tests, and `Feature.purchases` off.
class NoPurchases implements PurchaseService {
  const NoPurchases();

  @override
  bool get isPro => false;

  @override
  Stream<bool> get proChanges => const Stream.empty();

  @override
  Future<List<Plan>> loadPlans() async => const [];

  @override
  Future<PurchaseResult> buy(Plan plan) async => PurchaseResult.unavailable;

  @override
  Future<PurchaseResult> restore() async => PurchaseResult.unavailable;

  @override
  Future<List<Consumable>> loadConsumables(String offering) async => const [];

  @override
  Future<PurchaseResult> buyConsumable(Consumable consumable) async =>
      PurchaseResult.unavailable;

  @override
  void deliverConsumables(Set<String> productIds, DeliverConsumable deliver) {}

  @override
  Future<void> linkAnalytics(String appInstanceId) async {}

  @override
  Future<void> setEmail(String email) async {}

  @override
  void dispose() {}
}

/// In memory, for tests and the sample data build: buying a plan turns
/// Pro on, unless [nextResult] says otherwise.
class MemoryPurchases implements PurchaseService {
  MemoryPurchases({
    this.plans = const [
      Plan(id: 'lifetime', kind: PlanKind.lifetime, price: r'$9.99'),
      Plan(id: 'monthly', kind: PlanKind.monthly, price: r'$1.99'),
    ],
    this._isPro = false,
    this.restorable = false,
    this.consumables = const [],
  });

  final List<Plan> plans;

  /// What [loadConsumables] gives, for any offering.
  final List<Consumable> consumables;
  Set<String> _deliverable = const {};
  DeliverConsumable? _deliver;

  /// Whether [restore] finds a purchase.
  bool restorable;

  /// What the next [buy] returns, then cleared. Null: purchased.
  PurchaseResult? nextResult;

  final _changes = StreamController<bool>.broadcast();
  bool _isPro;

  @override
  bool get isPro => _isPro;

  @override
  Stream<bool> get proChanges => _changes.stream;

  @override
  Future<List<Plan>> loadPlans() async => plans;

  @override
  Future<PurchaseResult> buy(Plan plan) async {
    final result = nextResult ?? PurchaseResult.purchased;
    nextResult = null;
    if (result == PurchaseResult.purchased) {
      _setPro(pro: true);
    }
    return result;
  }

  @override
  Future<PurchaseResult> restore() async {
    if (!restorable) {
      return PurchaseResult.nothingToRestore;
    }
    _setPro(pro: true);
    return PurchaseResult.restored;
  }

  @override
  Future<List<Consumable>> loadConsumables(String offering) async =>
      consumables;

  @override
  Future<PurchaseResult> buyConsumable(Consumable consumable) async {
    final result = nextResult ?? PurchaseResult.purchased;
    nextResult = null;
    final deliver = _deliver;
    if (result == PurchaseResult.purchased &&
        deliver != null &&
        _deliverable.contains(consumable.productId)) {
      await deliver(consumable.productId);
    }
    return result;
  }

  @override
  void deliverConsumables(Set<String> productIds, DeliverConsumable deliver) {
    _deliverable = productIds;
    _deliver = deliver;
  }

  void _setPro({required bool pro}) {
    if (pro != _isPro) {
      _isPro = pro;
      _changes.add(pro);
    }
  }

  /// What [linkAnalytics] was last given.
  String? analyticsId;

  @override
  Future<void> linkAnalytics(String appInstanceId) async =>
      analyticsId = appInstanceId;

  /// What [setEmail] was last given.
  String? email;

  @override
  Future<void> setEmail(String email) async => this.email = email;

  @override
  void dispose() => unawaited(_changes.close());
}
