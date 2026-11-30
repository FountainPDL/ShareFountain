import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:sf_net/sf_net.dart';
import 'package:test/test.dart';

class _Pair {
  _Pair(this.client, this.server, this.clientSocket, this.serverSocket);

  final SecureChannel client;
  final SecureChannel server;
  final Socket clientSocket;
  final Socket serverSocket;

  void close() {
    clientSocket.destroy();
    serverSocket.destroy();
  }
}

Future<_Pair> connectedPair() async {
  final listener = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
  final serverSide = listener.first;
  final clientSocket = await Socket.connect('127.0.0.1', listener.port);
  final serverSocket = await serverSide;
  await listener.close();

  final serverChannel = SecureChannel.accept(
    serverSocket,
    SocketReader(serverSocket),
  );
  final clientChannel = SecureChannel.connect(
    clientSocket,
    SocketReader(clientSocket),
  );
  return _Pair(
    await clientChannel,
    await serverChannel,
    clientSocket,
    serverSocket,
  );
}

void main() {
  test('both sides derive the same six-digit security code', () async {
    final pair = await connectedPair();
    addTearDown(pair.close);
    expect(pair.client.securityCode, pair.server.securityCode);
    expect(pair.client.securityCode, matches(RegExp(r'^\d{6}$')));
  });

  test('control and data records round trip in both directions', () async {
    final pair = await connectedPair();
    addTearDown(pair.close);

    await pair.client.sendControl({'type': 'hello', 'n': 7, 'text': 'héllo'});
    final fromClient = await pair.server.readControl();
    expect(fromClient['type'], 'hello');
    expect(fromClient['n'], 7);
    expect(fromClient['text'], 'héllo');

    await pair.server.sendControl({'type': 'reply'});
    expect((await pair.client.readControl())['type'], 'reply');

    final payload = Uint8List.fromList(List<int>.generate(1000, (i) => i % 256));
    await pair.client.sendData(payload.sublist(0, 400));
    await pair.client.sendData(payload.sublist(400));
    final got = <int>[];
    await pair.server.readData(1000, got.addAll);
    expect(got, payload);
  });

  test('many records stay in order (counter nonces)', () async {
    final pair = await connectedPair();
    addTearDown(pair.close);
    for (var i = 0; i < 50; i++) {
      await pair.client.sendControl({'i': i});
    }
    for (var i = 0; i < 50; i++) {
      expect((await pair.server.readControl())['i'], i);
    }
  });

  test('data larger than the declared length is rejected', () async {
    final pair = await connectedPair();
    addTearDown(pair.close);
    await pair.client.sendData(List<int>.filled(100, 1));
    await expectLater(
      pair.server.readData(50, (_) {}),
      throwsA(isA<ProtocolException>()),
    );
  });

  test('a control message where data is expected is rejected', () async {
    final pair = await connectedPair();
    addTearDown(pair.close);
    await pair.client.sendControl({'type': 'oops'});
    await expectLater(
      pair.server.readData(10, (_) {}),
      throwsA(isA<ProtocolException>()),
    );
  });

  test('a stranger without the magic bytes is rejected', () async {
    final listener = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final serverSide = listener.first;
    final client = await Socket.connect('127.0.0.1', listener.port);
    final server = await serverSide;
    addTearDown(() {
      client.destroy();
      server.destroy();
      listener.close();
    });

    client.add(List<int>.filled(36, 0));
    await client.flush();
    await expectLater(
      SecureChannel.accept(server, SocketReader(server)),
      throwsA(isA<SecureChannelException>()),
    );
  });

  test('an all-zero public key is rejected', () async {
    final listener = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final serverSide = listener.first;
    final client = await Socket.connect('127.0.0.1', listener.port);
    final server = await serverSide;
    addTearDown(() {
      client.destroy();
      server.destroy();
      listener.close();
    });

    client.add([0x53, 0x46, 0x76, 0x33, ...List<int>.filled(32, 0)]);
    await client.flush();
    await expectLater(
      SecureChannel.accept(server, SocketReader(server)),
      throwsA(isA<SecureChannelException>()),
    );
  });

  group('device identity', () {
    test('both sides learn each other\'s fingerprint', () async {
      final pair = await connectedPair();
      addTearDown(pair.close);
      final a = await DeviceIdentity.generate();
      final b = await DeviceIdentity.generate();

      final clientSees = pair.client.exchangeIdentity(a);
      final serverSees = pair.server.exchangeIdentity(b);
      expect((await clientSees).fingerprint, await b.fingerprint);
      expect((await serverSees).fingerprint, await a.fingerprint);
    });

    test('a proof replayed from another connection is rejected', () async {
      final first = await connectedPair();
      final second = await connectedPair();
      addTearDown(first.close);
      addTearDown(second.close);
      final victim = await DeviceIdentity.generate();

      final proof = await first.client.createIdentityProof(victim);
      // Positive control: the right connection accepts it.
      expect((await first.server.verifyIdentityProof(proof)).fingerprint,
          await victim.fingerprint);
      // Replayed into a different key exchange: must fail.
      await expectLater(
        second.server.verifyIdentityProof(proof),
        throwsA(isA<SecureChannelException>()),
      );
    });

    test('a proof signed as the wrong role is rejected', () async {
      final pair = await connectedPair();
      addTearDown(pair.close);
      final id = await DeviceIdentity.generate();
      // The server's own proof must not verify as if it came from the client.
      final serverProof = await pair.server.createIdentityProof(id);
      await expectLater(
        pair.server.verifyIdentityProof(serverProof),
        throwsA(isA<SecureChannelException>()),
      );
    });

    test('malformed proofs are rejected, not crashed on', () async {
      final pair = await connectedPair();
      addTearDown(pair.close);
      for (final bad in <Map<String, Object?>>[
        {},
        {'type': 'identity'},
        {'type': 'identity', 'key': 'AAAA', 'sig': 'AAAA'},
        {'type': 'identity', 'key': 5, 'sig': 6},
        {'type': 'offer', 'key': 'x', 'sig': 'y'},
      ]) {
        await expectLater(
          pair.server.verifyIdentityProof(bad),
          throwsA(isA<SecureChannelException>()),
          reason: '$bad',
        );
      }
    });

    test('a flipped signature bit is rejected', () async {
      final pair = await connectedPair();
      addTearDown(pair.close);
      final id = await DeviceIdentity.generate();
      final proof = await pair.client.createIdentityProof(id);
      final sig = List<int>.from(base64Decode(proof['sig']! as String));
      sig[0] ^= 1;
      final tampered = {...proof, 'sig': base64Encode(sig)};
      await expectLater(
        pair.server.verifyIdentityProof(tampered),
        throwsA(isA<SecureChannelException>()),
      );
    });
  });

  group('DeviceIdentity', () {
    test('sign and verify', () async {
      final id = await DeviceIdentity.generate();
      final message = [1, 2, 3, 4];
      final signature = await id.sign(message);
      expect(signature.length, 64);
      expect(await DeviceIdentity.verify(id.publicKey, message, signature),
          isTrue);
      expect(await DeviceIdentity.verify(id.publicKey, [1, 2, 3, 5], signature),
          isFalse);
      final other = await DeviceIdentity.generate();
      expect(await DeviceIdentity.verify(other.publicKey, message, signature),
          isFalse);
      expect(await DeviceIdentity.verify([1, 2], message, signature), isFalse);
    });

    test('the same seed always gives the same identity', () async {
      final seed = List<int>.generate(32, (i) => i);
      final a = await DeviceIdentity.fromSeed(seed);
      final b = await DeviceIdentity.fromSeed(seed);
      expect(a.publicKey, b.publicKey);
      expect(await a.fingerprint, await b.fingerprint);
      expect(await a.fingerprint, matches(RegExp(r'^[0-9a-f]{64}$')));
    });

    test('different seeds give different fingerprints', () async {
      final a = await DeviceIdentity.generate();
      final b = await DeviceIdentity.generate();
      expect(await a.fingerprint, isNot(await b.fingerprint));
    });

    test('a bad seed length is rejected', () async {
      await expectLater(
        DeviceIdentity.fromSeed([1, 2, 3]),
        throwsA(isA<ArgumentError>()),
      );
    });

    test('fingerprints are grouped for reading', () {
      expect(formatFingerprint('0123456789abcdef0123456789abcdef'),
          '0123 4567 89ab cdef');
      expect(formatFingerprint('abcd'), 'abcd');
    });
  });
}
