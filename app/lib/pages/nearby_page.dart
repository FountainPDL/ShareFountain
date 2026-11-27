import 'package:flutter/material.dart';
import 'package:sf_net/sf_net.dart';

import '../services/app_services.dart';
import 'page_scaffold.dart';
import 'unavailable_banner.dart';

class NearbyPage extends StatelessWidget {
  const NearbyPage({
    super.key,
    required this.services,
    required this.onSendTo,
  });

  final AppServices services;
  final void Function(PeerInfo peer) onSendTo;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return ListenableBuilder(
      listenable: services,
      builder: (context, _) {
        return PageBody(
          children: [
            Text('Nearby devices', style: text.headlineSmall),
            const SizedBox(height: 12),
            EngineBanner(services: services),
            if (services.discoveryError != null)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.warning_amber_outlined),
                  title: Text(services.discoveryError!),
                ),
              ),
            if (services.engineAvailable && services.peers.isEmpty)
              const Card(
                child: ListTile(
                  leading: Icon(Icons.radar),
                  title: Text('Looking for devices...'),
                  subtitle: Text(
                    'A device appears here while it has Receive switched on '
                    'and is on the same network. Some Wi-Fi networks and '
                    'hotspots block discovery; use the address on the Send '
                    'page then.',
                  ),
                ),
              ),
            for (final peer in services.peers)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.devices),
                  title: Text(peer.name),
                  subtitle: Text('${peer.platform} - ${peer.host}:${peer.port}'),
                  trailing: FilledButton.tonal(
                    onPressed: () => onSendTo(peer),
                    child: const Text('Send'),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
