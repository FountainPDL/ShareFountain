import 'package:flutter/material.dart';

import 'config/brand_config.dart';
import 'platform/platform_detect.dart';
import 'services/app_services.dart';
import 'settings/app_settings.dart';
import 'shell/adaptive_shell.dart';
import 'theme/app_theme.dart';

class ShareFountainApp extends StatelessWidget {
  const ShareFountainApp({
    super.key,
    required this.brand,
    required this.settings,
    required this.services,
  });

  final BrandConfig brand;
  final AppSettings settings;
  final AppServices services;

  @override
  Widget build(BuildContext context) {
    final theme = AppTheme(brand);
    final capabilities = detectCapabilities();
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) {
        final choice = settings.theme;
        return MaterialApp(
          title: brand.appName,
          debugShowCheckedModeBanner: false,
          theme: theme.light(),
          darkTheme:
              choice == ThemeChoice.amoled ? theme.amoled() : theme.dark(),
          themeMode: switch (choice) {
            ThemeChoice.light => ThemeMode.light,
            ThemeChoice.system => ThemeMode.system,
            ThemeChoice.dark || ThemeChoice.amoled => ThemeMode.dark,
          },
          home: AdaptiveShell(
            brand: brand,
            settings: settings,
            services: services,
            capabilities: capabilities,
          ),
        );
      },
    );
  }
}
