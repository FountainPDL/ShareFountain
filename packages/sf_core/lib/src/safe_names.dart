import 'package:path/path.dart' as p;

const _reservedWindowsNames = {
  'con', 'prn', 'aux', 'nul', //
  'com1', 'com2', 'com3', 'com4', 'com5', 'com6', 'com7', 'com8', 'com9',
  'lpt1', 'lpt2', 'lpt3', 'lpt4', 'lpt5', 'lpt6', 'lpt7', 'lpt8', 'lpt9',
};

final _illegalChars = RegExp(r'[\x00-\x1F<>:"/\\|?*]');

/// Makes a single file name safe on every supported platform.
///
/// Removes path separators, control and reserved characters, avoids Windows
/// reserved device names, trims dots/spaces and limits length to 255
/// characters while keeping the extension.
String sanitizeFileName(String name) {
  var clean = name.replaceAll(_illegalChars, '_').trim();
  clean = clean.replaceAll(RegExp(r'^[. ]+|[. ]+$'), '');
  if (clean.isEmpty) return 'unnamed';

  final dot = clean.indexOf('.');
  final stem = (dot == -1 ? clean : clean.substring(0, dot)).toLowerCase();
  if (_reservedWindowsNames.contains(stem)) clean = '_$clean';

  if (clean.length > 255) {
    final ext = p.extension(clean);
    final keep = ext.length < 20 ? ext : '';
    clean = clean.substring(0, 255 - keep.length) + keep;
  }
  return clean;
}

/// Safely joins an untrusted relative path (from a remote sender) under
/// [root]. Returns null when the path is absolute, empty or tries to escape
/// the root (path traversal).
String? safeJoin(String root, String relativePath) {
  if (relativePath.isEmpty) return null;
  if (relativePath.startsWith('/') ||
      relativePath.startsWith(r'\') ||
      RegExp(r'^[A-Za-z]:').hasMatch(relativePath)) {
    return null;
  }
  final segments = relativePath.split(RegExp(r'[\\/]'));
  final clean = <String>[];
  for (final segment in segments) {
    if (segment.isEmpty || segment == '.') continue;
    if (segment == '..') return null;
    clean.add(sanitizeFileName(segment));
  }
  if (clean.isEmpty) return null;
  return p.joinAll([root, ...clean]);
}
