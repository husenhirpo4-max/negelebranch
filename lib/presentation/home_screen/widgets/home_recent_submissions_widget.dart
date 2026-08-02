import 'package:flutter/material.dart';
import '../../../theme/app_theme.dart';
import '../../../services/supabase_service.dart';
import '../../../widgets/status_badge_widget.dart';

class HomeRecentSubmissionsWidget extends StatefulWidget {
  final bool isManager;
  final String? currentUsername;

  const HomeRecentSubmissionsWidget({
    super.key,
    required this.isManager,
    this.currentUsername,
  });

  @override
  State<HomeRecentSubmissionsWidget> createState() =>
      _HomeRecentSubmissionsWidgetState();
}

class _HomeRecentSubmissionsWidgetState
    extends State<HomeRecentSubmissionsWidget> {
  List<Map<String, dynamic>> _submissions = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadSubmissions();
  }

  Future<void> _loadSubmissions() async {
    setState(() => _isLoading = true);
    try {
      List<Map<String, dynamic>> data;
      if (widget.isManager) {
        // Manager sees all recent submissions — spec §10
        final today = DateTime.now();
        final dateKey =
            '${today.year}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';
        data = await SupabaseService.instance.getAllReportsForDate(dateKey);
        // For manager view, enrich with approval_status from activity_approvals
        if (data.isNotEmpty) {
          final logIds = data
              .map((l) => l['id']?.toString() ?? '')
              .where((id) => id.isNotEmpty)
              .toList();
          try {
            final appResponse = await SupabaseService.instance.client
                .from('activity_approvals')
                .select('activity_log_id, approval_status')
                .inFilter('activity_log_id', logIds);
            final approvals = List<Map<String, dynamic>>.from(appResponse);
            final approvalMap = <String, String>{};
            for (final a in approvals) {
              approvalMap[a['activity_log_id']?.toString() ?? ''] =
                  a['approval_status']?.toString() ?? 'pending';
            }
            data = data.map((log) {
              final lid = log['id']?.toString() ?? '';
              return {...log, 'approval_status': approvalMap[lid] ?? 'pending'};
            }).toList();
          } catch (_) {}
        }
        // Manager Recent Submissions: show only approved/rejected (not pending)
        data = data.where((item) {
          final status = item['approval_status']?.toString() ?? 'pending';
          return status == 'approved' || status == 'rejected';
        }).toList();
      } else {
        // Staff sees ONLY their own approved/rejected submissions — no pending
        if (widget.currentUsername == null || widget.currentUsername!.isEmpty) {
          data = [];
        } else {
          data = await SupabaseService.instance.getMyApprovedRejectedReports(
            widget.currentUsername!,
          );
        }
      }
      if (mounted) {
        setState(() {
          _submissions = data;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  ReportStatus _statusFromApproval(String? status) {
    switch (status) {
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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              widget.isManager ? 'Recent Submissions' : 'My Recent Reports',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: AppTheme.textPrimary,
              ),
            ),
            if (!widget.isManager)
              Text(
                'Last 5 reports',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppTheme.textSecondary,
                ),
              ),
          ],
        ),
        const SizedBox(height: 10),
        if (_isLoading)
          const Center(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: CircularProgressIndicator(color: AppTheme.primary),
            ),
          )
        else if (_submissions.isEmpty)
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: AppTheme.backgroundLight,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Center(
              child: Text(
                widget.isManager
                    ? 'No approved or rejected reports today'
                    : 'No approved or rejected reports yet',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: AppTheme.textSecondary,
                ),
              ),
            ),
          )
        else
          ..._submissions.asMap().entries.map((entry) {
            final i = entry.key;
            final item = entry.value;
            return TweenAnimationBuilder<double>(
              tween: Tween(begin: 0.0, end: 1.0),
              duration: Duration(milliseconds: 350 + i * 60),
              curve: Curves.easeOutCubic,
              builder: (context, value, child) {
                return Opacity(
                  opacity: value,
                  child: Transform.translate(
                    offset: Offset(0, (1 - value) * 12),
                    child: child,
                  ),
                );
              },
              child: _buildSubmissionItem(theme, item),
            );
          }),
      ],
    );
  }

  Widget _buildSubmissionItem(ThemeData theme, Map<String, dynamic> item) {
    final statusStr = item['approval_status']?.toString() ?? 'pending';
    final status = _statusFromApproval(statusStr);
    final name =
        item['employee_name']?.toString() ?? item['username']?.toString() ?? '';
    final team = item['team']?.toString() ?? '';
    final date = item['date']?.toString() ?? '';
    final deposit = (item['incremental_deposit'] ?? 0).toDouble();
    final customers = (item['customer_base'] ?? 0).toInt();
    final activations =
        ((item['a_birr_pro_activation'] ?? 0) +
                (item['atm_card_activation'] ?? 0) +
                (item['biller_activation'] ?? 0))
            .toInt();

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.surfaceLight,
        borderRadius: BorderRadius.circular(12),
        border: Border(
          left: BorderSide(
            color: status == ReportStatus.approved
                ? AppTheme.success
                : status == ReportStatus.rejected
                ? AppTheme.error
                : AppTheme.warning,
            width: 3,
          ),
        ),
        boxShadow: [
          BoxShadow(
            color: AppTheme.cardShadowColor,
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 18,
                backgroundColor: AppTheme.primaryContainer,
                child: Text(
                  name.isNotEmpty ? name[0].toUpperCase() : '?',
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: AppTheme.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textPrimary,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                    Row(
                      children: [
                        if (team.isNotEmpty) ...[
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 1,
                            ),
                            decoration: BoxDecoration(
                              color: AppTheme.primaryContainer,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              team,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: AppTheme.primary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                        ],
                        Text(
                          date,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: AppTheme.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              StatusBadgeWidget(status: status, compact: true),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              _kpiChip(theme, 'Deposit', '${deposit.toStringAsFixed(0)} ETB'),
              const SizedBox(width: 8),
              _kpiChip(theme, 'Customers', '$customers'),
              const SizedBox(width: 8),
              _kpiChip(theme, 'Activations', '$activations'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _kpiChip(ThemeData theme, String label, String value) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          color: AppTheme.backgroundLight,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: theme.textTheme.labelSmall?.copyWith(
                color: AppTheme.textSecondary,
                fontSize: 9,
              ),
            ),
            Text(
              value,
              style: theme.textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: AppTheme.textPrimary,
                fontSize: 11,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}
