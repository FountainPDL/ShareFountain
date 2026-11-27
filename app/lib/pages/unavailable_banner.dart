import 'package:flutter/material.dart';

import '../services/app_services.dart';

/// Shown when the transfer engine cannot run (web, tests, init failure).
class EngineBanner extends StatelessWidget {
  const EngineBanner({super.key, required this.services});

  final AppServices services;

  @override
  Widget build(BuildContext context) {
    if (services.engineAvailable) return const SizedBox.shrink();
    final reason = services.initError ??
        'File transfer is not available in this environment (for example a '
            'web browser). Use the Android or desktop app.';
    return Card(
      color: Theme.of(context).colorScheme.errorContainer,
      child: ListTile(
        leading: const Icon(Icons.info_outline),
        title: const Text('Transfers unavailable'),
        subtitle: Text(reason),
      ),
    );
  }
}
