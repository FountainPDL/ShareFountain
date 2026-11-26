import 'package:flutter/material.dart';

import '../config/brand_config.dart';
import '../settings/app_settings.dart';
import 'page_scaffold.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key, required this.brand, required this.settings});

  final BrandConfig brand;
  final AppSettings settings;

  static String _themeLabel(ThemeChoice choice) {
    switch (choice) {
      case ThemeChoice.system:
        return 'System';
      case ThemeChoice.light:
        return 'Light';
      case ThemeChoice.dark:
        return 'Dark';
      case ThemeChoice.amoled:
        return 'AMOLED';
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return PageBody(
      children: [
        Text('Appearance', style: text.titleLarge),
        const SizedBox(height: 8),
        ListenableBuilder(
          listenable: settings,
          builder: (context, _) {
            return SegmentedButton<ThemeChoice>(
              segments: [
                for (final c in ThemeChoice.values)
                  ButtonSegment(value: c, label: Text(_themeLabel(c))),
              ],
              selected: {settings.theme},
              onSelectionChanged: (s) => settings.theme = s.first,
            );
          },
        ),
        const SizedBox(height: 8),
        const Text('Theme changes are not saved between launches yet.'),
        const SizedBox(height: 24),
        Text('About', style: text.titleLarge),
        const SizedBox(height: 8),
        Card(
          child: ListTile(
            title: Text(brand.appName),
            subtitle: const Text(
              'Version 0.1.0 (Phase 0 foundation)\n'
              'Name, tagline and colours come from assets/config/brand.json.',
            ),
            isThreeLine: true,
          ),
        ),
      ],
    );
  }
}
