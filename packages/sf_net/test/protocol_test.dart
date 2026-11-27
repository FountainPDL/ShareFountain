import 'dart:async';

import 'package:sf_net/sf_net.dart';
import 'package:test/test.dart';

void main() {
  group('frames', () {
    test('round trip even when the stream delivers one byte at a time',
        () async {
      final controller = StreamController<List<int>>();
      final reader = SocketReader(controller.stream);
      final bytes = encodeFrame({'type': 'offer', 'n': 42, 'name': 'héllo'});

      final future = readFrame(reader);
      for (final b in bytes) {
        controller.add([b]);
      }
      final frame = await future;
      expect(frame['type'], 'offer');
      expect(frame['n'], 42);
      expect(frame['name'], 'héllo');
      await controller.close();
    });

    test('two frames in one chunk are both read', () async {
      final a = encodeFrame({'i': 1});
      final b = encodeFrame({'i': 2});
      final reader = SocketReader(Stream.value([...a, ...b]));
      expect((await readFrame(reader))['i'], 1);
      expect((await readFrame(reader))['i'], 2);
    });

    test('closed stream mid-frame throws ConnectionClosedException', () async {
      final bytes = encodeFrame({'type': 'x'});
      final reader = SocketReader(Stream.value(bytes.sublist(0, 6)));
      expect(readFrame(reader), throwsA(isA<ConnectionClosedException>()));
    });

    test('absurd frame length is rejected', () async {
      final reader =
          SocketReader(Stream.value([0xFF, 0xFF, 0xFF, 0xFF, 1, 2, 3]));
      expect(readFrame(reader), throwsA(isA<ProtocolException>()));
    });

    test('zero frame length is rejected', () async {
      final reader = SocketReader(Stream.value([0, 0, 0, 0]));
      expect(readFrame(reader), throwsA(isA<ProtocolException>()));
    });

    test('non-object JSON is rejected', () async {
      final body = [0x5B, 0x31, 0x5D]; // [1]
      final reader = SocketReader(Stream.value([0, 0, 0, 3, ...body]));
      expect(readFrame(reader), throwsA(isA<ProtocolException>()));
    });
  });

  group('readChunks', () {
    test('streams exactly N bytes and leaves the rest', () async {
      final reader = SocketReader(Stream.fromIterable([
        [1, 2, 3],
        [4, 5, 6, 7],
      ]));
      final got = <int>[];
      await reader.readChunks(5, got.addAll);
      expect(got, [1, 2, 3, 4, 5]);
      expect(await reader.readExact(2), [6, 7]);
    });
  });

  group('parseAnnouncement', () {
    List<int> msg(Map<String, Object?> m) =>
        encodeFrame(m).sublist(4); // JSON body only

    final valid = {
      'app': 'sharefountain',
      'v': 1,
      'id': 'peer1',
      'name': 'Pixel',
      'platform': 'android',
      'port': 47475,
    };

    test('accepts a valid announcement', () {
      final peer = parseAnnouncement(msg(valid), '192.168.1.5', ownId: 'me');
      expect(peer, isNotNull);
      expect(peer!.name, 'Pixel');
      expect(peer.host, '192.168.1.5');
      expect(peer.port, 47475);
    });

    test('ignores our own announcements', () {
      expect(
          parseAnnouncement(msg(valid), '1.2.3.4', ownId: 'peer1'), isNull);
    });

    test('ignores foreign apps, bad ports and garbage', () {
      expect(
          parseAnnouncement(msg({...valid, 'app': 'other'}), 'x', ownId: 'me'),
          isNull);
      expect(
          parseAnnouncement(msg({...valid, 'port': 70000}), 'x', ownId: 'me'),
          isNull);
      expect(
          parseAnnouncement(msg({...valid, 'port': '1'}), 'x', ownId: 'me'),
          isNull);
      expect(parseAnnouncement([1, 2, 3], 'x', ownId: 'me'), isNull);
    });

    test('truncates very long names', () {
      final peer = parseAnnouncement(
          msg({...valid, 'name': 'n' * 500}), 'x', ownId: 'me');
      expect(peer!.name.length, 64);
    });
  });
}
