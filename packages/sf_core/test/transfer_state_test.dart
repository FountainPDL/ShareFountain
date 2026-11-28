import 'package:sf_core/sf_core.dart';
import 'package:test/test.dart';

TransferSession _session({int total = 100}) => TransferSession(
      id: 's1',
      label: 'photos',
      source: 'phone',
      destination: 'laptop',
      totalBytes: total,
    );

void _advanceToVerifying(TransferSession s) {
  s.transitionTo(TransferState.preparing);
  s.transitionTo(TransferState.connecting);
  s.transitionTo(TransferState.waitingForApproval);
  s.transitionTo(TransferState.transferring);
  s.transitionTo(TransferState.verifying);
}

void main() {
  group('TransferSession', () {
    test('security code is unset until a handshake provides one', () {
      final s = _session();
      expect(s.securityCode, isNull);
      s.securityCode = '123456';
      expect(s.securityCode, '123456');
    });

    test('starts queued with history', () {
      final s = _session();
      expect(s.state, TransferState.queued);
      expect(s.history.single.state, TransferState.queued);
      expect(s.verification, VerificationStatus.notVerified);
    });

    test('rejects invalid transitions', () {
      final s = _session();
      expect(() => s.transitionTo(TransferState.transferring),
          throwsA(isA<InvalidTransitionError>()));
      expect(s.state, TransferState.queued);
    });

    test('cannot complete without verification', () {
      final s = _session();
      _advanceToVerifying(s);
      expect(() => s.transitionTo(TransferState.completed), throwsStateError);
    });

    test('successful verification completes the session', () {
      final s = _session();
      _advanceToVerifying(s);
      s.finishVerification(matches: true);
      expect(s.state, TransferState.completed);
      expect(s.verification, VerificationStatus.verified);
      expect(s.state.isTerminal, isTrue);
    });

    test('failed verification fails the session and is never verified', () {
      final s = _session();
      _advanceToVerifying(s);
      s.finishVerification(matches: false);
      expect(s.state, TransferState.failed);
      expect(s.verification, VerificationStatus.mismatch);
      expect(s.failureReason, contains('Verification failed'));
    });

    test('failed session can be retried and counts retries', () {
      final s = _session();
      s.transitionTo(TransferState.preparing);
      s.transitionTo(TransferState.failed, failureReason: 'no route');
      expect(s.failureReason, 'no route');
      s.transitionTo(TransferState.queued);
      expect(s.retryCount, 1);
      expect(s.failureReason, isNull);
    });

    test('interrupted session can resume through the queue', () {
      final s = _session();
      s.transitionTo(TransferState.preparing);
      s.transitionTo(TransferState.connecting);
      s.transitionTo(TransferState.transferring);
      s.transitionTo(TransferState.interrupted);
      expect(s.state.isRetryable, isTrue);
      s.transitionTo(TransferState.queued);
      expect(s.retryCount, 1);
    });

    test('pause and resume', () {
      final s = _session();
      s.transitionTo(TransferState.preparing);
      s.transitionTo(TransferState.connecting);
      s.transitionTo(TransferState.transferring);
      s.transitionTo(TransferState.paused);
      s.transitionTo(TransferState.transferring);
      expect(s.state, TransferState.transferring);
    });

    test('cancelled is terminal', () {
      final s = _session();
      s.transitionTo(TransferState.cancelled);
      expect(s.state.isTerminal, isTrue);
      expect(() => s.transitionTo(TransferState.queued),
          throwsA(isA<InvalidTransitionError>()));
    });

    test('progress is validated and computed', () {
      final s = _session(total: 200);
      s.updateProgress(50);
      expect(s.progress, 0.25);
      expect(() => s.updateProgress(201), throwsRangeError);
      expect(() => s.updateProgress(-1), throwsRangeError);
    });

    test('zero-byte transfer has zero progress, not NaN', () {
      expect(_session(total: 0).progress, 0);
    });
  });

  group('TransferState', () {
    test('every state has a transition entry', () {
      for (final state in TransferState.values) {
        expect(state.allowedNext, isNotNull);
      }
    });
  });
}
