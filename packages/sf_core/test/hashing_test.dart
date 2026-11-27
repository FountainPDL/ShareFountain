import 'dart:convert';

import 'package:sf_core/sf_core.dart';
import 'package:test/test.dart';

void main() {
  const emptyHash =
      'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855';
  const abcHash =
      'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad';

  test('sha256 of empty input', () {
    expect(sha256OfBytes(const []), emptyHash);
  });

  test('sha256 of "abc" (NIST vector)', () {
    expect(sha256OfBytes(utf8.encode('abc')), abcHash);
  });

  test('streamed hash equals one-shot hash regardless of chunking', () async {
    final bytes = utf8.encode('abc');
    final stream = Stream<List<int>>.fromIterable([
      bytes.sublist(0, 1),
      bytes.sublist(1, 2),
      bytes.sublist(2),
    ]);
    expect(await sha256OfStream(stream), abcHash);
  });

  test('streamed hash of empty stream', () async {
    expect(await sha256OfStream(const Stream<List<int>>.empty()), emptyHash);
  });

  test('incremental hash equals one-shot hash for any chunking', () {
    final bytes = List<int>.generate(10000, (i) => i % 251);
    final inc = IncrementalSha256();
    for (var i = 0; i < bytes.length; i += 777) {
      inc.add(bytes.sublist(i, i + 777 > bytes.length ? bytes.length : i + 777));
    }
    expect(inc.close(), sha256OfBytes(bytes));
    expect(inc.close(), sha256OfBytes(bytes), reason: 'close is idempotent');
    expect(() => inc.add([1]), throwsStateError);
  });

  test('incremental hash of nothing is the empty hash', () {
    expect(IncrementalSha256().close(), emptyHash);
  });
}
