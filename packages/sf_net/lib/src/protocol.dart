import 'dart:convert';
import 'dart:typed_data';

import 'socket_reader.dart';

/// Wire protocol version. A frame is a 4-byte big-endian length followed by
/// a UTF-8 JSON object. File contents are raw bytes between frames.
///
/// Sender -> receiver: offer, then for each file: file, <bytes>, fileEnd.
/// Receiver -> sender: accept | reject, then result.
const int sfProtocolVersion = 1;

const int discoveryPort = 47474;
const int defaultTransferPort = 47475;

const int maxFrameBytes = 4 * 1024 * 1024;
const int transferChunkBytes = 256 * 1024;
const int maxOfferedFiles = 20000;

class ProtocolException implements Exception {
  const ProtocolException(this.message);

  final String message;

  @override
  String toString() => 'ProtocolException: $message';
}

Uint8List encodeFrame(Map<String, Object?> message) {
  final body = utf8.encode(jsonEncode(message));
  if (body.length > maxFrameBytes) {
    throw const ProtocolException('Frame too large');
  }
  final out = Uint8List(4 + body.length);
  ByteData.view(out.buffer).setUint32(0, body.length, Endian.big);
  out.setRange(4, out.length, body);
  return out;
}

Future<Map<String, Object?>> readFrame(SocketReader reader) async {
  final head = await reader.readExact(4);
  final length = ByteData.sublistView(head).getUint32(0, Endian.big);
  if (length == 0 || length > maxFrameBytes) {
    throw ProtocolException('Invalid frame length $length');
  }
  final body = await reader.readExact(length);
  final decoded = jsonDecode(utf8.decode(body));
  if (decoded is! Map<String, dynamic>) {
    throw const ProtocolException('Frame is not a JSON object');
  }
  return decoded;
}
