/// A file offered by a sender (path is relative, folders are preserved).
class OfferedFile {
  const OfferedFile({required this.path, required this.size});

  final String path;
  final int size;
}

/// A transfer request waiting for the user's approval.
class IncomingOffer {
  const IncomingOffer({
    required this.id,
    required this.senderId,
    required this.senderName,
    required this.senderAddress,
    required this.securityCode,
    required this.senderFingerprint,
    required this.trusted,
    required this.resumeId,
    required this.files,
  });

  final String id;
  final String senderId;
  final String senderName;
  final String senderAddress;

  /// Both devices show this code; the user must confirm it matches.
  final String securityCode;

  /// The sender's proven identity (hex SHA-256 of its public key).
  final String senderFingerprint;

  /// True if the user already trusts this identity.
  final bool trusted;

  /// Stable across reconnects of one transfer; identifies resumable partials.
  final String resumeId;
  final List<OfferedFile> files;

  int get totalBytes => files.fold<int>(0, (sum, f) => sum + f.size);
}

typedef OfferHandler = Future<bool> Function(IncomingOffer offer);

/// A local file to send.
class SendItem {
  const SendItem({
    required this.absolutePath,
    required this.relativePath,
    required this.size,
  });

  final String absolutePath;
  final String relativePath;
  final int size;
}

/// A device found through discovery.
class PeerInfo {
  const PeerInfo({
    required this.id,
    required this.name,
    required this.platform,
    required this.host,
    required this.port,
    required this.lastSeen,
  });

  final String id;
  final String name;
  final String platform;
  final String host;
  final int port;
  final DateTime lastSeen;
}
