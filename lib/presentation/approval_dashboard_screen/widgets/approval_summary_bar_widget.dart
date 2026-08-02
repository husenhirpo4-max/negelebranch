import 'package:flutter/material.dart';
import '../../../theme/app_theme.dart';

class ApprovalSummaryBarWidget extends StatelessWidget {
  final int total;
  final int pending;
  final int approved;
  final int rejected;

  const ApprovalSummaryBarWidget({
    super.key,
    required this.total,
    required this.pending,
    required this.approved,
    required this.rejected,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        _metricTile(
          theme,
          'Total',
          total,
          AppTheme.primary,
          AppTheme.primaryContainer,
        ),
        const SizedBox(width: 8),
        _metricTile(
          theme,
          'Pending',
          pending,
          AppTheme.warning,
          AppTheme.warningContainer,
        ),
        const SizedBox(width: 8),
        _metricTile(
          theme,
          'Approved',
          approved,
          AppTheme.success,
          AppTheme.successContainer,
        ),
        const SizedBox(width: 8),
        _metricTile(
          theme,
          'Rejected',
          rejected,
          AppTheme.error,
          AppTheme.errorContainer,
        ),
      ],
    );
  }

  Widget _metricTile(
    ThemeData theme,
    String label,
    int value,
    Color color,
    Color bgColor,
  ) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '$value',
              style: theme.textTheme.headlineSmall?.copyWith(
                color: color,
                fontWeight: FontWeight.w800,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            Text(
              label,
              style: theme.textTheme.labelSmall?.copyWith(
                color: color.withAlpha(204),
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
