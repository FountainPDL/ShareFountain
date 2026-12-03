import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:sf_net/sf_net.dart';

import '../services/app_services.dart';
import '../util/format.dart';
import 'page_scaffold.dart';
import 'unavailable_banner.dart';

/// One thing the user picked: a single file or a whole folder.
class _Selection {
  _Selection({required this.title, required this.items, required this.isFolder});

  final String title;
  final List<SendItem> items;
  final bool isFolder;

  int get bytes => items.fold<int>(0, (sum, i) => sum + i.size);
}

class SendPage extends StatefulWidget {
  const SendPage({super.key, required this.services, required this.onSent});

  final AppServices services;

  /// Called after a transfer was started (to jump to the Transfers page).
  final VoidCallback onSent;

  @override
  State<SendPage> createState() => _SendPageState();
}

class _SendPageState extends State<SendPage> {
  final List<_Selection> _selections = [];
  final TextEditingController _host = TextEditingController();
  final TextEditingController _port =
      TextEditingController(text: '$defaultTransferPort');
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _host.dispose();
    _port.dispose();
    super.dispose();
  }

  int get _totalBytes => _selections.fold<int>(0, (sum, s) => sum + s.bytes);

  int get _totalFiles =>
      _selections.fold<int>(0, (sum, s) => sum + s.items.length);

  Future<void> _pickFiles() async {
    try {
      final result = await FilePicker.platform.pickFiles(allowMultiple: true);
      if (result == null) return;
      setState(() {
        _error = null;
        for (final file in result.files) {
          final path = file.path;
          if (path == null) continue;
          final already = _selections.any(
            (s) => !s.isFolder && s.items.single.absolutePath == path,
          );
          if (already) continue;
          _selections.add(_Selection(
            title: file.name,
            isFolder: false,
            items: [
              SendItem(
                absolutePath: path,
                relativePath: file.name,
                size: file.size,
              ),
            ],
          ));
        }
      });
    } on Object catch (e) {
      setState(() => _error = 'Could not open the file picker: $e');
    }
  }

  Future<void> _pickFolder() async {
    setState(() {
      _error = null;
      _busy = true;
    });
    try {
      if (!await widget.services.ensureFolderAccess()) {
        setState(() => _error =
            'Sending a folder needs "All files access". Allow it for Share '
            'Fountain in Android settings and try again.');
        return;
      }
      final path = await FilePicker.platform.getDirectoryPath();
      if (path == null) return;
      final items = await collectFolderItems(Directory(path));
      if (items.isEmpty) {
        setState(() => _error = 'That folder has no files to send.');
        return;
      }
      final name = items.first.relativePath.split('/').first;
      setState(() {
        _selections.removeWhere((s) => s.isFolder && s.title == name);
        _selections.add(_Selection(title: name, isFolder: true, items: items));
      });
    } on Object catch (e) {
      setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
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
    if (target == null || _selections.isEmpty) return;
    final items = [for (final s in _selections) ...s.items];
    if (items.length > maxOfferedFiles) {
      setState(() => _error =
          'That is ${items.length} files; the limit per transfer is '
          '$maxOfferedFiles. Send fewer or split it up.');
      return;
    }
    try {
      await widget.services.sendFiles(items, target);
      if (!mounted) return;
      setState(_selections.clear);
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
        final canSend =
            services.engineAvailable && _selections.isNotEmpty && target != null;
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
                    Text('1. Choose what to send', style: text.titleMedium),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        FilledButton.tonalIcon(
                          onPressed: _busy ? null : _pickFiles,
                          icon: const Icon(Icons.attach_file),
                          label: const Text('Select files'),
                        ),
                        FilledButton.tonalIcon(
                          onPressed: _busy ? null : _pickFolder,
                          icon: const Icon(Icons.folder_open),
                          label: const Text('Select folder'),
                        ),
                      ],
                    ),
                    if (_selections.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      for (final selection in _selections)
                        ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(
                            selection.isFolder
                                ? Icons.folder
                                : Icons.insert_drive_file_outlined,
                          ),
                          title: Text(
                            selection.title,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(
                            selection.isFolder
                                ? '${selection.items.length} files, '
                                    '${formatBytes(selection.bytes)}'
                                : formatBytes(selection.bytes),
                          ),
                          trailing: IconButton(
                            tooltip: 'Remove',
                            icon: const Icon(Icons.close),
                            onPressed: () =>
                                setState(() => _selections.remove(selection)),
                          ),
                        ),
                      Text('$_totalFiles file(s), ${formatBytes(_totalBytes)}'),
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
                        subtitle:
                            Text('${peer.platform} - ${peer.host}:${peer.port}'),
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
              'security code (not needed for trusted devices). If the '
              'connection drops, the transfer reconnects and continues where '
              'it stopped. Keep both apps open on the same Wi-Fi or hotspot.',
            ),
          ],
        );
      },
    );
  }
}
