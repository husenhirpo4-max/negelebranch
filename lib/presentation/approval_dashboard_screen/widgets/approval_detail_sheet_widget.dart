import 'package:flutter/material.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/status_badge_widget.dart';

class ApprovalDetailSheetWidget extends StatefulWidget {
  final Map<String, dynamic> submission;
  final void Function(String? remark, String? custom) onApprove;
  final void Function(String? remark, String? custom) onReject;

  const ApprovalDetailSheetWidget({
    super.key,
    required this.submission,
    required this.onApprove,
    required this.onReject,
  });

  @override
  State<ApprovalDetailSheetWidget> createState() =>
      _ApprovalDetailSheetWidgetState();
}

class _ApprovalDetailSheetWidgetState extends State<ApprovalDetailSheetWidget> {
  String? _selectedRemark;
  final _customRemarkCtrl = TextEditingController();
  bool _isProcessing = false;

  static const List<String> _standardRemarks = [
    'Good work',
    'Needs improvement',
    'Incomplete data',
    'Excellent performance',
  ];

  @override
  void dispose() {
    _customRemarkCtrl.dispose();
    super.dispose();
  }

  // Helper: get field with fallback for both real Supabase and legacy field names
  dynamic _field(String primary, [String? fallback]) {
    return widget.submission[primary] ??
        (fallback != null ? widget.submission[fallback] : null);
  }

  String _str(String primary, [String? fallback, String defaultVal = '']) {
    return (_field(primary, fallback) ?? defaultVal).toString();
  }

  double _dbl(String key, [double defaultVal = 0.0]) {
    final v = widget.submission[key];
    if (v == null) return defaultVal;
    return (v as num).toDouble();
  }

  int _int(String key, [int defaultVal = 0]) {
    final v = widget.submission[key];
    if (v == null) return defaultVal;
    return (v as num).toInt();
  }

  ReportStatus _statusFromString(String s) {
    switch (s) {
      case 'approved':
        return ReportStatus.approved;
      case 'rejected':
        return ReportStatus.rejected;
      default:
        return ReportStatus.pending;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final statusStr = _str('approval_status', 'status', 'pending');
    final status = _statusFromString(statusStr);
    final staffName = _str('employee_name', 'staff_name');

    return Container(
      height: MediaQuery.of(context).size.height * 0.92,
      decoration: const BoxDecoration(
        color: AppTheme.surfaceLight,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        children: [
          // Handle bar
          Container(
            margin: const EdgeInsets.only(top: 12),
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: AppTheme.primary.withAlpha(51),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          // Header
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Report Review',
                        style: theme.textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                      Text(
                        '$staffName · ${_str('report_date', 'submission_date')}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppTheme.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                StatusBadgeWidget(status: status),
              ],
            ),
          ),
          const Divider(height: 1),
          // Scrollable content
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildStaffInfo(theme, staffName),
                  const SizedBox(height: 16),
                  _buildActivitySection(theme),
                  const SizedBox(height: 16),
                  if (status == ReportStatus.pending) ...[
                    _buildApprovalActionsSection(theme),
                  ] else if (_str('standard_remark').isNotEmpty ||
                      _str('custom_remark').isNotEmpty) ...[
                    _buildExistingRemarkSection(theme),
                  ],
                  const SizedBox(height: 32),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStaffInfo(ThemeData theme, String staffName) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.primaryContainer.withAlpha(77),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 22,
            backgroundColor: AppTheme.primary,
            child: Text(
              staffName.isNotEmpty ? staffName[0].toUpperCase() : '?',
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
                fontSize: 18,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  staffName,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textPrimary,
                  ),
                ),
                Text(
                  '${_str('employee_id', 'staff_id')} · ${_str('branch')}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppTheme.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: AppTheme.primaryContainer,
              borderRadius: BorderRadius.circular(100),
            ),
            child: Text(
              _str('department', 'team'),
              style: theme.textTheme.labelSmall?.copyWith(
                color: AppTheme.primary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActivitySection(ThemeData theme) {
    // Extract cash collection account numbers if present
    final rawAccounts = widget.submission['cash_collection_account_numbers'];
    List<String> cashCollectionAccounts = [];
    if (rawAccounts is List) {
      cashCollectionAccounts = rawAccounts.map((e) => e.toString()).toList();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionLabel(theme, 'Activity Details', Icons.assignment_rounded),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppTheme.backgroundLight,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            children: [
              _infoRow(theme, 'Activity Type', _str('activity_type')),
              const Divider(height: 16),
              _infoRow(theme, 'Activity Value', _str('activity_value')),
              const Divider(height: 16),
              _infoRow(
                theme,
                'Report Date',
                _str('report_date', 'submission_date'),
              ),
              const Divider(height: 16),
              _infoRow(theme, 'Submission Time', _str('submission_time')),
              if (_str('standard_remark').isNotEmpty ||
                  _str('custom_remark').isNotEmpty) ...[
                const Divider(height: 16),
                _infoRow(
                  theme,
                  'Remark',
                  _str('standard_remark').isNotEmpty
                      ? _str('standard_remark')
                      : _str('custom_remark'),
                ),
              ],
            ],
          ),
        ),
        // Cash Collection Account Numbers section
        if (cashCollectionAccounts.isNotEmpty) ...[
          const SizedBox(height: 12),
          _buildCashCollectionAccountsSection(theme, cashCollectionAccounts),
        ],
      ],
    );
  }

  Widget _buildCashCollectionAccountsSection(
    ThemeData theme,
    List<String> accounts,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionLabel(
          theme,
          'Cash Collection Account Numbers',
          Icons.credit_card_rounded,
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFF1565C0).withAlpha(10),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFF1565C0).withAlpha(50)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: accounts.asMap().entries.map((e) {
              final idx = e.key;
              final account = e.value;
              return Padding(
                padding: EdgeInsets.only(
                  bottom: idx < accounts.length - 1 ? 8 : 0,
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF1565C0).withAlpha(20),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        '${idx + 1}',
                        style: const TextStyle(
                          color: Color(0xFF1565C0),
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        account,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppTheme.textPrimary,
                          fontWeight: FontWeight.w600,
                          fontFamily: 'monospace',
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }).toList(),
          ),
        ),
      ],
    );
  }

  Widget _infoRow(ThemeData theme, String label, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 120,
          child: Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              color: AppTheme.textSecondary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        Expanded(
          child: Text(
            value.isEmpty ? '—' : value,
            style: theme.textTheme.bodySmall?.copyWith(
              color: AppTheme.textPrimary,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildApprovalActionsSection(ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionLabel(theme, 'Approval Decision', Icons.how_to_reg_rounded),
        const SizedBox(height: 10),
        Text(
          'Standard Remark',
          style: theme.textTheme.labelMedium?.copyWith(
            color: AppTheme.textSecondary,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: _standardRemarks.map((remark) {
            final isSelected = _selectedRemark == remark;
            return ChoiceChip(
              label: Text(remark),
              selected: isSelected,
              onSelected: (_) =>
                  setState(() => _selectedRemark = isSelected ? null : remark),
              selectedColor: AppTheme.primaryContainer,
              backgroundColor: AppTheme.backgroundLight,
              labelStyle: TextStyle(
                color: isSelected ? AppTheme.primary : AppTheme.textSecondary,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w400,
                fontSize: 12,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(100),
                side: BorderSide(
                  color: isSelected
                      ? AppTheme.primary
                      : AppTheme.primary.withAlpha(51),
                ),
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 12),
        TextFormField(
          controller: _customRemarkCtrl,
          maxLines: 3,
          decoration: const InputDecoration(
            labelText: 'Custom Remark (optional)',
            hintText: 'Add a custom note for the staff member...',
            alignLabelWithHint: true,
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: SizedBox(
                height: 48,
                child: OutlinedButton.icon(
                  onPressed: _isProcessing
                      ? null
                      : () {
                          if (_selectedRemark == null &&
                              _customRemarkCtrl.text.trim().isEmpty) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Please select a remark or add a custom note before rejecting',
                                ),
                                backgroundColor: AppTheme.error,
                              ),
                            );
                            return;
                          }
                          setState(() => _isProcessing = true);
                          widget.onReject(
                            _selectedRemark,
                            _customRemarkCtrl.text.trim().isEmpty
                                ? null
                                : _customRemarkCtrl.text.trim(),
                          );
                        },
                  icon: const Icon(Icons.cancel_rounded, size: 18),
                  label: const Text(
                    'Reject',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppTheme.error,
                    side: const BorderSide(color: AppTheme.error, width: 1.5),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: SizedBox(
                height: 48,
                child: ElevatedButton.icon(
                  onPressed: _isProcessing
                      ? null
                      : () {
                          setState(() => _isProcessing = true);
                          widget.onApprove(
                            _selectedRemark,
                            _customRemarkCtrl.text.trim().isEmpty
                                ? null
                                : _customRemarkCtrl.text.trim(),
                          );
                        },
                  icon: _isProcessing
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.check_circle_rounded, size: 18),
                  label: const Text(
                    'Approve',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.success,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildExistingRemarkSection(ThemeData theme) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.backgroundLight,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.primary.withAlpha(38)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionLabel(theme, 'Manager Remarks', Icons.comment_rounded),
          const SizedBox(height: 8),
          if (_str('standard_remark').isNotEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: AppTheme.primaryContainer,
                borderRadius: BorderRadius.circular(100),
              ),
              child: Text(
                _str('standard_remark'),
                style: theme.textTheme.labelMedium?.copyWith(
                  color: AppTheme.primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          if (_str('custom_remark').isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              _str('custom_remark'),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: AppTheme.textPrimary,
                height: 1.5,
              ),
            ),
          ],
          if (_str('approved_by').isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              'By: ${_str('approved_by')}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppTheme.textSecondary,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _sectionLabel(ThemeData theme, String label, IconData icon) {
    return Row(
      children: [
        Icon(icon, size: 16, color: AppTheme.primary),
        const SizedBox(width: 6),
        Text(
          label,
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
            color: AppTheme.textPrimary,
          ),
        ),
      ],
    );
  }

  String _formatEtb(double amount) {
    if (amount >= 1000000) {
      return '${(amount / 1000000).toStringAsFixed(1)}M';
    } else if (amount >= 1000) {
      return '${(amount / 1000).toStringAsFixed(0)}K';
    }
    return amount.toStringAsFixed(0);
  }
}
