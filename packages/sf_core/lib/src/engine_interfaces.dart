import 'capabilities.dart';
import 'transfer_session.dart';

/// A remote device that can send or receive files.
class DeviceInfo {
  const DeviceInfo({
    required this.id,
    required this.name,
    required this.platform,
    this.address,
    this.port,
  });

  final String id;
  final String name;
  final SfPlatform platform;
  final String? address;
  final int? port;
}

/// One file or folder entry offered in a transfer.
class TransferItem {
  const TransferItem({
    required this.relativePath,
    required this.sizeBytes,
    this.sha256,
  });

  final String relativePath;
  final int sizeBytes;
  final String? sha256;
}

/// Finds nearby devices (mDNS, UDP broadcast, Wi-Fi Direct, ...).
/// Implemented per platform; Phase 2 provides the first real adapters.
abstract class DiscoveryAdapter {
  String get id;
  Stream<DeviceInfo> discover();
  Future<void> stop();
}

/// The transfer engine contract used by every UI. Phase 2 implements it.
abstract class TransferEngine {
  Stream<TransferSession> get sessions;

  Future<TransferSession> send({
    required List<TransferItem> items,
    required DeviceInfo target,
  });

  Future<void> pause(String sessionId);
  Future<void> resume(String sessionId);
  Future<void> cancel(String sessionId);
  Future<void> retry(String sessionId);
}

/// Platform-specific integration surface (file pickers, app listing, ...).
abstract class PlatformAdapter {
  SfPlatform get platform;
  CapabilityRegistry get capabilities;
}
