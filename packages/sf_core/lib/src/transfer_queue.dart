import 'transfer_session.dart';

enum TransferPriority { high, normal, low }

class _Entry {
  _Entry(this.session, this.priority, this.sequence);
  final TransferSession session;
  final TransferPriority priority;
  final int sequence;
}

/// Priority queue: higher priority first, FIFO within a priority.
class TransferQueue {
  final List<_Entry> _entries = [];
  int _sequence = 0;

  int get length => _entries.length;
  bool get isEmpty => _entries.isEmpty;

  bool contains(String sessionId) =>
      _entries.any((e) => e.session.id == sessionId);

  void add(
    TransferSession session, {
    TransferPriority priority = TransferPriority.normal,
  }) {
    if (contains(session.id)) {
      throw ArgumentError('Session ${session.id} is already queued.');
    }
    _entries.add(_Entry(session, priority, _sequence++));
  }

  TransferSession? peek() {
    final best = _best();
    return best?.session;
  }

  TransferSession? takeNext() {
    final best = _best();
    if (best == null) return null;
    _entries.remove(best);
    return best.session;
  }

  bool remove(String sessionId) {
    final before = _entries.length;
    _entries.removeWhere((e) => e.session.id == sessionId);
    return _entries.length != before;
  }

  _Entry? _best() {
    if (_entries.isEmpty) return null;
    var best = _entries.first;
    for (final e in _entries.skip(1)) {
      final byPriority = e.priority.index.compareTo(best.priority.index);
      if (byPriority < 0 || (byPriority == 0 && e.sequence < best.sequence)) {
        best = e;
      }
    }
    return best;
  }
}
