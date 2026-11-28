import 'package:flutter/material.dart';

import '../config/brand_config.dart';
import '../services/app_services.dart';
import '../settings/app_settings.dart';
import 'page_scaffold.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({
    super.key,
    required this.brand,
    required this.settings,
    required this.services,
  });

  final BrandConfig brand;
  final AppSettings settings;
  final AppServices services;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late final TextEditingController _name =
      TextEditingController(text: widget.services.deviceName);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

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
    final settings = widget.settings;
    final services = widget.services;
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
        Text('This device', style: text.titleLarge),
        const SizedBox(height: 8),
        TextField(
          controller: _name,
          enabled: services.engineAvailable,
          maxLength: 40,
          decoration: const InputDecoration(
            labelText: 'Device name (shown to other devices)',
            border: OutlineInputBorder(),
          ),
          onSubmitted: services.setDeviceName,
        ),
        ListenableBuilder(
          listenable: services,
          builder: (context, _) {
            if (!services.supportsDownloadsFolder) {
              return const SizedBox.shrink();
            }
            return SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Save received files in Downloads'),
              subtitle: Text(
                services.useDownloads
                    ? 'Saving to Downloads/ShareFountain.'
                    : 'Needs "All files access". Otherwise files go to the '
                        'app\'s own folder.',
              ),
              value: services.useDownloads,
              onChanged: services.engineAvailable
                  ? (v) => services.setUseDownloads(v)
                  : null,
            );
          },
        ),
        const SizedBox(height: 24),
        Text('About', style: text.titleLarge),
        const SizedBox(height: 8),
        Card(
          child: ListTile(
            title: Text(widget.brand.appName),
            subtitle: const Text(
              'Version 0.3.0\n'
              'Encrypted local Wi-Fi file transfer. Name, tagline and colours come '
              'from assets/config/brand.json.',
            ),
            isThreeLine: true,
          ),
        ),
      ],
    );
  }
}
