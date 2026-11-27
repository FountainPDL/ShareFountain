import 'package:flutter/material.dart';

import '../services/app_services.dart';
import 'page_scaffold.dart';
import 'unavailable_banner.dart';

class ReceivePage extends StatefulWidget {
  const ReceivePage({super.key, required this.services});

  final AppServices services;

  @override
  State<ReceivePage> createState() => _ReceivePageState();
}

class _ReceivePageState extends State<ReceivePage> {
  @override
  void initState() {
    super.initState();
    widget.services.refreshAddresses();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return ListenableBuilder(
      listenable: widget.services,
      builder: (context, _) {
        final services = widget.services;
        return PageBody(
          children: [
            Text('Receive files', style: text.headlineSmall),
            const SizedBox(height: 12),
            EngineBanner(services: services),
            Card(
              child: SwitchListTile(
                title: const Text('Ready to receive'),
                subtitle: Text(
                  services.receiving
                      ? 'Visible to nearby devices as "${services.deviceName}".'
                      : 'Switch on so other devices can find and send to you.',
                ),
                value: services.receiving,
                onChanged: services.engineAvailable
                    ? (value) => services.setReceiving(value)
                    : null,
              ),
            ),
            if (services.receiveError != null)
              Card(
                color: Theme.of(context).colorScheme.errorContainer,
                child: ListTile(
                  leading: const Icon(Icons.error_outline),
                  title: Text(services.receiveError!),
                ),
              ),
            if (services.receiving)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Your address', style: text.titleMedium),
                      const SizedBox(height: 8),
                      if (services.localAddresses.isEmpty)
                        const Text(
                          'No network address found. Connect to Wi-Fi or '
                          'turn on a hotspot.',
                        ),
                      for (final address in services.localAddresses)
                        SelectableText('$address : ${services.receivePort}'),
                      const SizedBox(height: 8),
                      const Text(
                        'If the sender cannot see this device, they can type '
                        'the address above on the Send page.',
                      ),
                    ],
                  ),
                ),
              ),
            FutureBuilder<String>(
              future: services.describeReceiveDir(),
              builder: (context, snapshot) {
                return Card(
                  child: ListTile(
                    leading: const Icon(Icons.folder_open),
                    title: const Text('Files are saved to'),
                    subtitle: SelectableText(snapshot.data ?? '...'),
                  ),
                );
              },
            ),
            const SizedBox(height: 8),
            const Text(
              'Every incoming transfer asks for your approval first. Files '
              'are checked with SHA-256 and only reported complete when they '
              'match. Keep the app open while receiving.',
            ),
          ],
        );
      },
    );
  }
}
