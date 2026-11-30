import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

String _hex(List<int> bytes) =>
    bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

/// Hex SHA-256 of a public key: the stable ID of a device.
Future<String> fingerprintOf(List<int> publicKey) async {
  final hash = await Sha256().hash(publicKey);
  return _hex(hash.bytes);
}

/// "abcd1234ef567890..." -> "abcd 1234 ef56 7890" (first 16 hex digits).
String formatFingerprint(String fingerprint) {
  final short = fingerprint.length > 16 ? fingerprint.substring(0, 16) : fingerprint;
  final groups = <String>[];
  for (var i = 0; i < short.length; i += 4) {
    groups.add(short.substring(i, i + 4 > short.length ? short.length : i + 4));
  }
  return groups.join(' ');
}

/// What a peer proved about itself during the handshake.
class PeerIdentity {
  const PeerIdentity(this.publicKey, this.fingerprint);

  final Uint8List publicKey;
  final String fingerprint;
}

/// A device's permanent Ed25519 identity.
///
/// The 32-byte [seed] is the private key. Store it privately and never send
/// it anywhere; the public key and its fingerprint are what other devices
/// learn and remember.
class DeviceIdentity {
  DeviceIdentity._(this._keyPair, this.publicKey, this.seed);

  static final Ed25519 _algorithm = Ed25519();

  final SimpleKeyPair _keyPair;
  final Uint8List publicKey;
  final Uint8List seed;

  static Future<DeviceIdentity> generate() {
    final random = Random.secure();
    return fromSeed(List<int>.generate(32, (_) => random.nextInt(256)));
  }

  static Future<DeviceIdentity> fromSeed(List<int> seed) async {
    if (seed.length != 32) {
      throw ArgumentError('An identity seed must be 32 bytes.');
    }
    final keyPair = await _algorithm.newKeyPairFromSeed(seed);
    final publicKey = await keyPair.extractPublicKey();
    return DeviceIdentity._(
      keyPair,
      Uint8List.fromList(publicKey.bytes),
      Uint8List.fromList(seed),
    );
  }

  Future<String> get fingerprint => fingerprintOf(publicKey);

  Future<Uint8List> sign(List<int> message) async {
    final signature = await _algorithm.sign(message, keyPair: _keyPair);
    return Uint8List.fromList(signature.bytes);
  }

  /// True only for a valid signature by [publicKey] over [message].
  static Future<bool> verify(
    List<int> publicKey,
    List<int> message,
    List<int> signature,
  ) async {
    try {
      return await _algorithm.verify(
        message,
        signature: Signature(
          signature,
          publicKey: SimplePublicKey(publicKey, type: KeyPairType.ed25519),
        ),
      );
    } on Object {
      return false;
    }
  }
}
