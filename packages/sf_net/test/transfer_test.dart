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
  _Proxy(this.server, this.captured, this.connectionBytes);

  final ServerSocket server;
  final List<int> captured;

  /// Client-to-server bytes carried by each connection, in order.
  final List<int> connectionBytes;

  int get port => server.port;
}

/// A man-in-the-middle relay that records all traffic, can flip one bit of
/// the client-to-server stream, and can cut the FIRST connection after a
/// number of client bytes (to simulate a Wi-Fi drop).
Future<_Proxy> startProxy(
  int targetPort, {
  int? flipClientByte,
  int? dropAfterClientBytes,
}) async {
  final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
  final captured = <int>[];
  final connectionBytes = <int>[];

  // Writes and closes on a connection the other side may already have torn
  // down must never throw: that is exactly what happens when the receiver
  // rejects tampered data or we cut the line.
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
    final index = connectionBytes.length;
    connectionBytes.add(0);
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
        var out = Uint8List.fromList(data);
        final drop = dropAfterClientBytes;
        var cut = false;
        if (index == 0 && drop != null && seen + out.length >= drop) {
          out = out.sublist(0, drop - seen);
          cut = true;
        }
        final flip = flipClientByte;
        if (flip != null && flip >= seen && flip < seen + out.length) {
          out[flip - seen] ^= 0x01;
        }
        seen += out.length;
        connectionBytes[index] += out.length;
        captured.addAll(out);
        if (out.isNotEmpty) safeAdd(upstream, out);
        if (cut) {
          client.destroy();
          upstream.destroy();
        }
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
  return _Proxy(server, captured, connectionBytes);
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

  TransferSender makeSender({int maxReconnect = 3}) => TransferSender(
        deviceId: 'tx',
        deviceName: 'Sender',
        identity: txIdentity,
        isTrusted: trusted.contains,
        maxReconnectAttempts: maxReconnect,
        reconnectDelay: const Duration(milliseconds: 50),
      );

  int partialBytes() {
    final base = Directory('${dst.path}/.sf_partial');
    if (!base.existsSync()) return 0;
    var total = 0;
    for (final entity in base.listSync(recursive: true)) {
      if (entity is File && entity.path.endsWith('.part')) {
        total += entity.lengthSync();
      }
    }
    return total;
  }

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
    sender = makeSender();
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
      'resumeId': 'raw1',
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

  test('a bit flipped inside file data is detected and never saved',
      () async {
    final f = makeFile('big.bin', 700 * 1024);
    final proxy = await startProxy(receiver.boundPort, flipClientByte: 300000);
    addTearDown(() => proxy.server.close());
    final once = makeSender(maxReconnect: 0);

    final session = await once.send(
      host: '127.0.0.1',
      port: proxy.port,
      items: [item(f, 'big.bin')],
    );
    await waitFor(() => settled(session));
    expect(session.state, isNot(TransferState.completed));
    expect(File('${dst.path}/big.bin').existsSync(), isFalse);

    // Whatever was kept for resuming must be authentic: an exact prefix of
    // the real file, never any of the tampered bytes.
    await waitFor(() => partialBytes() > 0);
    final source = f.readAsBytesSync();
    final parts = Directory('${dst.path}/.sf_partial')
        .listSync(recursive: true)
        .whereType<File>()
        .where((e) => e.path.endsWith('.part'));
    for (final part in parts) {
      final kept = part.readAsBytesSync();
      expect(kept, source.sublist(0, kept.length));
    }
  });

  test('tampering can never corrupt a file, even if reconnecting heals it',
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

    final saved = File('${dst.path}/big.bin');
    if (session.state == TransferState.completed) {
      // Resuming skipped past the tampered position: the result must be
      // byte-for-byte the real file.
      expect(saved.readAsBytesSync(), f.readAsBytesSync());
    } else {
      expect(saved.existsSync(), isFalse);
    }
  });

  test('a failed checksum leaves no resume folder behind', () async {
    final socket = await Socket.connect('127.0.0.1', receiver.boundPort);
    final channel = await SecureChannel.connect(socket, SocketReader(socket));
    await channel.exchangeIdentity(txIdentity);
    await channel.sendControl({
      'type': 'offer',
      'v': sfProtocolVersion,
      'id': 'cs1',
      'resumeId': 'cs1',
      'senderId': 'x',
      'senderName': 'Raw',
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
    expect((await channel.readControl())['ok'], false);
    socket.destroy();
    await waitFor(partialAreaEmpty);
    expect(Directory('${dst.path}/.sf_partial').listSync(), isEmpty);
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

  group('resume and reconnect', () {
    test('an interrupted transfer continues from where it stopped', () async {
      final f = makeFile('big.bin', 3 * 1024 * 1024);
      final proxy = await startProxy(
        receiver.boundPort,
        dropAfterClientBytes: 1500 * 1024,
      );
      addTearDown(() => proxy.server.close());
      final manual = makeSender(maxReconnect: 0);

      final session = await manual.send(
        host: '127.0.0.1',
        port: proxy.port,
        items: [item(f, 'big.bin')],
      );
      await waitFor(() => session.state == TransferState.interrupted);
      await waitFor(() => partialBytes() > 0);
      final held = partialBytes();
      expect(held, lessThan(f.lengthSync()));

      manual.retry(session.id);
      await waitFor(() => session.state == TransferState.completed);

      expect(File('${dst.path}/big.bin').readAsBytesSync(),
          f.readAsBytesSync());
      expect(proxy.connectionBytes.length, 2);
      // The second connection carried only the rest, not the whole file.
      expect(proxy.connectionBytes[1],
          lessThan(f.lengthSync() - held + 64 * 1024));
      expect(offers.length, 1,
          reason: 'a continuation of an accepted transfer is not asked again');
      await waitFor(partialAreaEmpty);
    });

    test('reconnects by itself after a connection drop', () async {
      final f = makeFile('big.bin', 3 * 1024 * 1024);
      final proxy = await startProxy(
        receiver.boundPort,
        dropAfterClientBytes: 1500 * 1024,
      );
      addTearDown(() => proxy.server.close());

      final session = await sender.send(
        host: '127.0.0.1',
        port: proxy.port,
        items: [item(f, 'big.bin')],
      );
      await waitFor(() => session.state == TransferState.completed);

      expect(session.history.any((h) => h.state == TransferState.reconnecting),
          isTrue);
      expect(File('${dst.path}/big.bin').readAsBytesSync(),
          f.readAsBytesSync());
      expect(offers.length, 1);
      expect(proxy.connectionBytes.length, 2);
    });

    test('a source file changed in between restarts from the beginning',
        () async {
      final f = makeFile('big.bin', 3 * 1024 * 1024);
      final proxy = await startProxy(
        receiver.boundPort,
        dropAfterClientBytes: 1500 * 1024,
      );
      addTearDown(() => proxy.server.close());
      final manual = makeSender(maxReconnect: 0);

      final session = await manual.send(
        host: '127.0.0.1',
        port: proxy.port,
        items: [item(f, 'big.bin')],
      );
      await waitFor(() => session.state == TransferState.interrupted);
      await waitFor(() => partialBytes() > 0);

      // Same size, different content inside the part already delivered.
      final changed = f.readAsBytesSync();
      changed[100] ^= 0xFF;
      f.writeAsBytesSync(changed);

      manual.retry(session.id);
      await waitFor(() => session.state == TransferState.completed);

      expect(File('${dst.path}/big.bin').readAsBytesSync(), changed);
      expect(proxy.connectionBytes[1], greaterThanOrEqualTo(f.lengthSync()),
          reason: 'the whole file had to be sent again');
    });

    test('partial data is scoped to the sender identity', () async {
      final f = makeFile('big.bin', 3 * 1024 * 1024);
      final proxy = await startProxy(
        receiver.boundPort,
        dropAfterClientBytes: 1500 * 1024,
      );
      addTearDown(() => proxy.server.close());
      final manual = makeSender(maxReconnect: 0);
      final session = await manual.send(
        host: '127.0.0.1',
        port: proxy.port,
        items: [item(f, 'big.bin')],
      );
      await waitFor(() => session.state == TransferState.interrupted);
      await waitFor(() => partialBytes() > 0);

      final names = Directory('${dst.path}/.sf_partial')
          .listSync()
          .map((e) => e.uri.pathSegments.where((x) => x.isNotEmpty).last)
          .toList();
      final prefix = (await txIdentity.fingerprint).substring(0, 16);
      expect(names.single, startsWith('${prefix}_'));
    });

    test('a finished transfer that is offered again is not duplicated',
        () async {
      Future<Map<String, Object?>> rawSend() async {
        final socket = await Socket.connect('127.0.0.1', receiver.boundPort);
        final channel =
            await SecureChannel.connect(socket, SocketReader(socket));
        await channel.exchangeIdentity(txIdentity);
        await channel.sendControl({
          'type': 'offer',
          'v': sfProtocolVersion,
          'id': 'o${DateTime.now().microsecondsSinceEpoch}',
          'resumeId': 'same-transfer',
          'senderId': 'x',
          'senderName': 'Raw',
          'files': [
            {'path': 'x.bin', 'size': 3},
          ],
        });
        final reply = await channel.readControl();
        if (reply['type'] != 'accept') {
          socket.destroy();
          return reply;
        }
        await channel.sendControl({'type': 'file', 'index': 0, 'size': 3});
        await channel.sendData([1, 2, 3]);
        await channel.sendControl({
          'type': 'fileEnd',
          'index': 0,
          'sha256': sha256OfBytes([1, 2, 3]),
        });
        final result = await channel.readControl();
        socket.destroy();
        return result;
      }

      final first = await rawSend();
      expect(first['ok'], true);
      final second = await rawSend();
      expect(second['type'], 'done');
      expect(File('${dst.path}/x.bin').existsSync(), isTrue);
      expect(File('${dst.path}/x (1).bin').existsSync(), isFalse);
    });

    test('nothing is placed unless every file verified (all or nothing)',
        () async {
      final socket = await Socket.connect('127.0.0.1', receiver.boundPort);
      final channel = await SecureChannel.connect(socket, SocketReader(socket));
      await channel.exchangeIdentity(txIdentity);
      await channel.sendControl({
        'type': 'offer',
        'v': sfProtocolVersion,
        'id': 'aon1',
        'resumeId': 'aon1',
        'senderId': 'x',
        'senderName': 'Raw',
        'files': [
          {'path': 'good.bin', 'size': 3},
          {'path': 'bad.bin', 'size': 3},
        ],
      });
      expect((await channel.readControl())['type'], 'accept');

      await channel.sendControl({'type': 'file', 'index': 0, 'size': 3});
      await channel.sendData([1, 2, 3]);
      await channel.sendControl({
        'type': 'fileEnd',
        'index': 0,
        'sha256': sha256OfBytes([1, 2, 3]),
      });
      await channel.sendControl({'type': 'file', 'index': 1, 'size': 3});
      await channel.sendData([4, 5, 6]);
      await channel.sendControl({
        'type': 'fileEnd',
        'index': 1,
        'sha256': '0' * 64,
      });
      final result = await channel.readControl();
      expect(result['ok'], false);
      expect(File('${dst.path}/good.bin').existsSync(), isFalse,
          reason: 'a verified file must not be placed when another failed');
      expect(File('${dst.path}/bad.bin').existsSync(), isFalse);
      socket.destroy();
    });

    test('abandoned partial data older than three days is removed on start',
        () async {
      final old = Directory('${dst.path}/.sf_partial/old_transfer')
        ..createSync(recursive: true);
      File('${old.path}/0.part')
        ..writeAsBytesSync([1, 2, 3])
        ..setLastModifiedSync(DateTime.now().subtract(const Duration(days: 4)));
      final fresh = Directory('${dst.path}/.sf_partial/fresh_transfer')
        ..createSync(recursive: true);
      File('${fresh.path}/0.part').writeAsBytesSync([1]);

      final other = TransferReceiver(
        deviceId: 'rx2',
        deviceName: 'Receiver 2',
        destination: () async => dst.path,
        onOffer: (_) async => true,
        identity: await DeviceIdentity.generate(),
        port: 0,
      );
      await other.start();
      addTearDown(other.stop);

      await waitFor(() => !old.existsSync());
      expect(fresh.existsSync(), isTrue);
    });
  });
}
