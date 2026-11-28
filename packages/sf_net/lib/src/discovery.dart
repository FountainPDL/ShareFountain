import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'models.dart';
import 'protocol.dart';

/// Parses a discovery datagram. Returns null for anything that is not a
/// valid Share Fountain announcement from another device.
PeerInfo? parseAnnouncement(
  List<int> data,
  String address, {
  required String ownId,
  DateTime? now,
}) {
  try {
    final decoded = jsonDecode(utf8.decode(data));
    if (decoded is! Map) return null;
    if (decoded['app'] != 'sharefountain' || decoded['v'] != 1) return null;
    // Ignore devices running an incompatible (older, unencrypted) version.
    if (decoded['proto'] != sfProtocolVersion) return null;
    final id = decoded['id'];
    final name = decoded['name'];
    final platform = decoded['platform'];
    final port = decoded['port'];
    if (id is! String || id.isEmpty || id == ownId) return null;
    if (name is! String || name.isEmpty) return null;
    if (port is! int || port < 1 || port > 65535) return null;
    return PeerInfo(
      id: id,
      name: name.length > 64 ? name.substring(0, 64) : name,
      platform: platform is String ? platform : 'unknown',
      host: address,
      port: port,
      lastSeen: now ?? DateTime.now(),
    );
  } on Object {
    return null;
  }
}

/// UDP broadcast discovery.
///
/// Devices that are ready to receive announce themselves every two seconds;
/// everyone listens. Some Wi-Fi networks and phone hotspots block broadcast
/// traffic, so the UI always offers manual IP entry as well.
class DiscoveryService {
  DiscoveryService({
    required this.deviceId,
    required this.platform,
    this.port = discoveryPort,
  });

  final String deviceId;
  final String platform;
  final int port;

  final Map<String, PeerInfo> _peers = {};
  final StreamController<List<PeerInfo>> _controller =
      StreamController<List<PeerInfo>>.broadcast();
  RawDatagramSocket? _socket;
  Timer? _announceTimer;
  Timer? _expireTimer;
  String? _announceName;
  int? _announcePort;

  Stream<List<PeerInfo>> get peers => _controller.stream;

  List<PeerInfo> get currentPeers {
    final list = _peers.values.toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return List.unmodifiable(list);
  }

  bool get isListening => _socket != null;
  bool get isAnnouncing => _announceTimer != null;

  Future<void> start() async {
    if (_socket != null) return;
    final socket = await RawDatagramSocket.bind(
      InternetAddress.anyIPv4,
      port,
      reuseAddress: true,
    );
    socket.broadcastEnabled = true;
    socket.listen(
      (event) {
        if (event != RawSocketEvent.read) return;
        var datagram = socket.receive();
        while (datagram != null) {
          _onDatagram(datagram);
          datagram = socket.receive();
        }
      },
      onError: (Object _) {},
    );
    _socket = socket;
    _expireTimer =
        Timer.periodic(const Duration(seconds: 3), (_) => _expire());
  }

  void startAnnouncing({required String name, required int transferPort}) {
    _announceName = name;
    _announcePort = transferPort;
    _announceTimer?.cancel();
    _announceTimer =
        Timer.periodic(const Duration(seconds: 2), (_) => unawaited(_announce()));
    unawaited(_announce());
  }

  void stopAnnouncing() {
    _announceTimer?.cancel();
    _announceTimer = null;
    _announceName = null;
    _announcePort = null;
  }

  Future<void> stop() async {
    stopAnnouncing();
    _expireTimer?.cancel();
    _expireTimer = null;
    _socket?.close();
    _socket = null;
    _peers.clear();
    _emitPeers();
  }

  Future<void> _announce() async {
    final socket = _socket;
    final name = _announceName;
    final transferPort = _announcePort;
    if (socket == null || name == null || transferPort == null) return;

    final bytes = utf8.encode(jsonEncode({
      'app': 'sharefountain',
      'v': 1,
      'proto': sfProtocolVersion,
      'id': deviceId,
      'name': name,
      'platform': platform,
      'port': transferPort,
    }));

    final targets = <String, InternetAddress>{
      '255.255.255.255': InternetAddress('255.255.255.255'),
    };
    try {
      final interfaces =
          await NetworkInterface.list(type: InternetAddressType.IPv4);
      for (final iface in interfaces) {
        for (final address in iface.addresses) {
          final raw = address.rawAddress;
          if (address.isLoopback || raw.length != 4) continue;
          final broadcast = InternetAddress.fromRawAddress(
            Uint8List.fromList([raw[0], raw[1], raw[2], 255]),
          );
          targets[broadcast.address] = broadcast;
        }
      }
    } on Object {
      // Fall back to the global broadcast address only.
    }

    for (final target in targets.values) {
      try {
        socket.send(bytes, target, port);
      } on Object {
        // Network unreachable on this interface; try the others.
      }
    }
  }

  void _onDatagram(Datagram datagram) {
    final peer = parseAnnouncement(
      datagram.data,
      datagram.address.address,
      ownId: deviceId,
    );
    if (peer == null) return;
    final previous = _peers[peer.id];
    _peers[peer.id] = peer;
    final changed = previous == null ||
        previous.name != peer.name ||
        previous.host != peer.host ||
        previous.port != peer.port;
    if (changed) _emitPeers();
  }

  void _expire() {
    final cutoff = DateTime.now().subtract(const Duration(seconds: 9));
    final before = _peers.length;
    _peers.removeWhere((_, peer) => peer.lastSeen.isBefore(cutoff));
    if (_peers.length != before) _emitPeers();
  }

  void _emitPeers() {
    if (!_controller.isClosed) _controller.add(currentPeers);
  }
}
