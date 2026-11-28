import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../services/supabase_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/empty_state_widget.dart';
import '../../widgets/status_badge_widget.dart';
import './widgets/approval_card_widget.dart';
import './widgets/approval_detail_sheet_widget.dart';
import './widgets/approval_summary_bar_widget.dart';

class ApprovalDashboardScreen extends StatefulWidget {
  const ApprovalDashboardScreen({super.key});

  @override
  State<ApprovalDashboardScreen> createState() =>
      _ApprovalDashboardScreenState();
}

class _ApprovalDashboardScreenState extends State<ApprovalDashboardScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  bool _isLoading = false;
  List<Map<String, dynamic>> _allApprovals = [];
  RealtimeChannel? _realtimeChannel;

  // Bulk approval state
  bool _bulkMode = false;
  final Set<String> _selectedIds = {};

  List<Map<String, dynamic>> get _pendingList =>
      _allApprovals.where((m) => m['approval_status'] == 'pending').toList();
  List<Map<String, dynamic>> get _approvedList =>
      _allApprovals.where((m) => m['approval_status'] == 'approved').toList();
  List<Map<String, dynamic>> get _rejectedList =>
      _allApprovals.where((m) => m['approval_status'] == 'rejected').toList();

  bool get _isManager =>
      SupabaseService.instance.currentUser?.isManager ?? false;

  bool get _isDirector =>
      SupabaseService.instance.currentUser?.isDirector ?? false;

  bool get _isAreaManager =>
      SupabaseService.instance.currentUser?.isAreaManager ?? false;

  bool get _isManagerOrDirector => _isManager || _isDirector || _isAreaManager;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _tabController.addListener(() {
      if (_tabController.index != 0 && _bulkMode) {
        setState(() {
          _bulkMode = false;
          _selectedIds.clear();
        });
      }
    });
    _loadData();
    _subscribeRealtime();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _realtimeChannel?.unsubscribe();
    super.dispose();
  }

  // Real-time sync — spec §14
  void _subscribeRealtime() {
    _realtimeChannel = SupabaseService.instance.subscribeToApprovals(_loadData);
  }

  Future<void> _loadData() async {
    if (!mounted) return;
    setState(() => _isLoading = true);
    try {
      final data = await SupabaseService.instance.getAllApprovals();
      if (mounted) {
        setState(() {
          _allApprovals = data;
          _isLoading = false;
          // Clear selections if items no longer pending
          _selectedIds.removeWhere(
            (id) => !data.any(
              (m) =>
                  m['id']?.toString() == id &&
                  m['approval_status'] == 'pending',
            ),
          );
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _toggleBulkMode() {
    setState(() {
      _bulkMode = !_bulkMode;
      if (!_bulkMode) _selectedIds.clear();
    });
  }

  void _toggleSelectAll() {
    setState(() {
      if (_selectedIds.length == _pendingList.length) {
        _selectedIds.clear();
      } else {
        _selectedIds.clear();
        for (final item in _pendingList) {
          final id = item['id']?.toString() ?? '';
          if (id.isNotEmpty) _selectedIds.add(id);
        }
      }
    });
  }

  void _toggleSelect(String id) {
    setState(() {
      if (_selectedIds.contains(id)) {
        _selectedIds.remove(id);
      } else {
        _selectedIds.add(id);
      }
    });
  }

  Future<void> _bulkApprove() async {
    if (_selectedIds.isEmpty) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: AppTheme.success.withAlpha(20),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(
                Icons.check_circle_rounded,
                color: AppTheme.success,
                size: 22,
              ),
            ),
            const SizedBox(width: 10),
            const Text('Confirm Bulk Approval'),
          ],
        ),
        content: Text(
          'You are about to approve ${_selectedIds.length} report${_selectedIds.length > 1 ? 's' : ''}.\n\nThis action will update the Team Report and Cumulative Report immediately.\n\nProceed?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.success,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: Text('Approve ${_selectedIds.length}'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() => _isLoading = true);
    final result = await SupabaseService.instance.bulkApproveReports(
      approvalIds: _selectedIds.toList(),
      remark: 'Bulk approved by Branch Manager',
    );

    if (!mounted) return;
    setState(() {
      _bulkMode = false;
      _selectedIds.clear();
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(
              result['success'] == true
                  ? Icons.check_circle_rounded
                  : Icons.error_rounded,
              color: Colors.white,
              size: 18,
            ),
            const SizedBox(width: 8),
            Text(
              result['success'] == true
                  ? '${result['approved']} report${(result['approved'] as int) > 1 ? 's' : ''} approved successfully'
                  : 'Bulk approval failed. Please try again.',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ],
        ),
        backgroundColor: result['success'] == true
            ? AppTheme.success
            : AppTheme.error,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );

    await _loadData();
  }

  void _openDetailSheet(Map<String, dynamic> submission) {
    final submissionId = submission['id']?.toString() ?? '';
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => ApprovalDetailSheetWidget(
        key: ValueKey('detail_$submissionId'),
        submission: Map<String, dynamic>.from(submission),
        onApprove: (remark, custom) async {
          Navigator.pop(ctx);
          final success = await SupabaseService.instance.approveReport(
            submission['id']?.toString() ?? '',
            remark ?? '',
          );
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Row(
                  children: [
                    Icon(
                      success
                          ? Icons.check_circle_rounded
                          : Icons.error_rounded,
                      color: Colors.white,
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      success
                          ? 'Report approved — ${submission['employee_name'] ?? ''}'
                          : 'Failed to approve report',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
                backgroundColor: success ? AppTheme.success : AppTheme.error,
                behavior: SnackBarBehavior.floating,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            );
            if (success) _loadData();
          }
        },
        onReject: (remark, custom) async {
          Navigator.pop(ctx);
          // remark contains the required rejection reason
          final rejectionReason = remark ?? custom ?? '';
          if (rejectionReason.isEmpty) {
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Rejection reason is required.'),
                  backgroundColor: AppTheme.error,
                ),
              );
            }
            return;
          }
          final success = await SupabaseService.instance.rejectReport(
            submission['id']?.toString() ?? '',
            rejectionReason,
          );
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Row(
                  children: [
                    Icon(
                      success ? Icons.cancel_rounded : Icons.error_rounded,
                      color: Colors.white,
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      success
                          ? 'Report rejected — ${submission['employee_name'] ?? ''}'
                          : 'Failed to reject report',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
                backgroundColor: success ? AppTheme.error : AppTheme.warning,
                behavior: SnackBarBehavior.floating,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            );
            if (success) _loadData();
          }
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: AppTheme.backgroundLight,
      body: SafeArea(
        child: NestedScrollView(
          headerSliverBuilder: (context, innerBoxIsScrolled) => [
            SliverAppBar(
              backgroundColor: AppTheme.primary,
              elevation: 0,
              scrolledUnderElevation: 2,
              shadowColor: AppTheme.cardShadowColor,
              pinned: true,
              leading: Navigator.of(context).canPop()
                  ? IconButton(
                      onPressed: () => Navigator.of(context).maybePop(),
                      icon: const Icon(
                        Icons.arrow_back_rounded,
                        color: Colors.white,
                      ),
                      tooltip: 'Back',
                    )
                  : null,
              title: Text(
                'Approval Dashboard',
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
              actions: [
                // Bulk mode toggle — manager/director only, only on pending tab
                if (_isManagerOrDirector && _tabController.index == 0)
                  TextButton.icon(
                    onPressed: _toggleBulkMode,
                    icon: Icon(
                      _bulkMode ? Icons.close_rounded : Icons.checklist_rounded,
                      size: 18,
                    ),
                    label: Text(_bulkMode ? 'Cancel' : 'Bulk'),
                    style: TextButton.styleFrom(
                      foregroundColor: _bulkMode
                          ? AppTheme.error
                          : Colors.white,
                    ),
                  ),
                IconButton(
                  onPressed: _loadData,
                  icon: const Icon(Icons.refresh_rounded, color: Colors.white),
                  tooltip: 'Refresh',
                ),
              ],
              bottom: PreferredSize(
                preferredSize: Size.fromHeight(_bulkMode ? 140 : 100),
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      child: ApprovalSummaryBarWidget(
                        total: _allApprovals.length,
                        pending: _pendingList.length,
                        approved: _approvedList.length,
                        rejected: _rejectedList.length,
                      ),
                    ),
                    // Bulk action bar
                    if (_bulkMode && _tabController.index == 0)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 6,
                        ),
                        color: AppTheme.primary.withAlpha(10),
                        child: Row(
                          children: [
                            // Select All checkbox
                            Checkbox(
                              value:
                                  _pendingList.isNotEmpty &&
                                  _selectedIds.length == _pendingList.length,
                              tristate:
                                  _selectedIds.isNotEmpty &&
                                  _selectedIds.length < _pendingList.length,
                              onChanged: (_) => _toggleSelectAll(),
                              activeColor: AppTheme.primary,
                            ),
                            GestureDetector(
                              onTap: _toggleSelectAll,
                              child: Text(
                                'Select All (${_pendingList.length})',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: AppTheme.primary,
                                ),
                              ),
                            ),
                            const Spacer(),
                            if (_selectedIds.isNotEmpty)
                              ElevatedButton.icon(
                                onPressed: _bulkApprove,
                                icon: const Icon(
                                  Icons.check_circle_rounded,
                                  size: 16,
                                ),
                                label: Text('Approve ${_selectedIds.length}'),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppTheme.success,
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 6,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  textStyle: theme.textTheme.labelMedium
                                      ?.copyWith(fontWeight: FontWeight.w700),
                                ),
                              ),
                          ],
                        ),
                      ),
                    TabBar(
                      controller: _tabController,
                      labelColor: AppTheme.primary,
                      unselectedLabelColor: AppTheme.textSecondary,
                      indicatorColor: AppTheme.primary,
                      indicatorWeight: 3,
                      labelStyle: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                      tabs: [
                        Tab(
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Text('Pending'),
                              const SizedBox(width: 6),
                              if (_pendingList.isNotEmpty)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 1,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppTheme.warningContainer,
                                    borderRadius: BorderRadius.circular(100),
                                  ),
                                  child: Text(
                                    '${_pendingList.length}',
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: AppTheme.warning,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const Tab(text: 'Approved'),
                        const Tab(text: 'Rejected'),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
          body: _isLoading
              ? const Center(
                  child: CircularProgressIndicator(color: AppTheme.primary),
                )
              : TabBarView(
                  controller: _tabController,
                  children: [
                    _buildPendingList(),
                    _buildSubmissionList(_approvedList, ReportStatus.approved),
                    _buildSubmissionList(_rejectedList, ReportStatus.rejected),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _buildPendingList() {
    if (_pendingList.isEmpty) {
      return EmptyStateWidget(
        icon: Icons.pending_actions_rounded,
        title: 'No Pending Reports',
        description:
            'All reports have been reviewed. Check back after staff submit their daily reports.',
      );
    }

    return RefreshIndicator(
      onRefresh: _loadData,
      color: AppTheme.primary,
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: _pendingList.length,
        itemBuilder: (context, index) {
          final item = _pendingList[index];
          final id = item['id']?.toString() ?? '';
          final isSelected = _selectedIds.contains(id);

          return TweenAnimationBuilder<double>(
            tween: Tween(begin: 0.0, end: 1.0),
            duration: Duration(milliseconds: 300 + index * 60),
            curve: Curves.easeOutCubic,
            builder: (context, value, child) => Opacity(
              opacity: value,
              child: Transform.translate(
                offset: Offset(0, (1 - value) * 16),
                child: child,
              ),
            ),
            child: _bulkMode
                ? GestureDetector(
                    onTap: () => _toggleSelect(id),
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: isSelected
                              ? AppTheme.primary
                              : Colors.transparent,
                          width: 2,
                        ),
                      ),
                      child: Row(
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(left: 8),
                            child: Checkbox(
                              value: isSelected,
                              onChanged: (_) => _toggleSelect(id),
                              activeColor: AppTheme.primary,
                            ),
                          ),
                          Expanded(
                            child: ApprovalCardWidget(
                              submission: item,
                              onTap: () => _toggleSelect(id),
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : ApprovalCardWidget(
                    submission: item,
                    onTap: () => _openDetailSheet(item),
                    onApprove: () async {
                      final success = await SupabaseService.instance
                          .approveReport(id, '');
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Row(
                              children: [
                                Icon(
                                  success
                                      ? Icons.check_circle_rounded
                                      : Icons.error_rounded,
                                  color: Colors.white,
                                  size: 18,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  success
                                      ? 'Report approved — ${item['employee_name'] ?? ''}'
                                      : 'Failed to approve report',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                            backgroundColor: success
                                ? AppTheme.success
                                : AppTheme.error,
                            behavior: SnackBarBehavior.floating,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                        );
                        if (success) _loadData();
                      }
                    },
                    onReject: (reason) async {
                      final success = await SupabaseService.instance
                          .rejectReport(id, reason);
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Row(
                              children: [
                                Icon(
                                  success
                                      ? Icons.cancel_rounded
                                      : Icons.error_rounded,
                                  color: Colors.white,
                                  size: 18,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  success
                                      ? 'Report rejected — ${item['employee_name'] ?? ''}'
                                      : 'Failed to reject report',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                            backgroundColor: success
                                ? AppTheme.error
                                : AppTheme.warning,
                            behavior: SnackBarBehavior.floating,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                        );
                        if (success) _loadData();
                      }
                    },
                  ),
          );
        },
      ),
    );
  }

  Widget _buildSubmissionList(
    List<Map<String, dynamic>> items,
    ReportStatus status,
  ) {
    if (items.isEmpty) {
      return EmptyStateWidget(
        icon: status == ReportStatus.approved
            ? Icons.check_circle_rounded
            : Icons.cancel_rounded,
        title:
            'No ${status.name[0].toUpperCase()}${status.name.substring(1)} Reports',
        description:
            'No reports with ${status.name} status for the current period.',
      );
    }

    return RefreshIndicator(
      onRefresh: _loadData,
      color: AppTheme.primary,
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: items.length,
        itemBuilder: (context, index) {
          return TweenAnimationBuilder<double>(
            tween: Tween(begin: 0.0, end: 1.0),
            duration: Duration(milliseconds: 300 + index * 60),
            curve: Curves.easeOutCubic,
            builder: (context, value, child) => Opacity(
              opacity: value,
              child: Transform.translate(
                offset: Offset(0, (1 - value) * 16),
                child: child,
              ),
            ),
            child: ApprovalCardWidget(
              submission: items[index],
              onTap: () => _openDetailSheet(items[index]),
            ),
          );
        },
      ),
    );
  }
}
