import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:purchases_flutter/purchases_flutter.dart' as rc;

import '../../domain/purchases/purchase_service.dart';
import '../../domain/settings/settings_store.dart';

/// Pro through RevenueCat. Until RevenueCat answers (offline, or at start)
/// Pro comes from the last answer saved on the device, with its expiry, so
/// a Pro user sees no ads in that time and a lapsed one does not stay Pro.
class RevenueCatPurchases implements PurchaseService {
  RevenueCatPurchases._(this._store, this._entitlement, this._isPro);

  /// Reads the saved Pro state, then starts RevenueCat without waiting for
  /// it. [apiKey] is the platform's public SDK key.
  static Future<RevenueCatPurchases> start({
    required String apiKey,
    required String entitlement,
    required SettingsStore store,
  }) async {
    final purchases = RevenueCatPurchases._(
      store,
      entitlement,
      await readSavedPro(store),
    );
    unawaited(purchases._configure(apiKey));
    return purchases;
  }

  /// Saved as `lifetime` or the expiry in ISO 8601.
  static const savedProKey = 'pro_until';
  static const _lifetime = 'lifetime';

  final SettingsStore _store;
  final String _entitlement;
  final _changes = StreamController<bool>.broadcast();
  final Map<String, rc.Package> _packages = {};
  bool _isPro;
  bool _configured = false;
  bool _disposed = false;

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
      if (_disposed) {
        return;
      }
      _configured = true;
      rc.Purchases.addCustomerInfoUpdateListener(_customerInfoChanged);
      _customerInfoChanged(await rc.Purchases.getCustomerInfo());
    } on Object catch (error) {
      // Offline with nothing cached: the saved state holds meanwhile.
      debugPrint('RevenueCat did not start: $error');
    }
  }

  /// Returns whether Pro is on, and saves it with its expiry.
  bool _customerInfoChanged(rc.CustomerInfo info) {
    if (_disposed) {
      return false;
    }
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
  Future<PurchaseResult> buy(Plan plan) async {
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
  Future<PurchaseResult> restore() async {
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
