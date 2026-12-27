import 'dart:async';

import 'package:flutter_app_template/src/core/env/app_env.dart';
import 'package:flutter_app_template/src/domain/ads/ad_service.dart';
import 'package:flutter_app_template/src/domain/purchases/purchase_service.dart';
import 'package:flutter_app_template/src/domain/usage/analytics.dart';
import 'package:flutter_app_template/src/presentation/router/app_router.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/test_app.dart';

/// Purchases on: a RevenueCat key in `.env`.
final _env = AppEnv.fromMap(const {
  'REVENUECAT_ANDROID_KEY': 'goog_x',
  'PRIVACY_URL': 'https://example.com/privacy',
  'TERMS_URL': 'https://example.com/terms',
});

void main() {
  testWidgets('Settings opens the paywall, buying turns Pro on', (
    tester,
  ) async {
    final purchases = MemoryPurchases();
    await pumpTestApp(
      tester,
      location: AppRoutes.settings,
      services: testServices(env: _env, purchases: purchases),
    );
    expect(find.text('On'), findsNothing);

    await tester.tap(find.text('Pro'));
    await tester.pumpAndSettle();
    expect(find.text('Lifetime'), findsOneWidget);
    expect(find.text(r'$9.99'), findsOneWidget);
    expect(find.text('Monthly'), findsOneWidget);
    expect(find.text('Privacy policy'), findsOneWidget);
    expect(find.text('Terms of use'), findsOneWidget);
    expect(
      find.text(
        'Subscriptions renew until you cancel them in your store account.',
      ),
      findsOneWidget,
    );

    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(purchases.isPro, isTrue);
    expect(find.byType(SnackBar), findsNothing);
    expect(find.text('Pro is on. Thank you!'), findsOneWidget);
    expect(find.text('Continue'), findsNothing);
    expect(find.text('Restore purchases'), findsNothing);

    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.text('On'), findsOneWidget);
  });

  testWidgets('buying spins until the store answers', (tester) async {
    final purchases = _SlowStore();
    await pumpTestApp(
      tester,
      location: AppRoutes.settings,
      services: testServices(env: _env, purchases: purchases),
    );
    await tester.tap(find.text('Pro'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue'));
    await tester.pump();
    expect(find.text('Processing…'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    // A second tap buys nothing more.
    await tester.tap(find.text('Processing…'));
    await tester.pump();
    expect(purchases.asked, 1);

    purchases.answer.complete();
    await tester.pumpAndSettle();
    expect(find.text('Pro is on. Thank you!'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('left too soon, it still says how it ended', (tester) async {
    final purchases = _SlowStore();
    await pumpTestApp(
      tester,
      location: AppRoutes.settings,
      services: testServices(env: _env, purchases: purchases),
    );
    await tester.tap(find.text('Pro'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue'));
    await tester.pump();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Processing…'), findsNothing);

    purchases.answer.complete();
    await tester.pumpAndSettle();
    expect(find.widgetWithText(SnackBar, 'Pro is on.'), findsOneWidget);
  });

  testWidgets('with no plans, Restore says it is working', (tester) async {
    final purchases = _SlowStore(plans: const []);
    await pumpTestApp(
      tester,
      location: AppRoutes.settings,
      services: testServices(env: _env, purchases: purchases),
    );
    await tester.tap(find.text('Pro'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Restore purchases'));
    await tester.pump();
    expect(find.text('Processing…'), findsOneWidget);

    purchases.answer.complete();
    await tester.pumpAndSettle();
    expect(find.text('No purchases to restore.'), findsOneWidget);
    expect(find.text('Restore purchases'), findsOneWidget);
  });

  testWidgets('a cancelled purchase says nothing, restore says why not', (
    tester,
  ) async {
    final purchases = MemoryPurchases()..nextResult = PurchaseResult.cancelled;
    final analytics = MemoryAnalytics();
    await pumpTestApp(
      tester,
      location: AppRoutes.pro,
      services: testServices(
        env: _env,
        purchases: purchases,
        analytics: analytics,
      ),
    );

    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsNothing);
    expect(purchases.isPro, isFalse);

    await tester.tap(find.text('Restore purchases'));
    await tester.pumpAndSettle();
    expect(find.text('No purchases to restore.'), findsOneWidget);
    expect(
      [for (final event in analytics.events) event.name],
      ['pro_view', 'pro_buy', 'pro_restore'],
    );
    expect(
      [for (final event in analytics.events) event.params['result']],
      [null, 'cancelled', 'nothingToRestore'],
    );
  });

  testWidgets('no plans: says so and tries again', (tester) async {
    final purchases = MemoryPurchases(plans: const []);
    await pumpTestApp(
      tester,
      location: AppRoutes.pro,
      services: testServices(env: _env, purchases: purchases),
    );
    expect(find.text("Couldn't load plans."), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
  });

  testWidgets('the Pro row needs purchases on', (tester) async {
    await pumpTestApp(tester, location: AppRoutes.settings);
    expect(find.text('Pro'), findsNothing);
  });

  testWidgets('Ad privacy shows when consent can be changed', (tester) async {
    final ads = MemoryAds(privacyOptionsRequired: true);
    await pumpTestApp(
      tester,
      location: AppRoutes.settings,
      services: testServices(ads: ads),
    );
    await tester.tap(find.text('Ad privacy'));
    await tester.pumpAndSettle();
    expect(ads.privacyFormsShown, 1);

    await pumpTestApp(tester, location: AppRoutes.settings);
    expect(find.text('Ad privacy'), findsNothing);
  });
}

/// Answers once told to.
class _SlowStore extends MemoryPurchases {
  _SlowStore({super.plans});

  final answer = Completer<void>();
  int asked = 0;

  @override
  Future<PurchaseResult> buy(Plan plan) async {
    asked++;
    await answer.future;
    return super.buy(plan);
  }

  @override
  Future<PurchaseResult> restore() async {
    await answer.future;
    return super.restore();
  }
}
