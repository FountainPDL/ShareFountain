import 'package:flutter/material.dart';
import 'package:sf_core/sf_core.dart';

import '../platform/platform_detect.dart';
import 'page_scaffold.dart';
import 'support_chip.dart';

class ToolsPage extends StatelessWidget {
  const ToolsPage({super.key, required this.capabilities});

  final CapabilityRegistry capabilities;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return PageBody(
      children: [
        Text('Capability registry', style: text.headlineSmall),
        const SizedBox(height: 4),
        Text(
          'What ${platformLabel(capabilities.platform)} can support in '
          'principle, and whether this build implements it. Runtime checks '
          'for permissions and OS version arrive with the platform adapters.',
        ),
        const SizedBox(height: 16),
        for (final entry in capabilities.all) CapabilityTile(entry: entry),
      ],
    );
  }
}
