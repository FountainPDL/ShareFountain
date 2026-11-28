import 'dart:async';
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

    client.add([0x53, 0x46, 0x76, 0x32, ...List<int>.filled(32, 0)]);
    await client.flush();
    await expectLater(
      SecureChannel.accept(server, SocketReader(server)),
      throwsA(isA<SecureChannelException>()),
    );
  });
}
