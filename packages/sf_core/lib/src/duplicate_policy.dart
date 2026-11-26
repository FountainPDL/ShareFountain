import 'package:path/path.dart' as p;

enum DuplicatePolicy { replace, skip, keepBoth, replaceIfNewer, ask }

enum DuplicateAction { write, skip, writeWithNewName, askUser }

class DuplicateDecision {
  const DuplicateDecision(this.action, {this.fileName});
  final DuplicateAction action;

  /// The name to use when [action] is write or writeWithNewName.
  final String? fileName;
}

/// Returns "name (1).ext", "name (2).ext", ... not present in [existing]
/// (compared case-insensitively).
String uniqueName(String name, Set<String> existing) {
  final lower = existing.map((e) => e.toLowerCase()).toSet();
  if (!lower.contains(name.toLowerCase())) return name;
  final ext = p.extension(name);
  final stem = ext.isEmpty ? name : name.substring(0, name.length - ext.length);
  var i = 1;
  while (lower.contains('$stem ($i)$ext'.toLowerCase())) {
    i++;
  }
  return '$stem ($i)$ext';
}

DuplicateDecision decideDuplicate({
  required DuplicatePolicy policy,
  required String name,
  required Set<String> existingNames,
  DateTime? incomingModified,
  DateTime? existingModified,
}) {
  final exists = existingNames.any((e) => e.toLowerCase() == name.toLowerCase());
  if (!exists) {
    return DuplicateDecision(DuplicateAction.write, fileName: name);
  }
  switch (policy) {
    case DuplicatePolicy.replace:
      return DuplicateDecision(DuplicateAction.write, fileName: name);
    case DuplicatePolicy.skip:
      return const DuplicateDecision(DuplicateAction.skip);
    case DuplicatePolicy.keepBoth:
      return DuplicateDecision(
        DuplicateAction.writeWithNewName,
        fileName: uniqueName(name, existingNames),
      );
    case DuplicatePolicy.replaceIfNewer:
      if (incomingModified != null &&
          existingModified != null &&
          incomingModified.isAfter(existingModified)) {
        return DuplicateDecision(DuplicateAction.write, fileName: name);
      }
      return const DuplicateDecision(DuplicateAction.skip);
    case DuplicatePolicy.ask:
      return const DuplicateDecision(DuplicateAction.askUser);
  }
}
