import 'dart:io';

import 'package:sf_net/sf_net.dart';
import 'package:test/test.dart';

void main() {
  late Directory tmp;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('sf_folder_test_');
  });

  tearDown(() async {
    await tmp.delete(recursive: true);
  });

  File write(String relative, List<int> bytes) {
    final f = File('${tmp.path}/$relative')..createSync(recursive: true);
    f.writeAsBytesSync(bytes);
    return f;
  }

  test('lists nested files with the folder name and forward slashes', () async {
    final root = Directory('${tmp.path}/Holiday')..createSync();
    write('Holiday/a.txt', [1, 2, 3]);
    write('Holiday/photos/2026/b.jpg', List.filled(10, 7));
    write('Holiday/photos/c.jpg', [1]);

    final items = await collectFolderItems(root);
    expect(items.map((i) => i.relativePath).toList(), [
      'Holiday/a.txt',
      'Holiday/photos/2026/b.jpg',
      'Holiday/photos/c.jpg',
    ]);
    expect(items.map((i) => i.size).toList(), [3, 10, 1]);
    for (final item in items) {
      expect(File(item.absolutePath).existsSync(), isTrue);
      expect(item.relativePath.contains('\\'), isFalse);
    }
  });

  test('empty folders produce nothing', () async {
    final root = Directory('${tmp.path}/Empty')..createSync();
    Directory('${root.path}/inner').createSync();
    expect(await collectFolderItems(root), isEmpty);
  });

  test('symbolic links are never followed', () async {
    final outside = write('outside/secret.txt', [9, 9, 9]);
    final root = Directory('${tmp.path}/Docs')..createSync();
    write('Docs/real.txt', [1]);
    try {
      Link('${root.path}/link-to-file').createSync(outside.path);
      Link('${root.path}/link-to-dir').createSync('${tmp.path}/outside');
    } on FileSystemException {
      markTestSkipped('Symbolic links are not available here.');
      return;
    }
    final items = await collectFolderItems(root);
    expect(items.map((i) => i.relativePath).toList(), ['Docs/real.txt']);
  });

  test('too many files is reported clearly', () async {
    final root = Directory('${tmp.path}/Many')..createSync();
    for (var i = 0; i < 5; i++) {
      write('Many/f$i.txt', [i]);
    }
    await expectLater(
      collectFolderItems(root, maxFiles: 3),
      throwsA(isA<StateError>()),
    );
  });

  test('items survive the receiver path rules (no traversal possible)',
      () async {
    final root = Directory('${tmp.path}/Safe')..createSync();
    write('Safe/ok.txt', [1]);
    final items = await collectFolderItems(root);
    for (final item in items) {
      expect(item.relativePath.startsWith('/'), isFalse);
      expect(item.relativePath.contains('..'), isFalse);
    }
  });
}
