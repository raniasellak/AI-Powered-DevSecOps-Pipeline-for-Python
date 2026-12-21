import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// Pastille de statut (offre, candidature, mission).
class StatusChip extends StatelessWidget {
  final String label;
  final String status;
  const StatusChip({super.key, required this.label, required this.status});

  Color get _color {
    switch (status) {
      case 'accepted':
      case 'confirmed':
      case 'paid':
        return AppTheme.success;
      case 'rejected':
      case 'cancelled':
      case 'expired':
        return AppTheme.accent;
      case 'draft':
      case 'delivered':
      case 'invoiced':
        return AppTheme.warning;
      default:
        return AppTheme.primary;
    }
  }

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: _color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(label,
            style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: _color)),
      );
}
