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

enum _Outcome { finished, dropped }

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
/// file's SHA-256 matched.
///
/// Resilience: if the connection drops mid-transfer the sender reconnects up
/// to [maxReconnectAttempts] times and continues from the bytes the receiver
/// already holds (after proving, with a hash, that its file still starts with
/// them). When reconnecting is exhausted the transfer is "interrupted" and
/// [retry] continues it the same way.
class TransferSender {
  TransferSender({
    required this.deviceId,
    required this.deviceName,
    required this.identity,
    this.isTrusted,
    this.maxReconnectAttempts = 3,
    this.reconnectDelay = const Duration(seconds: 2),
  });

  final String deviceId;
  final String deviceName;

  /// This device's permanent identity, proven to every receiver.
  final DeviceIdentity identity;

  /// Whether a receiver's fingerprint is already trusted by the user.
  final bool Function(String fingerprint)? isTrusted;

  /// Automatic reconnects after a connection drop (0 disables them).
  final int maxReconnectAttempts;
  final Duration reconnectDelay;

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
      label: items.length == 1
          ? items.first.relativePath
          : '${items.length} files',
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

  /// Continues a failed or interrupted transfer. Bytes the receiver already
  /// holds are not sent again.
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
    var reconnects = 0;
    while (true) {
      final outcome = await _attempt(c, reconnect: reconnects > 0);
      if (outcome == _Outcome.finished || c.cancelled) return;

      // The connection dropped while data was in flight.
      if (reconnects >= maxReconnectAttempts) {
        _toInterrupted(s);
        return;
      }
      reconnects++;
      _toReconnecting(s);
      await Future<void>.delayed(reconnectDelay);
      if (c.cancelled) return;
    }
  }

  void _toReconnecting(TransferSession s) {
    if (s.state == TransferState.verifying) {
      s.transitionTo(TransferState.transferring);
    }
    if (s.state == TransferState.transferring) {
      s.transitionTo(TransferState.reconnecting);
    }
    _emit(s);
  }

  void _toInterrupted(TransferSession s) {
    if (s.state == TransferState.verifying) {
      s.transitionTo(TransferState.transferring);
    }
    if (s.state.canMoveTo(TransferState.interrupted)) {
      s.transitionTo(TransferState.interrupted);
    }
    _emit(s);
  }

  bool _isLost(Object error) =>
      error is ConnectionClosedException ||
      error is SocketException ||
      error is TimeoutException;

  Future<_Outcome> _attempt(_Control c, {required bool reconnect}) async {
    final s = c.session;
    Socket? socket;
    try {
      if (!reconnect) {
        s.transitionTo(TransferState.preparing);
        _emit(s);
      }
      for (final item in c.items) {
        final file = File(item.absolutePath);
        if (!await file.exists()) {
          throw StateError('File not found: ${item.relativePath}');
        }
        if (await file.length() != item.size) {
          throw StateError('File changed since selection: ${item.relativePath}');
        }
      }
      if (!reconnect) {
        s.transitionTo(TransferState.connecting);
        _emit(s);
      }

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
        'id': '${s.id}-${s.retryCount}-${DateTime.now().microsecondsSinceEpoch}',
        'resumeId': s.id,
        'senderId': deviceId,
        'senderName': deviceName,
        'files': [
          for (final item in c.items)
            {'path': item.relativePath, 'size': item.size},
        ],
      });
      if (!reconnect) {
        s.transitionTo(TransferState.waitingForApproval);
        _emit(s);
      }

      final reply =
          await channel.readControl().timeout(const Duration(seconds: 150));
      if (reply['type'] == 'reject') {
        s.transitionTo(
          TransferState.failed,
          failureReason: 'The receiver declined the transfer.',
        );
        _emit(s);
        return _Outcome.finished;
      }
      if (reply['type'] == 'done') {
        // The receiver already has and verified this exact transfer.
        s.transitionTo(TransferState.transferring);
        s.updateProgress(s.totalBytes);
        s.transitionTo(TransferState.verifying);
        s.finishVerification(matches: true);
        _emit(s);
        return _Outcome.finished;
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
      final have = _parseHave(reply['have'], c.items);
      s.transitionTo(TransferState.transferring);
      _emit(s);

      var sent = 0;
      var lastEmit = DateTime.now();
      for (var i = 0; i < c.items.length; i++) {
        final item = c.items[i];
        var fullHasher = IncrementalSha256();
        var begin = 0;

        final header = <String, Object?>{
          'type': 'file',
          'index': i,
          'size': item.size,
        };
        if (have[i] > 0) {
          // Prove our file still starts with the bytes the receiver holds.
          final prefixHasher = IncrementalSha256();
          await _hashPrefix(
            item.absolutePath,
            have[i],
            [prefixHasher, fullHasher],
          );
          header['start'] = have[i];
          header['prefixSha256'] = prefixHasher.close();
        }
        await channel.sendControl(header);
        if (have[i] > 0) {
          final ack =
              await channel.readControl().timeout(const Duration(seconds: 120));
          if (ack['type'] != 'ack' || ack['index'] != i) {
            throw const ProtocolException('Unexpected resume reply');
          }
          if (ack['start'] == have[i]) {
            begin = have[i];
          } else if (ack['start'] == 0) {
            // The receiver's bytes do not match our file: start over.
            fullHasher = IncrementalSha256();
          } else {
            throw const ProtocolException('Invalid resume offset');
          }
        }

        sent += begin;
        s.updateProgress(sent);
        final raf = await File(item.absolutePath).open();
        try {
          await raf.setPosition(begin);
          var remaining = item.size - begin;
          while (remaining > 0) {
            final gate = c.pauseGate;
            if (gate != null) await gate.future;
            if (c.cancelled) throw const _Cancelled();
            final want =
                remaining < transferChunkBytes ? remaining : transferChunkBytes;
            final chunk = await raf.read(want);
            if (chunk.isEmpty) {
              throw StateError(
                'File shrank while sending: ${item.relativePath}',
              );
            }
            fullHasher.add(chunk);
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
          'sha256': fullHasher.close(),
        });
      }

      if (c.cancelled) return _Outcome.finished;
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
      return _Outcome.finished;
    } on _Cancelled {
      // cancel() already moved the session to cancelled.
      return _Outcome.finished;
    } on Object catch (error) {
      if (c.cancelled) return _Outcome.finished;
      final inFlight = s.state == TransferState.transferring ||
          s.state == TransferState.verifying ||
          s.state == TransferState.reconnecting;
      if (_isLost(error) && inFlight) return _Outcome.dropped;
      _fail(s, error);
      return _Outcome.finished;
    } finally {
      socket?.destroy();
      c.socket = null;
    }
  }

  /// Bytes the receiver says it already holds, validated against our files.
  List<int> _parseHave(Object? raw, List<SendItem> items) {
    if (raw is List && raw.length == items.length) {
      final have = <int>[];
      for (var i = 0; i < raw.length; i++) {
        final value = raw[i];
        if (value is! int || value < 0 || value > items[i].size) {
          return List<int>.filled(items.length, 0);
        }
        have.add(value);
      }
      return have;
    }
    return List<int>.filled(items.length, 0);
  }

  Future<void> _hashPrefix(
    String path,
    int length,
    List<IncrementalSha256> hashers,
  ) async {
    final raf = await File(path).open();
    try {
      var remaining = length;
      while (remaining > 0) {
        final chunk = await raf.read(math.min(remaining, transferChunkBytes));
        if (chunk.isEmpty) throw StateError('File changed while sending.');
        for (final hasher in hashers) {
          hasher.add(chunk);
        }
        remaining -= chunk.length;
      }
    } finally {
      await raf.close();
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
    if (error is TimeoutException) {
      return 'Timed out waiting for the other device.';
    }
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
