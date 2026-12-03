/// Share Fountain wire protocol, version 4 (encrypted, device identity, resumable).
///
/// 1. Client sends the 4 bytes "SFv3" and its 32-byte X25519 public key.
/// 2. Server answers with its 32-byte X25519 public key.
/// 3. Both derive two ChaCha20-Poly1305 keys (one per direction) and a
///    six-digit security code with HKDF-SHA256 over the shared secret.
/// 4. Everything after that is encrypted records (see SecureChannel).
/// 5. Both sides prove their long-term Ed25519 identity by signing the
///    handshake transcript (see DeviceIdentity); a known identity means the
///    user does not need to compare the security code.
///
/// Application messages, inside the encrypted records:
///   both: identity (client first)
///   sender -> receiver: offer {resumeId, files}
///   receiver -> sender: accept {have[]} | reject | done
///   sender -> receiver, per file: file {start, prefixSha256}, <data>, fileEnd
///   receiver -> sender, only if start > 0: ack {start}
///   receiver -> sender: result
///
/// Resume: `resumeId` stays the same across reconnects of one transfer.
/// `have[i]` is how many bytes of file i the receiver already holds. The
/// sender proves its file still starts with those bytes (prefixSha256); the
/// receiver checks its own bytes and acks the offset to continue from, or 0
/// to restart that file. `done` means this exact transfer already finished.
const int sfProtocolVersion = 4;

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
