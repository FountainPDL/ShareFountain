import 'package:sf_core/sf_core.dart';
import 'package:test/test.dart';

TransferSession _s(String id) => TransferSession(
      id: id,
      label: id,
      source: 'a',
      destination: 'b',
      totalBytes: 1,
    );

void main() {
  group('TransferQueue', () {
    test('is FIFO within the same priority', () {
      final q = TransferQueue()
        ..add(_s('1'))
        ..add(_s('2'))
        ..add(_s('3'));
      expect(q.takeNext()!.id, '1');
      expect(q.takeNext()!.id, '2');
      expect(q.takeNext()!.id, '3');
      expect(q.takeNext(), isNull);
    });

    test('higher priority goes first', () {
      final q = TransferQueue()
        ..add(_s('low'), priority: TransferPriority.low)
        ..add(_s('normal'))
        ..add(_s('high'), priority: TransferPriority.high);
      expect(q.takeNext()!.id, 'high');
      expect(q.takeNext()!.id, 'normal');
      expect(q.takeNext()!.id, 'low');
    });

    test('rejects duplicates and supports removal', () {
      final q = TransferQueue()..add(_s('1'));
      expect(() => q.add(_s('1')), throwsArgumentError);
      expect(q.remove('1'), isTrue);
      expect(q.remove('1'), isFalse);
      expect(q.isEmpty, isTrue);
    });

    test('peek does not remove', () {
      final q = TransferQueue()..add(_s('1'));
      expect(q.peek()!.id, '1');
      expect(q.length, 1);
    });
  });
}
