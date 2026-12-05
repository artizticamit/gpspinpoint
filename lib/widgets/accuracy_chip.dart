import 'package:flutter/material.dart';

import '../services/location_service.dart';

class AccuracyChip extends StatelessWidget {
  final String accuracyLabel;
  final AccuracyLabel? level;

  const AccuracyChip({
    super.key,
    required this.accuracyLabel,
    this.level,
  });

  Color _colorForLevel(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return switch (level) {
      AccuracyLabel.excellent => Colors.green,
      AccuracyLabel.good => Colors.teal,
      AccuracyLabel.moderate => Colors.amber.shade700,
      AccuracyLabel.poor => Colors.deepOrange,
      AccuracyLabel.veryPoor => scheme.error,
      null => scheme.secondary,
    };
  }

  @override
  Widget build(BuildContext context) {
    final color = _colorForLevel(context);
    return Chip(
      avatar: Icon(Icons.gps_fixed_rounded, size: 16, color: color),
      label: Text(
        accuracyLabel,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
      backgroundColor: color.withValues(alpha: 0.12),
      side: BorderSide(color: color.withValues(alpha: 0.3)),
      visualDensity: VisualDensity.compact,
      padding: const EdgeInsets.symmetric(horizontal: 4),
    );
  }
}
