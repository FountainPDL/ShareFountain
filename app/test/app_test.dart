import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:share_fountain/app.dart';
import 'package:share_fountain/config/brand_config.dart';
import 'package:share_fountain/settings/app_settings.dart';

Widget _app([AppSettings? settings]) => ShareFountainApp(
      brand: BrandConfig.defaults,
      settings: settings ?? AppSettings(),
    );

void main() {
  group('BrandConfig', () {
    test('parses hex colours', () {
      expect(parseHexColor('#1E88E5'), const Color(0xFF1E88E5));
      expect(parseHexColor('00E5A8'), const Color(0xFF00E5A8));
    });

    test('rejects invalid colours', () {
      expect(parseHexColor('nope'), isNull);
      expect(parseHexColor('#12345'), isNull);
      expect(parseHexColor(null), isNull);
    });

    test('fromJson falls back to defaults for bad values', () {
      final brand = BrandConfig.fromJson({'appName': '', 'seedColor': 5});
      expect(brand.appName, BrandConfig.defaults.appName);
      expect(brand.seedColor, BrandConfig.defaults.seedColor);
    });

    test('fromJson applies custom branding', () {
      final brand = BrandConfig.fromJson({
        'appName': 'Other',
        'tagline': 'Hi',
        'seedColor': '#112233',
      });
      expect(brand.appName, 'Other');
      expect(brand.tagline, 'Hi');
      expect(brand.seedColor, const Color(0xFF112233));
    });
  });

  group('App shell', () {
    testWidgets('shows the Home dashboard with brand name', (tester) async {
      await tester.pumpWidget(_app());
      expect(find.text('Share Fountain'), findsWidgets);
      expect(find.text('Capabilities on this platform'), findsOneWidget);
    });

    testWidgets('drawer navigates to Settings and changes theme',
        (tester) async {
      final settings = AppSettings();
      await tester.pumpWidget(_app(settings));

      await tester.tap(find.byTooltip('Open navigation menu'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();

      expect(find.text('Appearance'), findsOneWidget);

      await tester.tap(find.text('AMOLED'));
      await tester.pumpAndSettle();
      expect(settings.theme, ThemeChoice.amoled);
    });

    testWidgets('planned feature pages say they are not implemented',
        (tester) async {
      await tester.pumpWidget(_app());

      await tester.tap(find.byTooltip('Open navigation menu'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Send'));
      await tester.pumpAndSettle();

      expect(find.text('Not implemented yet'), findsOneWidget);
    });

    testWidgets('Home button opens the capability registry', (tester) async {
      await tester.pumpWidget(_app());
      await tester.tap(find.text('View capability registry'));
      await tester.pumpAndSettle();
      expect(find.text('Capability registry'), findsOneWidget);
    });
  });
}
