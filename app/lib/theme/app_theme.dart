import 'package:flutter/material.dart';

import '../config/brand_config.dart';

class AppTheme {
  const AppTheme(this.brand);

  final BrandConfig brand;

  ThemeData light() => _build(Brightness.light);

  ThemeData dark() => _build(Brightness.dark);

  ThemeData amoled() {
    final base = _build(Brightness.dark);
    return base.copyWith(
      scaffoldBackgroundColor: Colors.black,
      colorScheme: base.colorScheme.copyWith(surface: Colors.black),
      appBarTheme: const AppBarTheme(backgroundColor: Colors.black),
      drawerTheme: const DrawerThemeData(backgroundColor: Colors.black),
    );
  }

  ThemeData _build(Brightness brightness) {
    final scheme = ColorScheme.fromSeed(
      seedColor: brand.seedColor,
      secondary: brand.accentColor,
      brightness: brightness,
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      visualDensity: VisualDensity.adaptivePlatformDensity,
    );
  }
}
