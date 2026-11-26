import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:sf_core/sf_core.dart';

import '../config/brand_config.dart';
import '../platform/platform_detect.dart';
import 'page_scaffold.dart';

class HomePage extends StatelessWidget {
  const HomePage({
    super.key,
    required this.brand,
    required this.capabilities,
    required this.onOpenTools,
  });

  final BrandConfig brand;
  final CapabilityRegistry capabilities;
  final VoidCallback onOpenTools;

  String get _buildMode {
    if (kReleaseMode) return 'release';
    if (kProfileMode) return 'profile';
    return 'debug';
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final supported = capabilities.countPotential(SupportLevel.supported);
    final limited = capabilities.countPotential(SupportLevel.limited);
    final unsupported = capabilities.countPotential(SupportLevel.unsupported);

    return PageBody(
      children: [
        Text(brand.appName, style: text.headlineMedium),
        const SizedBox(height: 4),
        Text(brand.tagline, style: text.bodyLarge),
        const SizedBox(height: 16),
        Card(
          child: ListTile(
            leading: const Icon(Icons.devices),
            title: Text(platformLabel(capabilities.platform)),
            subtitle: Text('Running a $_buildMode build.'),
          ),
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Capabilities on this platform', style: text.titleMedium),
                const SizedBox(height: 8),
                Text(
                  '$supported supported, $limited limited by the OS, '
                  '$unsupported unavailable. '
                  '${capabilities.implementedCount} implemented in this build.',
                ),
                const SizedBox(height: 12),
                FilledButton.tonal(
                  onPressed: onOpenTools,
                  child: const Text('View capability registry'),
                ),
              ],
            ),
          ),
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Project status', style: text.titleMedium),
                const SizedBox(height: 8),
                const Text(
                  'Phase 0 foundation. The transfer engine, discovery and '
                  'file operations are not implemented yet, so there is '
                  'nothing to send or receive in this build. Each section '
                  'in the menu describes what it will do.',
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
