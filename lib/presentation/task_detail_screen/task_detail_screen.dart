import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:share_plus/share_plus.dart';
import 'package:flutter/foundation.dart';

import '../../services/supabase_service.dart';
import '../../theme/app_theme.dart';
import 'task_detail_export_web.dart'
    if (dart.library.io) 'task_detail_export_io.dart';

class TaskDetailScreen extends StatefulWidget {
  final Map<String, dynamic> task;
  final List<Map<String, dynamic>> assignments;

  const TaskDetailScreen({
    super.key,
    required this.task,
    required this.assignments,
  });

  @override
  State<TaskDetailScreen> createState() => _TaskDetailScreenState();
}

class _TaskDetailScreenState extends State<TaskDetailScreen> {
  final GlobalKey _exportKey = GlobalKey();
  List<Map<String, dynamic>> _auditLog = [];
  bool _isLoadingAudit = false;
  bool _showAudit = false;
  bool _isExporting = false;

  bool get _isManager =>
      SupabaseService.instance.currentUser?.isManager ?? false;

  @override
  void initState() {
    super.initState();
    _loadAuditLog();
  }

  Future<void> _loadAuditLog() async {
    setState(() => _isLoadingAudit = true);
    try {
      final log = await SupabaseService.instance.getTaskAuditLog(
        widget.task['id']?.toString() ?? '',
      );
      if (mounted) setState(() => _auditLog = log);
    } catch (_) {}
    if (mounted) setState(() => _isLoadingAudit = false);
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
      final h = dt.hour > 12 ? dt.hour - 12 : (dt.hour == 0 ? 12 : dt.hour);
      final ampm = dt.hour >= 12 ? 'PM' : 'AM';
      final m = dt.minute.toString().padLeft(2, '0');
      return '${dt.day} ${months[dt.month - 1]} ${dt.year}, $h:$m $ampm';
    } catch (_) {
      return dtStr ?? '-';
    }
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'Completed':
        return AppTheme.success;
      case 'In Progress':
        return AppTheme.primary;
      case 'Expired':
      case 'Unable to Complete':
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

  String _buildFileName() {
    final taskId = widget.task['id']?.toString() ?? 'task';
    final now = DateTime.now();
    return 'Task_${taskId}_${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}.png';
  }

  Future<Uint8List?> _captureScreenshot() async {
    try {
      // Allow the widget to fully render before capturing
      await Future.delayed(const Duration(milliseconds: 150));
      final boundary =
          _exportKey.currentContext?.findRenderObject()
              as RenderRepaintBoundary?;
      if (boundary == null) return null;
      final image = await boundary.toImage(pixelRatio: 3.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      return byteData?.buffer.asUint8List();
    } catch (_) {
      return null;
    }
  }

  Future<void> _exportAsPng() async {
    setState(() => _isExporting = true);
    try {
      final bytes = await _captureScreenshot();
      if (bytes == null) {
        _showSnackBar(
          'Could not capture screenshot. Please try again.',
          isError: true,
        );
        return;
      }
      final fileName = _buildFileName();
      await downloadTaskScreenshot(pngBytes: bytes, fileName: fileName);
      _showSnackBar('Screenshot saved: $fileName');
    } catch (e) {
      _showSnackBar('Screenshot failed. Please try again.', isError: true);
    }
    if (mounted) setState(() => _isExporting = false);
  }

  Future<void> _shareAsPng() async {
    setState(() => _isExporting = true);
    try {
      final bytes = await _captureScreenshot();
      if (bytes == null) {
        _showSnackBar(
          'Could not capture screenshot. Please try again.',
          isError: true,
        );
        return;
      }
      final fileName = _buildFileName();
      final taskTitle = widget.task['title']?.toString() ?? 'Task';
      if (kIsWeb) {
        // On web, download the file instead of sharing
        await downloadTaskScreenshot(pngBytes: bytes, fileName: fileName);
        _showSnackBar('Screenshot downloaded for sharing.');
      } else {
        final filePath = await saveTaskScreenshotToTemp(
          pngBytes: bytes,
          fileName: fileName,
        );
        if (filePath != null) {
          await Share.shareXFiles(
            [XFile(filePath, mimeType: 'image/png')],
            text:
                'Task Assignment: $taskTitle\nA/Negele Branch – Daily Activity',
            subject: 'Task Assignment – $taskTitle',
          );
        }
      }
    } catch (e) {
      _showSnackBar('Share failed. Please try again.', isError: true);
    }
    if (mounted) setState(() => _isExporting = false);
  }

  void _showSnackBar(String msg, {bool isError = false}) {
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

  void _showEditDialog() {
    if (!_isManager) return;
    final task = widget.task;
    final titleCtrl = TextEditingController(
      text: task['title']?.toString() ?? '',
    );
    final descCtrl = TextEditingController(
      text: task['description']?.toString() ?? '',
    );

    // Ensure priority is a valid value from the list
    const validPriorities = ['Normal', 'Important', 'Urgent'];
    String priority = task['priority']?.toString() ?? 'Normal';
    if (!validPriorities.contains(priority)) priority = 'Normal';

    // Ensure status is a valid value from the list
    const validStatuses = [
      'Pending',
      'In Progress',
      'Completed',
      'Pending Review',
      'Returned',
      'Expired',
    ];
    String status = task['status']?.toString() ?? 'Pending';
    if (!validStatuses.contains(status)) status = 'Pending';

    final remarksCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text(
            'Edit Task',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Task Title',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12),
                ),
                const SizedBox(height: 4),
                TextField(
                  controller: titleCtrl,
                  decoration: InputDecoration(
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Description',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12),
                ),
                const SizedBox(height: 4),
                TextField(
                  controller: descCtrl,
                  maxLines: 3,
                  decoration: InputDecoration(
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Priority',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12),
                ),
                const SizedBox(height: 4),
                DropdownButtonFormField<String>(
                  initialValue: priority,
                  decoration: InputDecoration(
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                  ),
                  items: validPriorities
                      .map((p) => DropdownMenuItem(value: p, child: Text(p)))
                      .toList(),
                  onChanged: (v) =>
                      setDialogState(() => priority = v ?? priority),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Status',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12),
                ),
                const SizedBox(height: 4),
                DropdownButtonFormField<String>(
                  initialValue: status,
                  decoration: InputDecoration(
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                  ),
                  items: validStatuses
                      .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                      .toList(),
                  onChanged: (v) => setDialogState(() => status = v ?? status),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Remarks / Notes',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12),
                ),
                const SizedBox(height: 4),
                TextField(
                  controller: remarksCtrl,
                  decoration: InputDecoration(
                    hintText: 'Reason for edit...',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primary,
              ),
              onPressed: () async {
                Navigator.pop(ctx);
                try {
                  final success = await SupabaseService.instance
                      .managerUpdateTask(
                        taskId: widget.task['id']?.toString() ?? '',
                        updates: {
                          'title': titleCtrl.text.trim(),
                          'description': descCtrl.text.trim(),
                          'priority': priority,
                          'status': status,
                        },
                        notes: remarksCtrl.text.trim(),
                      );
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          success
                              ? 'Task updated successfully'
                              : 'Unable to complete this action. Please try again or contact the administrator.',
                        ),
                        backgroundColor: success
                            ? AppTheme.success
                            : Colors.red,
                        behavior: SnackBarBehavior.floating,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    );
                    if (success) {
                      setState(() {
                        widget.task['title'] = titleCtrl.text.trim();
                        widget.task['description'] = descCtrl.text.trim();
                        widget.task['priority'] = priority;
                        widget.task['status'] = status;
                      });
                      _loadAuditLog();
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
                }
              },
              child: const Text('Save', style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final task = widget.task;
    final assignments = widget.assignments;
    final isEkub = task['task_type']?.toString() == 'Ekub';
    final ekubName = task['ekub_name']?.toString();
    final priority = task['priority']?.toString() ?? 'Normal';
    final status = task['status']?.toString() ?? 'Pending';

    return Scaffold(
      backgroundColor: AppTheme.backgroundLight,
      appBar: AppBar(
        backgroundColor: const Color(0xFF0A1628),
        elevation: 0,
        scrolledUnderElevation: 2,
        shadowColor: AppTheme.cardShadowColor,
        iconTheme: const IconThemeData(color: Color(0xFFFF8C00)),
        title: Text(
          'Task Details',
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w700,
            color: Colors.white,
          ),
        ),
        actions: [
          if (_isManager)
            IconButton(
              onPressed: _showEditDialog,
              icon: const Icon(Icons.edit_rounded, color: AppTheme.primary),
              tooltip: 'Edit Task',
            ),
          if (_isExporting)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 12),
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  color: Color(0xFFFF8C00),
                  strokeWidth: 2,
                ),
              ),
            )
          else ...[
            IconButton(
              onPressed: _exportAsPng,
              icon: const Icon(
                Icons.camera_alt_rounded,
                color: Color(0xFFFF8C00),
              ),
              tooltip: 'Take Screenshot',
            ),
            IconButton(
              onPressed: _shareAsPng,
              icon: const Icon(Icons.share_rounded, color: Color(0xFFFF8C00)),
              tooltip: 'Share',
            ),
          ],
          PopupMenuButton<String>(
            icon: const Icon(
              Icons.more_vert_rounded,
              color: AppTheme.textPrimary,
            ),
            onSelected: (val) {
              if (val == 'audit') setState(() => _showAudit = !_showAudit);
            },
            itemBuilder: (_) => [
              const PopupMenuItem(
                value: 'audit',
                child: Row(
                  children: [
                    Icon(Icons.history_rounded, size: 18),
                    SizedBox(width: 8),
                    Text('Audit Trail'),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: RepaintBoundary(
          key: _exportKey,
          child: Container(
            color: AppTheme.backgroundLight,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header Banner
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [AppTheme.primary, AppTheme.secondary],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        padding: const EdgeInsets.all(6),
                        child: Image.asset(
                          'assets/images/awash_logo-1784852610292.png',
                          fit: BoxFit.contain,
                          semanticLabel: 'Awash Bank official logo',
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              task['title']?.toString() ?? '',
                              style: theme.textTheme.titleMedium?.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                _headerChip(priority, _priorityColor(priority)),
                                const SizedBox(width: 6),
                                _headerChip(status, _statusColor(status)),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // Employee Information Section
                _sectionCard(
                  theme,
                  'Employee Information',
                  Icons.person_rounded,
                  AppTheme.primary,
                  [
                    ...assignments.map(
                      (a) => Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              CircleAvatar(
                                radius: 18,
                                backgroundColor: AppTheme.primaryContainer,
                                child: Text(
                                  (a['employee_name']?.toString() ?? 'E')
                                      .substring(0, 1)
                                      .toUpperCase(),
                                  style: const TextStyle(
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
                                      a['employee_name']?.toString() ?? '',
                                      style: theme.textTheme.bodyMedium
                                          ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                          ),
                                    ),
                                    Text(
                                      'Staff ID: ${a['employee_username']?.toString() ?? ''}',
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                            color: AppTheme.textSecondary,
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                              _statusBadge(
                                a['status']?.toString() ?? 'Pending',
                                _statusColor(a['status']?.toString() ?? ''),
                              ),
                            ],
                          ),
                          if (assignments.indexOf(a) < assignments.length - 1)
                            const Divider(height: 16),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // Task Information Section
                _sectionCard(
                  theme,
                  'Task Information',
                  Icons.assignment_rounded,
                  Colors.deepOrange,
                  [
                    _infoRow(
                      theme,
                      'Task Name',
                      task['title']?.toString() ?? '-',
                    ),
                    _infoRow(
                      theme,
                      'Task Type',
                      task['task_type']?.toString() ?? '-',
                    ),
                    if (isEkub && ekubName != null && ekubName.isNotEmpty)
                      _infoRow(
                        theme,
                        'Ekub Name',
                        ekubName,
                        valueColor: AppTheme.primary,
                      ),
                    _infoRow(
                      theme,
                      'Priority',
                      priority,
                      valueColor: _priorityColor(priority),
                    ),
                    _infoRow(
                      theme,
                      'Status',
                      status,
                      valueColor: _statusColor(status),
                    ),
                    _infoRow(
                      theme,
                      'Start Date',
                      _fmtDt(task['start_datetime']?.toString()),
                    ),
                    _infoRow(
                      theme,
                      'Due Date',
                      _fmtDt(task['due_datetime']?.toString()),
                    ),
                    if ((task['description']?.toString() ?? '').isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        'Description / Instructions',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: AppTheme.textSecondary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AppTheme.backgroundLight,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.grey.shade200),
                        ),
                        child: Text(
                          task['description']?.toString() ?? '',
                          style: theme.textTheme.bodyMedium,
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 12),

                // Assignment Information Section
                _sectionCard(
                  theme,
                  'Assignment Information',
                  Icons.manage_accounts_rounded,
                  Colors.teal,
                  [
                    _infoRow(
                      theme,
                      'Assigned By',
                      task['assigned_by_name']?.toString() ?? 'Branch Manager',
                    ),
                    _infoRow(
                      theme,
                      'Assigned Date',
                      _fmtDt(task['created_at']?.toString()),
                    ),
                    if ((task['last_updated_by']?.toString() ?? '').isNotEmpty)
                      _infoRow(
                        theme,
                        'Last Updated By',
                        task['last_updated_by']?.toString() ?? '-',
                      ),
                    if ((task['last_updated_at']?.toString() ?? '').isNotEmpty)
                      _infoRow(
                        theme,
                        'Last Updated',
                        _fmtDt(task['last_updated_at']?.toString()),
                      ),
                  ],
                ),
                const SizedBox(height: 12),

                // Employee Responses Section
                if (assignments.any((a) => a['response'] != null)) ...[
                  _sectionCard(
                    theme,
                    'Employee Responses',
                    Icons.rate_review_rounded,
                    Colors.purple,
                    [
                      ...assignments.where((a) => a['response'] != null).map((
                        a,
                      ) {
                        final resp = a['response'] as Map<String, dynamic>;
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              a['employee_name']?.toString() ?? '',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 4),
                            _infoRow(
                              theme,
                              'Status',
                              resp['completion_status']?.toString() ?? '-',
                              valueColor: _statusColor(
                                resp['completion_status']?.toString() ?? '',
                              ),
                            ),
                            if ((resp['completion_note']?.toString() ?? '')
                                .isNotEmpty)
                              _infoRow(
                                theme,
                                'Note',
                                resp['completion_note']?.toString() ?? '-',
                              ),
                            if ((resp['completed_at']?.toString() ?? '')
                                .isNotEmpty)
                              _infoRow(
                                theme,
                                'Completed At',
                                _fmtDt(resp['completed_at']?.toString()),
                              ),
                            if (assignments
                                    .where((a) => a['response'] != null)
                                    .toList()
                                    .indexOf(a) <
                                assignments
                                        .where((a) => a['response'] != null)
                                        .length -
                                    1)
                              const Divider(height: 16),
                          ],
                        );
                      }),
                    ],
                  ),
                  const SizedBox(height: 12),
                ],

                // Audit Trail Section
                if (_showAudit) ...[
                  _sectionCard(
                    theme,
                    'Audit Trail',
                    Icons.history_rounded,
                    Colors.blueGrey,
                    [
                      if (_isLoadingAudit)
                        const Center(
                          child: CircularProgressIndicator(
                            color: AppTheme.primary,
                          ),
                        )
                      else if (_auditLog.isEmpty)
                        Text(
                          'No audit records found.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: AppTheme.textSecondary,
                          ),
                        )
                      else
                        ..._auditLog.map(
                          (log) => Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  width: 8,
                                  height: 8,
                                  margin: const EdgeInsets.only(top: 5),
                                  decoration: const BoxDecoration(
                                    color: AppTheme.primary,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '${log['action']?.toString().toUpperCase() ?? ''} by ${log['performed_by_name']?.toString() ?? ''}',
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                              fontWeight: FontWeight.w700,
                                            ),
                                      ),
                                      if ((log['notes']?.toString() ?? '')
                                          .isNotEmpty)
                                        Text(
                                          log['notes']?.toString() ?? '',
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                                color: AppTheme.textSecondary,
                                              ),
                                        ),
                                      Text(
                                        _fmtDt(log['performed_at']?.toString()),
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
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
                    ],
                  ),
                  const SizedBox(height: 12),
                ],

                // Export Buttons
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _exportAsPng,
                        icon: const Icon(Icons.image_rounded, size: 18),
                        label: const Text('Export PNG'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppTheme.primary,
                          side: const BorderSide(color: AppTheme.primary),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () =>
                            setState(() => _showAudit = !_showAudit),
                        icon: const Icon(Icons.history_rounded, size: 18),
                        label: Text(_showAudit ? 'Hide Audit' : 'Audit Trail'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.blueGrey,
                          side: const BorderSide(color: Colors.blueGrey),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _sectionCard(
    ThemeData theme,
    String title,
    IconData icon,
    Color color,
    List<Widget> children,
  ) {
    return Container(
      width: double.infinity,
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
                Icon(icon, color: color, size: 18),
                const SizedBox(width: 8),
                Text(
                  title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: children,
            ),
          ),
        ],
      ),
    );
  }

  Widget _infoRow(
    ThemeData theme,
    String label,
    String value, {
    Color? valueColor,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 110,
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

  Widget _headerChip(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: Colors.white.withAlpha(40),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withAlpha(100)),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: Colors.white,
          fontSize: 10,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  Widget _statusBadge(String label, Color color) {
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
}
