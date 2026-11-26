import 'package:flutter/material.dart';
import 'package:sf_core/sf_core.dart';

import '../shell/destinations.dart';
import 'page_scaffold.dart';
import 'support_chip.dart';

/// Honest placeholder for a feature that is not built yet: it says so,
/// names the phase, and shows what this platform could support.
class PlannedFeaturePage extends StatelessWidget {
  const PlannedFeaturePage({
    super.key,
    required this.feature,
    required this.capabilities,
  });

  final PlannedFeature feature;
  final CapabilityRegistry capabilities;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return PageBody(
      children: [
        Text(feature.title, style: text.headlineSmall),
        const SizedBox(height: 8),
        Text(feature.summary),
        const SizedBox(height: 16),
        Card(
          child: ListTile(
            leading: const Icon(Icons.construction),
            title: const Text('Not implemented yet'),
            subtitle: Text('Planned: ${feature.phase}'),
          ),
        ),
        const SizedBox(height: 8),
        Text('Needs on this platform', style: text.titleMedium),
        const SizedBox(height: 8),
        for (final id in feature.needs) CapabilityTile(entry: capabilities[id]),
      ],
    );
  }
}
