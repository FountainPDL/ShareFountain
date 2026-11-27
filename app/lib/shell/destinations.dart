import 'package:flutter/material.dart';
import 'package:sf_core/sf_core.dart';

class AppDestination {
  const AppDestination({
    required this.label,
    required this.icon,
    required this.selectedIcon,
  });

  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

const List<AppDestination> destinations = [
  AppDestination(
    label: 'Home',
    icon: Icons.home_outlined,
    selectedIcon: Icons.home,
  ),
  AppDestination(
    label: 'Send',
    icon: Icons.upload_outlined,
    selectedIcon: Icons.upload,
  ),
  AppDestination(
    label: 'Receive',
    icon: Icons.download_outlined,
    selectedIcon: Icons.download,
  ),
  AppDestination(
    label: 'Nearby',
    icon: Icons.radar_outlined,
    selectedIcon: Icons.radar,
  ),
  AppDestination(
    label: 'Files',
    icon: Icons.folder_outlined,
    selectedIcon: Icons.folder,
  ),
  AppDestination(
    label: 'Apps',
    icon: Icons.apps_outlined,
    selectedIcon: Icons.apps,
  ),
  AppDestination(
    label: 'Transfers',
    icon: Icons.swap_vert_outlined,
    selectedIcon: Icons.swap_vert,
  ),
  AppDestination(
    label: 'Tools',
    icon: Icons.build_outlined,
    selectedIcon: Icons.build,
  ),
  AppDestination(
    label: 'Settings',
    icon: Icons.settings_outlined,
    selectedIcon: Icons.settings,
  ),
];

const int sendIndex = 1;
const int receiveIndex = 2;
const int nearbyIndex = 3;
const int transfersIndex = 6;
const int toolsIndex = 7;
const int settingsIndex = 8;

/// Describes a feature that is not implemented yet.
class PlannedFeature {
  const PlannedFeature({
    required this.title,
    required this.summary,
    required this.phase,
    required this.needs,
  });

  final String title;
  final String summary;
  final String phase;
  final List<CapabilityId> needs;
}

const Map<String, PlannedFeature> plannedFeatures = {
  'Files': PlannedFeature(
    title: 'Files',
    summary: 'Browse storage, preview media and documents, search, '
        'compress and manage files.',
    phase: 'Phase 3 - File management',
    needs: [CapabilityId.nativeFileBrowser],
  ),
  'Apps': PlannedFeature(
    title: 'Apps',
    summary: 'List installed apps, extract APKs and split packages with a '
        'hashed export manifest, within what Android allows.',
    phase: 'Phase 4 - App transfer',
    needs: [
      CapabilityId.installedAppBrowser,
      CapabilityId.apkExtraction,
      CapabilityId.appInstallFlow,
    ],
  ),
};
