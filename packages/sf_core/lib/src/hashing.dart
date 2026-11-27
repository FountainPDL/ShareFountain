import 'dart:convert';

import 'package:crypto/crypto.dart';

/// SHA-256 of a byte stream (hex, lowercase).
Future<String> sha256OfStream(Stream<List<int>> stream) async {
  final digest = await sha256.bind(stream).first;
  return digest.toString();
}

/// SHA-256 of in-memory bytes (hex, lowercase).
String sha256OfBytes(List<int> bytes) => sha256.convert(bytes).toString();

class _DigestSink implements Sink<Digest> {
  Digest? value;

  @override
  void add(Digest data) => value = data;

  @override
  void close() {}
}

/// Incremental SHA-256 for data that arrives in chunks (file transfer).
///
/// Call [add] for every chunk, then [close] once to get the hex digest.
class IncrementalSha256 {
  IncrementalSha256() : _sink = _DigestSink() {
    _input = sha256.startChunkedConversion(_sink);
  }

  final _DigestSink _sink;
  late final ByteConversionSink _input;
  String? _result;

  void add(List<int> bytes) {
    if (_result != null) throw StateError('Hash already closed.');
    _input.add(bytes);
  }

  String close() {
    if (_result == null) {
      _input.close();
      _result = _sink.value.toString();
    }
    return _result!;
  }
}
