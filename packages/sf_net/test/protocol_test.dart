import 'dart:async';
import 'dart:convert';

import 'package:sf_net/sf_net.dart';
import 'package:test/test.dart';

void main() {
  group('SocketReader', () {
    test('readExact reassembles data split across chunks', () async {
      final reader = SocketReader(Stream.fromIterable([
        [1],
        [2, 3],
        [4, 5, 6],
      ]));
      expect(await reader.readExact(4), [1, 2, 3, 4]);
      expect(await reader.readExact(2), [5, 6]);
    });

    test('a closed stream throws ConnectionClosedException', () async {
      final reader = SocketReader(Stream.value([1, 2, 3]));
      await expectLater(
        reader.readExact(10),
        throwsA(isA<ConnectionClosedException>()),
      );
    });

    test('readChunks streams exactly N bytes and leaves the rest', () async {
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
    List<int> msg(Map<String, Object?> m) => utf8.encode(jsonEncode(m));

    final valid = <String, Object?>{
      'app': 'sharefountain',
      'v': 1,
      'proto': sfProtocolVersion,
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
      expect(parseAnnouncement(msg(valid), '1.2.3.4', ownId: 'peer1'), isNull);
    });

    test('ignores devices speaking an older, unencrypted protocol', () {
      expect(
        parseAnnouncement(msg({...valid, 'proto': 1}), 'x', ownId: 'me'),
        isNull,
      );
      final noProto = {...valid}..remove('proto');
      expect(parseAnnouncement(msg(noProto), 'x', ownId: 'me'), isNull);
    });

    test('ignores foreign apps, bad ports and garbage', () {
      expect(
        parseAnnouncement(msg({...valid, 'app': 'other'}), 'x', ownId: 'me'),
        isNull,
      );
      expect(
        parseAnnouncement(msg({...valid, 'port': 70000}), 'x', ownId: 'me'),
        isNull,
      );
      expect(
        parseAnnouncement(msg({...valid, 'port': '1'}), 'x', ownId: 'me'),
        isNull,
      );
      expect(parseAnnouncement([1, 2, 3], 'x', ownId: 'me'), isNull);
    });

    test('truncates very long names', () {
      final peer = parseAnnouncement(
        msg({...valid, 'name': 'n' * 500}),
        'x',
        ownId: 'me',
      );
      expect(peer!.name.length, 64);
    });
  });
}
