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
  final _rejectionReasonCtrl = TextEditingController();
  bool _isProcessing = false;
  bool _showRejectForm = false;

  static const List<String> _standardRemarks = [
    'Good work',
    'Needs improvement',
    'Incomplete data',
    'Excellent performance',
  ];

  @override
  void initState() {
    super.initState();
    _selectedRemark = null;
    _isProcessing = false;
    _showRejectForm = false;
  }

  @override
  void didUpdateWidget(ApprovalDetailSheetWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldId = oldWidget.submission['id']?.toString() ?? '';
    final newId = widget.submission['id']?.toString() ?? '';
    if (oldId != newId) {
      setState(() {
        _selectedRemark = null;
        _customRemarkCtrl.clear();
        _rejectionReasonCtrl.clear();
        _isProcessing = false;
        _showRejectForm = false;
      });
    }
  }

  @override
  void dispose() {
    _customRemarkCtrl.dispose();
    _rejectionReasonCtrl.dispose();
    super.dispose();
  }

  dynamic _field(String primary, [String? fallback]) {
    return widget.submission[primary] ??
        (fallback != null ? widget.submission[fallback] : null);
  }

  String _str(String primary, [String? fallback, String defaultVal = '']) {
    return (_field(primary, fallback) ?? defaultVal).toString();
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

  String _fmt(dynamic value) {
    if (value == null) return '—';
    final v = value is num
        ? value.toDouble()
        : double.tryParse(value.toString());
    if (v != null) {
      final intVal = v.toInt();
      final abs = intVal.abs();
      final formatted = abs.toString().replaceAllMapped(
        RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
        (m) => '${m[1]},',
      );
      return intVal < 0 ? '-$formatted' : formatted;
    }
    return value.toString().isEmpty ? '—' : value.toString();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final statusStr = _str('approval_status', 'status', 'pending');
    final status = _statusFromString(statusStr);
    final staffName = _str('employee_name', 'staff_name');

    return Container(
      height: MediaQuery.of(context).size.height * 0.95,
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
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Pending Report Review',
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
                  _buildFullSubmissionDetails(theme),
                  const SizedBox(height: 16),
                  if (status == ReportStatus.pending) ...[
                    _buildApprovalActionsSection(theme),
                  ] else if (_str('standard_remark').isNotEmpty ||
                      _str('custom_remark').isNotEmpty ||
                      _str('rejection_reason').isNotEmpty) ...[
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
    final staffId = _str('employee_id', 'staff_id');
    final branch = _str('branch');
    final team = _str('team', 'department');

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.primaryContainer.withAlpha(77),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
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
                    if (staffId.isNotEmpty)
                      Text(
                        'Staff ID: $staffId',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppTheme.textSecondary,
                        ),
                      ),
                  ],
                ),
              ),
              if (team.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: AppTheme.primaryContainer,
                    borderRadius: BorderRadius.circular(100),
                  ),
                  child: Text(
                    team,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: AppTheme.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
            ],
          ),
          if (branch.isNotEmpty) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(
                  Icons.business_rounded,
                  size: 14,
                  color: AppTheme.textSecondary,
                ),
                const SizedBox(width: 4),
                Text(
                  branch,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppTheme.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildFullSubmissionDetails(ThemeData theme) {
    final rawAccounts = widget.submission['cash_collection_account_numbers'];
    List<String> cashCollectionAccounts = [];
    if (rawAccounts is List) {
      cashCollectionAccounts = rawAccounts.map((e) => e.toString()).toList();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ── Submission Info ──
        _sectionLabel(theme, 'Submission Info', Icons.info_outline_rounded),
        const SizedBox(height: 8),
        _infoCard(theme, [
          _infoRow(
            theme,
            'Report Date',
            _str('report_date', 'submission_date'),
          ),
          const Divider(height: 12),
          _infoRow(theme, 'Submitted At', _str('submission_time')),
          const Divider(height: 12),
          _infoRow(theme, 'Branch', _str('branch')),
          const Divider(height: 12),
          _infoRow(theme, 'Team', _str('team', 'department')),
          const Divider(height: 12),
          _infoRow(theme, 'Staff ID', _str('employee_id', 'staff_id')),
        ]),
        const SizedBox(height: 16),

        // ── Financial Activities ──
        _sectionLabel(
          theme,
          'Financial Activities',
          Icons.account_balance_rounded,
        ),
        const SizedBox(height: 8),
        _infoCard(theme, [
          _infoRow(
            theme,
            'Deposit',
            _fmt(widget.submission['incremental_deposit']),
          ),
          const Divider(height: 12),
          _infoRow(
            theme,
            'Cash Collection',
            _fmt(widget.submission['cash_collection']),
          ),
          const Divider(height: 12),
          _infoRow(
            theme,
            'Customer Base',
            _fmt(widget.submission['customer_base']),
          ),
        ]),
        const SizedBox(height: 16),

        // ── Digital Activations ──
        _sectionLabel(
          theme,
          'Digital Activations',
          Icons.phone_android_rounded,
        ),
        const SizedBox(height: 8),
        _infoCard(theme, [
          _infoRow(
            theme,
            'A-Birr Recruitment',
            _fmt(widget.submission['a_birr_pro_activation']),
          ),
          const Divider(height: 12),
          _infoRow(
            theme,
            'A-Birr Activation',
            _fmt(widget.submission['a_birr_activation']),
          ),
          const Divider(height: 12),
          _infoRow(
            theme,
            'Card Recruitment',
            _fmt(widget.submission['atm_card_activation']),
          ),
          const Divider(height: 12),
          _infoRow(
            theme,
            'Card Activation',
            _fmt(widget.submission['card_activation']),
          ),
          const Divider(height: 12),
          _infoRow(
            theme,
            'Biller Activation',
            _fmt(widget.submission['biller_activation']),
          ),
          const Divider(height: 12),
          _infoRow(
            theme,
            'Agent Activation',
            _fmt(widget.submission['agent_activation']),
          ),
          const Divider(height: 12),
          _infoRow(theme, 'POS', _fmt(widget.submission['pos_activation'])),
          const Divider(height: 12),
          _infoRow(theme, 'E-School', _fmt(widget.submission['e_school'])),
        ]),

        // ── Custom / Additional Activities ──
        ..._buildCustomActivities(theme),

        // ── Activity Type (if present) ──
        if (_str('activity_type').isNotEmpty) ...[
          const SizedBox(height: 16),
          _sectionLabel(theme, 'Activity Details', Icons.assignment_rounded),
          const SizedBox(height: 8),
          _infoCard(theme, [
            _infoRow(theme, 'Activity Type', _str('activity_type')),
            const Divider(height: 12),
            _infoRow(theme, 'Activity Value', _str('activity_value')),
          ]),
        ],

        // ── Additional Input / Notes ──
        if (_str('additional_input').isNotEmpty ||
            _str('additional_details').isNotEmpty ||
            _str('notes').isNotEmpty ||
            _str('comments').isNotEmpty) ...[
          const SizedBox(height: 16),
          _sectionLabel(theme, 'Additional Notes', Icons.notes_rounded),
          const SizedBox(height: 8),
          _infoCard(theme, [
            if (_str('additional_input').isNotEmpty)
              _infoRow(theme, 'Additional Input', _str('additional_input')),
            if (_str('additional_details').isNotEmpty) ...[
              const Divider(height: 12),
              _infoRow(theme, 'Additional Details', _str('additional_details')),
            ],
            if (_str('notes').isNotEmpty) ...[
              const Divider(height: 12),
              _infoRow(theme, 'Notes', _str('notes')),
            ],
            if (_str('comments').isNotEmpty) ...[
              const Divider(height: 12),
              _infoRow(theme, 'Comments', _str('comments')),
            ],
          ]),
        ],

        // ── Cash Collection Accounts ──
        if (cashCollectionAccounts.isNotEmpty) ...[
          const SizedBox(height: 16),
          _buildCashCollectionAccountsSection(theme, cashCollectionAccounts),
        ],

        // ── Ekub ──
        if (widget.submission['ekub_name'] != null ||
            widget.submission['ekub_amount'] != null) ...[
          const SizedBox(height: 16),
          _sectionLabel(theme, 'Ekub Details', Icons.savings_rounded),
          const SizedBox(height: 8),
          _infoCard(theme, [
            _infoRow(theme, 'Ekub Name', _str('ekub_name')),
            const Divider(height: 12),
            _infoRow(theme, 'Amount', _fmt(widget.submission['ekub_amount'])),
          ]),
        ],

        // ── Attendance / Wellbeing ──
        if (widget.submission['attendance'] != null ||
            widget.submission['wellbeing'] != null ||
            widget.submission['attendance_status'] != null) ...[
          const SizedBox(height: 16),
          _sectionLabel(theme, 'Attendance & Wellbeing', Icons.people_rounded),
          const SizedBox(height: 8),
          _infoCard(theme, [
            if (widget.submission['attendance'] != null)
              _infoRow(theme, 'Attendance', _str('attendance')),
            if (widget.submission['attendance_status'] != null) ...[
              const Divider(height: 12),
              _infoRow(theme, 'Status', _str('attendance_status')),
            ],
            if (widget.submission['wellbeing'] != null) ...[
              const Divider(height: 12),
              _infoRow(theme, 'Wellbeing', _str('wellbeing')),
            ],
          ]),
        ],
      ],
    );
  }

  /// Build custom/dynamic activity rows from the submission map.
  /// Shows any key that looks like a custom activity field not already shown.
  List<Widget> _buildCustomActivities(ThemeData theme) {
    const knownKeys = {
      'id',
      'employee_id',
      'employee_name',
      'staff_id',
      'staff_name',
      'branch',
      'team',
      'department',
      'report_date',
      'submission_date',
      'submission_time',
      'created_at',
      'updated_at',
      'approval_status',
      'status',
      'approved_by',
      'approved_at',
      'rejected_by',
      'rejected_at',
      'standard_remark',
      'custom_remark',
      'rejection_reason',
      'incremental_deposit',
      'cash_collection',
      'customer_base',
      'a_birr_pro_activation',
      'a_birr_activation',
      'atm_card_activation',
      'card_activation',
      'biller_activation',
      'agent_activation',
      'pos_activation',
      'e_school',
      'activity_type',
      'activity_value',
      'cash_collection_account_numbers',
      'ekub_name',
      'ekub_amount',
      'attendance',
      'attendance_status',
      'wellbeing',
      'additional_input',
      'additional_details',
      'notes',
      'comments',
    };

    final customEntries = <MapEntry<String, dynamic>>[];
    for (final entry in widget.submission.entries) {
      if (!knownKeys.contains(entry.key) && entry.value != null) {
        final v = entry.value;
        // Only show scalar values (not nested objects/lists that are already handled)
        if (v is! Map && !(v is List && v.isEmpty)) {
          customEntries.add(entry);
        }
      }
    }

    if (customEntries.isEmpty) return [];

    final rows = <Widget>[];
    for (int i = 0; i < customEntries.length; i++) {
      rows.add(
        _infoRow(
          theme,
          _humanizeKey(customEntries[i].key),
          _fmt(customEntries[i].value),
        ),
      );
      if (i < customEntries.length - 1) {
        rows.add(const Divider(height: 12));
      }
    }

    return [
      const SizedBox(height: 16),
      _sectionLabel(theme, 'Additional Activities', Icons.add_chart_rounded),
      const SizedBox(height: 8),
      _infoCard(theme, rows),
    ];
  }

  String _humanizeKey(String key) {
    return key
        .replaceAll('_', ' ')
        .split(' ')
        .map((w) => w.isNotEmpty ? '${w[0].toUpperCase()}${w.substring(1)}' : w)
        .join(' ');
  }

  Widget _infoCard(ThemeData theme, List<Widget> children) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.backgroundLight,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(children: children),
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
          width: 140,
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
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildApprovalActionsSection(ThemeData theme) {
    if (_showRejectForm) {
      return _buildRejectForm(theme);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionLabel(theme, 'Approval Decision', Icons.how_to_reg_rounded),
        const SizedBox(height: 10),
        Text(
          'Standard Remark (for approval)',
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
                          setState(() => _showRejectForm = true);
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

  Widget _buildRejectForm(ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionLabel(theme, 'Rejection Reason', Icons.cancel_rounded),
        const SizedBox(height: 4),
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: AppTheme.error.withAlpha(15),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: AppTheme.error.withAlpha(60)),
          ),
          child: Row(
            children: [
              Icon(
                Icons.warning_amber_rounded,
                color: AppTheme.error,
                size: 16,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'A rejection reason is required. The employee will see this reason.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppTheme.error,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        TextFormField(
          controller: _rejectionReasonCtrl,
          maxLines: 4,
          autofocus: true,
          decoration: InputDecoration(
            labelText: 'Rejection Reason *',
            hintText: 'Explain why this report is being rejected...',
            alignLabelWithHint: true,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: AppTheme.error),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: AppTheme.error, width: 2),
            ),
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
                          setState(() {
                            _showRejectForm = false;
                            _rejectionReasonCtrl.clear();
                          });
                        },
                  icon: const Icon(Icons.arrow_back_rounded, size: 18),
                  label: const Text('Back'),
                  style: OutlinedButton.styleFrom(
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
                          final reason = _rejectionReasonCtrl.text.trim();
                          if (reason.isEmpty) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Please provide a rejection reason before rejecting.',
                                ),
                                backgroundColor: AppTheme.error,
                              ),
                            );
                            return;
                          }
                          setState(() => _isProcessing = true);
                          widget.onReject(reason, null);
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
                      : const Icon(Icons.cancel_rounded, size: 18),
                  label: const Text(
                    'Confirm Reject',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.error,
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
          _sectionLabel(theme, 'Manager Decision', Icons.comment_rounded),
          const SizedBox(height: 8),
          if (_str('rejection_reason').isNotEmpty) ...[
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppTheme.error.withAlpha(15),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppTheme.error.withAlpha(60)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.cancel_rounded,
                        size: 14,
                        color: AppTheme.error,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'Rejection Reason',
                        style: TextStyle(
                          color: AppTheme.error,
                          fontWeight: FontWeight.w700,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _str('rejection_reason'),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: AppTheme.textPrimary,
                      height: 1.5,
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (_str('standard_remark').isNotEmpty) ...[
            const SizedBox(height: 8),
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
          ],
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
}
