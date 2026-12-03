import 'dart:io';

import 'package:path/path.dart' as p;

import 'models.dart';
import 'protocol.dart';

/// Lists every file under [root] as [SendItem]s, keeping the folder structure
/// (paths are `<folder name>/<relative path>` with forward slashes).
///
/// Symbolic links are skipped (never followed, so a link cannot pull in files
/// from elsewhere) and empty folders produce nothing. Throws a [StateError]
/// if there are more than [maxFiles] files.
Future<List<SendItem>> collectFolderItems(
  Directory root, {
  int maxFiles = maxOfferedFiles,
}) async {
  final rootPath = root.absolute.path;
  var name = p.basename(rootPath);
  if (name.isEmpty || name == '.' || name == '/') name = 'folder';

  final items = <SendItem>[];
  await for (final entity in root.list(recursive: true, followLinks: false)) {
    if (entity is! File) continue;
    if (items.length >= maxFiles) {
      throw StateError('That folder has more than $maxFiles files.');
    }
    final relative = p.split(p.relative(entity.path, from: rootPath)).join('/');
    items.add(SendItem(
      absolutePath: entity.path,
      relativePath: '$name/$relative',
      size: await entity.length(),
    ));
  }
  items.sort((a, b) => a.relativePath.compareTo(b.relativePath));
  return items;
}
