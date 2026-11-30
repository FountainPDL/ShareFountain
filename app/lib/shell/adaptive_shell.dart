import 'package:flutter/material.dart';
import 'package:sf_core/sf_core.dart';
import 'package:sf_net/sf_net.dart' show formatFingerprint;

import '../config/brand_config.dart';
import '../pages/home_page.dart';
import '../pages/nearby_page.dart';
import '../pages/planned_feature_page.dart';
import '../pages/receive_page.dart';
import '../pages/send_page.dart';
import '../pages/settings_page.dart';
import '../pages/tools_page.dart';
import '../pages/transfers_page.dart';
import '../services/app_services.dart';
import '../settings/app_settings.dart';
import '../util/format.dart';
import 'destinations.dart';

/// Navigation shell.
///
/// Wide windows (desktop, tablets, web) get a navigation rail; narrow
/// screens (phones) get a navigation drawer so all nine sections stay
/// reachable without cramming them into a bottom bar.
class AdaptiveShell extends StatefulWidget {
  const AdaptiveShell({
    super.key,
    required this.brand,
    required this.settings,
    required this.services,
    required this.capabilities,
  });

  final BrandConfig brand;
  final AppSettings settings;
  final AppServices services;
  final CapabilityRegistry capabilities;

  @override
  State<AdaptiveShell> createState() => _AdaptiveShellState();
}

class _AdaptiveShellState extends State<AdaptiveShell> {
  int _index = 0;
  final Set<PendingOffer> _shown = {};

  static const double _railBreakpoint = 840;
  static const double _extendedBreakpoint = 1100;

  @override
  void initState() {
    super.initState();
    widget.services.addListener(_onServices);
  }

  @override
  void dispose() {
    widget.services.removeListener(_onServices);
    super.dispose();
  }

  void _select(int index) => setState(() => _index = index);

  /// Shows an approval dialog for each new incoming transfer, on any page.
  void _onServices() {
    for (final pending in widget.services.pendingOffers) {
      if (_shown.add(pending)) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _showOffer(pending);
        });
      }
    }
  }

  Future<void> _showOffer(PendingOffer pending) async {
    final offer = pending.offer;
    final accepted = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          scrollable: true,
          title: const Text('Incoming files'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${offer.senderName} (${offer.senderAddress}) wants to send '
                '${offer.files.length} file(s), ${formatBytes(offer.totalBytes)}.',
              ),
              const SizedBox(height: 12),
              if (offer.trusted) ...[
                Row(
                  children: [
                    const Icon(Icons.verified_user, size: 20),
                    const SizedBox(width: 8),
                    Text(
                      'Trusted device',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                const Text(
                  'You verified this device before. Its identity was proven '
                  'cryptographically, so no code comparison is needed.',
                ),
              ] else ...[
                Text(
                  'Security code',
                  style: Theme.of(context).textTheme.labelLarge,
                ),
                Text(
                  formatSecurityCode(offer.securityCode),
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                const SizedBox(height: 4),
                const Text(
                  'New device. Accept only if the sender\'s screen shows the '
                  'same code; a different code means someone may be '
                  'intercepting.',
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: pending.trustRequested,
                  onChanged: (v) =>
                      setDialogState(() => pending.trustRequested = v ?? false),
                  title: const Text('Trust this device'),
                  subtitle: const Text(
                    'Skip the code check next time (only after the codes '
                    'matched).',
                  ),
                ),
              ],
              const SizedBox(height: 8),
              Text(
                'Device ID ${formatFingerprint(offer.senderFingerprint)}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 8),
              Text(
                '${offer.files.take(5).map((f) => f.path).join('\n')}'
                '${offer.files.length > 5 ? '\n...' : ''}',
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Decline'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Accept'),
            ),
          ],
        ),
      ),
    );
    pending.respond(accepted ?? false);
    if (mounted && (accepted ?? false)) _select(transfersIndex);
  }

  Widget _page() {
    final label = destinations[_index].label;
    switch (_index) {
      case 0:
        return HomePage(
          brand: widget.brand,
          capabilities: widget.capabilities,
          onOpenTools: () => _select(toolsIndex),
          onNavigate: _select,
        );
      case sendIndex:
        return SendPage(
          services: widget.services,
          onSent: () => _select(transfersIndex),
        );
      case receiveIndex:
        return ReceivePage(services: widget.services);
      case nearbyIndex:
        return NearbyPage(
          services: widget.services,
          onSendTo: (peer) {
            widget.services.selectPeer(peer.id);
            _select(sendIndex);
          },
        );
      case transfersIndex:
        return TransfersPage(services: widget.services);
      case toolsIndex:
        return ToolsPage(capabilities: widget.capabilities);
      case settingsIndex:
        return SettingsPage(
          brand: widget.brand,
          settings: widget.settings,
          services: widget.services,
        );
      default:
        return PlannedFeaturePage(
          feature: plannedFeatures[label]!,
          capabilities: widget.capabilities,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final title = destinations[_index].label;

    if (width >= _railBreakpoint) {
      final extended = width >= _extendedBreakpoint;
      return Scaffold(
        body: SafeArea(
          child: Row(
            children: [
              NavigationRail(
                extended: extended,
                selectedIndex: _index,
                onDestinationSelected: _select,
                labelType: extended
                    ? NavigationRailLabelType.none
                    : NavigationRailLabelType.all,
                leading: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    widget.brand.appName,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                destinations: [
                  for (final d in destinations)
                    NavigationRailDestination(
                      icon: Icon(d.icon),
                      selectedIcon: Icon(d.selectedIcon),
                      label: Text(d.label),
                    ),
                ],
              ),
              const VerticalDivider(width: 1),
              Expanded(child: _page()),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: Text(title)),
      drawer: NavigationDrawer(
        selectedIndex: _index,
        onDestinationSelected: (i) {
          Navigator.of(context).pop();
          _select(i);
        },
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(28, 24, 16, 8),
            child: Text(
              widget.brand.appName,
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ),
          for (final d in destinations)
            NavigationDrawerDestination(
              icon: Icon(d.icon),
              selectedIcon: Icon(d.selectedIcon),
              label: Text(d.label),
            ),
        ],
      ),
      body: SafeArea(child: _page()),
    );
  }
}
