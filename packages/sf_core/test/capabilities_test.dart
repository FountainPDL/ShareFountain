import 'package:sf_core/sf_core.dart';
import 'package:test/test.dart';

void main() {
  group('CapabilityRegistry', () {
    test('every platform declares every capability', () {
      for (final platform in SfPlatform.values) {
        final registry = CapabilityRegistry.forPlatform(platform);
        for (final id in CapabilityId.values) {
          expect(registry[id].id, id, reason: '${platform.name}/${id.name}');
        }
        expect(registry.all.length, CapabilityId.values.length);
      }
    });

    test('unknown platform supports nothing', () {
      final registry = CapabilityRegistry.forPlatform(SfPlatform.unknown);
      expect(registry.countPotential(SupportLevel.supported), 0);
      expect(registry.countPotential(SupportLevel.limited), 0);
    });

    test('app listing and APK extraction are Android-only', () {
      for (final platform in SfPlatform.values) {
        final registry = CapabilityRegistry.forPlatform(platform);
        final level = registry[CapabilityId.apkExtraction].potential;
        if (platform == SfPlatform.android) {
          expect(level, SupportLevel.limited);
        } else {
          expect(level, SupportLevel.unsupported, reason: platform.name);
        }
      }
    });

    test('web cannot host a portal or discover via mDNS', () {
      final web = CapabilityRegistry.forPlatform(SfPlatform.web);
      expect(web[CapabilityId.webPortalHost].potential,
          SupportLevel.unsupported);
      expect(web[CapabilityId.mdnsDiscovery].potential,
          SupportLevel.unsupported);
    });

    test('only local transfer and UDP discovery are implemented, on Android',
        () {
      final android = CapabilityRegistry.forPlatform(SfPlatform.android);
      expect(android.implementedCount, 2);
      expect(android[CapabilityId.localTransfer].implemented, isTrue);
      expect(android[CapabilityId.udpBroadcastDiscovery].implemented, isTrue);
      for (final platform in SfPlatform.values) {
        if (platform == SfPlatform.android) continue;
        expect(CapabilityRegistry.forPlatform(platform).implementedCount, 0,
            reason: platform.name);
      }
    });
  });
}
