import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:path/path.dart' as p;
import 'package:sf_core/sf_core.dart';

import 'identity.dart';
import 'models.dart';
import 'protocol.dart';
import 'secure_channel.dart';
import 'socket_reader.dart';

class _Recent {
  const _Recent(this.offerKey, this.at, this.completed);

  final String offerKey;
  final DateTime at;
  final bool completed;
}

class _Active {
  _Active(this.socket);

  final Socket socket;
  final Completer<void> finished = Completer<void>();
}

/// Accepts incoming transfers over TCP.
///
/// Safety rules enforced here:
/// - every remote path goes through [safeJoin] (no traversal, no absolute paths)
/// - nothing is placed in the destination until EVERY file's SHA-256 matched
///   (all-or-nothing), so a failed transfer never leaves half a folder behind
/// - a transfer is only reported completed after every file verified
///
/// Resume: received bytes are kept in `.sf_partial/<sender id>_<resumeId>`
/// when a connection drops. The sender must prove its file still starts with
/// those bytes before they are reused. Partials are scoped to the sender's
/// proven identity, so one device cannot touch another's. Abandoned partials
/// are deleted after three days.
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

  static const Duration _stalePartialAge = Duration(days: 3);
  static const Duration _continuationWindow = Duration(minutes: 15);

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
  final Map<String, _Recent> _recent = {};
  final Map<String, _Active> _active = {};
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
    unawaited(_cleanupStalePartials());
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
    var keepPartial = false;
    String? activeOwner;
    _Active? activeEntry;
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

      final continuationKey = '${peer.fingerprint}|${offer.resumeId}';
      final offerKey = _offerKey(offer.files);
      final recent = _recent[continuationKey];
      final continuing = recent != null &&
          recent.offerKey == offerKey &&
          DateTime.now().difference(recent.at) < _continuationWindow;

      // This exact transfer already finished (the sender missed our result).
      if (continuing && recent.completed) {
        await ch.sendControl({'type': 'done'});
        return;
      }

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

      // A reconnect of a transfer the user already accepted is not asked again.
      var accepted = continuing;
      if (!accepted) {
        try {
          accepted = await onOffer(offer).timeout(approvalTimeout);
        } on TimeoutException {
          accepted = false;
        }
      }
      if (!accepted) {
        await ch.sendControl({'type': 'reject', 'reason': 'declined'});
        s.transitionTo(TransferState.cancelled);
        _emit(s);
        return;
      }
      _recent[continuationKey] = _Recent(offerKey, DateTime.now(), false);

      final root = await destination();
      final owner =
          '${peer.fingerprint.substring(0, 16)}_${_safeId(offer.resumeId)}';

      // A reconnect can arrive while the receiver still believes the old
      // connection is alive (half-open TCP). Two handlers must never write
      // the same partial files, so the new connection takes over: the old one
      // is shut down and allowed to finish its cleanup first.
      final previous = _active[owner];
      if (previous != null) {
        previous.socket.destroy();
        try {
          await previous.finished.future.timeout(const Duration(seconds: 10));
        } on TimeoutException {
          // Proceed anyway; the old handler is already torn down.
        }
      }
      final mine = _Active(socket);
      _active[owner] = mine;
      activeOwner = owner;
      activeEntry = mine;

      partialDir = Directory(p.join(root, '.sf_partial', owner));
      await partialDir.create(recursive: true);
      keepPartial = true; // until the whole transfer succeeds
      final have = await _prepareResume(partialDir, offer.files, offerKey);

      await ch.sendControl({
        'type': 'accept',
        'v': sfProtocolVersion,
        'receiverId': deviceId,
        'receiverName': deviceName,
        'have': have,
      });
      s.transitionTo(TransferState.transferring);
      _emit(s);

      var transferred = 0;
      var lastEmit = DateTime.now();
      final failures = <String>[];
      final verified = <int, File>{};

      for (var i = 0; i < offer.files.length; i++) {
        final file = offer.files[i];
        final head = await ch.readControl();
        if (head['type'] != 'file' ||
            head['index'] != i ||
            head['size'] != file.size) {
          throw const ProtocolException('Unexpected file header');
        }

        final temp = File(p.join(partialDir.path, '$i.part'));
        var hasher = IncrementalSha256();
        var begin = 0;
        final start = head['start'];
        if (start is int && start > 0) {
          // The sender wants to continue at `start`; check our bytes match.
          final claimed = head['prefixSha256'];
          var matches = false;
          if (start == have[i] && claimed is String) {
            final prefixHasher = IncrementalSha256();
            final readAll = await _hashPrefix(temp, start, [prefixHasher, hasher]);
            matches = readAll && prefixHasher.close() == claimed;
          }
          if (matches) {
            begin = start;
          } else {
            hasher = IncrementalSha256();
            if (await temp.exists()) await temp.delete();
          }
          await ch.sendControl({'type': 'ack', 'index': i, 'start': begin});
        } else if (await temp.exists()) {
          await temp.delete();
        }

        transferred += begin;
        s.updateProgress(transferred);
        if (begin == 0) await temp.create();
        final sink = temp.openWrite(
          mode: begin > 0 ? FileMode.append : FileMode.write,
        );
        var sinceFlush = 0;
        try {
          await ch.readData(file.size - begin, (chunk) async {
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
        if (trailer['sha256'] != hasher.close()) {
          failures.add('${file.path}: checksum mismatch');
          if (await temp.exists()) await temp.delete();
          continue;
        }
        verified[i] = temp;
      }

      s.updateProgress(transferred);
      s.transitionTo(TransferState.verifying);
      _emit(s);

      // All-or-nothing: only move files into place once every file verified.
      if (failures.isEmpty) {
        for (final entry in verified.entries) {
          final target = safeJoin(root, offer.files[entry.key].path);
          if (target == null) {
            failures.add('${offer.files[entry.key].path}: unsafe path');
            break;
          }
          await _place(entry.value, target);
        }
      }
      final ok = failures.isEmpty;
      if (ok) {
        keepPartial = false;
        _recent[continuationKey] = _Recent(offerKey, DateTime.now(), true);
      }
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
          // Keep the folder only if it holds bytes worth resuming; an empty
          // one (nothing received, or only bad data that was discarded) is
          // just clutter.
          if (await partialDir.exists() &&
              (!keepPartial || !await _hasPartialData(partialDir))) {
            await partialDir.delete(recursive: true);
          }
        } on Object {
          // Best effort cleanup.
        }
      }
      final entry = activeEntry;
      final owner = activeOwner;
      if (entry != null && owner != null) {
        if (identical(_active[owner], entry)) _active.remove(owner);
        if (!entry.finished.isCompleted) entry.finished.complete();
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

  Future<bool> _hasPartialData(Directory dir) async {
    await for (final entity in dir.list(followLinks: false)) {
      if (entity is File && entity.path.endsWith('.part')) return true;
    }
    return false;
  }

  /// Identifies one exact list of files; partials are only reused for it.
  String _offerKey(List<OfferedFile> files) => sha256OfBytes(
        utf8.encode(
          files.map((f) => '${f.path.length}:${f.path}:${f.size}').join('\n'),
        ),
      );

  /// Discards partials that belong to a different file list and reports how
  /// many bytes of each file we already hold.
  Future<List<int>> _prepareResume(
    Directory dir,
    List<OfferedFile> files,
    String offerKey,
  ) async {
    final keyFile = File(p.join(dir.path, 'key'));
    final existingKey =
        await keyFile.exists() ? await keyFile.readAsString() : '';
    if (existingKey != offerKey) {
      await for (final entity in dir.list(followLinks: false)) {
        if (entity is File && entity.path.endsWith('.part')) {
          await entity.delete();
        }
      }
      await keyFile.writeAsString(offerKey);
    }
    final have = <int>[];
    for (var i = 0; i < files.length; i++) {
      final part = File(p.join(dir.path, '$i.part'));
      var length = 0;
      if (await part.exists()) {
        length = await part.length();
        if (length > files[i].size) {
          await part.delete();
          length = 0;
        }
      }
      have.add(length);
    }
    return have;
  }

  /// Feeds the first [length] bytes of [file] to every hasher. Returns false
  /// if the file is shorter than that.
  Future<bool> _hashPrefix(
    File file,
    int length,
    List<IncrementalSha256> hashers,
  ) async {
    final raf = await file.open();
    try {
      var remaining = length;
      while (remaining > 0) {
        final chunk = await raf.read(math.min(remaining, transferChunkBytes));
        if (chunk.isEmpty) return false;
        for (final hasher in hashers) {
          hasher.add(chunk);
        }
        remaining -= chunk.length;
      }
      return true;
    } finally {
      await raf.close();
    }
  }

  Future<void> _cleanupStalePartials() async {
    try {
      final root = await destination();
      final base = Directory(p.join(root, '.sf_partial'));
      if (!await base.exists()) return;
      final cutoff = DateTime.now().subtract(_stalePartialAge);
      await for (final entity in base.list(followLinks: false)) {
        if (entity is! Directory) continue;
        var latest = (await entity.stat()).modified;
        var sawFile = false;
        await for (final inner in entity.list(followLinks: false)) {
          if (inner is! File) continue;
          final modified = (await inner.stat()).modified;
          if (!sawFile || modified.isAfter(latest)) latest = modified;
          sawFile = true;
        }
        if (latest.isBefore(cutoff)) await entity.delete(recursive: true);
      }
    } on Object {
      // Best effort: a failed cleanup must never affect transfers.
    }
  }

  /// Moves a verified file into place, applying the duplicate policy.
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
    final resumeId = frame['resumeId'];
    final senderId = frame['senderId'];
    final senderName = frame['senderName'];
    final rawFiles = frame['files'];
    if (id is! String ||
        id.isEmpty ||
        id.length > 64 ||
        resumeId is! String ||
        resumeId.isEmpty ||
        resumeId.length > 64 ||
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
      resumeId: resumeId,
      files: files,
    );
  }

  static String _safeId(String id) =>
      id.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
}
