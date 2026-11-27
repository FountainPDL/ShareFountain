import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

class ConnectionClosedException implements Exception {
  const ConnectionClosedException();

  @override
  String toString() => 'Connection closed unexpectedly';
}

/// Sequential reader over a byte stream (a socket).
///
/// Supports exact-length reads and streaming a fixed number of bytes to a
/// callback without holding them all in memory. Not safe for concurrent reads.
class SocketReader {
  SocketReader(Stream<List<int>> stream)
      : _iterator = StreamIterator<List<int>>(stream);

  final StreamIterator<List<int>> _iterator;
  List<int> _buffer = const <int>[];
  int _position = 0;

  Future<bool> _fill() async {
    while (_position >= _buffer.length) {
      if (!await _iterator.moveNext()) return false;
      _buffer = _iterator.current;
      _position = 0;
    }
    return true;
  }

  Future<Uint8List> readExact(int length) async {
    final out = Uint8List(length);
    var filled = 0;
    while (filled < length) {
      if (!await _fill()) throw const ConnectionClosedException();
      final take = math.min(length - filled, _buffer.length - _position);
      out.setRange(filled, filled + take, _buffer, _position);
      filled += take;
      _position += take;
    }
    return out;
  }

  /// Reads exactly [length] bytes and hands them to [onChunk] piece by piece.
  Future<void> readChunks(
    int length,
    FutureOr<void> Function(List<int> chunk) onChunk,
  ) async {
    var remaining = length;
    while (remaining > 0) {
      if (!await _fill()) throw const ConnectionClosedException();
      final take = math.min(remaining, _buffer.length - _position);
      await onChunk(_buffer.sublist(_position, _position + take));
      _position += take;
      remaining -= take;
    }
  }

  Future<void> cancel() async {
    await _iterator.cancel();
  }
}
