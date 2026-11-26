/// Transfer session state machine definition.
library;

enum TransferState {
  queued,
  preparing,
  connecting,
  waitingForApproval,
  transferring,
  paused,
  reconnecting,
  verifying,
  completed,
  failed,
  cancelled,
  interrupted,
}

const Map<TransferState, Set<TransferState>> _transitions = {
  TransferState.queued: {TransferState.preparing, TransferState.cancelled},
  TransferState.preparing: {
    TransferState.connecting,
    TransferState.failed,
    TransferState.cancelled,
  },
  TransferState.connecting: {
    TransferState.waitingForApproval,
    TransferState.transferring,
    TransferState.failed,
    TransferState.cancelled,
  },
  TransferState.waitingForApproval: {
    TransferState.transferring,
    TransferState.failed,
    TransferState.cancelled,
  },
  TransferState.transferring: {
    TransferState.paused,
    TransferState.reconnecting,
    TransferState.verifying,
    TransferState.failed,
    TransferState.cancelled,
    TransferState.interrupted,
  },
  TransferState.paused: {
    TransferState.transferring,
    TransferState.cancelled,
    TransferState.interrupted,
  },
  TransferState.reconnecting: {
    TransferState.transferring,
    TransferState.failed,
    TransferState.cancelled,
    TransferState.interrupted,
  },
  TransferState.verifying: {
    TransferState.completed,
    TransferState.transferring,
    TransferState.failed,
    TransferState.cancelled,
  },
  TransferState.interrupted: {
    TransferState.queued,
    TransferState.failed,
    TransferState.cancelled,
  },
  TransferState.failed: {TransferState.queued},
  TransferState.completed: <TransferState>{},
  TransferState.cancelled: <TransferState>{},
};

extension TransferStateRules on TransferState {
  Set<TransferState> get allowedNext => _transitions[this]!;

  bool canMoveTo(TransferState next) => allowedNext.contains(next);

  /// Completed and cancelled sessions can never change again.
  bool get isTerminal => allowedNext.isEmpty;

  /// Failed or interrupted sessions can be retried / resumed.
  bool get isRetryable =>
      this == TransferState.failed || this == TransferState.interrupted;

  bool get isActive =>
      this == TransferState.preparing ||
      this == TransferState.connecting ||
      this == TransferState.waitingForApproval ||
      this == TransferState.transferring ||
      this == TransferState.reconnecting ||
      this == TransferState.verifying;
}
