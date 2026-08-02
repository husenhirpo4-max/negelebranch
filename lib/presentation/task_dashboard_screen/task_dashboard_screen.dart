import 'package:flutter/material.dart';

import '../../services/supabase_service.dart';
import '../../theme/app_theme.dart';

class TaskDashboardScreen extends StatefulWidget {
  const TaskDashboardScreen({super.key});

  @override
  State<TaskDashboardScreen> createState() => _TaskDashboardScreenState();
}

class _TaskDashboardScreenState extends State<TaskDashboardScreen> {
  List<Map<String, dynamic>> _tasks = [];
  bool _isLoading = false;
  dynamic _realtimeChannel;

  // Analytics data
  List<Map<String, dynamic>> _submissionTrend = [];
  Map<String, dynamic> _slaSummary = {};
  Map<String, dynamic> _taskCompletionStats = {};
  bool _isLoadingAnalytics = false;

  // Filters
  String? _filterEmployee;
  String? _filterTaskType;
  String? _filterStatus;

  List<StaffUser> _staffList = [];

  static const List<String> _taskTypes = [
    'Agent Activation',
    'POS Activation',
    'School Activation',
    'Other Bank Exchange Searching',
    'Ekub',
    'Cash Collecting',
    'Other Operations',
  ];

  static const List<String> _statuses = [
    'Pending',
    'In Progress',
    'Completed',
    'Expired',
  ];

  @override
  void initState() {
    super.initState();
    _loadData();
    _subscribeRealtime();
  }

  @override
  void dispose() {
    _realtimeChannel?.unsubscribe();
    super.dispose();
  }

  void _subscribeRealtime() {
    _realtimeChannel = SupabaseService.instance.subscribeToAllChanges(
      _loadData,
    );
  }

  Future<void> _loadData() async {
    if (!mounted) return;
    setState(() => _isLoading = true);
    try {
      final tasks = await SupabaseService.instance.getAllTasksForManager();
      final staff = await SupabaseService.instance.getActiveStaffList();
      if (mounted) {
        setState(() {
          _tasks = tasks;
          _staffList = staff;
        });
      }
    } catch (_) {}
    if (mounted) setState(() => _isLoading = false);
    _loadAnalytics();
  }

  Future<void> _loadAnalytics() async {
    if (!mounted) return;
    setState(() => _isLoadingAnalytics = true);
    try {
      final trend = await SupabaseService.instance.getKpiSubmissionTrend(
        days: 7,
      );
      final sla = await SupabaseService.instance.getApprovalSlaSummary();
      final taskStats = await SupabaseService.instance.getTaskCompletionStats();
      if (mounted) {
        setState(() {
          _submissionTrend = trend;
          _slaSummary = sla;
          _taskCompletionStats = taskStats;
        });
      }
    } catch (_) {}
    if (mounted) setState(() => _isLoadingAnalytics = false);
  }

  List<Map<String, dynamic>> get _filteredTasks {
    return _tasks.where((t) {
      if (_filterStatus != null &&
          _filterStatus!.isNotEmpty &&
          t['status'] != _filterStatus) {
        return false;
      }
      if (_filterTaskType != null &&
          _filterTaskType!.isNotEmpty &&
          t['task_type'] != _filterTaskType) {
        return false;
      }
      if (_filterEmployee != null && _filterEmployee!.isNotEmpty) {
        final assignments = (t['assignments'] as List<dynamic>? ?? [])
            .cast<Map<String, dynamic>>();
        final hasEmployee = assignments.any(
          (a) =>
              (a['employee_username']?.toString() ?? '').toUpperCase() ==
              _filterEmployee!.toUpperCase(),
        );
        if (!hasEmployee) return false;
      }
      return true;
    }).toList();
  }

  int get _totalCount => _tasks.length;
  int get _pendingCount => _tasks.where((t) => t['status'] == 'Pending').length;
  int get _inProgressCount =>
      _tasks.where((t) => t['status'] == 'In Progress').length;
  int get _completedCount =>
      _tasks.where((t) => t['status'] == 'Completed').length;
  int get _overdueCount => _tasks.where((t) => t['status'] == 'Expired').length;

  Color _statusColor(String status) {
    switch (status) {
      case 'Completed':
        return AppTheme.success;
      case 'In Progress':
        return AppTheme.primary;
      case 'Expired':
        return Colors.red;
      default:
        return Colors.orange;
    }
  }

  Color _priorityColor(String priority) {
    switch (priority) {
      case 'Urgent':
        return Colors.red;
      case 'Important':
        return Colors.orange;
      default:
        return AppTheme.success;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final filtered = _filteredTasks;

    return Scaffold(
      backgroundColor: AppTheme.backgroundLight,
      appBar: AppBar(
        backgroundColor: const Color(0xFF0A1628),
        elevation: 0,
        scrolledUnderElevation: 2,
        shadowColor: AppTheme.cardShadowColor,
        iconTheme: const IconThemeData(color: Color(0xFFFF8C00)),
        title: Text(
          'Task Dashboard',
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w700,
            color: Colors.white,
          ),
        ),
        actions: [
          IconButton(
            onPressed: _showFilterSheet,
            icon: Icon(
              Icons.filter_list_rounded,
              color:
                  (_filterEmployee != null ||
                      _filterTaskType != null ||
                      _filterStatus != null)
                  ? AppTheme.primary
                  : AppTheme.textPrimary,
            ),
            tooltip: 'Filter',
          ),
          IconButton(
            onPressed: _loadData,
            icon: const Icon(
              Icons.refresh_rounded,
              color: AppTheme.textPrimary,
            ),
          ),
        ],
      ),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(color: AppTheme.primary),
            )
          : RefreshIndicator(
              onRefresh: _loadData,
              color: AppTheme.primary,
              child: CustomScrollView(
                slivers: [
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // ── Task Summary Cards ──
                          Row(
                            children: [
                              Expanded(
                                child: _statCard(
                                  theme,
                                  'Total',
                                  _totalCount,
                                  Icons.assignment_rounded,
                                  AppTheme.primary,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: _statCard(
                                  theme,
                                  'Pending',
                                  _pendingCount,
                                  Icons.pending_actions_rounded,
                                  Colors.orange,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: _statCard(
                                  theme,
                                  'In Progress',
                                  _inProgressCount,
                                  Icons.autorenew_rounded,
                                  AppTheme.primary,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: _statCard(
                                  theme,
                                  'Completed',
                                  _completedCount,
                                  Icons.check_circle_rounded,
                                  AppTheme.success,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          _statCard(
                            theme,
                            'Overdue / Expired',
                            _overdueCount,
                            Icons.warning_amber_rounded,
                            Colors.red,
                            wide: true,
                          ),
                          const SizedBox(height: 20),

                          // ── Live Analytics Section ──
                          Text(
                            'Live Analytics',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: AppTheme.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 12),

                          // KPI Submission Trend
                          _analyticsCard(
                            theme,
                            'KPI Submission Rate (7 Days)',
                            Icons.trending_up_rounded,
                            AppTheme.primary,
                            _isLoadingAnalytics
                                ? const Center(
                                    child: Padding(
                                      padding: EdgeInsets.all(20),
                                      child: CircularProgressIndicator(
                                        color: AppTheme.primary,
                                      ),
                                    ),
                                  )
                                : _buildSubmissionTrendChart(theme),
                          ),
                          const SizedBox(height: 12),

                          // Approval SLA + Task Completion Row
                          Row(
                            children: [
                              Expanded(
                                child: _analyticsCard(
                                  theme,
                                  'Approval SLA',
                                  Icons.timer_rounded,
                                  Colors.teal,
                                  _isLoadingAnalytics
                                      ? const Center(
                                          child: Padding(
                                            padding: EdgeInsets.all(16),
                                            child: CircularProgressIndicator(
                                              color: Colors.teal,
                                            ),
                                          ),
                                        )
                                      : _buildSlaWidget(theme),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: _analyticsCard(
                                  theme,
                                  'Task Completion',
                                  Icons.task_alt_rounded,
                                  Colors.deepPurple,
                                  _isLoadingAnalytics
                                      ? const Center(
                                          child: Padding(
                                            padding: EdgeInsets.all(16),
                                            child: CircularProgressIndicator(
                                              color: Colors.deepPurple,
                                            ),
                                          ),
                                        )
                                      : _buildTaskCompletionWidget(theme),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 20),

                          // Active filters indicator
                          if (_filterEmployee != null ||
                              _filterTaskType != null ||
                              _filterStatus != null) ...[
                            Row(
                              children: [
                                const Icon(
                                  Icons.filter_list_rounded,
                                  size: 16,
                                  color: AppTheme.primary,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  'Filters active — ${filtered.length} results',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: AppTheme.primary,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const Spacer(),
                                GestureDetector(
                                  onTap: () => setState(() {
                                    _filterEmployee = null;
                                    _filterTaskType = null;
                                    _filterStatus = null;
                                  }),
                                  child: Text(
                                    'Clear',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: Colors.red,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                          ],

                          Text(
                            'All Tasks (${filtered.length})',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: AppTheme.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 10),
                        ],
                      ),
                    ),
                  ),
                  if (filtered.isEmpty)
                    SliverToBoxAdapter(
                      child: Center(
                        child: Padding(
                          padding: const EdgeInsets.all(40),
                          child: Column(
                            children: [
                              Icon(
                                Icons.task_alt_rounded,
                                size: 64,
                                color: AppTheme.textSecondary.withAlpha(100),
                              ),
                              const SizedBox(height: 12),
                              Text(
                                'No tasks found',
                                style: theme.textTheme.titleMedium?.copyWith(
                                  color: AppTheme.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    )
                  else
                    SliverList(
                      delegate: SliverChildBuilderDelegate((context, index) {
                        final task = filtered[index];
                        return Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                          child: _buildTaskCard(theme, task),
                        );
                      }, childCount: filtered.length),
                    ),
                ],
              ),
            ),
    );
  }

  Widget _analyticsCard(
    ThemeData theme,
    String title,
    IconData icon,
    Color color,
    Widget child,
  ) {
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.surfaceLight,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withAlpha(60)),
        boxShadow: [
          BoxShadow(
            color: AppTheme.cardShadowColor,
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: color.withAlpha(20),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(14),
              ),
            ),
            child: Row(
              children: [
                Icon(icon, color: color, size: 16),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    title,
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: color,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(padding: const EdgeInsets.all(12), child: child),
        ],
      ),
    );
  }

  Widget _buildSubmissionTrendChart(ThemeData theme) {
    if (_submissionTrend.isEmpty) {
      return Text(
        'No data',
        style: theme.textTheme.bodySmall?.copyWith(
          color: AppTheme.textSecondary,
        ),
      );
    }
    final maxRate = _submissionTrend
        .map((d) => (d['rate'] as num).toDouble())
        .fold(0.0, (a, b) => a > b ? a : b);
    final displayMax = maxRate > 0 ? maxRate : 100.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: _submissionTrend.map((d) {
            final rate = (d['rate'] as num).toDouble();
            final barHeight = displayMax > 0
                ? (rate / displayMax * 60).clamp(4.0, 60.0)
                : 4.0;
            final isToday = d == _submissionTrend.last;
            return Column(
              children: [
                Text(
                  '${rate.toInt()}%',
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: 9,
                    fontWeight: FontWeight.w700,
                    color: isToday ? AppTheme.primary : AppTheme.textSecondary,
                  ),
                ),
                const SizedBox(height: 4),
                Container(
                  width: 22,
                  height: barHeight,
                  decoration: BoxDecoration(
                    color: isToday
                        ? AppTheme.primary
                        : AppTheme.primary.withAlpha(100),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  d['day_label']?.toString() ?? '',
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: 9,
                    color: isToday ? AppTheme.primary : AppTheme.textSecondary,
                    fontWeight: isToday ? FontWeight.w700 : FontWeight.normal,
                  ),
                ),
              ],
            );
          }).toList(),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Icon(Icons.people_rounded, size: 12, color: AppTheme.textSecondary),
            const SizedBox(width: 4),
            Text(
              'Today: ${_submissionTrend.isNotEmpty ? _submissionTrend.last['submission_count'] : 0} / 16 submitted',
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppTheme.textSecondary,
                fontSize: 11,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildSlaWidget(ThemeData theme) {
    final avgHours = (_slaSummary['avg_hours'] as num?)?.toDouble() ?? 0.0;
    final approved = _slaSummary['approved'] as int? ?? 0;
    final rejected = _slaSummary['rejected'] as int? ?? 0;
    final total = _slaSummary['total'] as int? ?? 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${avgHours.toStringAsFixed(1)}h',
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w800,
            color: Colors.teal,
          ),
        ),
        Text(
          'Avg. approval time',
          style: theme.textTheme.bodySmall?.copyWith(
            color: AppTheme.textSecondary,
            fontSize: 10,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            _miniStat(theme, '$approved', 'Approved', AppTheme.success),
            const SizedBox(width: 8),
            _miniStat(theme, '$rejected', 'Rejected', Colors.red),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          '$total total processed',
          style: theme.textTheme.bodySmall?.copyWith(
            color: AppTheme.textSecondary,
            fontSize: 10,
          ),
        ),
      ],
    );
  }

  Widget _buildTaskCompletionWidget(ThemeData theme) {
    final avgHours =
        (_taskCompletionStats['avg_hours'] as num?)?.toDouble() ?? 0.0;
    final completed = _taskCompletionStats['completed'] as int? ?? 0;
    final totalTasks = _taskCompletionStats['total_tasks'] as int? ?? 0;
    final rate = totalTasks > 0 ? (completed / totalTasks * 100).round() : 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${avgHours.toStringAsFixed(1)}h',
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w800,
            color: Colors.deepPurple,
          ),
        ),
        Text(
          'Avg. completion time',
          style: theme.textTheme.bodySmall?.copyWith(
            color: AppTheme.textSecondary,
            fontSize: 10,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            _miniStat(theme, '$completed', 'Done', AppTheme.success),
            const SizedBox(width: 8),
            _miniStat(theme, '$rate%', 'Rate', Colors.deepPurple),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          '$totalTasks total tasks',
          style: theme.textTheme.bodySmall?.copyWith(
            color: AppTheme.textSecondary,
            fontSize: 10,
          ),
        ),
      ],
    );
  }

  Widget _miniStat(ThemeData theme, String value, String label, Color color) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          value,
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w800,
            color: color,
          ),
        ),
        Text(
          label,
          style: theme.textTheme.bodySmall?.copyWith(
            color: AppTheme.textSecondary,
            fontSize: 9,
          ),
        ),
      ],
    );
  }

  Widget _statCard(
    ThemeData theme,
    String label,
    int count,
    IconData icon,
    Color color, {
    bool wide = false,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withAlpha(20),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withAlpha(60)),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 28),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '$count',
                style: theme.textTheme.titleLarge?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(
                label,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppTheme.textSecondary,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTaskCard(ThemeData theme, Map<String, dynamic> task) {
    final priority = task['priority']?.toString() ?? 'Normal';
    final status = task['status']?.toString() ?? 'Pending';
    final taskType = task['task_type']?.toString() ?? '';
    final ekubName = task['ekub_name']?.toString();
    final assignments = (task['assignments'] as List<dynamic>? ?? [])
        .cast<Map<String, dynamic>>();

    return Container(
      decoration: BoxDecoration(
        color: AppTheme.surfaceLight,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _statusColor(status).withAlpha(60)),
        boxShadow: [
          BoxShadow(
            color: AppTheme.cardShadowColor,
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    task['title']?.toString() ?? '',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: AppTheme.textPrimary,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 8),
                _chip(priority, _priorityColor(priority)),
                const SizedBox(width: 6),
                _chip(status, _statusColor(status)),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Icon(
                  Icons.category_outlined,
                  size: 13,
                  color: AppTheme.textSecondary,
                ),
                const SizedBox(width: 4),
                Text(
                  taskType,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppTheme.textSecondary,
                  ),
                ),
                if (ekubName != null && ekubName.isNotEmpty) ...[
                  const SizedBox(width: 6),
                  Icon(
                    Icons.savings_outlined,
                    size: 13,
                    color: AppTheme.primary,
                  ),
                  const SizedBox(width: 3),
                  Expanded(
                    child: Text(
                      ekubName,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppTheme.primary,
                        fontWeight: FontWeight.w600,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 6),
            if (assignments.isNotEmpty) ...[
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: assignments.take(4).map((a) {
                  final empStatus = a['status']?.toString() ?? 'Pending';
                  return Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: _statusColor(empStatus).withAlpha(20),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: _statusColor(empStatus).withAlpha(60),
                      ),
                    ),
                    child: Text(
                      '${a['employee_name']?.toString() ?? ''} · $empStatus',
                      style: TextStyle(
                        color: _statusColor(empStatus),
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  );
                }).toList(),
              ),
              if (assignments.length > 4)
                Text(
                  '+${assignments.length - 4} more',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppTheme.textSecondary,
                  ),
                ),
            ],
            const SizedBox(height: 6),
            Row(
              children: [
                Icon(
                  Icons.alarm_rounded,
                  size: 13,
                  color: AppTheme.textSecondary,
                ),
                const SizedBox(width: 4),
                Text(
                  'Due: ${_fmtDt(task['due_datetime']?.toString())}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppTheme.textSecondary,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _chip(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withAlpha(30),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withAlpha(80)),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 10,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  String _fmtDt(String? dtStr) {
    if (dtStr == null || dtStr.isEmpty) return '-';
    try {
      final dt = DateTime.parse(dtStr).toLocal();
      const months = [
        'Jan',
        'Feb',
        'Mar',
        'Apr',
        'May',
        'Jun',
        'Jul',
        'Aug',
        'Sep',
        'Oct',
        'Nov',
        'Dec',
      ];
      return '${dt.day} ${months[dt.month - 1]} ${dt.year}';
    } catch (_) {
      return dtStr;
    }
  }

  void _showFilterSheet() {
    String? tempEmployee = _filterEmployee;
    String? tempType = _filterTaskType;
    String? tempStatus = _filterStatus;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) {
        final theme = Theme.of(context);
        return StatefulBuilder(
          builder: (ctx, setModalState) => Container(
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
            ),
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      'Filter Tasks',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const Spacer(),
                    TextButton(
                      onPressed: () => setModalState(() {
                        tempEmployee = null;
                        tempType = null;
                        tempStatus = null;
                      }),
                      child: const Text('Clear All'),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  'Employee',
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 6),
                DropdownButtonFormField<String>(
                  initialValue: tempEmployee,
                  decoration: InputDecoration(
                    hintText: 'All employees',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                  ),
                  items: [
                    const DropdownMenuItem<String>(
                      value: null,
                      child: Text('All employees'),
                    ),
                    ..._staffList.map(
                      (s) => DropdownMenuItem<String>(
                        value: s.username,
                        child: Text(s.fullName),
                      ),
                    ),
                  ],
                  onChanged: (v) => setModalState(() => tempEmployee = v),
                ),
                const SizedBox(height: 12),
                Text(
                  'Task Type',
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 6),
                DropdownButtonFormField<String>(
                  initialValue: tempType,
                  decoration: InputDecoration(
                    hintText: 'All types',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                  ),
                  items: [
                    const DropdownMenuItem<String>(
                      value: null,
                      child: Text('All types'),
                    ),
                    ..._taskTypes.map(
                      (t) => DropdownMenuItem<String>(value: t, child: Text(t)),
                    ),
                  ],
                  onChanged: (v) => setModalState(() => tempType = v),
                ),
                const SizedBox(height: 12),
                Text(
                  'Status',
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 6),
                DropdownButtonFormField<String>(
                  initialValue: tempStatus,
                  decoration: InputDecoration(
                    hintText: 'All statuses',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                  ),
                  items: [
                    const DropdownMenuItem<String>(
                      value: null,
                      child: Text('All statuses'),
                    ),
                    ..._statuses.map(
                      (s) => DropdownMenuItem<String>(value: s, child: Text(s)),
                    ),
                  ],
                  onChanged: (v) => setModalState(() => tempStatus = v),
                ),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () {
                      setState(() {
                        _filterEmployee = tempEmployee;
                        _filterTaskType = tempType;
                        _filterStatus = tempStatus;
                      });
                      Navigator.pop(context);
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text(
                      'Apply Filters',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),
        );
      },
    );
  }
}
