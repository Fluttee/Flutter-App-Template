import 'package:material_ui/material_ui.dart';

import '../../../core/env/build_flags.dart';
import '../../../core/features/feature.dart';
import '../../../core/features/feature_flags.dart';
import '../../app_scope.dart';

/// Debug and profile builds only (the route is left out of release): which
/// features run and why not, and a reset for the saved settings. In
/// English only, like any tool for developers.
class DevToolsScreen extends StatelessWidget {
  const DevToolsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final features = scope.services.features;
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

String _stateText(FeatureState state) => switch (state) {
  FeatureState.on => 'On',
  FeatureState.offInCode => 'Off in appFeatures',
  FeatureState.missingConfig => 'Off: no config (.env, Firebase)',
  FeatureState.offRemotely => 'Off by Remote Config',
};
