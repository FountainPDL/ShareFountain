import 'package:flutter/material.dart';

import 'app.dart';
import 'config/brand_config.dart';
import 'services/app_services.dart';
import 'settings/app_settings.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final brand = await BrandConfig.load();
  final services = AppServices();
  await services.init();
  runApp(
    ShareFountainApp(
      brand: brand,
      settings: AppSettings(),
      services: services,
    ),
  );
}
