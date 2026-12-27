import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/features/feature.dart';
import '../../../domain/purchases/purchase_service.dart';
import '../../../domain/usage/app_events.dart';
import '../../app_scope.dart';
import '../../l10n.dart';
import '../../open_link.dart';
import '../../router/app_router.dart';
import '../../theme/app_colors.dart';

/// The paywall: what Pro gives, the store's plans, Continue and Restore.
/// Prices come from the store, never from code. The stores ask for the
/// renewal terms and the privacy and terms links on this screen.
class ProScreen extends StatefulWidget {
  const ProScreen({super.key});

  @override
  State<ProScreen> createState() => _ProScreenState();
}

class _ProScreenState extends State<ProScreen> {
  late final PurchaseService _purchases;
  late final AppEvents _events;
  late final StreamSubscription<bool> _proChanges;
  List<Plan>? _plans;
  Plan? _picked;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final services = AppScope.read(context).services;
    _purchases = services.purchases;
    _events = AppEvents(services.analytics);
    if (!_purchases.isPro) {
      unawaited(_events.proView());
    }
    _proChanges = _purchases.proChanges.listen((_) => setState(() {}));
    unawaited(_loadPlans());
  }

  Future<void> _loadPlans() async {
    setState(() => _plans = null);
    final plans = await _purchases.loadPlans();
    if (mounted) {
      setState(() {
        _plans = plans;
        _picked = plans.firstOrNull;
      });
    }
  }

  @override
  void dispose() {
    unawaited(_proChanges.cancel());
    super.dispose();
  }

  Future<void> _run(
    Future<PurchaseResult> Function() action,
    Future<void> Function(PurchaseResult) log,
  ) async {
    if (_busy) {
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    final l10n = context.l10n;
    setState(() => _busy = true);
    final result = await action();
    unawaited(log(result));
    if (mounted) {
      setState(() => _busy = false);
    }
    final message = _messageOf(l10n, result);
    // On this screen the thank you says it.
    final thanked =
        _purchases.isPro &&
        mounted &&
        (ModalRoute.of(context)?.isActive ?? true);
    if (message != null && !thanked && messenger.mounted) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(message)));
    }
  }

  void _close() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRoutes.home);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final services = AppScope.of(context).services;
    final env = services.env;
    final pro = _purchases.isPro;
    final plans = _plans;
    final picked = _picked;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.proTitle)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (services.features.isOn(Feature.ads))
              ListTile(
                leading: const Icon(Icons.block),
                title: Text(l10n.proBenefitNoAds),
              ),
            const SizedBox(height: 8),
            if (pro) ...[
              Semantics(
                liveRegion: true,
                child: ListTile(
                  leading: Icon(
                    Icons.verified,
                    color: theme.colorScheme.primary,
                  ),
                  title: Text(l10n.proActive),
                ),
              ),
              const SizedBox(height: 16),
              FilledButton(onPressed: _close, child: Text(l10n.actionDone)),
            ] else if (plans == null)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (plans.isEmpty)
              ListTile(
                leading: Icon(
                  Icons.cloud_off_outlined,
                  color: AppColors.of(context).warning,
                ),
                title: Text(l10n.proPlansFailed),
                trailing: TextButton(
                  onPressed: _loadPlans,
                  child: Text(l10n.actionTryAgain),
                ),
              )
            else ...[
              RadioGroup<Plan>(
                groupValue: picked,
                onChanged: (plan) {
                  if (!_busy) {
                    setState(() => _picked = plan);
                  }
                },
                child: Column(
                  children: [
                    for (final plan in plans)
                      RadioListTile<Plan>(
                        value: plan,
                        title: Text(_nameOf(l10n, plan)),
                        subtitle: Text(
                          plan.kind.renews ? l10n.planRenews : l10n.planOneTime,
                        ),
                        secondary: Text(
                          plan.price,
                          style: theme.textTheme.titleMedium,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _busy || picked == null
                    ? null
                    : () => _run(() => _purchases.buy(picked), _events.proBuy),
                icon: _busy ? const _Spinner() : null,
                label: Text(_busy ? l10n.purchaseBusy : l10n.proContinue),
              ),
            ],
            if (!pro) ...[
              const SizedBox(height: 8),
              TextButton(
                onPressed: _busy
                    ? null
                    : () => _run(_purchases.restore, _events.proRestore),
                child: Text(
                  // With no plans there is no Continue button to say it.
                  _busy && picked == null ? l10n.purchaseBusy : l10n.proRestore,
                ),
              ),
            ],
            if (plans?.any((plan) => plan.kind.renews) ?? false)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  l10n.proRenewTerms,
                  style: theme.textTheme.bodySmall,
                  textAlign: TextAlign.center,
                ),
              ),
            Wrap(
              alignment: WrapAlignment.center,
              children: [
                if (env.privacyUrl.isNotEmpty)
                  TextButton(
                    onPressed: () => openLink(context, env.privacyUrl),
                    child: Text(l10n.settingsPrivacy),
                  ),
                if (env.termsUrl.isNotEmpty)
                  TextButton(
                    onPressed: () => openLink(context, env.termsUrl),
                    child: Text(l10n.settingsTerms),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Beside the button's text while the store works.
class _Spinner extends StatelessWidget {
  const _Spinner();

  @override
  Widget build(BuildContext context) => const SizedBox.square(
    dimension: 18,
    child: CircularProgressIndicator(strokeWidth: 2.5),
  );
}

String _nameOf(AppLocalizations l10n, Plan plan) => switch (plan.kind) {
  PlanKind.lifetime => l10n.planLifetime,
  PlanKind.yearly => l10n.planYearly,
  PlanKind.sixMonths => l10n.planSixMonths,
  PlanKind.threeMonths => l10n.planThreeMonths,
  PlanKind.twoMonths => l10n.planTwoMonths,
  PlanKind.monthly => l10n.planMonthly,
  PlanKind.weekly => l10n.planWeekly,
  PlanKind.other => plan.title.isEmpty ? plan.id : plan.title,
};

/// Null when the user closed the store's sheet: they know.
String? _messageOf(AppLocalizations l10n, PurchaseResult result) =>
    switch (result) {
      PurchaseResult.purchased => l10n.purchaseDone,
      PurchaseResult.restored => l10n.purchaseRestored,
      PurchaseResult.nothingToRestore => l10n.purchaseNothingToRestore,
      PurchaseResult.cancelled => null,
      PurchaseResult.pending => l10n.purchasePending,
      PurchaseResult.entitlementPending => l10n.purchaseEntitlementPending,
      PurchaseResult.notAllowed => l10n.purchaseNotAllowed,
      PurchaseResult.network => l10n.purchaseNetwork,
      PurchaseResult.unavailable => l10n.purchaseUnavailable,
      PurchaseResult.failed => l10n.purchaseFailed,
    };
