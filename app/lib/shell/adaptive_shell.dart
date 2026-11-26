import 'package:flutter/material.dart';
import 'package:sf_core/sf_core.dart';

import '../config/brand_config.dart';
import '../pages/home_page.dart';
import '../pages/planned_feature_page.dart';
import '../pages/settings_page.dart';
import '../pages/tools_page.dart';
import '../settings/app_settings.dart';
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
    required this.capabilities,
  });

  final BrandConfig brand;
  final AppSettings settings;
  final CapabilityRegistry capabilities;

  @override
  State<AdaptiveShell> createState() => _AdaptiveShellState();
}

class _AdaptiveShellState extends State<AdaptiveShell> {
  int _index = 0;

  static const double _railBreakpoint = 840;
  static const double _extendedBreakpoint = 1100;

  void _select(int index) => setState(() => _index = index);

  Widget _page() {
    final label = destinations[_index].label;
    switch (_index) {
      case 0:
        return HomePage(
          brand: widget.brand,
          capabilities: widget.capabilities,
          onOpenTools: () => _select(toolsIndex),
        );
      case toolsIndex:
        return ToolsPage(capabilities: widget.capabilities);
      case settingsIndex:
        return SettingsPage(brand: widget.brand, settings: widget.settings);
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
