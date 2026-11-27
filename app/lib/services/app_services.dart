import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:sf_core/sf_core.dart';
import 'package:sf_net/sf_net.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Where to send files.
class SendTarget {
  const SendTarget(this.host, this.port, this.label);

  final String host;
  final int port;
  final String label;
}

/// An incoming request waiting for the user's decision.
class PendingOffer {
  PendingOffer(this.offer);

  final IncomingOffer offer;
  final Completer<bool> _decision = Completer<bool>();

  Future<bool> get decision => _decision.future;

  void respond(bool accept) {
    if (!_decision.isCompleted) _decision.complete(accept);
  }
}

/// Owns discovery, the sender, the receiver and persisted settings.
///
/// UI listens to this object. With [enableEngine] false (tests, unsupported
/// platforms) nothing touches the network or disk.
class AppServices extends ChangeNotifier {
  AppServices({this.enableEngine = true});

  final bool enableEngine;

  bool _initialized = false;
  String? initError;
  String? discoveryError;
  String? receiveError;

  String deviceId = '';
  String deviceName = 'Share Fountain';
  bool useDownloads = false;
  bool allFilesAccessGranted = false;

  bool receiving = false;
  int? receivePort;
  List<String> localAddresses = const [];

  List<PeerInfo> peers = const [];
  String? selectedPeerId;

  final List<TransferSession> sessions = [];
  final List<PendingOffer> pendingOffers = [];
  final Set<String> _outgoing = {};

  SharedPreferences? _prefs;
  TransferSender? _sender;
  TransferReceiver? _receiver;
  DiscoveryService? _discovery;

  bool get engineAvailable =>
      enableEngine && !kIsWeb && _initialized && initError == null;

  PeerInfo? get selectedPeer {
    for (final peer in peers) {
      if (peer.id == selectedPeerId) return peer;
    }
    return null;
  }

  bool isOutgoing(String sessionId) => _outgoing.contains(sessionId);

  Future<void> init() async {
    if (!enableEngine || kIsWeb) return;
    try {
      _prefs = await SharedPreferences.getInstance();
      final prefs = _prefs!;
      deviceId = prefs.getString('deviceId') ?? _newDeviceId();
      await prefs.setString('deviceId', deviceId);
      deviceName = prefs.getString('deviceName') ?? _defaultName();
      useDownloads = prefs.getBool('useDownloads') ?? false;

      _sender = TransferSender(deviceId: deviceId, deviceName: deviceName);
      _sender!.sessions.listen((s) => _onSession(s, outgoing: true));

      _discovery = DiscoveryService(
        deviceId: deviceId,
        platform: defaultTargetPlatform.name,
      );
      _initialized = true;
      await _refreshPermission();
      await refreshAddresses();
      try {
        await _discovery!.start();
        _discovery!.peers.listen((list) {
          peers = list;
          notifyListeners();
        });
      } on Object catch (e) {
        discoveryError = 'Device discovery is unavailable: $e';
      }
    } on Object catch (e) {
      initError = '$e';
      _initialized = false;
    }
    notifyListeners();
  }

  String _newDeviceId() {
    final random = Random.secure();
    return List.generate(
      16,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
  }

  String _defaultName() {
    final suffix = deviceId.substring(0, 4).toUpperCase();
    return 'Share Fountain $suffix';
  }

  Future<void> refreshAddresses() async {
    if (!engineAvailable) return;
    localAddresses = await localIPv4Addresses();
    notifyListeners();
  }

  // ---- settings -----------------------------------------------------------

  Future<void> setDeviceName(String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty || trimmed == deviceName) return;
    deviceName = trimmed.length > 40 ? trimmed.substring(0, 40) : trimmed;
    await _prefs?.setString('deviceName', deviceName);
    final port = receivePort;
    if (receiving && port != null) {
      _discovery?.startAnnouncing(name: deviceName, transferPort: port);
    }
    notifyListeners();
  }

  bool get supportsDownloadsFolder =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<void> _refreshPermission() async {
    if (!supportsDownloadsFolder) return;
    try {
      allFilesAccessGranted = await Permission.manageExternalStorage.isGranted;
    } on Object {
      allFilesAccessGranted = false;
    }
  }

  /// Turns "save to Downloads/ShareFountain" on or off. Turning it on asks
  /// Android for "All files access"; if refused it stays off.
  Future<void> setUseDownloads(bool value) async {
    if (!value) {
      useDownloads = false;
    } else {
      try {
        final status = await Permission.manageExternalStorage.request();
        allFilesAccessGranted = status.isGranted;
        useDownloads = status.isGranted;
      } on Object {
        useDownloads = false;
      }
    }
    await _prefs?.setBool('useDownloads', useDownloads);
    notifyListeners();
  }

  Future<String> _resolveReceiveDir() async {
    if (useDownloads && supportsDownloadsFolder) {
      await _refreshPermission();
      if (allFilesAccessGranted) {
        final dir = Directory('/storage/emulated/0/Download/ShareFountain');
        await dir.create(recursive: true);
        return dir.path;
      }
    }
    Directory base;
    try {
      base = await getExternalStorageDirectory() ??
          await getApplicationDocumentsDirectory();
    } on Object {
      base = await getApplicationDocumentsDirectory();
    }
    final dir = Directory('${base.path}/ShareFountain');
    await dir.create(recursive: true);
    return dir.path;
  }

  /// Text describing where received files go (for the UI).
  Future<String> describeReceiveDir() async {
    if (!engineAvailable) return 'Unavailable';
    try {
      return await _resolveReceiveDir();
    } on Object catch (e) {
      return 'Unavailable ($e)';
    }
  }

  // ---- receiving ----------------------------------------------------------

  Future<void> setReceiving(bool on) async {
    if (!engineAvailable) return;
    if (on) {
      try {
        final receiver = TransferReceiver(
          deviceId: deviceId,
          deviceName: deviceName,
          destination: _resolveReceiveDir,
          onOffer: _onOffer,
        );
        await receiver.start();
        receiver.sessions.listen((s) => _onSession(s, outgoing: false));
        _receiver = receiver;
        receivePort = receiver.boundPort;
        receiving = true;
        receiveError = null;
        _discovery?.startAnnouncing(
          name: deviceName,
          transferPort: receiver.boundPort,
        );
        await refreshAddresses();
      } on Object catch (e) {
        receiving = false;
        receiveError = 'Could not start receiving: $e';
      }
    } else {
      await _receiver?.stop();
      _receiver = null;
      _discovery?.stopAnnouncing();
      receiving = false;
      receivePort = null;
    }
    notifyListeners();
  }

  Future<bool> _onOffer(IncomingOffer offer) async {
    final pending = PendingOffer(offer);
    pendingOffers.add(pending);
    notifyListeners();
    final accepted = await pending.decision;
    pendingOffers.remove(pending);
    notifyListeners();
    return accepted;
  }

  // ---- sending ------------------------------------------------------------

  void selectPeer(String? id) {
    selectedPeerId = id;
    notifyListeners();
  }

  Future<void> sendFiles(List<SendItem> items, SendTarget target) async {
    final sender = _sender;
    if (sender == null || !engineAvailable) {
      throw StateError('Transfers are not available on this platform.');
    }
    await sender.send(host: target.host, port: target.port, items: items);
  }

  void pause(String id) => _sender?.pause(id);
  void resume(String id) => _sender?.resume(id);
  void cancel(String id) => _sender?.cancel(id);
  void retry(String id) => _sender?.retry(id);

  void _onSession(TransferSession session, {required bool outgoing}) {
    if (!sessions.contains(session)) {
      sessions.insert(0, session);
      if (outgoing) _outgoing.add(session.id);
    }
    notifyListeners();
  }

  void clearFinished() {
    sessions.removeWhere(
      (s) =>
          s.state == TransferState.completed ||
          s.state == TransferState.cancelled ||
          s.state == TransferState.failed,
    );
    notifyListeners();
  }

  @override
  void dispose() {
    unawaited(_receiver?.stop());
    unawaited(_discovery?.stop());
    super.dispose();
  }
}
