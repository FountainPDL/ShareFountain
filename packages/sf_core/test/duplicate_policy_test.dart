import 'package:sf_core/sf_core.dart';
import 'package:test/test.dart';

void main() {
  group('uniqueName', () {
    test('returns the name when free', () {
      expect(uniqueName('a.txt', {'b.txt'}), 'a.txt');
    });

    test('adds a counter before the extension', () {
      expect(uniqueName('a.txt', {'a.txt'}), 'a (1).txt');
      expect(uniqueName('a.txt', {'a.txt', 'a (1).txt'}), 'a (2).txt');
    });

    test('is case-insensitive and handles no extension', () {
      expect(uniqueName('Notes', {'notes'}), 'Notes (1)');
    });
  });

  group('decideDuplicate', () {
    final existing = {'a.txt'};

    test('no conflict always writes', () {
      for (final policy in DuplicatePolicy.values) {
        final d = decideDuplicate(
            policy: policy, name: 'new.txt', existingNames: existing);
        expect(d.action, DuplicateAction.write);
        expect(d.fileName, 'new.txt');
      }
    });

    test('replace writes over the existing file', () {
      final d = decideDuplicate(
          policy: DuplicatePolicy.replace,
          name: 'a.txt',
          existingNames: existing);
      expect(d.action, DuplicateAction.write);
    });

    test('skip skips', () {
      final d = decideDuplicate(
          policy: DuplicatePolicy.skip,
          name: 'a.txt',
          existingNames: existing);
      expect(d.action, DuplicateAction.skip);
    });

    test('keepBoth renames', () {
      final d = decideDuplicate(
          policy: DuplicatePolicy.keepBoth,
          name: 'a.txt',
          existingNames: existing);
      expect(d.action, DuplicateAction.writeWithNewName);
      expect(d.fileName, 'a (1).txt');
    });

    test('replaceIfNewer compares modification times', () {
      final older = DateTime(2024, 1, 1);
      final newer = DateTime(2025, 1, 1);
      expect(
        decideDuplicate(
          policy: DuplicatePolicy.replaceIfNewer,
          name: 'a.txt',
          existingNames: existing,
          incomingModified: newer,
          existingModified: older,
        ).action,
        DuplicateAction.write,
      );
      expect(
        decideDuplicate(
          policy: DuplicatePolicy.replaceIfNewer,
          name: 'a.txt',
          existingNames: existing,
          incomingModified: older,
          existingModified: newer,
        ).action,
        DuplicateAction.skip,
      );
    });

    test('replaceIfNewer without timestamps is conservative (skip)', () {
      final d = decideDuplicate(
          policy: DuplicatePolicy.replaceIfNewer,
          name: 'a.txt',
          existingNames: existing);
      expect(d.action, DuplicateAction.skip);
    });

    test('ask defers to the user', () {
      final d = decideDuplicate(
          policy: DuplicatePolicy.ask,
          name: 'a.txt',
          existingNames: existing);
      expect(d.action, DuplicateAction.askUser);
    });
  });
}
