import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:sf_core/sf_core.dart';

import 'identity.dart';
import 'models.dart';
import 'protocol.dart';
import 'secure_channel.dart';
import 'socket_reader.dart';

class _Cancelled implements Exception {
  const _Cancelled();
}

class _Control {
  _Control(this.session, this.host, this.port, this.items);

  final TransferSession session;
  final String host;
  final int port;
  final List<SendItem> items;
  Socket? socket;
  bool cancelled = false;
  Completer<void>? pauseGate;
}

/// Sends files to a receiver over TCP.
///
/// A send is only reported completed after the receiver confirms that every
/// file's SHA-256 matched. Pause, resume, cancel and retry are supported;
/// a retry restarts the whole transfer (byte-level resume is not implemented).
class TransferSender {
  TransferSender({
    required this.deviceId,
    required this.deviceName,
    required this.identity,
    this.isTrusted,
  });

  final String deviceId;
  final String deviceName;

  /// This device's permanent identity, proven to every receiver.
  final DeviceIdentity identity;

  /// Whether a receiver's fingerprint is already trusted by the user.
  final bool Function(String fingerprint)? isTrusted;

  final Map<String, _Control> _controls = {};
  final StreamController<TransferSession> _sessions =
      StreamController<TransferSession>.broadcast();
  final math.Random _random = math.Random.secure();

  Stream<TransferSession> get sessions => _sessions.stream;

  void _emit(TransferSession s) {
    if (!_sessions.isClosed) _sessions.add(s);
  }

  String _newId() {
    final bytes = List<int>.generate(8, (_) => _random.nextInt(256));
    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return '${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}$hex';
  }

  /// Starts a transfer in the background and returns its session.
  Future<TransferSession> send({
    required String host,
    required int port,
    required List<SendItem> items,
  }) async {
    if (items.isEmpty) throw ArgumentError('Nothing to send.');
    final session = TransferSession(
      id: _newId(),
      label: items.length == 1 ? items.first.relativePath : '${items.length} files',
      source: 'This device',
      destination: '$host:$port',
      totalBytes: items.fold<int>(0, (sum, i) => sum + i.size),
    );
    final control = _Control(session, host, port, List.unmodifiable(items));
    _controls[session.id] = control;
    _emit(session);
    unawaited(_run(control));
    return session;
  }

  void pause(String sessionId) {
    final c = _controls[sessionId];
    if (c == null || c.session.state != TransferState.transferring) return;
    c.pauseGate = Completer<void>();
    c.session.transitionTo(TransferState.paused);
    _emit(c.session);
  }

  void resume(String sessionId) {
    final c = _controls[sessionId];
    if (c == null || c.session.state != TransferState.paused) return;
    c.session.transitionTo(TransferState.transferring);
    final gate = c.pauseGate;
    c.pauseGate = null;
    gate?.complete();
    _emit(c.session);
  }

  void cancel(String sessionId) {
    final c = _controls[sessionId];
    if (c == null) return;
    final s = c.session;
    if (s.state.isTerminal || !s.state.canMoveTo(TransferState.cancelled)) {
      return;
    }
    c.cancelled = true;
    final gate = c.pauseGate;
    c.pauseGate = null;
    gate?.complete();
    c.socket?.destroy();
    s.transitionTo(TransferState.cancelled);
    _emit(s);
  }

  /// Restarts a failed or interrupted transfer from the beginning.
  void retry(String sessionId) {
    final c = _controls[sessionId];
    if (c == null || !c.session.state.isRetryable) return;
    c.cancelled = false;
    c.pauseGate = null;
    c.session.transitionTo(TransferState.queued);
    c.session.updateProgress(0);
    _emit(c.session);
    unawaited(_run(c));
  }

  Future<void> _run(_Control c) async {
    final s = c.session;
    Socket? socket;
    try {
      s.transitionTo(TransferState.preparing);
      _emit(s);
      for (final item in c.items) {
        final file = File(item.absolutePath);
        if (!await file.exists()) {
          throw StateError('File not found: ${item.relativePath}');
        }
        if (await file.length() != item.size) {
          throw StateError('File changed since selection: ${item.relativePath}');
        }
      }

      s.transitionTo(TransferState.connecting);
      _emit(s);
      socket = await Socket.connect(
        c.host,
        c.port,
        timeout: const Duration(seconds: 8),
      );
      c.socket = socket;
      // A write to a closed connection completes `done` with an error. We
      // already handle failures through flush(); observing `done` stops the
      // same error from also surfacing as an unhandled exception.
      unawaited(socket.done.then<void>((_) {}, onError: (Object _) {}));
      if (c.cancelled) throw const _Cancelled();
      socket.setOption(SocketOption.tcpNoDelay, true);
      final reader = SocketReader(socket);
      final channel = await SecureChannel.connect(socket, reader)
          .timeout(const Duration(seconds: 15));
      s.securityCode = channel.securityCode;
      final peer = await channel
          .exchangeIdentity(identity)
          .timeout(const Duration(seconds: 15));
      s.peerFingerprint = peer.fingerprint;
      s.peerTrusted = isTrusted?.call(peer.fingerprint) ?? false;
      _emit(s);

      await channel.sendControl({
        'type': 'offer',
        'v': sfProtocolVersion,
        'id': '${s.id}-${s.retryCount}',
        'senderId': deviceId,
        'senderName': deviceName,
        'files': [
          for (final item in c.items)
            {'path': item.relativePath, 'size': item.size},
        ],
      });
      s.transitionTo(TransferState.waitingForApproval);
      _emit(s);

      final reply =
          await channel.readControl().timeout(const Duration(seconds: 150));
      if (reply['type'] == 'reject') {
        s.transitionTo(
          TransferState.failed,
          failureReason: 'The receiver declined the transfer.',
        );
        _emit(s);
        return;
      }
      if (reply['type'] != 'accept') {
        throw const ProtocolException('Unexpected reply from receiver');
      }

      final receiverName = reply['receiverName'];
      if (receiverName is String && receiverName.isNotEmpty) {
        s.peerName = receiverName.length > 64
            ? receiverName.substring(0, 64)
            : receiverName;
      }
      s.transitionTo(TransferState.transferring);
      _emit(s);

      var sent = 0;
      var lastEmit = DateTime.now();
      for (var i = 0; i < c.items.length; i++) {
        final item = c.items[i];
        await channel.sendControl({'type': 'file', 'index': i, 'size': item.size});
        final hasher = IncrementalSha256();
        final raf = await File(item.absolutePath).open();
        try {
          var remaining = item.size;
          while (remaining > 0) {
            final gate = c.pauseGate;
            if (gate != null) await gate.future;
            if (c.cancelled) throw const _Cancelled();
            final want =
                remaining < transferChunkBytes ? remaining : transferChunkBytes;
            final chunk = await raf.read(want);
            if (chunk.isEmpty) {
              throw StateError('File shrank while sending: ${item.relativePath}');
            }
            hasher.add(chunk);
            await channel.sendData(chunk);
            remaining -= chunk.length;
            sent += chunk.length;
            final now = DateTime.now();
            if (now.difference(lastEmit).inMilliseconds >= 100) {
              lastEmit = now;
              s.updateProgress(sent);
              _emit(s);
            }
          }
        } finally {
          await raf.close();
        }
        await channel.sendControl({
          'type': 'fileEnd',
          'index': i,
          'sha256': hasher.close(),
        });
      }

      if (c.cancelled) return;
      s.updateProgress(sent);
      s.transitionTo(TransferState.verifying);
      _emit(s);
      final result =
          await channel.readControl().timeout(const Duration(seconds: 120));
      if (result['type'] != 'result') {
        throw const ProtocolException('Unexpected final reply');
      }
      s.finishVerification(matches: result['ok'] == true);
      _emit(s);
    } on _Cancelled {
      // cancel() already moved the session to cancelled.
    } on Object catch (error) {
      if (c.cancelled) return;
      _fail(s, error);
    } finally {
      socket?.destroy();
      c.socket = null;
    }
  }

  void _fail(TransferSession s, Object error) {
    if (s.state.isTerminal) return;
    final lost = error is ConnectionClosedException || error is SocketException;
    if (lost &&
        (s.state == TransferState.transferring ||
            s.state == TransferState.paused ||
            s.state == TransferState.reconnecting)) {
      s.transitionTo(TransferState.interrupted);
    } else if (s.state.canMoveTo(TransferState.failed)) {
      s.transitionTo(TransferState.failed, failureReason: _describe(error));
    }
    _emit(s);
  }

  String _describe(Object error) {
    if (error is TimeoutException) return 'Timed out waiting for the other device.';
    if (error is SocketException) {
      return 'Could not reach the other device (${error.message}).';
    }
    if (error is ConnectionClosedException) return 'Connection lost.';
    if (error is ProtocolException) return error.message;
    if (error is SecureChannelException) return error.message;
    if (error is StateError) return error.message;
    return '$error';
  }
}
