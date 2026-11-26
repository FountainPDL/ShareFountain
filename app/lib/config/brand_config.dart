import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Product identity, loaded from assets/config/brand.json so the name,
/// tagline and colours can change without touching application code.
class BrandConfig {
  const BrandConfig({
    required this.appName,
    required this.tagline,
    required this.seedColor,
    required this.accentColor,
  });

  static const BrandConfig defaults = BrandConfig(
    appName: 'Share Fountain',
    tagline: 'Send · Receive · Share · More',
    seedColor: Color(0xFF1E88E5),
    accentColor: Color(0xFF00E5A8),
  );

  final String appName;
  final String tagline;
  final Color seedColor;
  final Color accentColor;

  factory BrandConfig.fromJson(Map<String, dynamic> json) {
    return BrandConfig(
      appName: _string(json['appName'], defaults.appName),
      tagline: _string(json['tagline'], defaults.tagline),
      seedColor: parseHexColor(json['seedColor']) ?? defaults.seedColor,
      accentColor: parseHexColor(json['accentColor']) ?? defaults.accentColor,
    );
  }

  /// Loads the brand file; falls back to [defaults] if it is missing or
  /// malformed so the app always starts.
  static Future<BrandConfig> load({AssetBundle? bundle}) async {
    try {
      final raw =
          await (bundle ?? rootBundle).loadString('assets/config/brand.json');
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return BrandConfig.fromJson(decoded);
      }
    } catch (_) {
      // Fall through to defaults.
    }
    return defaults;
  }

  static String _string(Object? value, String fallback) =>
      value is String && value.trim().isNotEmpty ? value : fallback;
}

/// Parses "#RRGGBB" (or "RRGGBB"). Returns null if invalid.
Color? parseHexColor(Object? value) {
  if (value is! String) return null;
  final hex = value.startsWith('#') ? value.substring(1) : value;
  if (!RegExp(r'^[0-9a-fA-F]{6}$').hasMatch(hex)) return null;
  return Color(0xFF000000 | int.parse(hex, radix: 16));
}
