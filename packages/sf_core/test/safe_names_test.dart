import 'package:sf_core/sf_core.dart';
import 'package:test/test.dart';

void main() {
  group('sanitizeFileName', () {
    test('keeps normal names', () {
      expect(sanitizeFileName('holiday photo.jpg'), 'holiday photo.jpg');
    });

    test('removes separators and illegal characters', () {
      expect(sanitizeFileName('a/b\\c:d*e?.txt'), 'a_b_c_d_e_.txt');
    });

    test('empty and dot-only names become unnamed', () {
      expect(sanitizeFileName(''), 'unnamed');
      expect(sanitizeFileName('...'), 'unnamed');
      expect(sanitizeFileName('  '), 'unnamed');
    });

    test('Windows reserved names are prefixed', () {
      expect(sanitizeFileName('CON'), '_CON');
      expect(sanitizeFileName('nul.txt'), '_nul.txt');
      expect(sanitizeFileName('com1.log'), '_com1.log');
    });

    test('long names are shortened but keep the extension', () {
      final name = '${'a' * 400}.mp4';
      final clean = sanitizeFileName(name);
      expect(clean.length, 255);
      expect(clean.endsWith('.mp4'), isTrue);
    });

    test('control characters are replaced', () {
      expect(sanitizeFileName('bad\x00name\n.txt'), 'bad_name_.txt');
    });
  });

  group('safeJoin', () {
    test('joins plain relative paths under the root', () {
      expect(safeJoin('/dl', 'a/b/c.txt'), '/dl/a/b/c.txt');
    });

    test('rejects path traversal', () {
      expect(safeJoin('/dl', '../etc/passwd'), isNull);
      expect(safeJoin('/dl', 'a/../../x'), isNull);
      expect(safeJoin('/dl', r'a\..\..\x'), isNull);
    });

    test('rejects absolute paths', () {
      expect(safeJoin('/dl', '/etc/passwd'), isNull);
      expect(safeJoin('/dl', r'\windows\system32'), isNull);
      expect(safeJoin('/dl', r'C:\windows'), isNull);
    });

    test('rejects empty paths', () {
      expect(safeJoin('/dl', ''), isNull);
      expect(safeJoin('/dl', './'), isNull);
    });

    test('ignores dot and empty segments', () {
      expect(safeJoin('/dl', './a//b.txt'), '/dl/a/b.txt');
    });
  });
}
