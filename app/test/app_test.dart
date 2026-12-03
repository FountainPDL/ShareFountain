import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sf_core/sf_core.dart';
import 'package:share_fountain/app.dart';
import 'package:share_fountain/config/brand_config.dart';
import 'package:share_fountain/services/app_services.dart';
import 'package:share_fountain/settings/app_settings.dart';
import 'package:share_fountain/util/format.dart';

// The engine is disabled in widget tests: no sockets, no disk, no plugins.
Widget _app([AppSettings? settings, AppServices? services]) =>
    ShareFountainApp(
      brand: BrandConfig.defaults,
      settings: settings ?? AppSettings(),
      services: services ?? AppServices(enableEngine: false),
    );

/// A destination label inside the open navigation drawer (the same word can
/// also appear on the page behind it).
Finder drawerItem(String label) => find.descendant(
      of: find.byType(NavigationDrawer),
      matching: find.text(label),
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

  group('trusted devices', () {
    test('trust, list and remove', () async {
      final services = AppServices(enableEngine: false);
      expect(services.isTrusted('abc'), isFalse);
      await services.trustDevice('abc', '  Pixel ');
      expect(services.isTrusted('abc'), isTrue);
      expect(services.trustedDevices['abc'], 'Pixel');
      await services.untrustDevice('abc');
      expect(services.isTrusted('abc'), isFalse);
      expect(services.trustedDevices, isEmpty);
    });

    test('a blank name gets a placeholder and an empty id is ignored',
        () async {
      final services = AppServices(enableEngine: false);
      await services.trustDevice('abc', '   ');
      expect(services.trustedDevices['abc'], 'Unnamed device');
      await services.trustDevice('', 'Nobody');
      expect(services.trustedDevices.length, 1);
    });

    test('the exposed map cannot be edited from outside', () {
      final services = AppServices(enableEngine: false);
      expect(() => services.trustedDevices['x'] = 'y', throwsUnsupportedError);
    });

    test('trustFromSession uses the proven identity and name', () async {
      final services = AppServices(enableEngine: false);
      final session = TransferSession(
        id: 's',
        label: 'f',
        source: 'a',
        destination: 'b',
        totalBytes: 1,
      )
        ..peerFingerprint = 'f' * 64
        ..peerName = 'Pixel 9';
      await services.trustFromSession(session);
      expect(services.isTrusted('f' * 64), isTrue);
      expect(services.trustedDevices['f' * 64], 'Pixel 9');
      expect(session.peerTrusted, isTrue);
    });

    test('trustFromSession ignores sessions with no proven identity',
        () async {
      final services = AppServices(enableEngine: false);
      final session = TransferSession(
        id: 's',
        label: 'f',
        source: 'a',
        destination: 'b',
        totalBytes: 1,
      );
      await services.trustFromSession(session);
      expect(services.trustedDevices, isEmpty);
      expect(session.peerTrusted, isFalse);
    });

    test('clearFinished removes incoming interrupted transfers (sender resumes)',
        () {
      final services = AppServices(enableEngine: false);
      final incoming = TransferSession(
        id: 'in',
        label: 'x',
        source: 'a',
        destination: 'b',
        totalBytes: 1,
      )
        ..transitionTo(TransferState.preparing)
        ..transitionTo(TransferState.connecting)
        ..transitionTo(TransferState.transferring)
        ..transitionTo(TransferState.interrupted);
      services.sessions.add(incoming);
      services.clearFinished();
      expect(services.sessions, isEmpty);
    });

    test('auto-accept is off by default', () {
      expect(AppServices(enableEngine: false).autoAcceptTrusted, isFalse);
    });
  });

  group('formatting', () {
    test('security code is grouped for easy comparison', () {
      expect(formatSecurityCode('123456'), '123 456');
      expect(formatSecurityCode('000042'), '000 042');
      expect(formatSecurityCode('12'), '12');
    });

    test('byte sizes', () {
      expect(formatBytes(0), '0 B');
      expect(formatBytes(1536), '1.5 KB');
      expect(formatBytes(5 * 1024 * 1024), '5.0 MB');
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
      await tester.tap(drawerItem('Settings'));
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
      await tester.tap(drawerItem('Files'));
      await tester.pumpAndSettle();

      expect(find.text('Not implemented yet'), findsOneWidget);
    });

    testWidgets('Send page works and explains when transfers are unavailable',
        (tester) async {
      await tester.pumpWidget(_app());

      await tester.tap(find.byTooltip('Open navigation menu'));
      await tester.pumpAndSettle();
      await tester.tap(drawerItem('Send'));
      await tester.pumpAndSettle();

      expect(find.text('Send files'), findsOneWidget);
      expect(find.text('Select files'), findsOneWidget);
      expect(find.text('Select folder'), findsOneWidget);
      expect(find.text('Transfers unavailable'), findsOneWidget);
      final sendButton = find.ancestor(
        of: find.text('Send'),
        matching: find.bySubtype<FilledButton>(),
      );
      expect(tester.widget<FilledButton>(sendButton).onPressed, isNull);
    });

    testWidgets('Settings lists trusted devices and lets you remove them',
        (tester) async {
      final services = AppServices(enableEngine: false);
      await services.trustDevice('a' * 64, 'Pixel');
      await tester.pumpWidget(_app(null, services));

      await tester.tap(find.byTooltip('Open navigation menu'));
      await tester.pumpAndSettle();
      await tester.tap(drawerItem('Settings'));
      await tester.pumpAndSettle();

      // The Settings page has several scrollables (the page list and the
      // text field's own), so name the page list explicitly.
      await tester.scrollUntilVisible(
        find.text('Pixel'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Trusted devices'), findsOneWidget);

      await tester.tap(find.byTooltip('Remove trust'));
      await tester.pumpAndSettle();
      expect(services.isTrusted('a' * 64), isFalse);
      expect(find.text('No trusted devices yet.'), findsOneWidget);
    });

    testWidgets('Receive and Transfers pages render', (tester) async {
      await tester.pumpWidget(_app());

      await tester.tap(find.byTooltip('Open navigation menu'));
      await tester.pumpAndSettle();
      await tester.tap(drawerItem('Receive'));
      await tester.pumpAndSettle();
      expect(find.text('Receive files'), findsOneWidget);

      await tester.tap(find.byTooltip('Open navigation menu'));
      await tester.pumpAndSettle();
      await tester.tap(drawerItem('Transfers'));
      await tester.pumpAndSettle();
      expect(find.text('No transfers yet'), findsOneWidget);
    });

    testWidgets('Home Send button jumps to the Send page', (tester) async {
      await tester.pumpWidget(_app());
      await tester.tap(find.text('Send files'));
      await tester.pumpAndSettle();
      expect(find.text('Select files'), findsOneWidget);
    });

    testWidgets('Home button opens the capability registry', (tester) async {
      await tester.pumpWidget(_app());
      await tester.tap(find.text('View capability registry'));
      await tester.pumpAndSettle();
      expect(find.text('Capability registry'), findsOneWidget);
    });
  });
}
