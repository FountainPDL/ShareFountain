import 'package:flutter/material.dart';
import 'package:sf_core/sf_core.dart';

String supportLabel(SupportLevel level) {
  switch (level) {
    case SupportLevel.supported:
      return 'Supported';
    case SupportLevel.limited:
      return 'Limited';
    case SupportLevel.unsupported:
      return 'Unavailable';
  }
}

IconData supportIcon(SupportLevel level) {
  switch (level) {
    case SupportLevel.supported:
      return Icons.check_circle_outline;
    case SupportLevel.limited:
      return Icons.warning_amber_outlined;
    case SupportLevel.unsupported:
      return Icons.block;
  }
}

class CapabilityTile extends StatelessWidget {
  const CapabilityTile({super.key, required this.entry});

  final CapabilityEntry entry;

  @override
  Widget build(BuildContext context) {
    final note = entry.note.isEmpty ? '' : ' - ${entry.note}';
    final status = entry.implemented ? 'Implemented' : 'Not implemented yet';
    return Card(
      child: ListTile(
        leading: Icon(supportIcon(entry.potential)),
        title: Text(entry.id.label),
        subtitle: Text(
          '${supportLabel(entry.potential)} on this platform$note\n$status',
        ),
        isThreeLine: true,
      ),
    );
  }
}
