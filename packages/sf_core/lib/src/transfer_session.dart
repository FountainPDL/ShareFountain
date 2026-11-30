import 'transfer_state.dart';

enum VerificationStatus { notVerified, verified, mismatch }

class InvalidTransitionError extends StateError {
  InvalidTransitionError(TransferState from, TransferState to)
      : super('Invalid transfer transition: ${from.name} -> ${to.name}');
}

class StateChange {
  const StateChange(this.state, this.at);
  final TransferState state;
  final DateTime at;
}

/// One transfer session with a validated state machine.
///
/// A session is only ever reported as verified after [finishVerification]
/// succeeds; it cannot reach [TransferState.completed] any other way.
class TransferSession {
  TransferSession({
    required this.id,
    required this.label,
    required this.source,
    required this.destination,
    required this.totalBytes,
    DateTime? createdAt,
  })  : assert(totalBytes >= 0),
        createdAt = createdAt ?? DateTime.now() {
    _history.add(StateChange(TransferState.queued, this.createdAt));
  }

  final String id;
  final String label;
  final String source;
  final String destination;
  final int totalBytes;
  final DateTime createdAt;

  /// Six-digit code both devices derive from the encrypted handshake. The
  /// user compares it on both screens; a mismatch means someone is
  /// intercepting the connection. Null until the handshake completes.
  String? securityCode;

  /// The other device's long-term identity (hex SHA-256 of its public key),
  /// proven during the handshake. Null until then.
  String? peerFingerprint;

  /// The other device's display name (as it announced itself).
  String? peerName;

  /// True when [peerFingerprint] is in the user's trusted-devices list, so
  /// the security code comparison is not needed.
  bool peerTrusted = false;

  TransferState _state = TransferState.queued;
  int _transferredBytes = 0;
  int _retryCount = 0;
  String? _failureReason;
  VerificationStatus _verification = VerificationStatus.notVerified;
  final List<StateChange> _history = [];

  TransferState get state => _state;
  int get transferredBytes => _transferredBytes;
  int get retryCount => _retryCount;
  String? get failureReason => _failureReason;
  VerificationStatus get verification => _verification;
  List<StateChange> get history => List.unmodifiable(_history);

  double get progress =>
      totalBytes == 0 ? 0 : _transferredBytes / totalBytes;

  void transitionTo(TransferState next, {String? failureReason, DateTime? at}) {
    if (!_state.canMoveTo(next)) {
      throw InvalidTransitionError(_state, next);
    }
    if (next == TransferState.completed &&
        _verification != VerificationStatus.verified) {
      throw StateError('Cannot complete a transfer that is not verified.');
    }
    if (next == TransferState.queued && _state.isRetryable) {
      _retryCount++;
      _failureReason = null;
      _verification = VerificationStatus.notVerified;
    }
    if (next == TransferState.failed) {
      _failureReason = failureReason ?? 'Unknown failure';
    }
    _state = next;
    _history.add(StateChange(next, at ?? DateTime.now()));
  }

  void updateProgress(int bytes) {
    if (bytes < 0 || bytes > totalBytes) {
      throw RangeError.range(bytes, 0, totalBytes, 'bytes');
    }
    _transferredBytes = bytes;
  }

  /// Records the result of integrity verification (state must be verifying).
  void finishVerification({required bool matches}) {
    if (_state != TransferState.verifying) {
      throw StateError('Verification only applies in the verifying state.');
    }
    if (matches) {
      _verification = VerificationStatus.verified;
      transitionTo(TransferState.completed);
    } else {
      _verification = VerificationStatus.mismatch;
      transitionTo(
        TransferState.failed,
        failureReason: 'Verification failed: content does not match.',
      );
    }
  }
}
