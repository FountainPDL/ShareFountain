/// Share Fountain wire protocol, version 2 (encrypted).
///
/// 1. Client sends the 4 bytes "SFv2" and its 32-byte X25519 public key.
/// 2. Server answers with its 32-byte X25519 public key.
/// 3. Both derive two ChaCha20-Poly1305 keys (one per direction) and a
///    six-digit security code with HKDF-SHA256 over the shared secret.
/// 4. Everything after that is encrypted records (see SecureChannel).
///
/// Application messages, inside the encrypted records:
///   sender -> receiver: offer, then per file: file, <data>, fileEnd
///   receiver -> sender: accept | reject, then result
const int sfProtocolVersion = 2;

const int discoveryPort = 47474;
const int defaultTransferPort = 47475;

/// Largest control message (offers with thousands of files fit easily).
const int maxFrameBytes = 4 * 1024 * 1024;
const int transferChunkBytes = 256 * 1024;
const int maxOfferedFiles = 20000;

class ProtocolException implements Exception {
  const ProtocolException(this.message);

  final String message;

  @override
  String toString() => 'ProtocolException: $message';
}
