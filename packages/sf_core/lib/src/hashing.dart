import 'package:crypto/crypto.dart';

/// SHA-256 of a byte stream (hex, lowercase).
Future<String> sha256OfStream(Stream<List<int>> stream) async {
  final digest = await sha256.bind(stream).first;
  return digest.toString();
}

/// SHA-256 of in-memory bytes (hex, lowercase).
String sha256OfBytes(List<int> bytes) => sha256.convert(bytes).toString();
