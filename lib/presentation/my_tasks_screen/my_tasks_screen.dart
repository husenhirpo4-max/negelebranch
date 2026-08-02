import 'package:flutter/material.dart';

import '../../services/supabase_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/watermark_background.dart';

class MyTasksScreen extends StatefulWidget {
  const MyTasksScreen({super.key});

  @override
  State<MyTasksScreen> createState() => _MyTasksScreenState();
}

class _MyTasksScreenState extends State<MyTasksScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  List<Map<String, dynamic>> _assignments = [];
  bool _isLoading = false;
  dynamic _realtimeChannel;

  String? get _myUsername => SupabaseService.instance.currentUser?.username;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _loadData();
    _subscribeRealtime();
  }

  @override
  void dispose() {
    _tabController.dispose();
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
      final data = await SupabaseService.instance.getMyTaskAssignments(
        _myUsername ?? '',
      );
      if (mounted) setState(() => _assignments = data);
    } catch (_) {}
    if (mounted) setState(() => _isLoading = false);
  }

  List<Map<String, dynamic>> get _activeTasks => _assignments
      .where((a) => a['status'] == 'Pending' || a['status'] == 'In Progress')
      .toList();

  List<Map<String, dynamic>> get _doneTasks => _assignments
      .where(
        (a) =>
            a['status'] == 'Completed' ||
            a['status'] == 'Expired' ||
            a['status'] == 'Unable to Complete',
      )
      .toList();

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

  Color _statusColor(String status) {
    switch (status) {
      case 'Completed':
        return AppTheme.success;
      case 'In Progress':
        return AppTheme.primary;
      case 'Expired':
        return Colors.red;
      case 'Unable to Complete':
        return Colors.red;
      default:
        return Colors.orange;
    }
  }

  String _deadlineCountdown(String? dueDtStr) {
    if (dueDtStr == null || dueDtStr.isEmpty) return '';
    try {
      final due = DateTime.parse(dueDtStr).toLocal();
      final now = DateTime.now();
      final diff = due.difference(now);
      if (diff.isNegative) return 'Overdue';
      if (diff.inDays > 0) return '${diff.inDays}d ${diff.inHours % 24}h left';
      if (diff.inHours > 0) {
        return '${diff.inHours}h ${diff.inMinutes % 60}m left';
      }
      return '${diff.inMinutes}m left';
    } catch (_) {
      return '';
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: AppTheme.backgroundLight,
      body: WatermarkBackground(
        child: SafeArea(
          child: Column(
            children: [
              Container(
                color: AppTheme.surfaceLight,
                padding: const EdgeInsets.fromLTRB(16, 12, 8, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(right: 10),
                          child: Image.asset(
                            'assets/images/awash_logo-1784852610292.png',
                            height: 36,
                            semanticLabel: 'Awash Bank official logo',
                          ),
                        ),
                        Expanded(
                          child: Text(
                            'My Assigned Tasks',
                            style: theme.textTheme.headlineSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: AppTheme.textPrimary,
                            ),
                          ),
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
                    const SizedBox(height: 8),
                    TabBar(
                      controller: _tabController,
                      labelColor: AppTheme.primary,
                      unselectedLabelColor: AppTheme.textSecondary,
                      indicatorColor: AppTheme.primary,
                      tabs: [
                        Tab(text: 'Active (${_activeTasks.length})'),
                        Tab(text: 'Done (${_doneTasks.length})'),
                      ],
                    ),
                  ],
                ),
              ),
              Expanded(
                child: _isLoading
                    ? const Center(
                        child: CircularProgressIndicator(
                          color: AppTheme.primary,
                        ),
                      )
                    : TabBarView(
                        controller: _tabController,
                        children: [
                          _buildList(theme, _activeTasks),
                          _buildList(theme, _doneTasks),
                        ],
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildList(ThemeData theme, List<Map<String, dynamic>> items) {
    if (items.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.task_alt_rounded,
              size: 64,
              color: AppTheme.textSecondary.withAlpha(100),
            ),
            const SizedBox(height: 12),
            Text(
              'No tasks here',
              style: theme.textTheme.titleMedium?.copyWith(
                color: AppTheme.textSecondary,
              ),
            ),
          ],
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _loadData,
      color: AppTheme.primary,
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: items.length,
        itemBuilder: (context, index) =>
            _buildAssignmentCard(theme, items[index]),
      ),
    );
  }

  Widget _buildAssignmentCard(
    ThemeData theme,
    Map<String, dynamic> assignment,
  ) {
    final task = assignment['task'] as Map<String, dynamic>? ?? {};
    final priority = task['priority']?.toString() ?? 'Normal';
    final status = assignment['status']?.toString() ?? 'Pending';
    final taskType = task['task_type']?.toString() ?? '';
    final ekubName = task['ekub_name']?.toString();
    final isEkub = taskType == 'Ekub';
    final dueDtStr = task['due_datetime']?.toString();
    final countdown = _deadlineCountdown(dueDtStr);
    final isOverdue = countdown == 'Overdue';

    return GestureDetector(
      onTap: () => _showTaskDetail(context, assignment),
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(
          color: AppTheme.surfaceLight,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isOverdue
                ? Colors.red.withAlpha(100)
                : _priorityColor(priority).withAlpha(60),
          ),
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
                      task['title']?.toString() ?? 'Task',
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
                  if (isEkub && ekubName != null && ekubName.isNotEmpty) ...[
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
              Row(
                children: [
                  Icon(
                    Icons.timer_outlined,
                    size: 13,
                    color: isOverdue ? Colors.red : AppTheme.textSecondary,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    countdown.isNotEmpty ? countdown : 'No deadline',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: isOverdue ? Colors.red : AppTheme.textSecondary,
                      fontWeight: isOverdue
                          ? FontWeight.w700
                          : FontWeight.normal,
                    ),
                  ),
                  const Spacer(),
                  _chip(status, _statusColor(status)),
                ],
              ),
            ],
          ),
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

  void _showTaskDetail(BuildContext context, Map<String, dynamic> assignment) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) =>
          _TaskDetailSheet(assignment: assignment, onUpdated: _loadData),
    );
  }
}

// ─── TASK DETAIL SHEET FOR EMPLOYEE ─────────────────────────────────────────

class _TaskDetailSheet extends StatefulWidget {
  final Map<String, dynamic> assignment;
  final VoidCallback onUpdated;

  const _TaskDetailSheet({required this.assignment, required this.onUpdated});

  @override
  State<_TaskDetailSheet> createState() => _TaskDetailSheetState();
}

class _TaskDetailSheetState extends State<_TaskDetailSheet> {
  String _completionStatus = 'In Progress';
  final _noteCtrl = TextEditingController();
  bool _isSaving = false;

  static const List<String> _statuses = [
    'Pending',
    'In Progress',
    'Completed',
    'Unable to Complete',
  ];

  @override
  void initState() {
    super.initState();
    _completionStatus =
        widget.assignment['status']?.toString() ?? 'In Progress';
  }

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  String _fmtDt(String? dtStr) {
    if (dtStr == null || dtStr.isEmpty) return '-';
    try {
      final dt = DateTime.parse(dtStr).toLocal();
      final months = [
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
      final h = dt.hour > 12 ? dt.hour - 12 : (dt.hour == 0 ? 12 : dt.hour);
      final ampm = dt.hour >= 12 ? 'PM' : 'AM';
      final m = dt.minute.toString().padLeft(2, '0');
      return '${dt.day} ${months[dt.month - 1]} ${dt.year}, $h:$m $ampm';
    } catch (_) {
      return dtStr;
    }
  }

  Future<void> _submitResponse() async {
    setState(() => _isSaving = true);
    try {
      final success = await SupabaseService.instance.submitTaskResponse(
        assignmentId: widget.assignment['id']?.toString() ?? '',
        taskId: widget.assignment['task_id']?.toString() ?? '',
        employeeUsername: SupabaseService.instance.currentUser?.username ?? '',
        employeeName: SupabaseService.instance.currentUser?.fullName ?? '',
        completionStatus: _completionStatus,
        completionNote: _noteCtrl.text.trim(),
        completedAt:
            _completionStatus == 'Completed' ||
                _completionStatus == 'Unable to Complete'
            ? DateTime.now()
            : null,
      );
      if (mounted) {
        if (success) {
          Navigator.pop(context);
          widget.onUpdated();
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: const Text('Task response submitted'),
              backgroundColor: AppTheme.success,
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          );
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: const Text(
                'Unable to complete this action. Please try again or contact the administrator.',
              ),
              backgroundColor: Colors.red,
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text(
              'Unable to complete this action. Please try again or contact the administrator.',
            ),
            backgroundColor: Colors.red,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'Completed':
        return AppTheme.success;
      case 'In Progress':
        return AppTheme.primary;
      case 'Expired':
        return Colors.red;
      case 'Unable to Complete':
        return Colors.red;
      default:
        return Colors.orange;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final task = widget.assignment['task'] as Map<String, dynamic>? ?? {};
    final isEkub = task['task_type']?.toString() == 'Ekub';
    final ekubName = task['ekub_name']?.toString();
    final currentStatus = widget.assignment['status']?.toString() ?? 'Pending';
    final isDone =
        currentStatus == 'Completed' || currentStatus == 'Unable to Complete';

    return DraggableScrollableSheet(
      initialChildSize: 0.9,
      maxChildSize: 0.97,
      minChildSize: 0.4,
      builder: (_, controller) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: Column(
          children: [
            Container(
              margin: const EdgeInsets.only(top: 10, bottom: 4),
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey.shade300,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Task Details',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: ListView(
                controller: controller,
                padding: const EdgeInsets.all(16),
                children: [
                  Text(
                    task['title']?.toString() ?? '',
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 12),
                  _row(
                    theme,
                    Icons.category_outlined,
                    'Task Type',
                    task['task_type']?.toString() ?? '',
                  ),
                  if (isEkub && ekubName != null && ekubName.isNotEmpty)
                    _row(
                      theme,
                      Icons.savings_rounded,
                      'Ekub',
                      ekubName,
                      valueColor: AppTheme.primary,
                    ),
                  _row(
                    theme,
                    Icons.flag_rounded,
                    'Priority',
                    task['priority']?.toString() ?? '',
                  ),
                  _row(
                    theme,
                    Icons.info_outline_rounded,
                    'Status',
                    currentStatus,
                    valueColor: _statusColor(currentStatus),
                  ),
                  _row(
                    theme,
                    Icons.play_circle_outline_rounded,
                    'Start',
                    _fmtDt(task['start_datetime']?.toString()),
                  ),
                  _row(
                    theme,
                    Icons.alarm_rounded,
                    'Deadline',
                    _fmtDt(task['due_datetime']?.toString()),
                  ),
                  _row(
                    theme,
                    Icons.person_outline_rounded,
                    'Assigned By',
                    task['assigned_by_name']?.toString() ?? 'Branch Manager',
                  ),
                  _row(
                    theme,
                    Icons.calendar_today_rounded,
                    'Assigned Date',
                    _fmtDt(widget.assignment['assigned_at']?.toString()),
                  ),
                  if ((task['description']?.toString() ?? '').isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      'Description',
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppTheme.backgroundLight,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        task['description']?.toString() ?? '',
                        style: theme.textTheme.bodyMedium,
                      ),
                    ),
                  ],
                  if (!isDone) ...[
                    const SizedBox(height: 20),
                    const Divider(),
                    const SizedBox(height: 12),
                    Text(
                      'Update Progress',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 10),
                    // Status selection
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: _statuses.map((s) {
                        final sel = _completionStatus == s;
                        final c = _statusColor(s);
                        return GestureDetector(
                          onTap: () => setState(() => _completionStatus = s),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: sel ? c.withAlpha(30) : Colors.transparent,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: sel ? c : Colors.grey.shade300,
                                width: sel ? 2 : 1,
                              ),
                            ),
                            child: Text(
                              s,
                              style: TextStyle(
                                color: sel ? c : AppTheme.textSecondary,
                                fontWeight: sel
                                    ? FontWeight.w700
                                    : FontWeight.normal,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 12),
                    // Note
                    TextField(
                      controller: _noteCtrl,
                      decoration: InputDecoration(
                        hintText: 'Completion note / feedback (optional)',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide(color: Colors.grey.shade300),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide(color: Colors.grey.shade300),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: const BorderSide(
                            color: AppTheme.primary,
                            width: 2,
                          ),
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                      ),
                      maxLines: 3,
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: _isSaving ? null : _submitResponse,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.primary,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        icon: _isSaving
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  color: Colors.white,
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.send_rounded),
                        label: Text(
                          _isSaving ? 'Submitting...' : 'Submit Response',
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 15,
                          ),
                        ),
                      ),
                    ),
                  ] else ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: _statusColor(currentStatus).withAlpha(20),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: _statusColor(currentStatus).withAlpha(80),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.check_circle_rounded,
                            color: _statusColor(currentStatus),
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'Task response already submitted',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: _statusColor(currentStatus),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 20),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(
    ThemeData theme,
    IconData icon,
    String label,
    String value, {
    Color? valueColor,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: AppTheme.textSecondary),
          const SizedBox(width: 8),
          SizedBox(
            width: 90,
            child: Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppTheme.textSecondary,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
                color: valueColor ?? AppTheme.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
