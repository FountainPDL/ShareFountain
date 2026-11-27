/// Platform capability registry.
///
/// Every platform declares what it could *potentially* support
/// ([SupportLevel]) and, separately, whether that capability is actually
/// *implemented* in the current build ([CapabilityEntry.implemented]).
/// The UI must show both honestly.
library;

enum SfPlatform { android, ios, windows, macos, linux, web, unknown }

enum SupportLevel {
  /// The platform provides the needed APIs without major restrictions.
  supported,

  /// Possible, but with OS restrictions, permissions or caveats.
  limited,

  /// The platform cannot provide this capability.
  unsupported,
}

enum CapabilityId {
  localTransfer,
  mdnsDiscovery,
  udpBroadcastDiscovery,
  wifiDirect,
  bluetoothAssist,
  qrPairing,
  nativeFileBrowser,
  installedAppBrowser,
  apkExtraction,
  appInstallFlow,
  backgroundTransfer,
  webPortalHost,
  dragAndDrop,
  shareSheet,
  systemTray,
  notifications,
}

extension CapabilityIdLabel on CapabilityId {
  String get label {
    switch (this) {
      case CapabilityId.localTransfer:
        return 'Local network transfer';
      case CapabilityId.mdnsDiscovery:
        return 'mDNS / DNS-SD discovery';
      case CapabilityId.udpBroadcastDiscovery:
        return 'UDP broadcast discovery';
      case CapabilityId.wifiDirect:
        return 'Wi-Fi Direct';
      case CapabilityId.bluetoothAssist:
        return 'Bluetooth-assisted discovery';
      case CapabilityId.qrPairing:
        return 'QR pairing';
      case CapabilityId.nativeFileBrowser:
        return 'Native file browsing';
      case CapabilityId.installedAppBrowser:
        return 'Installed app browser';
      case CapabilityId.apkExtraction:
        return 'APK extraction';
      case CapabilityId.appInstallFlow:
        return 'App install flow';
      case CapabilityId.backgroundTransfer:
        return 'Background transfer';
      case CapabilityId.webPortalHost:
        return 'Host web transfer portal';
      case CapabilityId.dragAndDrop:
        return 'Drag and drop';
      case CapabilityId.shareSheet:
        return 'System share sheet';
      case CapabilityId.systemTray:
        return 'System tray';
      case CapabilityId.notifications:
        return 'Notifications';
    }
  }
}

class CapabilityEntry {
  const CapabilityEntry(
    this.id,
    this.potential, {
    this.note = '',
    this.implemented = false,
  });

  final CapabilityId id;

  /// What the platform could support in principle.
  final SupportLevel potential;

  /// Whether this build actually implements it. Phase 0: always false.
  final bool implemented;

  /// Human-readable caveat or explanation.
  final String note;
}

class CapabilityRegistry {
  CapabilityRegistry._(this.platform, this._entries);

  factory CapabilityRegistry.forPlatform(SfPlatform platform) {
    final overrides = _declarations[platform] ?? const {};
    final entries = <CapabilityId, CapabilityEntry>{
      for (final id in CapabilityId.values)
        id: overrides[id] ??
            CapabilityEntry(
              id,
              SupportLevel.unsupported,
              note: 'Not available on this platform.',
            ),
    };
    return CapabilityRegistry._(platform, entries);
  }

  final SfPlatform platform;
  final Map<CapabilityId, CapabilityEntry> _entries;

  CapabilityEntry operator [](CapabilityId id) => _entries[id]!;

  List<CapabilityEntry> get all => List.unmodifiable(_entries.values);

  int countPotential(SupportLevel level) =>
      _entries.values.where((e) => e.potential == level).length;

  int get implementedCount => _entries.values.where((e) => e.implemented).length;
}

CapabilityEntry _e(CapabilityId id, SupportLevel level, String note) =>
    CapabilityEntry(id, level, note: note);

const _s = SupportLevel.supported;
const _l = SupportLevel.limited;

final Map<SfPlatform, Map<CapabilityId, CapabilityEntry>> _declarations = {
  SfPlatform.android: {
    for (final e in [
      CapabilityEntry(CapabilityId.localTransfer, _s,
          note: 'TCP over Wi-Fi or hotspot.', implemented: true),
      _e(CapabilityId.mdnsDiscovery, _s, 'Needs multicast lock.'),
      CapabilityEntry(CapabilityId.udpBroadcastDiscovery, _s,
          note: 'Some networks and hotspots block broadcasts; use manual IP.',
          implemented: true),
      _e(CapabilityId.wifiDirect, _s, 'Needs nearby-devices permissions.'),
      _e(CapabilityId.bluetoothAssist, _l, 'Permissions vary by version.'),
      _e(CapabilityId.qrPairing, _s, 'Camera permission to scan.'),
      _e(CapabilityId.nativeFileBrowser, _s, 'Scoped storage limits paths.'),
      _e(CapabilityId.installedAppBrowser, _l,
          'Package visibility rules apply (Android 11+).'),
      _e(CapabilityId.apkExtraction, _l,
          'Readable for installed apps; some packages restricted.'),
      _e(CapabilityId.appInstallFlow, _l,
          'Always requires explicit user confirmation.'),
      _e(CapabilityId.backgroundTransfer, _l, 'Needs a foreground service.'),
      _e(CapabilityId.webPortalHost, _s, 'Local HTTP server.'),
      _e(CapabilityId.shareSheet, _s, 'Share intents.'),
      _e(CapabilityId.notifications, _s, 'Runtime permission (Android 13+).'),
    ])
      e.id: e,
  },
  SfPlatform.ios: {
    for (final e in [
      _e(CapabilityId.localTransfer, _s, 'Needs local-network permission.'),
      _e(CapabilityId.mdnsDiscovery, _s, 'Bonjour; declared in Info.plist.'),
      _e(CapabilityId.udpBroadcastDiscovery, _l, 'Restricted by the OS.'),
      _e(CapabilityId.bluetoothAssist, _l, 'Limited background use.'),
      _e(CapabilityId.qrPairing, _s, 'Camera permission to scan.'),
      _e(CapabilityId.nativeFileBrowser, _l, 'Sandbox + document picker only.'),
      _e(CapabilityId.backgroundTransfer, _l, 'Strict background limits.'),
      _e(CapabilityId.webPortalHost, _l, 'Foreground only.'),
      _e(CapabilityId.dragAndDrop, _l, 'iPadOS only.'),
      _e(CapabilityId.shareSheet, _s, 'Share extension.'),
      _e(CapabilityId.notifications, _s, 'Runtime permission.'),
    ])
      e.id: e,
  },
  SfPlatform.windows: _desktop(trayNote: 'Native tray icon.', trayLevel: _s),
  SfPlatform.macos: _desktop(trayNote: 'Menu bar item.', trayLevel: _s),
  SfPlatform.linux: _desktop(
    trayNote: 'Depends on desktop environment.',
    trayLevel: _l,
  ),
  SfPlatform.web: {
    for (final e in [
      _e(CapabilityId.localTransfer, _l,
          'Browsers cannot listen for connections; needs a native host.'),
      _e(CapabilityId.qrPairing, _s, 'Display; scanning needs camera access.'),
      _e(CapabilityId.nativeFileBrowser, _l,
          'File System Access API in some browsers only.'),
      _e(CapabilityId.backgroundTransfer, _l, 'Tab must stay open.'),
      _e(CapabilityId.dragAndDrop, _s, 'Standard browser drag and drop.'),
      _e(CapabilityId.shareSheet, _l, 'Web Share API, browser dependent.'),
      _e(CapabilityId.notifications, _l, 'Browser permission required.'),
    ])
      e.id: e,
  },
};

Map<CapabilityId, CapabilityEntry> _desktop({
  required String trayNote,
  required SupportLevel trayLevel,
}) {
  return {
    for (final e in [
      _e(CapabilityId.localTransfer, _s, 'TCP over LAN.'),
      _e(CapabilityId.mdnsDiscovery, _s, 'May need firewall permission.'),
      _e(CapabilityId.udpBroadcastDiscovery, _s, 'Firewall may block it.'),
      _e(CapabilityId.wifiDirect, _l, 'Hardware and driver dependent.'),
      _e(CapabilityId.bluetoothAssist, _l, 'Hardware dependent.'),
      _e(CapabilityId.qrPairing, _s, 'Display QR; scanning needs a camera.'),
      _e(CapabilityId.nativeFileBrowser, _s, 'Full file-system access.'),
      _e(CapabilityId.backgroundTransfer, _s, 'Runs while the app is open.'),
      _e(CapabilityId.webPortalHost, _s, 'Local HTTP server.'),
      _e(CapabilityId.dragAndDrop, _s, 'Native drag and drop.'),
      _e(CapabilityId.shareSheet, _l, 'Varies by OS.'),
      CapabilityEntry(CapabilityId.systemTray, trayLevel, note: trayNote),
      _e(CapabilityId.notifications, _s, 'Desktop notifications.'),
    ])
      e.id: e,
  };
}
