import 'dart:async';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:sf_core/sf_core.dart';

import 'identity.dart';
import 'models.dart';
import 'protocol.dart';
import 'secure_channel.dart';
import 'socket_reader.dart';

/// Accepts incoming transfers over TCP.
///
/// Safety rules enforced here:
/// - every remote path goes through [safeJoin] (no traversal, no absolute paths)
/// - files are written to a partial area and only moved into place after
///   their SHA-256 matches; mismatches are discarded and reported
/// - a transfer is only reported completed after every file verified
class TransferReceiver {
  TransferReceiver({
    required this.deviceId,
    required this.deviceName,
    required this.destination,
    required this.onOffer,
    required this.identity,
    this.isTrusted,
    this.duplicatePolicy = DuplicatePolicy.keepBoth,
    this.port = defaultTransferPort,
    this.approvalTimeout = const Duration(seconds: 120),
  });

  final String deviceId;
  final String deviceName;

  /// Folder that received files are saved under.
  final Future<String> Function() destination;

  /// Asks the user whether to accept. Returning false rejects.
  final OfferHandler onOffer;

  /// This device's permanent identity, proven to every sender.
  final DeviceIdentity identity;

  /// Whether a sender's fingerprint is already trusted by the user.
  final bool Function(String fingerprint)? isTrusted;

  /// replace, skip and keepBoth are honoured; other policies fall back to
  /// keepBoth in this version.
  final DuplicatePolicy duplicatePolicy;

  final int port;
  final Duration approvalTimeout;

  ServerSocket? _server;
  final Set<Socket> _open = {};
  final StreamController<TransferSession> _sessions =
      StreamController<TransferSession>.broadcast();

  Stream<TransferSession> get sessions => _sessions.stream;

  /// The port actually bound (differs from [port] if that was busy or 0).
  int get boundPort => _server?.port ?? 0;

  bool get isRunning => _server != null;

  Future<void> start() async {
    if (_server != null) return;
    try {
      _server = await ServerSocket.bind(InternetAddress.anyIPv4, port);
    } on SocketException {
      if (port == 0) rethrow;
      _server = await ServerSocket.bind(InternetAddress.anyIPv4, 0);
    }
    _server!.listen(
      (socket) {
        _open.add(socket);
        unawaited(_handle(socket).whenComplete(() => _open.remove(socket)));
      },
      onError: (Object _) {},
    );
  }

  Future<void> stop() async {
    final server = _server;
    _server = null;
    await server?.close();
    for (final socket in _open.toList()) {
      socket.destroy();
    }
    _open.clear();
  }

  void _emit(TransferSession session) {
    if (!_sessions.isClosed) _sessions.add(session);
  }

  Future<void> _handle(Socket socket) async {
    final reader = SocketReader(socket);
    SecureChannel? channel;
    TransferSession? session;
    Directory? partialDir;
    try {
      socket.setOption(SocketOption.tcpNoDelay, true);
      unawaited(socket.done.then<void>((_) {}, onError: (Object _) {}));
      final ch = await SecureChannel.accept(socket, reader)
          .timeout(const Duration(seconds: 15));
      channel = ch;
      final peer = await ch
          .exchangeIdentity(identity)
          .timeout(const Duration(seconds: 15));
      final trusted = isTrusted?.call(peer.fingerprint) ?? false;
      final frame = await ch.readControl().timeout(const Duration(seconds: 15));
      final offer = _parseOffer(
        frame,
        socket.remoteAddress.address,
        ch.securityCode,
        peer.fingerprint,
        trusted,
      );

      final s = TransferSession(
        id: offer.id,
        label: offer.files.length == 1
            ? offer.files.first.path
            : '${offer.files.length} files',
        source: '${offer.senderName} (${offer.senderAddress})',
        destination: 'This device',
        totalBytes: offer.totalBytes,
      )
        ..securityCode = ch.securityCode
        ..peerFingerprint = peer.fingerprint
        ..peerName = offer.senderName
        ..peerTrusted = trusted;
      session = s;
      s.transitionTo(TransferState.preparing);
      s.transitionTo(TransferState.connecting);
      s.transitionTo(TransferState.waitingForApproval);
      _emit(s);

      var accepted = false;
      try {
        accepted = await onOffer(offer).timeout(approvalTimeout);
      } on TimeoutException {
        accepted = false;
      }
      if (!accepted) {
        await ch.sendControl({'type': 'reject', 'reason': 'declined'});
        s.transitionTo(TransferState.cancelled);
        _emit(s);
        return;
      }

      final root = await destination();
      partialDir = Directory(p.join(root, '.sf_partial', _safeId(offer.id)));
      await partialDir.create(recursive: true);

      await ch.sendControl({
        'type': 'accept',
        'v': sfProtocolVersion,
        'receiverId': deviceId,
        'receiverName': deviceName,
      });
      s.transitionTo(TransferState.transferring);
      _emit(s);

      var transferred = 0;
      var lastEmit = DateTime.now();
      final failures = <String>[];

      for (var i = 0; i < offer.files.length; i++) {
        final file = offer.files[i];
        final head = await ch.readControl();
        if (head['type'] != 'file' ||
            head['index'] != i ||
            head['size'] != file.size) {
          throw const ProtocolException('Unexpected file header');
        }

        final temp = File(p.join(partialDir.path, '$i.part'));
        await temp.create();
        final sink = temp.openWrite();
        final hasher = IncrementalSha256();
        var sinceFlush = 0;
        try {
          await ch.readData(file.size, (chunk) async {
            hasher.add(chunk);
            sink.add(chunk);
            transferred += chunk.length;
            sinceFlush += chunk.length;
            if (sinceFlush >= 4 * 1024 * 1024) {
              sinceFlush = 0;
              await sink.flush();
            }
            final now = DateTime.now();
            if (now.difference(lastEmit).inMilliseconds >= 100) {
              lastEmit = now;
              s.updateProgress(transferred);
              _emit(s);
            }
          });
        } finally {
          await sink.close();
        }

        final trailer = await ch.readControl();
        if (trailer['type'] != 'fileEnd' || trailer['index'] != i) {
          throw const ProtocolException('Unexpected file trailer');
        }
        final actual = hasher.close();
        if (trailer['sha256'] != actual) {
          failures.add('${file.path}: checksum mismatch');
          continue;
        }
        final target = safeJoin(root, file.path);
        if (target == null) {
          failures.add('${file.path}: unsafe path');
          continue;
        }
        await _place(temp, target);
      }

      s.updateProgress(transferred);
      s.transitionTo(TransferState.verifying);
      _emit(s);
      final ok = failures.isEmpty;
      await ch.sendControl({
        'type': 'result',
        'ok': ok,
        'failures': failures,
      });
      s.finishVerification(matches: ok);
      _emit(s);
    } on Object catch (error) {
      final s = session;
      if (s == null) {
        // Handshake or offer failed. If the encrypted channel exists, tell
        // the peer why; otherwise just drop the connection.
        try {
          await channel?.sendControl({'type': 'reject', 'reason': 'invalid'});
        } on Object {
          // The peer is gone; nothing more to do.
        }
      } else {
        _fail(s, error);
      }
    } finally {
      socket.destroy();
      if (partialDir != null) {
        try {
          if (await partialDir.exists()) {
            await partialDir.delete(recursive: true);
          }
        } on Object {
          // Best effort cleanup.
        }
      }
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
      s.transitionTo(TransferState.failed, failureReason: '$error');
    }
    _emit(s);
  }

  /// Moves a verified partial file into place, applying the duplicate policy.
  Future<void> _place(File temp, String target) async {
    final dir = Directory(p.dirname(target));
    await dir.create(recursive: true);
    final name = p.basename(target);
    final existing = <String>{};
    await for (final entity in dir.list(followLinks: false)) {
      existing.add(p.basename(entity.path));
    }
    final decision = decideDuplicate(
      policy: duplicatePolicy,
      name: name,
      existingNames: existing,
    );
    switch (decision.action) {
      case DuplicateAction.skip:
        await temp.delete();
        return;
      case DuplicateAction.write:
        final out = File(target);
        if (await out.exists()) await out.delete();
        await temp.rename(target);
        return;
      case DuplicateAction.writeWithNewName:
        await temp.rename(
          p.join(dir.path, decision.fileName ?? uniqueName(name, existing)),
        );
        return;
      case DuplicateAction.askUser:
        await temp.rename(p.join(dir.path, uniqueName(name, existing)));
        return;
    }
  }

  IncomingOffer _parseOffer(
    Map<String, Object?> frame,
    String address,
    String securityCode,
    String senderFingerprint,
    bool trusted,
  ) {
    if (frame['type'] != 'offer' || frame['v'] != sfProtocolVersion) {
      throw const ProtocolException('Unsupported request');
    }
    final id = frame['id'];
    final senderId = frame['senderId'];
    final senderName = frame['senderName'];
    final rawFiles = frame['files'];
    if (id is! String ||
        id.isEmpty ||
        id.length > 64 ||
        senderId is! String ||
        senderName is! String ||
        rawFiles is! List) {
      throw const ProtocolException('Malformed offer');
    }
    if (rawFiles.isEmpty || rawFiles.length > maxOfferedFiles) {
      throw const ProtocolException('Invalid file count');
    }
    final files = <OfferedFile>[];
    for (final raw in rawFiles) {
      if (raw is! Map) throw const ProtocolException('Malformed file entry');
      final path = raw['path'];
      final size = raw['size'];
      if (path is! String || size is! int || size < 0) {
        throw const ProtocolException('Malformed file entry');
      }
      if (safeJoin('/sf-root', path) == null) {
        throw ProtocolException('Unsafe path rejected: $path');
      }
      files.add(OfferedFile(path: path, size: size));
    }
    return IncomingOffer(
      id: id,
      senderId: senderId,
      senderName:
          senderName.length > 64 ? senderName.substring(0, 64) : senderName,
      senderAddress: address,
      securityCode: securityCode,
      senderFingerprint: senderFingerprint,
      trusted: trusted,
      files: files,
    );
  }

  static String _safeId(String id) =>
      id.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
}
