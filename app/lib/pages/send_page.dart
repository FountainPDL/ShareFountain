import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:sf_net/sf_net.dart';

import '../services/app_services.dart';
import '../util/format.dart';
import 'page_scaffold.dart';
import 'unavailable_banner.dart';

class SendPage extends StatefulWidget {
  const SendPage({super.key, required this.services, required this.onSent});

  final AppServices services;

  /// Called after a transfer was started (to jump to the Transfers page).
  final VoidCallback onSent;

  @override
  State<SendPage> createState() => _SendPageState();
}

class _SendPageState extends State<SendPage> {
  final List<PlatformFile> _files = [];
  final TextEditingController _host = TextEditingController();
  final TextEditingController _port =
      TextEditingController(text: '$defaultTransferPort');
  String? _error;

  @override
  void dispose() {
    _host.dispose();
    _port.dispose();
    super.dispose();
  }

  int get _totalBytes => _files.fold<int>(0, (sum, f) => sum + f.size);

  Future<void> _pick() async {
    try {
      final result = await FilePicker.platform.pickFiles(allowMultiple: true);
      if (result == null) return;
      setState(() {
        _error = null;
        for (final file in result.files) {
          final path = file.path;
          if (path != null && !_files.any((f) => f.path == path)) {
            _files.add(file);
          }
        }
      });
    } on Object catch (e) {
      setState(() => _error = 'Could not open the file picker: $e');
    }
  }

  SendTarget? _target() {
    final host = _host.text.trim();
    if (host.isNotEmpty) {
      final port = int.tryParse(_port.text.trim());
      if (port == null || port < 1 || port > 65535) return null;
      return SendTarget(host, port, host);
    }
    final peer = widget.services.selectedPeer;
    if (peer == null) return null;
    return SendTarget(peer.host, peer.port, peer.name);
  }

  Future<void> _send() async {
    final target = _target();
    if (target == null || _files.isEmpty) return;
    final items = [
      for (final f in _files)
        SendItem(absolutePath: f.path!, relativePath: f.name, size: f.size),
    ];
    try {
      await widget.services.sendFiles(items, target);
      if (!mounted) return;
      setState(_files.clear);
      widget.onSent();
    } on Object catch (e) {
      if (!mounted) return;
      setState(() => _error = '$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return ListenableBuilder(
      listenable: widget.services,
      builder: (context, _) {
        final services = widget.services;
        final target = _target();
        final canSend = services.engineAvailable &&
            _files.isNotEmpty &&
            target != null;
        return PageBody(
          children: [
            Text('Send files', style: text.headlineSmall),
            const SizedBox(height: 12),
            EngineBanner(services: services),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('1. Choose files', style: text.titleMedium),
                    const SizedBox(height: 8),
                    FilledButton.tonalIcon(
                      onPressed: _pick,
                      icon: const Icon(Icons.attach_file),
                      label: const Text('Select files'),
                    ),
                    if (_files.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      for (final f in _files)
                        ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: Text(f.name, overflow: TextOverflow.ellipsis),
                          subtitle: Text(formatBytes(f.size)),
                          trailing: IconButton(
                            tooltip: 'Remove',
                            icon: const Icon(Icons.close),
                            onPressed: () => setState(() => _files.remove(f)),
                          ),
                        ),
                      Text('${_files.length} file(s), ${formatBytes(_totalBytes)}'),
                    ],
                  ],
                ),
              ),
            ),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('2. Choose a device', style: text.titleMedium),
                    const SizedBox(height: 8),
                    if (services.peers.isEmpty)
                      const Text(
                        'No devices found yet. On the other device open '
                        'Receive and switch it on, or enter its address below.',
                      ),
                    for (final peer in services.peers)
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(
                          services.selectedPeerId == peer.id
                              ? Icons.radio_button_checked
                              : Icons.radio_button_unchecked,
                        ),
                        title: Text(peer.name),
                        subtitle: Text('${peer.platform} - ${peer.host}:${peer.port}'),
                        onTap: () {
                          _host.clear();
                          services.selectPeer(peer.id);
                        },
                      ),
                    const Divider(),
                    Text('Or enter an address', style: text.labelLarge),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          flex: 3,
                          child: TextField(
                            controller: _host,
                            keyboardType: TextInputType.url,
                            decoration: const InputDecoration(
                              labelText: 'IP address',
                              hintText: '192.168.1.20',
                              border: OutlineInputBorder(),
                            ),
                            onChanged: (_) => setState(() {}),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          flex: 2,
                          child: TextField(
                            controller: _port,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Port',
                              border: OutlineInputBorder(),
                            ),
                            onChanged: (_) => setState(() {}),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: canSend ? _send : null,
              icon: const Icon(Icons.send),
              label: Text(target == null ? 'Send' : 'Send to ${target.label}'),
            ),
            const SizedBox(height: 8),
            const Text(
              'The other device must approve the transfer. Both screens show a '
              'security code: check that it matches before accepting. Keep '
              'both apps open and on the same Wi-Fi or hotspot until it '
              'finishes.',
            ),
          ],
        );
      },
    );
  }
}
