import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:go_router/go_router.dart';

import '../../services/supabase_service.dart';
import '../../theme/app_theme.dart';
import '../../routes/app_routes.dart';
import '../task_detail_screen/task_detail_screen.dart';
import 'task_assignment_export_web.dart'
    if (dart.library.io) 'task_assignment_export_io.dart';

class TaskAssignmentScreen extends StatefulWidget {
  const TaskAssignmentScreen({super.key});

  @override
  State<TaskAssignmentScreen> createState() => _TaskAssignmentScreenState();
}

class _TaskAssignmentScreenState extends State<TaskAssignmentScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  List<Map<String, dynamic>> _tasks = [];
  bool _isLoading = false;
  bool _isExporting = false;
  dynamic _realtimeChannel;
  final GlobalKey _tableKey = GlobalKey();

  StaffUser? get _currentUser => SupabaseService.instance.currentUser;
  bool get _isManager =>
      (_currentUser?.isManager ?? false) ||
      (_currentUser?.isSuperAdmin ?? false);
  bool get _isGirdeg => _currentUser?.isGirdeg ?? false;
  bool get _isHayter => _currentUser?.isHayter ?? false;
  bool get _canCreateTasks =>
      _isManager || (_currentUser?.canCreateTasks ?? false);

  @override
  void initState() {
    super.initState();
    // 4 tabs: Pending, Active, Done, All Assignments Table
    _tabController = TabController(length: 4, vsync: this);
    _loadTasks();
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
      _loadTasks,
    );
  }

  Future<void> _loadTasks() async {
    if (!mounted) return;
    setState(() => _isLoading = true);
    try {
      List<Map<String, dynamic>> tasks;
      if (_isManager) {
        tasks = await SupabaseService.instance.getAllTasksForManager();
      } else if (_isGirdeg || _isHayter) {
        tasks = await SupabaseService.instance.getTasksCreatedBy(
          _currentUser?.username ?? '',
        );
      } else {
        tasks = [];
      }
      if (mounted) setState(() => _tasks = tasks);
    } catch (_) {}
    if (mounted) setState(() => _isLoading = false);
  }

  List<Map<String, dynamic>> get _pendingTasks =>
      _tasks.where((t) => t['status'] == 'Pending').toList();
  List<Map<String, dynamic>> get _activeTasks =>
      _tasks.where((t) => t['status'] == 'In Progress').toList();
  List<Map<String, dynamic>> get _completedTasks => _tasks
      .where((t) => t['status'] == 'Completed' || t['status'] == 'Expired')
      .toList();

  // Flatten all tasks into assignment rows for the table view
  List<Map<String, dynamic>> get _allAssignmentRows {
    final rows = <Map<String, dynamic>>[];
    for (final task in _tasks) {
      final assignments = (task['assignments'] as List<dynamic>? ?? [])
          .cast<Map<String, dynamic>>();
      if (assignments.isEmpty) {
        // Task with no assignments yet
        rows.add({
          'task_id': task['id'],
          'task_title': task['title'] ?? '',
          'task_type': task['task_type'] ?? '',
          'ekub_name': task['ekub_name'] ?? '',
          'description': task['description'] ?? '',
          'priority': task['priority'] ?? 'Normal',
          'task_status': task['status'] ?? 'Pending',
          'assigned_by_name': task['assigned_by_name'] ?? 'Branch Manager',
          'assigned_by_username': task['assigned_by_username'] ?? '',
          'start_datetime': task['start_datetime'] ?? '',
          'due_datetime': task['due_datetime'] ?? '',
          'employee_name': '-',
          'employee_username': '-',
          'employee_team': '-',
          'assignment_status': '-',
          'remarks': task['remarks'] ?? '',
          '_task': task,
        });
      } else {
        for (final a in assignments) {
          rows.add({
            'task_id': task['id'],
            'task_title': task['title'] ?? '',
            'task_type': task['task_type'] ?? '',
            'ekub_name': task['ekub_name'] ?? '',
            'description': task['description'] ?? '',
            'priority': task['priority'] ?? 'Normal',
            'task_status': task['status'] ?? 'Pending',
            'assigned_by_name': task['assigned_by_name'] ?? 'Branch Manager',
            'assigned_by_username': task['assigned_by_username'] ?? '',
            'start_datetime': task['start_datetime'] ?? '',
            'due_datetime': task['due_datetime'] ?? '',
            'employee_name': a['employee_name'] ?? '',
            'employee_username': a['employee_username'] ?? '',
            'employee_team': a['employee_team'] ?? '',
            'assignment_status': a['status'] ?? 'Pending',
            'remarks': a['remarks'] ?? task['remarks'] ?? '',
            '_task': task,
          });
        }
      }
    }
    return rows;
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

  Future<void> _exportTableAsPng() async {
    setState(() => _isExporting = true);
    try {
      await Future.delayed(const Duration(milliseconds: 100));
      final boundary =
          _tableKey.currentContext?.findRenderObject()
              as RenderRepaintBoundary?;
      if (boundary == null) {
        _showSnack('Could not capture table. Please try again.', isError: true);
        return;
      }
      final image = await boundary.toImage(pixelRatio: 2.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) {
        _showSnack('Export failed. Please try again.', isError: true);
        return;
      }
      final pngBytes = byteData.buffer.asUint8List();
      final now = DateTime.now();
      final fileName =
          'Task_Assignments_${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}.png';
      await exportTaskAssignmentPng(pngBytes: pngBytes, fileName: fileName);
      _showSnack('Table exported as PNG: $fileName');
    } catch (e) {
      _showSnack('Export failed: ${e.toString()}', isError: true);
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  Future<void> _exportTableAsHtml() async {
    setState(() => _isExporting = true);
    try {
      final rows = _allAssignmentRows;
      final now = DateTime.now();
      final genTime =
          '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')} '
          '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';

      final tableRows = rows
          .map((r) {
            final priority = r['priority']?.toString() ?? '';
            final taskStatus = r['task_status']?.toString() ?? '';
            final assignStatus = r['assignment_status']?.toString() ?? '';
            final due = _fmtDateStr(r['due_datetime']?.toString());
            final start = _fmtDateStr(r['start_datetime']?.toString());
            final ekub = r['ekub_name']?.toString() ?? '';
            return '''<tr>
          <td>${_esc(r['task_title']?.toString() ?? '')}</td>
          <td>${_esc(r['task_type']?.toString() ?? '')}${ekub.isNotEmpty ? '<br/><small>$ekub</small>' : ''}</td>
          <td>${_esc(r['description']?.toString() ?? '')}</td>
          <td><span class="badge priority-$priority">$priority</span></td>
          <td>${_esc(r['assigned_by_name']?.toString() ?? '')}</td>
          <td>${_esc(r['employee_name']?.toString() ?? '')}</td>
          <td>${_esc(r['employee_team']?.toString() ?? '')}</td>
          <td>$start</td>
          <td>$due</td>
          <td><span class="badge status-$taskStatus">$taskStatus</span></td>
          <td><span class="badge status-$assignStatus">$assignStatus</span></td>
          <td>${_esc(r['remarks']?.toString() ?? '')}</td>
        </tr>''';
          })
          .join('\n');

      final html =
          '''<!DOCTYPE html>
<html>
<head>
<meta charset="UTF-8"/>
<title>Task Assignments – A/Negele Branch</title>
<style>
  body { font-family: Arial, sans-serif; margin: 20px; color: #1A1A2E; font-size: 12px; }
  .header { background: #0A1628; color: #FF8C00; padding: 16px 20px; border-radius: 8px; margin-bottom: 16px; display: flex; align-items: center; gap: 16px; }
  .header h1 { margin: 0; font-size: 20px; color: #FF8C00; }
  .header h2 { margin: 4px 0 0; font-size: 13px; color: #fff; }
  .meta { background: #F0F4FF; padding: 10px 14px; border-radius: 6px; margin-bottom: 14px; }
  .meta span { margin-right: 20px; }
  table { width: 100%; border-collapse: collapse; font-size: 11px; }
  th { background: #0A1628; color: #FF8C00; padding: 9px 10px; text-align: left; font-weight: 700; white-space: nowrap; }
  td { padding: 7px 10px; border-bottom: 1px solid #E5E7EB; vertical-align: top; }
  tr:nth-child(even) td { background: #F5F7FA; }
  .badge { display: inline-block; padding: 2px 8px; border-radius: 12px; font-size: 10px; font-weight: 700; }
  .priority-Urgent { background: #FFE0E0; color: #C00; }
  .priority-Important { background: #FFF3E0; color: #E65100; }
  .priority-Normal { background: #E8F5E9; color: #2E7D32; }
  .status-Completed { background: #E8F5E9; color: #2E7D32; }
  .status-In.Progress, .status-In Progress { background: #E3F2FD; color: #1565C0; }
  .status-Pending { background: #FFF3E0; color: #E65100; }
  .status-Expired { background: #FFE0E0; color: #C00; }
  .footer { margin-top: 16px; font-size: 10px; color: #6B7280; text-align: right; }
  .summary { display: flex; gap: 16px; margin-bottom: 14px; }
  .stat-box { background: #F0F4FF; border-radius: 8px; padding: 10px 16px; text-align: center; flex: 1; }
  .stat-box .num { font-size: 22px; font-weight: 800; color: #0A1628; }
  .stat-box .lbl { font-size: 10px; color: #6B7280; }
</style>
</head>
<body>
<div class="header">
  <div>
    <h1>📋 Task Assignments</h1>
    <h2>A/Negele Branch – Awash Bank</h2>
  </div>
</div>
<div class="meta">
  <span><b>Total Tasks:</b> ${_tasks.length}</span>
  <span><b>Total Assignments:</b> ${rows.length}</span>
  <span><b>Generated:</b> $genTime</span>
  <span><b>Generated By:</b> ${_currentUser?.fullName ?? 'Branch Manager'}</span>
</div>
<div class="summary">
  <div class="stat-box"><div class="num">${_tasks.length}</div><div class="lbl">Total Tasks</div></div>
  <div class="stat-box"><div class="num">${_pendingTasks.length}</div><div class="lbl">Pending</div></div>
  <div class="stat-box"><div class="num">${_activeTasks.length}</div><div class="lbl">In Progress</div></div>
  <div class="stat-box"><div class="num">${_completedTasks.length}</div><div class="lbl">Completed/Expired</div></div>
</div>
<table>
  <thead>
    <tr>
      <th>Task Title</th>
      <th>Task Type</th>
      <th>Description</th>
      <th>Priority</th>
      <th>Assigned By</th>
      <th>Assigned To</th>
      <th>Team</th>
      <th>Start Date</th>
      <th>Due Date</th>
      <th>Task Status</th>
      <th>Assignment Status</th>
      <th>Remarks</th>
    </tr>
  </thead>
  <tbody>$tableRows</tbody>
</table>
<div class="footer">Generated by ${_currentUser?.fullName ?? 'Branch Manager'} &nbsp;|&nbsp; A/Negele Branch &nbsp;|&nbsp; $genTime</div>
</body>
</html>''';

      final fileName =
          'Task_Assignments_${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}.html';
      await exportTaskAssignmentHtml(htmlContent: html, fileName: fileName);
      _showSnack('Table exported successfully');
    } catch (e) {
      _showSnack('Export failed: ${e.toString()}', isError: true);
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  String _esc(String s) => s
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;');

  void _showSnack(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: isError ? Colors.red : AppTheme.success,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (!_canCreateTasks) {
      return Scaffold(
        backgroundColor: AppTheme.backgroundLight,
        body: const Center(child: Text('Access denied.')),
      );
    }

    return Scaffold(
      backgroundColor: AppTheme.backgroundLight,
      body: SafeArea(
        child: Column(
          children: [
            // App Bar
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
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Task Assignment',
                              style: theme.textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: AppTheme.textPrimary,
                              ),
                            ),
                            if (!_isManager)
                              Text(
                                'My Created Tasks',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: AppTheme.textSecondary,
                                ),
                              ),
                          ],
                        ),
                      ),
                      if (_isManager)
                        IconButton(
                          onPressed: () =>
                              context.push(AppRoutes.taskDashboardScreen),
                          icon: const Icon(
                            Icons.dashboard_rounded,
                            color: AppTheme.primary,
                          ),
                          tooltip: 'Task Dashboard',
                        ),
                      IconButton(
                        onPressed: _loadTasks,
                        icon: const Icon(
                          Icons.refresh_rounded,
                          color: AppTheme.textPrimary,
                        ),
                        tooltip: 'Refresh',
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TabBar(
                    controller: _tabController,
                    labelColor: AppTheme.primary,
                    unselectedLabelColor: AppTheme.textSecondary,
                    indicatorColor: AppTheme.primary,
                    isScrollable: true,
                    tabAlignment: TabAlignment.start,
                    tabs: [
                      Tab(text: 'Pending (${_pendingTasks.length})'),
                      Tab(text: 'Active (${_activeTasks.length})'),
                      Tab(text: 'Done (${_completedTasks.length})'),
                      const Tab(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.table_chart_rounded, size: 14),
                            SizedBox(width: 4),
                            Text('All Assignments'),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Expanded(
              child: _isLoading
                  ? const Center(
                      child: CircularProgressIndicator(color: AppTheme.primary),
                    )
                  : TabBarView(
                      controller: _tabController,
                      children: [
                        _buildTaskListView(theme, _pendingTasks),
                        _buildTaskListView(theme, _activeTasks),
                        _buildTaskListView(theme, _completedTasks),
                        _buildFullAssignmentTable(theme),
                      ],
                    ),
            ),
          ],
        ),
      ),
      floatingActionButton: _canCreateTasks
          ? FloatingActionButton.extended(
              onPressed: () => _showCreateTaskDialog(context),
              backgroundColor: AppTheme.primary,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.add_task_rounded),
              label: const Text(
                'New Task',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            )
          : null,
    );
  }

  // ─── FULL ASSIGNMENT TABLE VIEW ──────────────────────────────────────────

  Widget _buildFullAssignmentTable(ThemeData theme) {
    final rows = _allAssignmentRows;
    return Column(
      children: [
        // Export toolbar
        Container(
          color: const Color(0xFF0A1628),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            children: [
              const Icon(
                Icons.table_chart_rounded,
                color: Color(0xFFFF8C00),
                size: 18,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'All Task Assignments (${rows.length} rows)',
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (_isExporting)
                const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    color: Color(0xFFFF8C00),
                    strokeWidth: 2,
                  ),
                )
              else ...[
                _exportBtn(
                  icon: Icons.image_rounded,
                  label: 'PNG',
                  onTap: () {
                    _tabController.animateTo(3);
                    Future.delayed(
                      const Duration(milliseconds: 300),
                      _exportTableAsPng,
                    );
                  },
                ),
                const SizedBox(width: 8),
                _exportBtn(
                  icon: Icons.download_rounded,
                  label: 'Export',
                  onTap: _exportTableAsHtml,
                ),
              ],
            ],
          ),
        ),
        // Summary stats row
        Container(
          color: const Color(0xFF0A1628).withAlpha(10),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: [
              _summaryChip(
                theme,
                '${_tasks.length}',
                'Tasks',
                AppTheme.primary,
              ),
              const SizedBox(width: 8),
              _summaryChip(
                theme,
                '${_pendingTasks.length}',
                'Pending',
                Colors.orange,
              ),
              const SizedBox(width: 8),
              _summaryChip(
                theme,
                '${_activeTasks.length}',
                'Active',
                AppTheme.primary,
              ),
              const SizedBox(width: 8),
              _summaryChip(
                theme,
                '${_completedTasks.length}',
                'Done',
                AppTheme.success,
              ),
            ],
          ),
        ),
        // Table
        Expanded(
          child: rows.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.assignment_outlined,
                        size: 64,
                        color: AppTheme.textSecondary.withAlpha(100),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'No task assignments found',
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: AppTheme.textSecondary,
                        ),
                      ),
                    ],
                  ),
                )
              : SingleChildScrollView(
                  padding: const EdgeInsets.all(12),
                  child: RepaintBoundary(
                    key: _tableKey,
                    child: Container(
                      color: Colors.white,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Table header branding
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 12,
                            ),
                            decoration: const BoxDecoration(
                              color: Color(0xFF0A1628),
                              borderRadius: BorderRadius.vertical(
                                top: Radius.circular(12),
                              ),
                            ),
                            child: Row(
                              children: [
                                Image.asset(
                                  'assets/images/awash_logo-1784852610292.png',
                                  height: 32,
                                  semanticLabel: 'Awash Bank logo',
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Task Assignment Report',
                                        style: theme.textTheme.titleMedium
                                            ?.copyWith(
                                              color: const Color(0xFFFF8C00),
                                              fontWeight: FontWeight.w800,
                                            ),
                                      ),
                                      Text(
                                        'A/Negele Branch – Awash Bank',
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(color: Colors.white70),
                                      ),
                                    ],
                                  ),
                                ),
                                Text(
                                  _fmtDateStr(DateTime.now().toIso8601String()),
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: Colors.white54,
                                    fontSize: 10,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          // Horizontal scroll for wide table
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: _buildDataTable(theme, rows),
                          ),
                          // Footer
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.grey.shade50,
                              border: Border(
                                top: BorderSide(color: Colors.grey.shade200),
                              ),
                              borderRadius: const BorderRadius.vertical(
                                bottom: Radius.circular(12),
                              ),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'Total: ${rows.length} assignment rows | ${_tasks.length} tasks',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: AppTheme.textSecondary,
                                    fontSize: 10,
                                  ),
                                ),
                                Text(
                                  'Generated by ${_currentUser?.fullName ?? 'Branch Manager'}',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: AppTheme.textSecondary,
                                    fontSize: 10,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
        ),
      ],
    );
  }

  Widget _buildDataTable(ThemeData theme, List<Map<String, dynamic>> rows) {
    const headerStyle = TextStyle(
      color: Color(0xFFFF8C00),
      fontWeight: FontWeight.w800,
      fontSize: 11,
    );
    const cellStyle = TextStyle(color: Color(0xFF1A1A2E), fontSize: 11);

    return Table(
      border: TableBorder(
        horizontalInside: BorderSide(color: Colors.grey.shade200),
        bottom: BorderSide(color: Colors.grey.shade300),
        left: BorderSide(color: Colors.grey.shade300),
        right: BorderSide(color: Colors.grey.shade300),
      ),
      defaultColumnWidth: const IntrinsicColumnWidth(),
      children: [
        // Header row
        TableRow(
          decoration: const BoxDecoration(color: Color(0xFF0A1628)),
          children: [
            _th('#', headerStyle),
            _th('Task Title', headerStyle),
            _th('Task Type', headerStyle),
            _th('Ekub Name', headerStyle),
            _th('Description', headerStyle),
            _th('Priority', headerStyle),
            _th('Assigned By', headerStyle),
            _th('Assigned To', headerStyle),
            _th('Employee Team', headerStyle),
            _th('Start Date', headerStyle),
            _th('Due Date', headerStyle),
            _th('Task Status', headerStyle),
            _th('Assignment Status', headerStyle),
            _th('Remarks', headerStyle),
          ],
        ),
        // Data rows
        ...rows.asMap().entries.map((entry) {
          final idx = entry.key;
          final r = entry.value;
          final isEven = idx % 2 == 0;
          final priority = r['priority']?.toString() ?? 'Normal';
          final taskStatus = r['task_status']?.toString() ?? 'Pending';
          final assignStatus = r['assignment_status']?.toString() ?? '-';
          final due = _fmtDateStr(r['due_datetime']?.toString());
          final start = _fmtDateStr(r['start_datetime']?.toString());

          return TableRow(
            decoration: BoxDecoration(
              color: isEven ? Colors.white : const Color(0xFFF5F7FA),
            ),
            children: [
              _td('${idx + 1}', cellStyle),
              _td(
                r['task_title']?.toString() ?? '',
                cellStyle,
                bold: true,
                maxWidth: 160,
              ),
              _td(r['task_type']?.toString() ?? '', cellStyle, maxWidth: 120),
              _td(r['ekub_name']?.toString() ?? '-', cellStyle, maxWidth: 120),
              _td(
                r['description']?.toString() ?? '-',
                cellStyle,
                maxWidth: 180,
              ),
              _tdBadge(priority, _priorityColor(priority)),
              _td(
                r['assigned_by_name']?.toString() ?? '',
                cellStyle,
                maxWidth: 130,
              ),
              _td(
                r['employee_name']?.toString() ?? '-',
                cellStyle,
                bold: true,
                maxWidth: 130,
              ),
              _td(
                r['employee_team']?.toString() ?? '-',
                cellStyle,
                maxWidth: 100,
              ),
              _td(start, cellStyle),
              _td(due, cellStyle),
              _tdBadge(taskStatus, _statusColor(taskStatus)),
              _tdBadge(
                assignStatus == '-' ? '-' : assignStatus,
                assignStatus == '-' ? Colors.grey : _statusColor(assignStatus),
              ),
              _td(r['remarks']?.toString() ?? '-', cellStyle, maxWidth: 160),
            ],
          );
        }),
      ],
    );
  }

  Widget _th(String text, TextStyle style) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      child: Text(text, style: style, maxLines: 2),
    );
  }

  Widget _td(
    String text,
    TextStyle style, {
    bool bold = false,
    double? maxWidth,
  }) {
    final s = bold ? style.copyWith(fontWeight: FontWeight.w700) : style;
    final child = Text(
      text.isEmpty ? '-' : text,
      style: s,
      maxLines: 3,
      overflow: TextOverflow.ellipsis,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      child: maxWidth != null ? SizedBox(width: maxWidth, child: child) : child,
    );
  }

  Widget _tdBadge(String label, Color color) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      child: Container(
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
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    );
  }

  Widget _summaryChip(
    ThemeData theme,
    String value,
    String label,
    Color color,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withAlpha(20),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withAlpha(60)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            value,
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.w800,
              fontSize: 13,
            ),
          ),
          const SizedBox(width: 4),
          Text(label, style: TextStyle(color: color, fontSize: 11)),
        ],
      ),
    );
  }

  Widget _exportBtn({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: const Color(0xFFFF8C00),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: Colors.white, size: 14),
            const SizedBox(width: 4),
            Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ─── EXISTING LIST VIEW ──────────────────────────────────────────────────

  Widget _buildTaskListView(ThemeData theme, List<Map<String, dynamic>> tasks) {
    if (tasks.isEmpty) {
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
              'No tasks found',
              style: theme.textTheme.titleMedium?.copyWith(
                color: AppTheme.textSecondary,
              ),
            ),
          ],
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _loadTasks,
      color: AppTheme.primary,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            // Task List Table Header
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: AppTheme.primary.withAlpha(20),
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(10),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: Text(
                      'Employee / Task',
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: AppTheme.primary,
                      ),
                    ),
                  ),
                  Expanded(
                    flex: 2,
                    child: Text(
                      'Assigned By',
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: AppTheme.primary,
                      ),
                    ),
                  ),
                  Expanded(
                    flex: 2,
                    child: Text(
                      'Due Date',
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: AppTheme.primary,
                      ),
                    ),
                  ),
                  Expanded(
                    flex: 2,
                    child: Text(
                      'Status',
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: AppTheme.primary,
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 36,
                    child: Text('', style: theme.textTheme.labelSmall),
                  ),
                ],
              ),
            ),
            Container(
              decoration: BoxDecoration(
                color: AppTheme.surfaceLight,
                borderRadius: const BorderRadius.vertical(
                  bottom: Radius.circular(10),
                ),
                border: Border.all(color: Colors.grey.shade200),
                boxShadow: [
                  BoxShadow(
                    color: AppTheme.cardShadowColor,
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Column(
                children: tasks.asMap().entries.map((entry) {
                  final idx = entry.key;
                  final task = entry.value;
                  return _buildTaskTableRow(theme, task, idx, tasks.length);
                }).toList(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTaskTableRow(
    ThemeData theme,
    Map<String, dynamic> task,
    int idx,
    int total,
  ) {
    final priority = task['priority']?.toString() ?? 'Normal';
    final status = task['status']?.toString() ?? 'Pending';
    final taskType = task['task_type']?.toString() ?? '';
    final ekubName = task['ekub_name']?.toString();
    final dueStr = task['due_datetime']?.toString() ?? '';
    DateTime? due;
    try {
      due = DateTime.parse(dueStr);
    } catch (_) {}
    final isOverdue =
        due != null && due.isBefore(DateTime.now()) && status != 'Completed';
    final assignments = (task['assignments'] as List<dynamic>? ?? [])
        .cast<Map<String, dynamic>>();
    final employeeNames = assignments
        .map((a) => a['employee_name']?.toString() ?? '')
        .join(', ');

    return InkWell(
      onTap: () => _openTaskDetail(task),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          border: idx < total - 1
              ? Border(bottom: BorderSide(color: Colors.grey.shade100))
              : null,
          color: isOverdue ? Colors.red.withAlpha(10) : null,
        ),
        child: Row(
          children: [
            Expanded(
              flex: 3,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    task['title']?.toString() ?? '',
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: AppTheme.textPrimary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    taskType +
                        (ekubName != null && ekubName.isNotEmpty
                            ? ' · $ekubName'
                            : ''),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppTheme.textSecondary,
                      fontSize: 10,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (employeeNames.isNotEmpty)
                    Text(
                      employeeNames,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppTheme.primary,
                        fontSize: 10,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                ],
              ),
            ),
            Expanded(
              flex: 2,
              child: Text(
                task['assigned_by_name']?.toString() ?? 'BM',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppTheme.textSecondary,
                  fontSize: 10,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Expanded(
              flex: 2,
              child: Text(
                due != null ? _shortDate(due) : '-',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: isOverdue ? Colors.red : AppTheme.textSecondary,
                  fontWeight: isOverdue ? FontWeight.w700 : FontWeight.normal,
                  fontSize: 10,
                ),
              ),
            ),
            Expanded(flex: 2, child: _chip(status, _statusColor(status))),
            SizedBox(
              width: 36,
              child: PopupMenuButton<String>(
                iconSize: 18,
                padding: EdgeInsets.zero,
                onSelected: (val) async {
                  if (val == 'view') _openTaskDetail(task);
                  if (val == 'edit' && _isManager) _openEditTask(task);
                  if (val == 'delete' && _isManager) _deleteTask(task);
                  if (val == 'export') _exportTask(task);
                },
                itemBuilder: (_) => [
                  const PopupMenuItem(
                    value: 'view',
                    child: Row(
                      children: [
                        Icon(Icons.visibility_rounded, size: 16),
                        SizedBox(width: 6),
                        Text('View Details', style: TextStyle(fontSize: 13)),
                      ],
                    ),
                  ),
                  if (_isManager)
                    const PopupMenuItem(
                      value: 'edit',
                      child: Row(
                        children: [
                          Icon(Icons.edit_rounded, size: 16),
                          SizedBox(width: 6),
                          Text('Edit', style: TextStyle(fontSize: 13)),
                        ],
                      ),
                    ),
                  if (_isManager)
                    const PopupMenuItem(
                      value: 'delete',
                      child: Row(
                        children: [
                          Icon(
                            Icons.delete_outline_rounded,
                            size: 16,
                            color: Colors.red,
                          ),
                          SizedBox(width: 6),
                          Text(
                            'Delete',
                            style: TextStyle(fontSize: 13, color: Colors.red),
                          ),
                        ],
                      ),
                    ),
                  const PopupMenuItem(
                    value: 'export',
                    child: Row(
                      children: [
                        Icon(Icons.download_rounded, size: 16),
                        SizedBox(width: 6),
                        Text('Export', style: TextStyle(fontSize: 13)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _shortDate(DateTime dt) {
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
    return '${dt.day} ${months[dt.month - 1]}';
  }

  String _fmtDateStr(String? dtStr) {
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

  Future<void> _openTaskDetail(Map<String, dynamic> task) async {
    final assignments = await SupabaseService.instance.getTaskAssignments(
      task['id'],
    );
    if (!mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => TaskDetailScreen(task: task, assignments: assignments),
      ),
    );
  }

  Future<void> _deleteTask(Map<String, dynamic> task) async {
    if (!_isManager) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.delete_outline_rounded, color: Colors.red, size: 20),
            SizedBox(width: 8),
            Text('Delete Task Assignment'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Are you sure you want to delete this Task Assignment? This action cannot be undone.',
              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
            ),
            const SizedBox(height: 8),
            Text(
              'Task: ${task['title'] ?? ''}',
              style: const TextStyle(fontSize: 12, color: Colors.grey),
            ),
            Text(
              'Priority: ${task['priority'] ?? 'Normal'}',
              style: const TextStyle(fontSize: 12, color: Colors.grey),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Delete', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      try {
        final taskId = task['id']?.toString() ?? '';
        if (taskId.isEmpty) return;

        final manager = _currentUser!;
        final now = DateTime.now();

        // Write audit trail before deletion
        await SupabaseService.instance.client.from('task_audit_log').insert({
          'id': 'TAUDIT-DEL-${now.millisecondsSinceEpoch}-${manager.username}',
          'task_id': taskId,
          'action': 'deleted',
          'performed_by': manager.username,
          'performed_by_name': manager.fullName,
          'notes': 'Task deleted by manager: ${task['title'] ?? ''}',
          'performed_at': now.toIso8601String(),
          'created_at': now.toIso8601String(),
        });

        // Delete task assignments first
        await SupabaseService.instance.client
            .from('task_assignments')
            .delete()
            .eq('task_id', taskId);

        // Delete the task
        await SupabaseService.instance.client
            .from('tasks')
            .delete()
            .eq('id', taskId);

        if (mounted) {
          _showSnack('Task assignment deleted successfully');
          _loadTasks();
        }
      } catch (e) {
        if (mounted) {
          _showSnack('Failed to delete task: $e', isError: true);
        }
      }
    }
  }

  void _openEditTask(Map<String, dynamic> task) async {
    final assignments = await SupabaseService.instance.getTaskAssignments(
      task['id'],
    );
    if (!mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => TaskDetailScreen(task: task, assignments: assignments),
      ),
    ).then((_) => _loadTasks());
  }

  void _exportTask(Map<String, dynamic> task) async {
    final assignments = await SupabaseService.instance.getTaskAssignments(
      task['id'],
    );
    if (!mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => TaskDetailScreen(task: task, assignments: assignments),
      ),
    );
  }

  Widget _chip(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withAlpha(30),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withAlpha(80)),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 9,
          fontWeight: FontWeight.w700,
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }

  String _fmtDt(DateTime dt) {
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
    final h = dt.hour > 12 ? dt.hour - 12 : (dt.hour == 0 ? 12 : dt.hour);
    final ampm = dt.hour >= 12 ? 'PM' : 'AM';
    final m = dt.minute.toString().padLeft(2, '0');
    return '${dt.day} ${months[dt.month - 1]} ${dt.year}, $h:$m $ampm';
  }

  void _showCreateTaskDialog(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _CreateTaskSheet(onCreated: _loadTasks),
    );
  }
}

// ─── CREATE TASK SHEET ───────────────────────────────────────────────────────

class _CreateTaskSheet extends StatefulWidget {
  final VoidCallback onCreated;
  const _CreateTaskSheet({required this.onCreated});

  @override
  State<_CreateTaskSheet> createState() => _CreateTaskSheetState();
}

class _CreateTaskSheetState extends State<_CreateTaskSheet> {
  final _formKey = GlobalKey<FormState>();
  final _titleCtrl = TextEditingController();
  final _descCtrl = TextEditingController();

  String _taskType = 'Agent Activation';
  String _priority = 'Normal';
  // For Ekub task type: list of selected Ekub names (multi-Ekub support)
  List<String?> _selectedEkubs = [null];
  DateTime _startDt = DateTime.now();
  DateTime _dueDt = DateTime.now().add(const Duration(hours: 24));
  List<StaffUser> _allStaff = [];
  final Set<String> _selectedUsernames = {};
  bool _isLoading = false;
  bool _isSaving = false;

  // For Ekub task type: list of staff selections (one per row)
  List<String?> _ekubStaffSelections = [null];

  // Fixed Ekub list — 11 predefined options
  static const List<String> _ekubOptions = [
    'Aschenaki Ekub',
    'Birtukan Worja / Tekalign Ekub',
    'Dereje Duguma',
    'Dirib / Fikir Hotel',
    'Fikade Grocery',
    'Fikir Neway',
    'Kebede Adugna',
    'Millinieum Ekub',
    'Shalla Haik Ekub',
    'Teshome Bulbula',
    'Kemal Dibo',
  ];

  static const List<String> _taskTypes = [
    'Agent Activation',
    'POS Activation',
    'School Activation',
    'Other Bank Exchange Searching',
    'Ekub',
    'Cash Collecting',
    'Other Operations',
  ];

  static const List<String> _priorities = ['Normal', 'Important', 'Urgent'];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      final staff = await SupabaseService.instance.getActiveStaffList();
      if (mounted) setState(() => _allStaff = staff);
    } catch (_) {}
    if (mounted) setState(() => _isLoading = false);
  }

  Future<void> _pickDateTime(bool isStart) async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: isStart ? _startDt : _dueDt,
      firstDate: now.subtract(const Duration(days: 1)),
      lastDate: now.add(const Duration(days: 365)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(isStart ? _startDt : _dueDt),
    );
    if (time == null || !mounted) return;
    final dt = DateTime(
      date.year,
      date.month,
      date.day,
      time.hour,
      time.minute,
    );
    setState(() {
      if (isStart) {
        _startDt = dt;
      } else {
        _dueDt = dt;
      }
    });
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    // For Ekub task type, validate at least one Ekub selected and at least one staff
    if (_taskType == 'Ekub') {
      final validEkubs = _selectedEkubs
          .where((e) => e != null && e.isNotEmpty)
          .toSet()
          .toList();
      if (validEkubs.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Please select at least one Ekub')),
        );
        return;
      }
      final validStaff = _ekubStaffSelections.where((s) => s != null).toList();
      if (validStaff.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Please select at least one staff member'),
          ),
        );
        return;
      }
      // Populate _selectedUsernames from ekub staff selections
      _selectedUsernames.clear();
      for (final s in _ekubStaffSelections) {
        if (s != null) _selectedUsernames.add(s);
      }
    } else {
      if (_selectedUsernames.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Please select at least one employee')),
        );
        return;
      }
    }

    setState(() => _isSaving = true);
    try {
      final selectedStaff = _allStaff
          .where((s) => _selectedUsernames.contains(s.username))
          .toList();
      // For multi-Ekub: join all selected Ekub names with " | " separator
      String? ekubNameForTask;
      if (_taskType == 'Ekub') {
        final validEkubs = _selectedEkubs
            .where((e) => e != null && e.isNotEmpty)
            .toSet()
            .toList();
        ekubNameForTask = validEkubs.join(' | ');
      }
      final success = await SupabaseService.instance.createTask(
        title: _titleCtrl.text.trim(),
        taskType: _taskType,
        description: _descCtrl.text.trim(),
        priority: _priority,
        ekubName: _taskType == 'Ekub' ? ekubNameForTask : null,
        startDatetime: _startDt,
        dueDatetime: _dueDt,
        assignedEmployees: selectedStaff,
      );
      if (mounted) {
        if (success) {
          Navigator.pop(context);
          widget.onCreated();
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: const Text('Task created and employees notified'),
              backgroundColor: AppTheme.success,
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          );
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Failed to create task')),
          );
        }
      }
    } catch (_) {}
    if (mounted) setState(() => _isSaving = false);
  }

  String _fmtDt(DateTime dt) {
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
    final h = dt.hour > 12 ? dt.hour - 12 : (dt.hour == 0 ? 12 : dt.hour);
    final ampm = dt.hour >= 12 ? 'PM' : 'AM';
    final m = dt.minute.toString().padLeft(2, '0');
    return '${dt.day} ${months[dt.month - 1]} ${dt.year}, $h:$m $ampm';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return DraggableScrollableSheet(
      initialChildSize: 0.92,
      maxChildSize: 0.97,
      minChildSize: 0.5,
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
                      'Create New Task',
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
              child: _isLoading
                  ? const Center(
                      child: CircularProgressIndicator(color: AppTheme.primary),
                    )
                  : Form(
                      key: _formKey,
                      child: ListView(
                        controller: controller,
                        padding: const EdgeInsets.all(16),
                        children: [
                          _sectionLabel(theme, 'Task Title *'),
                          TextFormField(
                            controller: _titleCtrl,
                            decoration: _inputDec('Enter task title'),
                            validator: (v) =>
                                (v?.trim().isEmpty ?? true) ? 'Required' : null,
                          ),
                          const SizedBox(height: 14),
                          _sectionLabel(theme, 'Task Type *'),
                          DropdownButtonFormField<String>(
                            initialValue: _taskType,
                            decoration: _inputDec('Select task type'),
                            items: _taskTypes
                                .map(
                                  (t) => DropdownMenuItem(
                                    value: t,
                                    child: Text(t),
                                  ),
                                )
                                .toList(),
                            onChanged: (v) => setState(() {
                              _taskType = v ?? _taskType;
                              _selectedEkubs = [null];
                              _ekubStaffSelections = [null];
                              _selectedUsernames.clear();
                            }),
                          ),

                          // ── Ekub Task Type: Multi-Ekub + Staff dropdowns ──
                          if (_taskType == 'Ekub') ...[
                            const SizedBox(height: 14),
                            _sectionLabel(theme, 'Ekub Selection *'),
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF0F4FF),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: AppTheme.primary.withAlpha(60),
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Select Ekub(s)',
                                    style: theme.textTheme.labelMedium
                                        ?.copyWith(
                                          fontWeight: FontWeight.w700,
                                          color: AppTheme.primary,
                                        ),
                                  ),
                                  const SizedBox(height: 8),
                                  // Multi-Ekub rows
                                  ..._selectedEkubs.asMap().entries.map((
                                    entry,
                                  ) {
                                    final idx = entry.key;
                                    final selectedEkub = entry.value;
                                    return Padding(
                                      padding: const EdgeInsets.only(bottom: 8),
                                      child: Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.center,
                                        children: [
                                          Expanded(
                                            child: DropdownButtonFormField<String>(
                                              initialValue: selectedEkub,
                                              decoration: _inputDec(
                                                'Select Ekub ${idx + 1}',
                                              ),
                                              items: _ekubOptions
                                                  .map(
                                                    (e) => DropdownMenuItem(
                                                      value: e,
                                                      child: Text(
                                                        e,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                      ),
                                                    ),
                                                  )
                                                  .toList(),
                                              onChanged: (v) => setState(() {
                                                _selectedEkubs[idx] = v;
                                              }),
                                              validator: idx == 0
                                                  ? (v) =>
                                                        (v == null || v.isEmpty)
                                                        ? 'Please select an Ekub'
                                                        : null
                                                  : null,
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          // Remove button (except first row)
                                          if (idx > 0)
                                            IconButton(
                                              onPressed: () => setState(() {
                                                _selectedEkubs.removeAt(idx);
                                              }),
                                              icon: const Icon(
                                                Icons.remove_circle_outline,
                                                color: Colors.red,
                                                size: 22,
                                              ),
                                              padding: EdgeInsets.zero,
                                              constraints: const BoxConstraints(
                                                minWidth: 32,
                                                minHeight: 32,
                                              ),
                                            )
                                          else
                                            const SizedBox(width: 32),
                                        ],
                                      ),
                                    );
                                  }),
                                  const SizedBox(height: 4),
                                  // + Add Ekub button
                                  OutlinedButton.icon(
                                    onPressed: () => setState(() {
                                      _selectedEkubs.add(null);
                                    }),
                                    icon: const Icon(
                                      Icons.add_circle_outline,
                                      size: 18,
                                    ),
                                    label: const Text('+ Add Ekub'),
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: AppTheme.primary,
                                      side: const BorderSide(
                                        color: AppTheme.primary,
                                      ),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 14,
                                        vertical: 8,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 14),
                            _sectionLabel(theme, 'Staff Assignment *'),
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF0F4FF),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: AppTheme.primary.withAlpha(60),
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  // Staff rows
                                  ..._ekubStaffSelections.asMap().entries.map((
                                    entry,
                                  ) {
                                    final idx = entry.key;
                                    final selectedStaff = entry.value;
                                    return Padding(
                                      padding: const EdgeInsets.only(bottom: 8),
                                      child: Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.end,
                                        children: [
                                          Expanded(
                                            flex: 4,
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                if (idx == 0)
                                                  Text(
                                                    'Staff',
                                                    style: theme
                                                        .textTheme
                                                        .labelMedium
                                                        ?.copyWith(
                                                          fontWeight:
                                                              FontWeight.w700,
                                                          color: const Color(
                                                            0xFF0A1628,
                                                          ),
                                                        ),
                                                  ),
                                                if (idx == 0)
                                                  const SizedBox(height: 6),
                                                Container(
                                                  decoration: BoxDecoration(
                                                    color: Colors.white,
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          10,
                                                        ),
                                                    border: Border.all(
                                                      color:
                                                          Colors.grey.shade300,
                                                    ),
                                                  ),
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 10,
                                                      ),
                                                  child: DropdownButtonHideUnderline(
                                                    child: DropdownButton<String>(
                                                      value: selectedStaff,
                                                      hint: const Text(
                                                        'Select Staff',
                                                        style: TextStyle(
                                                          fontSize: 13,
                                                        ),
                                                      ),
                                                      isExpanded: true,
                                                      items: _allStaff.map((s) {
                                                        return DropdownMenuItem<
                                                          String
                                                        >(
                                                          value: s.username,
                                                          child: Text(
                                                            s.fullName,
                                                            overflow:
                                                                TextOverflow
                                                                    .ellipsis,
                                                            style:
                                                                const TextStyle(
                                                                  fontSize: 13,
                                                                ),
                                                          ),
                                                        );
                                                      }).toList(),
                                                      onChanged: (v) => setState(
                                                        () {
                                                          _ekubStaffSelections[idx] =
                                                              v;
                                                        },
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          if (idx > 0)
                                            IconButton(
                                              onPressed: () => setState(() {
                                                _ekubStaffSelections.removeAt(
                                                  idx,
                                                );
                                              }),
                                              icon: const Icon(
                                                Icons.remove_circle_outline,
                                                color: Colors.red,
                                                size: 22,
                                              ),
                                              padding: EdgeInsets.zero,
                                              constraints: const BoxConstraints(
                                                minWidth: 32,
                                                minHeight: 32,
                                              ),
                                            )
                                          else
                                            const SizedBox(width: 32),
                                        ],
                                      ),
                                    );
                                  }),
                                  const SizedBox(height: 4),
                                  OutlinedButton.icon(
                                    onPressed: () => setState(() {
                                      _ekubStaffSelections.add(null);
                                    }),
                                    icon: const Icon(
                                      Icons.add_circle_outline,
                                      size: 18,
                                    ),
                                    label: const Text('Add Staff (+)'),
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: AppTheme.primary,
                                      side: const BorderSide(
                                        color: AppTheme.primary,
                                      ),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 14,
                                        vertical: 8,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],

                          const SizedBox(height: 14),
                          _sectionLabel(theme, 'Priority'),
                          DropdownButtonFormField<String>(
                            initialValue: _priority,
                            decoration: _inputDec('Select priority'),
                            items: _priorities
                                .map(
                                  (p) => DropdownMenuItem(
                                    value: p,
                                    child: Text(p),
                                  ),
                                )
                                .toList(),
                            onChanged: (v) =>
                                setState(() => _priority = v ?? _priority),
                          ),
                          const SizedBox(height: 14),
                          _sectionLabel(
                            theme,
                            'Task Description / Instructions',
                          ),
                          TextFormField(
                            controller: _descCtrl,
                            maxLines: 3,
                            decoration: _inputDec(
                              'Enter task description and instructions',
                            ),
                          ),
                          const SizedBox(height: 14),
                          _sectionLabel(theme, 'Start Date & Time'),
                          InkWell(
                            onTap: () => _pickDateTime(true),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 14,
                              ),
                              decoration: BoxDecoration(
                                border: Border.all(color: Colors.grey.shade300),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.calendar_today_rounded,
                                    size: 18,
                                    color: AppTheme.primary,
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    _fmtDt(_startDt),
                                    style: theme.textTheme.bodyMedium,
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),
                          _sectionLabel(theme, 'Due Date & Time (Deadline) *'),
                          InkWell(
                            onTap: () => _pickDateTime(false),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 14,
                              ),
                              decoration: BoxDecoration(
                                border: Border.all(color: Colors.grey.shade300),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.alarm_rounded,
                                    size: 18,
                                    color: Colors.red,
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    _fmtDt(_dueDt),
                                    style: theme.textTheme.bodyMedium,
                                  ),
                                ],
                              ),
                            ),
                          ),

                          // ── Non-Ekub: standard employee checkbox list ──
                          if (_taskType != 'Ekub') ...[
                            const SizedBox(height: 14),
                            _sectionLabel(
                              theme,
                              'Assign To (Select Employee(s)) *',
                            ),
                            Container(
                              decoration: BoxDecoration(
                                border: Border.all(color: Colors.grey.shade300),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Column(
                                children: _allStaff.map((staff) {
                                  final selected = _selectedUsernames.contains(
                                    staff.username,
                                  );
                                  return CheckboxListTile(
                                    value: selected,
                                    onChanged: (v) => setState(() {
                                      if (v == true) {
                                        _selectedUsernames.add(staff.username);
                                      } else {
                                        _selectedUsernames.remove(
                                          staff.username,
                                        );
                                      }
                                    }),
                                    title: Text(
                                      staff.fullName,
                                      style: theme.textTheme.bodyMedium
                                          ?.copyWith(
                                            fontWeight: FontWeight.w600,
                                          ),
                                    ),
                                    subtitle: Text(
                                      '${staff.username} · ${staff.team}',
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                            color: AppTheme.textSecondary,
                                          ),
                                    ),
                                    activeColor: AppTheme.primary,
                                    dense: true,
                                  );
                                }).toList(),
                              ),
                            ),
                            if (_selectedUsernames.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 6,
                                children: _selectedUsernames.map((u) {
                                  final staff = _allStaff.firstWhere(
                                    (s) => s.username == u,
                                    orElse: () => StaffUser(
                                      id: '',
                                      username: u,
                                      fullName: u,
                                      team: '',
                                      role: 'staff',
                                    ),
                                  );
                                  return Chip(
                                    label: Text(
                                      staff.fullName.split(' ').first,
                                      style: const TextStyle(fontSize: 11),
                                    ),
                                    backgroundColor: AppTheme.primaryContainer,
                                    deleteIcon: const Icon(
                                      Icons.close,
                                      size: 14,
                                    ),
                                    onDeleted: () => setState(
                                      () => _selectedUsernames.remove(u),
                                    ),
                                  );
                                }).toList(),
                              ),
                            ],
                          ],

                          const SizedBox(height: 20),
                          SizedBox(
                            width: double.infinity,
                            child: ElevatedButton.icon(
                              onPressed: _isSaving ? null : _submit,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppTheme.primary,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 16,
                                ),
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
                                _isSaving
                                    ? 'Creating...'
                                    : 'Create & Assign Task',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 15,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 20),
                        ],
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sectionLabel(ThemeData theme, String label) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        label,
        style: theme.textTheme.labelLarge?.copyWith(
          color: AppTheme.textPrimary,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  InputDecoration _inputDec(String hint) {
    return InputDecoration(
      hintText: hint,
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
        borderSide: const BorderSide(color: AppTheme.primary, width: 2),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    );
  }
}
