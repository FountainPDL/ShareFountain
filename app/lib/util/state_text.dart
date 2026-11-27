import 'package:sf_core/sf_core.dart';

String stateLabel(TransferState state) {
  switch (state) {
    case TransferState.queued:
      return 'Queued';
    case TransferState.preparing:
      return 'Preparing';
    case TransferState.connecting:
      return 'Connecting';
    case TransferState.waitingForApproval:
      return 'Waiting for approval';
    case TransferState.transferring:
      return 'Transferring';
    case TransferState.paused:
      return 'Paused';
    case TransferState.reconnecting:
      return 'Reconnecting';
    case TransferState.verifying:
      return 'Verifying';
    case TransferState.completed:
      return 'Completed';
    case TransferState.failed:
      return 'Failed';
    case TransferState.cancelled:
      return 'Cancelled';
    case TransferState.interrupted:
      return 'Interrupted (connection lost)';
  }
}
