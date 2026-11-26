import 'package:flutter/material.dart';

import 'app.dart';
import 'config/brand_config.dart';
import 'settings/app_settings.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final brand = await BrandConfig.load();
  runApp(ShareFountainApp(brand: brand, settings: AppSettings()));
}
