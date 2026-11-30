import 'dart:async';
import 'dart:io';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:sf_core/sf_core.dart';
import 'package:sf_net/sf_net.dart';
import 'package:test/test.dart';

Future<void> waitFor(
  bool Function() condition, {
  Duration timeout = const Duration(seconds: 20),
}) async {
  final end = DateTime.now().add(timeout);
  while (!condition()) {
    if (DateTime.now().isAfter(end)) {
      throw TimeoutException('Condition not met in time');
    }
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
}

bool settled(TransferSession s) =>
    s.state == TransferState.completed ||
    s.state == TransferState.failed ||
    s.state == TransferState.cancelled ||
    s.state == TransferState.interrupted;

class _Proxy {
  _Proxy(this.server, this.captured);

  final ServerSocket server;
  final List<int> captured;

  int get port => server.port;
}

/// A man-in-the-middle relay that records all traffic and can flip one bit
/// of the client-to-server stream.
Future<_Proxy> startProxy(int targetPort, {int? flipClientByte}) async {
  final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
  final captured = <int>[];

  // Writes and closes on a connection the other side may already have torn
  // down must never throw: that is exactly what happens when the receiver
  // rejects tampered data.
  void safeAdd(Socket socket, List<int> data) {
    try {
      socket.add(data);
    } on Object {
      // Peer already gone.
    }
  }

  void safeClose(Socket socket) {
    socket.close().then<void>((_) {}, onError: (Object _) {});
  }

  void observe(Socket socket) {
    socket.done.then<void>((_) {}, onError: (Object _) {});
  }

  server.listen((client) async {
    observe(client);
    final Socket upstream;
    try {
      upstream = await Socket.connect('127.0.0.1', targetPort);
    } on Object {
      client.destroy();
      return;
    }
    observe(upstream);
    var seen = 0;
    client.listen(
      (data) {
        final out = Uint8List.fromList(data);
        final flip = flipClientByte;
        if (flip != null && flip >= seen && flip < seen + out.length) {
          out[flip - seen] ^= 0x01;
        }
        seen += out.length;
        captured.addAll(out);
        safeAdd(upstream, out);
      },
      onDone: () => safeClose(upstream),
      onError: (Object _) => upstream.destroy(),
    );
    upstream.listen(
      (data) {
        captured.addAll(data);
        safeAdd(client, data);
      },
      onDone: () => safeClose(client),
      onError: (Object _) => client.destroy(),
    );
  });
  return _Proxy(server, captured);
}

void main() {
  late Directory tmp;
  late Directory src;
  late Directory dst;
  late TransferReceiver receiver;
  late TransferSender sender;
  late DeviceIdentity rxIdentity;
  late DeviceIdentity txIdentity;
  final trusted = <String>{};
  final offers = <IncomingOffer>[];
  var acceptOffers = true;
  Completer<bool>? hold;
  final rnd = Random(7);

  File makeFile(String name, int size) {
    final f = File('${src.path}/$name');
    f.writeAsBytesSync(List<int>.generate(size, (_) => rnd.nextInt(256)));
    return f;
  }

  SendItem item(File f, String relative) => SendItem(
        absolutePath: f.path,
        relativePath: relative,
        size: f.lengthSync(),
      );

  bool partialAreaEmpty() {
    final d = Directory('${dst.path}/.sf_partial');
    return !d.existsSync() || d.listSync().isEmpty;
  }

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('sf_net_test_');
    src = Directory('${tmp.path}/src')..createSync();
    dst = Directory('${tmp.path}/dst')..createSync();
    acceptOffers = true;
    hold = null;
    trusted.clear();
    offers.clear();
    rxIdentity = await DeviceIdentity.generate();
    txIdentity = await DeviceIdentity.generate();
    receiver = TransferReceiver(
      deviceId: 'rx',
      deviceName: 'Receiver',
      destination: () async => dst.path,
      identity: rxIdentity,
      isTrusted: trusted.contains,
      onOffer: (offer) async {
        offers.add(offer);
        final h = hold;
        if (h != null) return h.future;
        return acceptOffers;
      },
      port: 0,
    );
    await receiver.start();
    sender = TransferSender(
      deviceId: 'tx',
      deviceName: 'Sender',
      identity: txIdentity,
      isTrusted: trusted.contains,
    );
  });

  tearDown(() async {
    await receiver.stop();
    await tmp.delete(recursive: true);
  });

  Future<TransferSession> sendTo(List<SendItem> items) =>
      sender.send(host: '127.0.0.1', port: receiver.boundPort, items: items);

  test('sends several files with folders and verifies them', () async {
    final big = makeFile('big.bin', 700 * 1024 + 13);
    final small = makeFile('small.txt', 5);
    final empty = makeFile('empty.dat', 0);

    final session = await sendTo([
      item(big, 'photos/2026/big.bin'),
      item(small, 'small.txt'),
      item(empty, 'empty.dat'),
    ]);
    await waitFor(() => settled(session));

    expect(session.state, TransferState.completed,
        reason: session.failureReason);
    expect(session.verification, VerificationStatus.verified);
    expect(session.progress, 1.0);
    expect(File('${dst.path}/photos/2026/big.bin').readAsBytesSync(),
        big.readAsBytesSync());
    expect(File('${dst.path}/small.txt').readAsBytesSync(),
        small.readAsBytesSync());
    expect(File('${dst.path}/empty.dat').lengthSync(), 0);
    await waitFor(partialAreaEmpty);
  });

  test('receiver side session also completes verified', () async {
    final seen = <TransferSession>[];
    final sub = receiver.sessions.listen(seen.add);
    final f = makeFile('a.txt', 1000);
    final session = await sendTo([item(f, 'a.txt')]);
    await waitFor(() => settled(session));
    await waitFor(() =>
        seen.isNotEmpty && seen.last.state == TransferState.completed);
    expect(seen.last.verification, VerificationStatus.verified);
    await sub.cancel();
  });

  test('declined transfer fails with a clear reason and writes nothing',
      () async {
    acceptOffers = false;
    final f = makeFile('a.txt', 100);
    final session = await sendTo([item(f, 'a.txt')]);
    await waitFor(() => settled(session));
    expect(session.state, TransferState.failed);
    expect(session.failureReason, contains('declined'));
    expect(File('${dst.path}/a.txt').existsSync(), isFalse);
  });

  test('retry after a decline succeeds once the receiver accepts', () async {
    acceptOffers = false;
    final f = makeFile('a.txt', 2048);
    final session = await sendTo([item(f, 'a.txt')]);
    await waitFor(() => settled(session));
    expect(session.state, TransferState.failed);

    acceptOffers = true;
    sender.retry(session.id);
    await waitFor(() => session.state == TransferState.completed);
    expect(session.retryCount, 1);
    expect(File('${dst.path}/a.txt').readAsBytesSync(), f.readAsBytesSync());
  });

  test('duplicate names are kept, never overwritten', () async {
    final f1 = makeFile('a.txt', 10);
    final first = await sendTo([item(f1, 'a.txt')]);
    await waitFor(() => settled(first));
    final f2 = makeFile('b.txt', 20);
    final second = await sendTo([item(f2, 'a.txt')]);
    await waitFor(() => settled(second));

    expect(second.state, TransferState.completed);
    expect(File('${dst.path}/a.txt').readAsBytesSync(), f1.readAsBytesSync());
    expect(File('${dst.path}/a (1).txt').readAsBytesSync(),
        f2.readAsBytesSync());
  });

  test('path traversal in an offer is rejected and nothing escapes', () async {
    final f = makeFile('a.txt', 10);
    final session = await sendTo([item(f, '../evil.txt')]);
    await waitFor(() => settled(session));
    expect(session.state, TransferState.failed);
    expect(File('${tmp.path}/evil.txt').existsSync(), isFalse);
    expect(File('${dst.path}/evil.txt').existsSync(), isFalse);
  });

  test('absolute paths in an offer are rejected', () async {
    final f = makeFile('a.txt', 10);
    final session = await sendTo([item(f, '/etc/evil.txt')]);
    await waitFor(() => settled(session));
    expect(session.state, TransferState.failed);
  });

  test('a wrong checksum is never accepted or saved', () async {
    final socket = await Socket.connect('127.0.0.1', receiver.boundPort);
    final channel = await SecureChannel.connect(socket, SocketReader(socket));
    await channel.exchangeIdentity(await DeviceIdentity.generate());
    await channel.sendControl({
      'type': 'offer',
      'v': sfProtocolVersion,
      'id': 'raw1',
      'senderId': 'x',
      'senderName': 'Raw client',
      'files': [
        {'path': 'x.bin', 'size': 3},
      ],
    });
    expect((await channel.readControl())['type'], 'accept');

    await channel.sendControl({'type': 'file', 'index': 0, 'size': 3});
    await channel.sendData([1, 2, 3]);
    await channel.sendControl({
      'type': 'fileEnd',
      'index': 0,
      'sha256': '0' * 64,
    });
    final result = await channel.readControl();
    expect(result['type'], 'result');
    expect(result['ok'], false);
    expect(File('${dst.path}/x.bin').existsSync(), isFalse);
    socket.destroy();
    await waitFor(partialAreaEmpty);
  });

  test('garbage from a stranger is rejected without crashing the server',
      () async {
    final socket = await Socket.connect('127.0.0.1', receiver.boundPort);
    socket.add([1, 2, 3, 4, 5, 6, 7, 8, 9, 10]);
    await socket.flush();
    socket.destroy();

    final f = makeFile('ok.txt', 10);
    final session = await sendTo([item(f, 'ok.txt')]);
    await waitFor(() => settled(session));
    expect(session.state, TransferState.completed);
  });

  test('cancelling while waiting for approval cancels cleanly', () async {
    hold = Completer<bool>();
    final f = makeFile('a.txt', 100);
    final session = await sendTo([item(f, 'a.txt')]);
    await waitFor(() => session.state == TransferState.waitingForApproval);

    sender.cancel(session.id);
    expect(session.state, TransferState.cancelled);
    hold!.complete(false);
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(session.state, TransferState.cancelled);
    expect(File('${dst.path}/a.txt').existsSync(), isFalse);
  });

  test('unreachable receiver fails with a readable reason', () async {
    final f = makeFile('a.txt', 10);
    final closed = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final port = closed.port;
    await closed.close();
    final session = await sender.send(
      host: '127.0.0.1',
      port: port,
      items: [item(f, 'a.txt')],
    );
    await waitFor(() => settled(session));
    expect(session.state, TransferState.failed);
    expect(session.failureReason, contains('Could not reach'));
  });

  test('missing source file fails before connecting', () async {
    final f = makeFile('a.txt', 10);
    final it = item(f, 'a.txt');
    f.deleteSync();
    final session = await sendTo([it]);
    await waitFor(() => settled(session));
    expect(session.state, TransferState.failed);
    expect(session.failureReason, contains('not found'));
  });

  test('both devices show the same security code', () async {
    final seen = <TransferSession>[];
    final sub = receiver.sessions.listen(seen.add);
    final f = makeFile('a.txt', 100);
    final session = await sendTo([item(f, 'a.txt')]);
    await waitFor(() => settled(session));
    await waitFor(() => seen.isNotEmpty);
    expect(session.securityCode, matches(RegExp(r'^\d{6}$')));
    expect(seen.first.securityCode, session.securityCode);
    await sub.cancel();
  });

  test('nothing readable crosses the network', () async {
    const marker = 'SECRET-MARKER-DO-NOT-LEAK-1234567890';
    final f = File('${src.path}/secret.txt')
      ..writeAsStringSync(List.filled(2000, marker).join('|'));
    final proxy = await startProxy(receiver.boundPort);
    addTearDown(() => proxy.server.close());

    final session = await sender.send(
      host: '127.0.0.1',
      port: proxy.port,
      items: [item(f, 'secret-file-name.txt')],
    );
    await waitFor(() => settled(session));
    expect(session.state, TransferState.completed,
        reason: session.failureReason);

    final wire = latin1.decode(proxy.captured);
    expect(wire.contains(marker), isFalse, reason: 'file content leaked');
    expect(wire.contains('secret-file-name'), isFalse,
        reason: 'file name leaked');
    expect(wire.contains('Sender'), isFalse, reason: 'device name leaked');
    expect(File('${dst.path}/secret-file-name.txt').readAsStringSync(),
        f.readAsStringSync());
  });

  test('a bit flipped in the offer is detected and nothing is saved',
      () async {
    final f = makeFile('a.txt', 100);
    // 36 handshake bytes + 4 length bytes, then ciphertext.
    final proxy = await startProxy(receiver.boundPort, flipClientByte: 45);
    addTearDown(() => proxy.server.close());

    final session = await sender.send(
      host: '127.0.0.1',
      port: proxy.port,
      items: [item(f, 'a.txt')],
    );
    await waitFor(() => settled(session));
    expect(session.state, TransferState.failed);
    expect(File('${dst.path}/a.txt').existsSync(), isFalse);
  });

  test('a bit flipped inside file data is detected and not completed',
      () async {
    final f = makeFile('big.bin', 700 * 1024);
    final proxy = await startProxy(receiver.boundPort, flipClientByte: 300000);
    addTearDown(() => proxy.server.close());

    final session = await sender.send(
      host: '127.0.0.1',
      port: proxy.port,
      items: [item(f, 'big.bin')],
    );
    await waitFor(() => settled(session));
    expect(session.state, isNot(TransferState.completed));
    expect(File('${dst.path}/big.bin').existsSync(), isFalse);
    await waitFor(partialAreaEmpty);
  });

  test('a tampered handshake key leads to failure, not a silent transfer',
      () async {
    final f = makeFile('a.txt', 100);
    // Byte 10 is inside the client's public key.
    final proxy = await startProxy(receiver.boundPort, flipClientByte: 10);
    addTearDown(() => proxy.server.close());

    final session = await sender.send(
      host: '127.0.0.1',
      port: proxy.port,
      items: [item(f, 'a.txt')],
    );
    await waitFor(() => settled(session));
    expect(session.state, TransferState.failed);
    expect(File('${dst.path}/a.txt').existsSync(), isFalse);
  });

  test('a stranger with the right length but wrong magic is dropped',
      () async {
    final socket = await Socket.connect('127.0.0.1', receiver.boundPort);
    socket.add(List<int>.filled(40, 0x41));
    await socket.flush();
    socket.destroy();

    final f = makeFile('ok.txt', 10);
    final session = await sendTo([item(f, 'ok.txt')]);
    await waitFor(() => settled(session));
    expect(session.state, TransferState.completed);
  });

  test('both sides learn each other\'s proven identity and name', () async {
    final seen = <TransferSession>[];
    final sub = receiver.sessions.listen(seen.add);
    final f = makeFile('a.txt', 100);
    final session = await sendTo([item(f, 'a.txt')]);
    await waitFor(() => settled(session));
    await waitFor(() => seen.isNotEmpty);

    expect(session.peerFingerprint, await rxIdentity.fingerprint);
    expect(seen.first.peerFingerprint, await txIdentity.fingerprint);
    expect(session.peerName, 'Receiver');
    expect(seen.first.peerName, 'Sender');
    await sub.cancel();
  });

  test('unknown devices are untrusted; trusted ones are recognised', () async {
    final f = makeFile('a.txt', 100);
    final first = await sendTo([item(f, 'a.txt')]);
    await waitFor(() => settled(first));
    expect(first.peerTrusted, isFalse);
    expect(offers.single.trusted, isFalse);

    // The user chooses to trust both devices.
    trusted
      ..add(await rxIdentity.fingerprint)
      ..add(await txIdentity.fingerprint);

    final second = await sendTo([item(f, 'a.txt')]);
    await waitFor(() => settled(second));
    expect(second.state, TransferState.completed);
    expect(second.peerTrusted, isTrue);
    expect(offers.last.trusted, isTrue);
    expect(offers.last.senderFingerprint, await txIdentity.fingerprint);
  });

  test('trusting only one side does not mark the other as trusted',
      () async {
    trusted.add(await txIdentity.fingerprint); // receiver knows the sender
    final f = makeFile('a.txt', 100);
    final session = await sendTo([item(f, 'a.txt')]);
    await waitFor(() => settled(session));
    expect(offers.single.trusted, isTrue);
    expect(session.peerTrusted, isFalse); // sender does not know the receiver
  });
}
