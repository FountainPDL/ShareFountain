import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

import 'identity.dart';
import 'protocol.dart';
import 'socket_reader.dart';

class SecureChannelException implements Exception {
  const SecureChannelException(this.message);

  final String message;

  @override
  String toString() => 'SecureChannelException: $message';
}

class SecureRecord {
  const SecureRecord(this.type, this.payload);

  final int type;
  final Uint8List payload;
}

const List<int> _magic = [0x53, 0x46, 0x76, 0x33]; // "SFv3"
const int _typeControl = 1;
const int _typeData = 2;
const int _tagBytes = 16;
const int _maxRecordBytes = maxFrameBytes + _tagBytes + 1;

/// Encrypted, authenticated, ordered message channel over a socket.
///
/// Security properties:
/// - confidentiality and integrity of every record (ChaCha20-Poly1305)
/// - records cannot be reordered, replayed or dropped (per-direction counter
///   is the nonce, so any change fails authentication)
/// - forward secrecy (fresh X25519 keys for every connection)
///
/// What it does NOT do by itself: authenticate who is on the other end. The
/// handshake is anonymous, so the user must compare [securityCode] on both
/// devices; a different code means someone is intercepting the connection.
///
/// All crypto lives in this file so the primitive library can be swapped
/// without touching the rest of the engine.
class SecureChannel {
  SecureChannel._({
    required IOSink sink,
    required SocketReader reader,
    required SecretKey sendKey,
    required SecretKey receiveKey,
    required List<int> transcript,
    required bool isClient,
    required this.securityCode,
  })  : _sink = sink,
        _reader = reader,
        _sendKey = sendKey,
        _receiveKey = receiveKey,
        _transcript = transcript,
        _isClient = isClient;

  static final Chacha20 _cipher = Chacha20.poly1305Aead();

  final IOSink _sink;
  final SocketReader _reader;
  final SecretKey _sendKey;
  final SecretKey _receiveKey;

  /// Client public key followed by server public key. Identity proofs sign
  /// this, which ties each identity to exactly this key exchange.
  final List<int> _transcript;
  final bool _isClient;
  int _sendCounter = 0;
  int _receiveCounter = 0;

  /// Six digits, identical on both devices when nobody is intercepting.
  final String securityCode;

  /// Client side of the handshake.
  static Future<SecureChannel> connect(IOSink sink, SocketReader reader) async {
    final algorithm = X25519();
    final keyPair = await algorithm.newKeyPair();
    final ownPublic =
        Uint8List.fromList((await keyPair.extractPublicKey()).bytes);
    sink.add([..._magic, ...ownPublic]);
    await sink.flush();
    final peerPublic = await reader.readExact(32);
    return _finish(
      sink: sink,
      reader: reader,
      algorithm: algorithm,
      keyPair: keyPair,
      ownPublic: ownPublic,
      peerPublic: peerPublic,
      isClient: true,
    );
  }

  /// Server side of the handshake.
  static Future<SecureChannel> accept(IOSink sink, SocketReader reader) async {
    final head = await reader.readExact(_magic.length + 32);
    for (var i = 0; i < _magic.length; i++) {
      if (head[i] != _magic[i]) {
        throw const SecureChannelException(
          'Not a Share Fountain v3 connection',
        );
      }
    }
    final peerPublic = Uint8List.sublistView(head, _magic.length);
    final algorithm = X25519();
    final keyPair = await algorithm.newKeyPair();
    final ownPublic =
        Uint8List.fromList((await keyPair.extractPublicKey()).bytes);
    sink.add(ownPublic);
    await sink.flush();
    return _finish(
      sink: sink,
      reader: reader,
      algorithm: algorithm,
      keyPair: keyPair,
      ownPublic: ownPublic,
      peerPublic: Uint8List.fromList(peerPublic),
      isClient: false,
    );
  }

  static Future<SecureChannel> _finish({
    required IOSink sink,
    required SocketReader reader,
    required X25519 algorithm,
    required SimpleKeyPair keyPair,
    required Uint8List ownPublic,
    required Uint8List peerPublic,
    required bool isClient,
  }) async {
    final shared = await _sharedSecret(algorithm, keyPair, peerPublic);

    final clientPublic = isClient ? ownPublic : peerPublic;
    final serverPublic = isClient ? peerPublic : ownPublic;
    final salt = [...clientPublic, ...serverPublic];
    final hkdf = Hkdf(hmac: Hmac.sha256(), outputLength: 32);

    Future<SecretKey> derive(String label) => hkdf.deriveKey(
          secretKey: shared,
          nonce: salt,
          info: utf8.encode(label),
        );

    final clientToServer = await derive('sharefountain v3 client->server');
    final serverToClient = await derive('sharefountain v3 server->client');
    final sasBytes = await (await derive('sharefountain v3 code')).extractBytes();

    // Arithmetic instead of shifts so the result is identical on every
    // platform (JavaScript bit operations are 32-bit signed).
    final value = sasBytes[0] * 16777216 +
        sasBytes[1] * 65536 +
        sasBytes[2] * 256 +
        sasBytes[3];
    final code = (value % 1000000).toString().padLeft(6, '0');

    return SecureChannel._(
      sink: sink,
      reader: reader,
      sendKey: isClient ? clientToServer : serverToClient,
      receiveKey: isClient ? serverToClient : clientToServer,
      transcript: salt,
      isClient: isClient,
      securityCode: code,
    );
  }

  /// X25519 agreement; any failure (bad length, low-order point, all-zero
  /// result) is reported as one clear exception.
  static Future<SecretKey> _sharedSecret(
    X25519 algorithm,
    SimpleKeyPair keyPair,
    Uint8List peerPublic,
  ) async {
    try {
      final shared = await algorithm.sharedSecretKey(
        keyPair: keyPair,
        remotePublicKey: SimplePublicKey(peerPublic, type: KeyPairType.x25519),
      );
      final bytes = await shared.extractBytes();
      if (bytes.every((b) => b == 0)) {
        throw const SecureChannelException('Rejected an invalid public key');
      }
      return shared;
    } on SecureChannelException {
      rethrow;
    } on Object {
      throw const SecureChannelException('Rejected an invalid public key');
    }
  }

  static Uint8List _nonce(int counter) {
    final nonce = Uint8List(12);
    final view = ByteData.view(nonce.buffer);
    view.setUint32(4, counter ~/ 4294967296, Endian.big);
    view.setUint32(8, counter % 4294967296, Endian.big);
    return nonce;
  }

  Future<void> _send(int type, List<int> payload) async {
    final plain = Uint8List(1 + payload.length)..[0] = type;
    plain.setRange(1, plain.length, payload);
    final box = await _cipher.encrypt(
      plain,
      secretKey: _sendKey,
      nonce: _nonce(_sendCounter++),
    );
    final cipherText = box.cipherText;
    final tag = box.mac.bytes;
    final length = cipherText.length + tag.length;
    final out = Uint8List(4 + length);
    ByteData.view(out.buffer).setUint32(0, length, Endian.big);
    out.setRange(4, 4 + cipherText.length, cipherText);
    out.setRange(4 + cipherText.length, out.length, tag);
    _sink.add(out);
    await _sink.flush();
  }

  List<int> _identityMessage({required bool signerIsClient}) => [
        ...utf8.encode('sharefountain v3 identity|'),
        signerIsClient ? 1 : 2,
        ..._transcript,
      ];

  /// Our identity proof: a signature over this connection's transcript.
  Future<Map<String, Object?>> createIdentityProof(
    DeviceIdentity identity,
  ) async {
    final signature =
        await identity.sign(_identityMessage(signerIsClient: _isClient));
    return {
      'type': 'identity',
      'key': base64Encode(identity.publicKey),
      'sig': base64Encode(signature),
    };
  }

  /// Verifies the peer's proof. A proof copied from another connection fails
  /// because the transcript (the ephemeral keys) differs.
  Future<PeerIdentity> verifyIdentityProof(Map<String, Object?> proof) async {
    final parsed = _parseProof(proof);
    final key = parsed.key;
    final signature = parsed.signature;
    final valid = await DeviceIdentity.verify(
      key,
      _identityMessage(signerIsClient: !_isClient),
      signature,
    );
    if (!valid) {
      throw const SecureChannelException('Peer identity proof is invalid');
    }
    return PeerIdentity(Uint8List.fromList(key), await fingerprintOf(key));
  }

  static ({List<int> key, List<int> signature}) _parseProof(
    Map<String, Object?> proof,
  ) {
    try {
      if (proof['type'] != 'identity') throw const FormatException();
      final key = base64Decode(proof['key']! as String);
      final signature = base64Decode(proof['sig']! as String);
      if (key.length == 32 && signature.length == 64) {
        return (key: key, signature: signature);
      }
    } on Object {
      // Fall through to the single error below.
    }
    throw const SecureChannelException('Malformed identity proof');
  }

  /// Both sides prove who they are. The client speaks first.
  Future<PeerIdentity> exchangeIdentity(DeviceIdentity identity) async {
    if (_isClient) {
      await sendControl(await createIdentityProof(identity));
      return verifyIdentityProof(await readControl());
    }
    final peer = await verifyIdentityProof(await readControl());
    await sendControl(await createIdentityProof(identity));
    return peer;
  }

  /// Sends one JSON control message. Calls must be awaited one at a time.
  Future<void> sendControl(Map<String, Object?> message) async {
    final body = utf8.encode(jsonEncode(message));
    if (body.length > maxFrameBytes) {
      throw const ProtocolException('Message too large');
    }
    await _send(_typeControl, body);
  }

  /// Sends file bytes. Calls must be awaited one at a time.
  Future<void> sendData(List<int> bytes) => _send(_typeData, bytes);

  Future<SecureRecord> read() async {
    final head = await _reader.readExact(4);
    final length = ByteData.sublistView(head).getUint32(0, Endian.big);
    if (length <= _tagBytes || length > _maxRecordBytes) {
      throw const SecureChannelException('Invalid record length');
    }
    final body = await _reader.readExact(length);
    final cipherText = Uint8List.sublistView(body, 0, length - _tagBytes);
    final tag = Uint8List.sublistView(body, length - _tagBytes);

    List<int> plain;
    try {
      plain = await _cipher.decrypt(
        SecretBox(cipherText, nonce: _nonce(_receiveCounter), mac: Mac(tag)),
        secretKey: _receiveKey,
      );
    } on Object {
      throw const SecureChannelException(
        'Message authentication failed (data was altered or corrupted)',
      );
    }
    _receiveCounter++;
    if (plain.isEmpty) {
      throw const SecureChannelException('Empty record');
    }
    return SecureRecord(plain[0], Uint8List.fromList(plain.sublist(1)));
  }

  Future<Map<String, Object?>> readControl() async {
    final record = await read();
    if (record.type != _typeControl) {
      throw const ProtocolException('Expected a control message');
    }
    final decoded = jsonDecode(utf8.decode(record.payload));
    if (decoded is! Map<String, dynamic>) {
      throw const ProtocolException('Control message is not a JSON object');
    }
    return decoded;
  }

  /// Reads data records totalling exactly [length] bytes.
  Future<void> readData(
    int length,
    FutureOr<void> Function(List<int> chunk) onChunk,
  ) async {
    var remaining = length;
    while (remaining > 0) {
      final record = await read();
      if (record.type != _typeData) {
        throw const ProtocolException('Expected file data');
      }
      final size = record.payload.length;
      if (size == 0 || size > remaining) {
        throw const ProtocolException('Unexpected data size');
      }
      await onChunk(record.payload);
      remaining -= size;
    }
  }
}
