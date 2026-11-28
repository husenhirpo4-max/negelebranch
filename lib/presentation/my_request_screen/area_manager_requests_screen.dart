import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../routes/app_routes.dart';
import '../../services/supabase_service.dart';
import '../../theme/app_theme.dart';

/// Area Manager Request Management Screen.
///
/// REVIEW & RESPOND ONLY — no submit option.
/// Displays ALL requests from ALL employees and ALL Branch Managers
/// within the Area Manager's assigned area (Hawassa & Dilla Area).
///
/// Routing rules enforced here:
/// • Employee requests → visible to Area Manager (and their BM)
/// • Branch Manager requests → visible to Area Manager only
///
/// Branch filter: no branch selected = all branches; branch selected = that branch only.
class AreaManagerRequestsScreen extends StatefulWidget {
  const AreaManagerRequestsScreen({super.key});

  @override
  State<AreaManagerRequestsScreen> createState() =>
      _AreaManagerRequestsScreenState();
}

class _AreaManagerRequestsScreenState extends State<AreaManagerRequestsScreen> {
  bool _isLoading = false;
  List<Map<String, dynamic>> _requests = [];

  // Filters
  String? _filterBranch;
  String? _filterCategory;
  String? _filterStatus;
  String? _filterRequesterRole; // 'Employee' | 'Branch Manager' | null

  static const List<String> _statusOptions = [
    'Submitted',
    'Under Review',
    'Forwarded',
    'Resolved',
    'Rejected',
  ];

  static const List<String> _categoryOptions = [
    'Personal',
    'Special Case',
    'HR',
    'Credit',
    'Audit',
    'Other Operational',
  ];

  static const List<String> _roleOptions = ['Employee', 'Branch Manager'];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    if (!mounted) return;
    setState(() => _isLoading = true);
    try {
      // Fetch all requests from the area (employee + BM)
      final reqs = await SupabaseService.instance.getAreaManagerRequests(
        branch: _filterBranch,
        requestCategory: _filterCategory,
        status: _filterStatus,
      );

      // Apply role filter in memory
      List<Map<String, dynamic>> filtered = reqs;
      if (_filterRequesterRole == 'Employee') {
        filtered = reqs
            .where((r) => r['requester_role']?.toString() == 'staff')
            .toList();
      } else if (_filterRequesterRole == 'Branch Manager') {
        filtered = reqs
            .where((r) => r['requester_role']?.toString() == 'manager')
            .toList();
      }

      if (mounted) setState(() => _requests = filtered);
    } catch (_) {}
    if (mounted) setState(() => _isLoading = false);
  }

  Future<void> _showAreaManagerResponseDialog(String requestId) async {
    final responseCtrl = TextEditingController();
    String selectedStatus = 'Under Review';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: const Text(
            'Respond to Request',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Status:',
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                children: ['Under Review', 'Resolved', 'Rejected']
                    .map(
                      (s) => ChoiceChip(
                        label: Text(s, style: const TextStyle(fontSize: 11)),
                        selected: selectedStatus == s,
                        onSelected: (_) => setS(() => selectedStatus = s),
                        selectedColor: AppTheme.primary,
                        labelStyle: TextStyle(
                          color: selectedStatus == s
                              ? Colors.white
                              : AppTheme.textPrimary,
                        ),
                      ),
                    )
                    .toList(),
              ),
              const SizedBox(height: 12),
              const Text(
                'Response:',
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: responseCtrl,
                maxLines: 4,
                decoration: InputDecoration(
                  hintText: 'Write your response...',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: FilledButton.styleFrom(backgroundColor: AppTheme.primary),
              child: const Text('Save Response'),
            ),
          ],
        ),
      ),
    );
    if (confirmed == true) {
      final err = await SupabaseService.instance.respondToRequest(
        requestId: requestId,
        responseText: responseCtrl.text.trim(),
        newStatus: selectedStatus,
        isAreaManagerResponding: true,
      );
      if (mounted) {
        if (err == null) {
          _loadData();
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: const Text('Response saved successfully.'),
              backgroundColor: AppTheme.success,
              behavior: SnackBarBehavior.floating,
            ),
          );
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(err), backgroundColor: AppTheme.error),
          );
        }
      }
    }
  }

  Future<void> _showRejectDialog(String requestId) async {
    final noteCtrl = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text(
          'Reject Request',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Add a reason for rejection (optional):'),
            const SizedBox(height: 10),
            TextField(
              controller: noteCtrl,
              maxLines: 3,
              decoration: InputDecoration(
                hintText: 'Reason...',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Reject'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await SupabaseService.instance.updateRequestStatus(
        requestId: requestId,
        newStatus: 'Rejected',
        note: noteCtrl.text.trim().isNotEmpty ? noteCtrl.text.trim() : null,
        isAreaManager: true,
      );
      if (mounted) _loadData();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: AppTheme.backgroundLight,
      appBar: AppBar(
        backgroundColor: AppTheme.primary,
        elevation: 0,
        leading: IconButton(
          onPressed: () => context.go(AppRoutes.homeScreen),
          icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'My Request – Review & Respond',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
            Text(
              'Hawassa & Dilla Area${_filterBranch != null ? ' · $_filterBranch' : ' · All Branches'}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: Colors.white.withAlpha(200),
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            onPressed: _loadData,
            icon: const Icon(Icons.refresh_rounded, color: Colors.white),
          ),
        ],
      ),
      body: Column(
        children: [
          _buildFilters(theme),
          Expanded(
            child: _isLoading
                ? const Center(
                    child: CircularProgressIndicator(color: AppTheme.primary),
                  )
                : _requests.isEmpty
                ? _buildEmpty(theme)
                : RefreshIndicator(
                    onRefresh: _loadData,
                    color: AppTheme.primary,
                    child: ListView.separated(
                      padding: const EdgeInsets.all(16),
                      itemCount: _requests.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (ctx, i) =>
                          _buildRequestCard(theme, _requests[i]),
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilters(ThemeData theme) {
    return Container(
      color: AppTheme.surfaceLight,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            _filterChip(
              theme,
              'Branch',
              _filterBranch,
              SupabaseService.instance.allKnownBranches,
              (v) => setState(() {
                _filterBranch = v;
                _loadData();
              }),
            ),
            const SizedBox(width: 8),
            _filterChip(
              theme,
              'Type',
              _filterCategory,
              _categoryOptions,
              (v) => setState(() {
                _filterCategory = v;
                _loadData();
              }),
            ),
            const SizedBox(width: 8),
            _filterChip(
              theme,
              'Status',
              _filterStatus,
              _statusOptions,
              (v) => setState(() {
                _filterStatus = v;
                _loadData();
              }),
            ),
            const SizedBox(width: 8),
            _filterChip(
              theme,
              'Role',
              _filterRequesterRole,
              _roleOptions,
              (v) => setState(() {
                _filterRequesterRole = v;
                _loadData();
              }),
            ),
            if (_filterBranch != null ||
                _filterCategory != null ||
                _filterStatus != null ||
                _filterRequesterRole != null) ...[
              const SizedBox(width: 8),
              GestureDetector(
                onTap: () => setState(() {
                  _filterBranch = null;
                  _filterCategory = null;
                  _filterStatus = null;
                  _filterRequesterRole = null;
                  _loadData();
                }),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.red.shade50,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: Colors.red.shade200),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.clear_rounded,
                        size: 14,
                        color: Colors.red.shade700,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'Clear',
                        style: TextStyle(
                          color: Colors.red.shade700,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _filterChip(
    ThemeData theme,
    String label,
    String? selected,
    List<String> options,
    void Function(String?) onSelected,
  ) {
    final isActive = selected != null;
    return GestureDetector(
      onTap: () async {
        final result = await showModalBottomSheet<String>(
          context: context,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
          ),
          builder: (ctx) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  'Filter by $label',
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                  ),
                ),
              ),
              const Divider(height: 1),
              ListTile(
                leading: Icon(
                  selected == null
                      ? Icons.radio_button_checked
                      : Icons.radio_button_unchecked,
                  color: selected == null ? AppTheme.primary : Colors.grey,
                ),
                title: Text('All ${label}s'),
                onTap: () => Navigator.pop(ctx, ''),
              ),
              ...options.map(
                (o) => ListTile(
                  leading: Icon(
                    selected == o
                        ? Icons.radio_button_checked
                        : Icons.radio_button_unchecked,
                    color: selected == o ? AppTheme.primary : Colors.grey,
                  ),
                  title: Text(o),
                  onTap: () => Navigator.pop(ctx, o),
                ),
              ),
              const SizedBox(height: 16),
            ],
          ),
        );
        if (result != null) {
          onSelected(result.isEmpty ? null : result);
        }
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: isActive ? AppTheme.primary : AppTheme.surfaceLight,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isActive ? AppTheme.primary : Colors.grey.shade300,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              isActive ? '$label: $selected' : label,
              style: TextStyle(
                color: isActive ? Colors.white : AppTheme.textPrimary,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(width: 4),
            Icon(
              Icons.keyboard_arrow_down_rounded,
              size: 16,
              color: isActive ? Colors.white : AppTheme.textSecondary,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmpty(ThemeData theme) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.inbox_rounded, size: 56, color: Colors.grey.shade300),
          const SizedBox(height: 12),
          Text(
            'No requests found',
            style: theme.textTheme.titleMedium?.copyWith(
              color: AppTheme.textSecondary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Requests from your area will appear here.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: AppTheme.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRequestCard(ThemeData theme, Map<String, dynamic> req) {
    final status = req['status']?.toString() ?? 'Submitted';
    final category = req['request_category']?.toString() ?? '';
    final details = req['request_details']?.toString() ?? '';
    final createdAt = req['created_at']?.toString() ?? '';
    final requestId = req['id']?.toString() ?? '';
    final requesterName = req['requester_name']?.toString() ?? '';
    final branch = req['branch']?.toString() ?? '';
    final role = req['requester_role']?.toString() ?? '';

    final managerResponse =
        req['manager_response']?.toString() ??
        req['manager_note']?.toString() ??
        '';
    final managerResponseBy = req['manager_response_by']?.toString() ?? '';
    final managerResponseAt = req['manager_response_at']?.toString() ?? '';
    final areaResponse =
        req['area_manager_response']?.toString() ??
        req['area_manager_note']?.toString() ??
        '';
    final areaResponseBy = req['area_manager_response_by']?.toString() ?? '';
    final areaResponseAt = req['area_manager_response_at']?.toString() ?? '';

    final statusColor = _statusColor(status);
    final dateStr = createdAt.length >= 10
        ? createdAt.substring(0, 10)
        : createdAt;
    final timeStr = createdAt.length >= 19 ? createdAt.substring(11, 16) : '';
    final roleLabel = role == 'manager'
        ? 'Branch Manager'
        : role == 'area_manager'
        ? 'Area Manager'
        : 'Employee';

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.surfaceLight,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: statusColor.withAlpha(80)),
        boxShadow: [
          BoxShadow(
            color: AppTheme.cardShadowColor,
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header row: category + role badge + status
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: AppTheme.primary.withAlpha(20),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  category,
                  style: TextStyle(
                    color: AppTheme.primary,
                    fontWeight: FontWeight.w700,
                    fontSize: 11,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: role == 'manager'
                      ? Colors.purple.withAlpha(20)
                      : Colors.teal.withAlpha(20),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  roleLabel,
                  style: TextStyle(
                    color: role == 'manager' ? Colors.purple : Colors.teal,
                    fontWeight: FontWeight.w600,
                    fontSize: 10,
                  ),
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: statusColor.withAlpha(25),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: statusColor.withAlpha(100)),
                ),
                child: Text(
                  status,
                  style: TextStyle(
                    color: statusColor,
                    fontWeight: FontWeight.w700,
                    fontSize: 11,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          // Requester info: name + branch
          Row(
            children: [
              Icon(
                Icons.person_rounded,
                size: 14,
                color: AppTheme.textSecondary,
              ),
              const SizedBox(width: 4),
              Text(
                requesterName,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: AppTheme.textPrimary,
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                Icons.business_rounded,
                size: 14,
                color: AppTheme.textSecondary,
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  branch,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppTheme.textSecondary,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          // Full request details
          Text(
            details,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: AppTheme.textPrimary,
            ),
          ),
          // Branch Manager response (preserved, never overwritten)
          if (managerResponse.isNotEmpty) ...[
            const SizedBox(height: 8),
            _buildResponseBlock(
              theme,
              label: 'Branch Manager Response',
              response: managerResponse,
              responderName: managerResponseBy,
              respondedAt: managerResponseAt,
              color: Colors.blue,
            ),
          ],
          // Area Manager response
          if (areaResponse.isNotEmpty) ...[
            const SizedBox(height: 6),
            _buildResponseBlock(
              theme,
              label: 'Area Manager Response',
              response: areaResponse,
              responderName: areaResponseBy,
              respondedAt: areaResponseAt,
              color: Colors.purple,
            ),
          ],
          const SizedBox(height: 8),
          Row(
            children: [
              Icon(
                Icons.access_time_rounded,
                size: 13,
                color: AppTheme.textSecondary,
              ),
              const SizedBox(width: 4),
              Text(
                '$dateStr${timeStr.isNotEmpty ? ' $timeStr' : ''}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppTheme.textSecondary,
                ),
              ),
            ],
          ),
          // Action buttons — Area Manager can respond/resolve/reject any request
          if (requestId.isNotEmpty) ...[
            const SizedBox(height: 10),
            const Divider(height: 1),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: _actionButton(
                    theme,
                    'Respond',
                    Icons.reply_rounded,
                    AppTheme.primary,
                    () => _showAreaManagerResponseDialog(requestId),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: _actionButton(
                    theme,
                    'Resolved',
                    Icons.check_circle_rounded,
                    Colors.green,
                    () async {
                      await SupabaseService.instance.updateRequestStatus(
                        requestId: requestId,
                        newStatus: 'Resolved',
                        isAreaManager: true,
                      );
                      if (mounted) _loadData();
                    },
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: _actionButton(
                    theme,
                    'Rejected',
                    Icons.cancel_rounded,
                    Colors.red,
                    () => _showRejectDialog(requestId),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildResponseBlock(
    ThemeData theme, {
    required String label,
    required String response,
    required String responderName,
    required String respondedAt,
    required Color color,
  }) {
    final dateStr = respondedAt.length >= 10
        ? respondedAt.substring(0, 10)
        : respondedAt;
    final timeStr = respondedAt.length >= 19
        ? respondedAt.substring(11, 16)
        : '';
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: color.withAlpha(15),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withAlpha(60)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.comment_rounded, size: 13, color: color),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  color: color,
                  fontWeight: FontWeight.w700,
                  fontSize: 11,
                ),
              ),
              if (responderName.isNotEmpty) ...[
                const SizedBox(width: 6),
                Text(
                  '• $responderName',
                  style: TextStyle(color: color.withAlpha(180), fontSize: 10),
                ),
              ],
              if (dateStr.isNotEmpty) ...[
                const Spacer(),
                Text(
                  '$dateStr${timeStr.isNotEmpty ? ' $timeStr' : ''}',
                  style: TextStyle(color: color.withAlpha(150), fontSize: 10),
                ),
              ],
            ],
          ),
          const SizedBox(height: 5),
          Text(
            response,
            style: TextStyle(color: color.withAlpha(220), fontSize: 12),
          ),
        ],
      ),
    );
  }

  Widget _actionButton(
    ThemeData theme,
    String label,
    IconData icon,
    Color color,
    VoidCallback onTap,
  ) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 7),
        decoration: BoxDecoration(
          color: color.withAlpha(20),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: color.withAlpha(80)),
        ),
        child: Column(
          children: [
            Icon(icon, color: color, size: 16),
            const SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(
                color: color,
                fontSize: 9,
                fontWeight: FontWeight.w700,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'Submitted':
        return Colors.blue;
      case 'Under Review':
        return Colors.orange;
      case 'Forwarded':
        return Colors.purple;
      case 'Resolved':
        return Colors.green;
      case 'Rejected':
        return Colors.red;
      default:
        return Colors.grey;
    }
  }
}
