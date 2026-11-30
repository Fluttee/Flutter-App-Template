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

/// How a purchase or a restore ended.
enum PurchaseResult {
  /// Pro is on.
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
  });

  final List<Plan> plans;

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

  void _setPro({required bool pro}) {
    if (pro != _isPro) {
      _isPro = pro;
      _changes.add(pro);
    }
  }

  @override
  void dispose() => unawaited(_changes.close());
}
