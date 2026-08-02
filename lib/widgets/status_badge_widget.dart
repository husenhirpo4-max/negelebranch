import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

enum ReportStatus { pending, approved, rejected, submitted, draft }

class StatusBadgeWidget extends StatelessWidget {
  final ReportStatus status;
  final bool compact;

  const StatusBadgeWidget({
    super.key,
    required this.status,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final config = _statusConfig(status);
    return Container(
      padding: compact
          ? const EdgeInsets.symmetric(horizontal: 8, vertical: 3)
          : const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: BoxDecoration(
        color: config['bg'] as Color,
        borderRadius: BorderRadius.circular(100),
        border: Border.all(color: (config['color'] as Color).withAlpha(77)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              color: config['color'] as Color,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 5),
          Text(
            config['label'] as String,
            style: TextStyle(
              fontSize: compact ? 10 : 11,
              fontWeight: FontWeight.w600,
              color: config['color'] as Color,
              letterSpacing: 0.3,
            ),
          ),
        ],
      ),
    );
  }

  Map<String, dynamic> _statusConfig(ReportStatus status) {
    switch (status) {
      case ReportStatus.pending:
        return {
          'label': 'Pending',
          'color': AppTheme.warning,
          'bg': AppTheme.warningContainer,
        };
      case ReportStatus.approved:
        return {
          'label': 'Approved',
          'color': AppTheme.success,
          'bg': AppTheme.successContainer,
        };
      case ReportStatus.rejected:
        return {
          'label': 'Rejected',
          'color': AppTheme.error,
          'bg': AppTheme.errorContainer,
        };
      case ReportStatus.submitted:
        return {
          'label': 'Submitted',
          'color': AppTheme.secondary,
          'bg': AppTheme.secondaryContainer,
        };
      case ReportStatus.draft:
        return {
          'label': 'Draft',
          'color': AppTheme.textSecondary,
          'bg': const Color(0xFFF3F4F6),
        };
    }
  }
}
