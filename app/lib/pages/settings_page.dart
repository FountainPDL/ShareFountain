import 'package:flutter/material.dart';
import 'package:sf_net/sf_net.dart' show formatFingerprint;

import '../config/app_version.dart';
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
        Text('Trusted devices', style: text.titleLarge),
        const SizedBox(height: 8),
        ListenableBuilder(
          listenable: services,
          builder: (context, _) {
            final devices = services.trustedDevices.entries.toList();
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (services.ownFingerprint != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: SelectableText(
                      'This device\'s ID: '
                      '${formatFingerprint(services.ownFingerprint!)}',
                    ),
                  ),
                if (devices.isEmpty)
                  const Text('No trusted devices yet.')
                else
                  for (final entry in devices)
                    Card(
                      child: ListTile(
                        leading: const Icon(Icons.verified_user),
                        title: Text(entry.value),
                        subtitle: Text('ID ${formatFingerprint(entry.key)}'),
                        trailing: IconButton(
                          tooltip: 'Remove trust',
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () => services.untrustDevice(entry.key),
                        ),
                      ),
                    ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Accept from trusted devices automatically'),
                  subtitle: const Text(
                    'Trusted devices can send you files without you tapping '
                    'Accept. Off by default.',
                  ),
                  value: services.autoAcceptTrusted,
                  onChanged: services.engineAvailable
                      ? (v) => services.setAutoAcceptTrusted(v)
                      : null,
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 24),
        Text('About', style: text.titleLarge),
        const SizedBox(height: 8),
        Card(
          child: ListTile(
            title: Text(widget.brand.appName),
            subtitle: Text(
              'Version $appVersion\n'
              'Encrypted local Wi-Fi file transfer. Name, tagline and colours '
              'come from assets/config/brand.json.',
            ),
            isThreeLine: true,
          ),
        ),
      ],
    );
  }
}
