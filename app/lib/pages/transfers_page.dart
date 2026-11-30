import 'package:flutter/material.dart';
import 'package:sf_core/sf_core.dart';
import 'package:sf_net/sf_net.dart' show formatFingerprint;

import '../services/app_services.dart';
import '../util/format.dart';
import '../util/state_text.dart';
import 'page_scaffold.dart';

class TransfersPage extends StatelessWidget {
  const TransfersPage({super.key, required this.services});

  final AppServices services;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return ListenableBuilder(
      listenable: services,
      builder: (context, _) {
        final sessions = services.sessions;
        return PageBody(
          children: [
            Row(
              children: [
                Expanded(child: Text('Transfers', style: text.headlineSmall)),
                if (sessions.isNotEmpty)
                  TextButton(
                    onPressed: services.clearFinished,
                    child: const Text('Clear finished'),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            if (sessions.isEmpty)
              const Card(
                child: ListTile(
                  leading: Icon(Icons.swap_vert),
                  title: Text('No transfers yet'),
                  subtitle: Text('Sent and received files will appear here.'),
                ),
              ),
            for (final s in sessions)
              _SessionCard(
                key: ValueKey(s),
                session: s,
                outgoing: services.isOutgoing(s.id),
                services: services,
              ),
          ],
        );
      },
    );
  }
}

class _SessionCard extends StatelessWidget {
  const _SessionCard({
    super.key,
    required this.session,
    required this.outgoing,
    required this.services,
  });

  final TransferSession session;
  final bool outgoing;
  final AppServices services;

  @override
  Widget build(BuildContext context) {
    final s = session;
    final active = s.state.isActive || s.state == TransferState.paused;
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(outgoing ? Icons.upload : Icons.download),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    s.label,
                    style: Theme.of(context).textTheme.titleMedium,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(outgoing ? 'To ${s.destination}' : 'From ${s.source}'),
            Text(stateLabel(s.state)),
            if (s.peerFingerprint != null)
              Text(
                s.peerTrusted
                    ? 'Trusted device${s.peerName == null ? '' : ': ${s.peerName}'}'
                    : 'New device - ID ${formatFingerprint(s.peerFingerprint!)}',
              ),
            if (s.securityCode != null)
              Text(
                s.peerTrusted
                    ? 'Encrypted (identity verified, no code check needed)'
                    : s.state == TransferState.waitingForApproval
                        ? 'Encrypted. Security code: '
                            '${formatSecurityCode(s.securityCode!)} - the '
                            'other device must show the same code.'
                        : 'Encrypted (code ${formatSecurityCode(s.securityCode!)})',
              ),
            if (active) ...[
              const SizedBox(height: 8),
              LinearProgressIndicator(
                value: s.state == TransferState.transferring ||
                        s.state == TransferState.paused
                    ? s.progress
                    : null,
              ),
              const SizedBox(height: 4),
              Text(
                '${formatBytes(s.transferredBytes)} of ${formatBytes(s.totalBytes)}',
              ),
            ],
            if (s.state == TransferState.completed)
              Text(
                '${formatBytes(s.totalBytes)} - verified with SHA-256',
                style: TextStyle(color: scheme.primary),
              ),
            if (s.failureReason != null)
              Text(s.failureReason!, style: TextStyle(color: scheme.error)),
            if (s.retryCount > 0) Text('Retries: ${s.retryCount}'),
            _actions(),
          ],
        ),
      ),
    );
  }

  Widget _actions() {
    final s = session;
    return Wrap(
      spacing: 8,
      children: [
        if (outgoing && s.state == TransferState.transferring)
          TextButton(
            onPressed: () => services.pause(s.id),
            child: const Text('Pause'),
          ),
        if (outgoing && s.state == TransferState.paused)
          TextButton(
            onPressed: () => services.resume(s.id),
            child: const Text('Resume'),
          ),
        if (outgoing && s.state.isRetryable)
          TextButton(
            onPressed: () => services.retry(s.id),
            child: const Text('Retry'),
          ),
        if (s.state == TransferState.completed &&
            s.peerFingerprint != null &&
            !s.peerTrusted)
          TextButton(
            onPressed: () => services.trustFromSession(s),
            child: const Text('Trust this device'),
          ),
        if (outgoing &&
            !s.state.isTerminal &&
            s.state.canMoveTo(TransferState.cancelled))
          TextButton(
            onPressed: () => services.cancel(s.id),
            child: const Text('Cancel'),
          ),
      ],
    );
  }
}
