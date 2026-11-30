import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../core/env/build_flags.dart';
import '../../../core/features/feature.dart';
import '../../../core/features/feature_flags.dart';
import '../../ads/ad_native_slot.dart';
import '../../app_scope.dart';

/// Debug and profile builds only (the route is left out of release): which
/// features run and why not, the ads, and a reset for the saved settings.
/// In English only, like any tool for developers.
class DevToolsScreen extends StatelessWidget {
  const DevToolsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final services = scope.services;
    final features = services.features;
    final ads = services.ads;
    return Scaffold(
      appBar: AppBar(title: const Text('Dev tools')),
      body: ListView(
        children: [
          const ListTile(
            title: Text('Sample data build'),
            subtitle: Text(sampleDataBuild ? 'Yes, .env ignored' : 'No'),
          ),
          const ListTile(title: Text('Features')),
          for (final feature in Feature.values)
            ListTile(
              dense: true,
              title: Text(feature.name),
              subtitle: feature.remoteSwitch
                  ? Text('Remote Config: ${feature.remoteOffKey}')
                  : null,
              trailing: Text(_stateText(features.stateOf(feature))),
            ),
          if (features.isOn(Feature.ads)) ...[
            const Divider(),
            StreamBuilder<void>(
              stream: ads.changes,
              builder: (context, _) => ListTile(
                title: const Text('Ads'),
                subtitle: Text(
                  'Status: ${ads.status.name}, '
                  'Pro: ${services.purchases.isPro}',
                ),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.fullscreen),
              title: const Text('Show interstitial'),
              subtitle: const Text('Skipped within the gap of the last one.'),
              onTap: () => _report(context, ads.showInterstitial()),
            ),
            ListTile(
              leading: const Icon(Icons.card_giftcard),
              title: const Text('Show rewarded'),
              onTap: () => _report(context, ads.showRewarded()),
            ),
            const AdNativeSlot(),
          ],
          if (features.isOn(Feature.review)) ...[
            const Divider(),
            ListTile(
              leading: const Icon(Icons.star_outline),
              title: const Text('Ask for a rating'),
              subtitle: const Text(
                'Skips the counts. The store may show nothing: Play only '
                'for apps installed from Play, iOS in debug always shows.',
              ),
              onTap: () => unawaited(services.review.requestReview()),
            ),
          ],
          const Divider(),
          ListTile(
            leading: const Icon(Icons.restart_alt),
            title: const Text('Reset settings'),
            subtitle: const Text('Theme and language back to the system.'),
            onTap: scope.settings.reset,
          ),
        ],
      ),
    );
  }
}

/// Shows what [result] ended with.
void _report(BuildContext context, Future<Object> result) {
  final messenger = ScaffoldMessenger.of(context);
  unawaited(
    result.then(
      (value) => messenger.showSnackBar(
        SnackBar(
          content: Text('Result: ${value is Enum ? value.name : value}'),
        ),
      ),
    ),
  );
}

String _stateText(FeatureState state) => switch (state) {
  FeatureState.on => 'On',
  FeatureState.offInCode => 'Off in appFeatures',
  FeatureState.missingConfig => 'Off: no config (.env, Firebase) or platform',
  FeatureState.offRemotely => 'Off by Remote Config',
};
