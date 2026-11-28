import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:share_plus/share_plus.dart';

import '../../services/supabase_service.dart';
import '../../theme/app_theme.dart';

class TaskAssignmentReportScreen extends StatefulWidget {
  const TaskAssignmentReportScreen({super.key});

  @override
  State<TaskAssignmentReportScreen> createState() =>
      _TaskAssignmentReportScreenState();
}

class _TaskAssignmentReportScreenState
    extends State<TaskAssignmentReportScreen> {
  // Filters
  DateTime? _dateFrom;
  DateTime? _dateTo;
  String? _selectedEmployee;
  String? _selectedStatus;

  bool _isLoading = false;
  bool _hasGenerated = false;
  bool _isSharing = false;

  List<Map<String, dynamic>> _allRows = [];
  List<Map<String, dynamic>> _filteredRows = [];
  List<String> _employeeNames = [];

  final GlobalKey _reportKey = GlobalKey();
  final ScrollController _scrollController = ScrollController();

  static const List<String> _statusOptions = [
    'All',
    'Pending',
    'In Progress',
    'Completed',
    'Expired',
  ];

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _dateFrom = DateTime(now.year, now.month, 1);
    _dateTo = now;
    _loadEmployees();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadEmployees() async {
    try {
      final tasks = await SupabaseService.instance.getAllTasksForManager();
      final names = <String>{};
      for (final task in tasks) {
        final assignments = (task['assignments'] as List<dynamic>? ?? [])
            .cast<Map<String, dynamic>>();
        for (final a in assignments) {
          final name = a['employee_name']?.toString() ?? '';
          if (name.isNotEmpty) names.add(name);
        }
      }
      if (mounted) {
        setState(() => _employeeNames = names.toList()..sort());
      }
    } catch (_) {}
  }

  Future<void> _generateReport() async {
    setState(() {
      _isLoading = true;
      _hasGenerated = true;
    });
    try {
      final tasks = await SupabaseService.instance.getAllTasksForManager();
      final rows = <Map<String, dynamic>>[];

      for (final task in tasks) {
        final assignments = (task['assignments'] as List<dynamic>? ?? [])
            .cast<Map<String, dynamic>>();
        if (assignments.isEmpty) {
          // Task with no assignments
          final baseRow = _buildRow(task, null);
          rows.addAll(_expandEkubRows(baseRow));
        } else {
          for (final a in assignments) {
            final baseRow = _buildRow(task, a);
            rows.addAll(_expandEkubRows(baseRow));
          }
        }
      }

      // Apply filters
      final fromStr = _dateFrom != null ? _fmtDateDb(_dateFrom!) : null;
      final toStr = _dateTo != null ? _fmtDateDb(_dateTo!) : null;

      final filtered = rows.where((row) {
        // Date filter on assigned_date
        final assignedDate = row['assigned_date']?.toString() ?? '';
        if (fromStr != null && assignedDate.isNotEmpty) {
          if (assignedDate.compareTo(fromStr) < 0) return false;
        }
        if (toStr != null && assignedDate.isNotEmpty) {
          if (assignedDate.compareTo(toStr) > 0) return false;
        }
        // Employee filter
        if (_selectedEmployee != null && _selectedEmployee!.isNotEmpty) {
          final empName = row['employee_name']?.toString() ?? '';
          if (!empName.toLowerCase().contains(
            _selectedEmployee!.toLowerCase(),
          )) {
            return false;
          }
        }
        // Status filter
        if (_selectedStatus != null &&
            _selectedStatus != 'All' &&
            _selectedStatus!.isNotEmpty) {
          final status = row['assignment_status']?.toString() ?? '';
          final taskStatus = row['task_status']?.toString() ?? '';
          if (status != _selectedStatus && taskStatus != _selectedStatus) {
            return false;
          }
        }
        return true;
      }).toList();

      if (mounted) {
        setState(() {
          _allRows = rows;
          _filteredRows = filtered;
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Error generating report: $e')));
      }
    }
    if (mounted) setState(() => _isLoading = false);
  }

  Map<String, dynamic> _buildRow(
    Map<String, dynamic> task,
    Map<String, dynamic>? assignment,
  ) {
    final response = assignment?['response'] as Map<String, dynamic>?;
    return {
      'task_id': task['id']?.toString() ?? '',
      'task_title': task['title']?.toString() ?? '',
      'task_type': task['task_type']?.toString() ?? '',
      'task_description': task['description']?.toString() ?? '',
      'assigned_by': task['assigned_by']?.toString() ?? '',
      'assigned_date': _extractDate(
        assignment?['assigned_at']?.toString() ??
            task['created_at']?.toString() ??
            '',
      ),
      'due_date': _extractDate(task['due_datetime']?.toString() ?? ''),
      'task_status': task['status']?.toString() ?? '',
      'employee_name': assignment?['employee_name']?.toString() ?? '',
      'staff_id': assignment?['employee_username']?.toString() ?? '',
      'assignment_status': assignment?['status']?.toString() ?? '',
      'completion_date': _extractDate(
        response?['submitted_at']?.toString() ?? '',
      ),
      'remarks':
          response?['remarks']?.toString() ??
          assignment?['remarks']?.toString() ??
          '',
      'ekub_name': task['ekub_name']?.toString() ?? '',
    };
  }

  /// Expand a single row into multiple rows if task_type == 'Ekub' and
  /// ekub_name contains multiple Ekubs separated by ' | '.
  List<Map<String, dynamic>> _expandEkubRows(Map<String, dynamic> row) {
    final taskType = row['task_type']?.toString() ?? '';
    if (taskType != 'Ekub') {
      // Non-Ekub task: single row, ekub_name left blank
      return [Map<String, dynamic>.from(row)..['ekub_name'] = ''];
    }
    final ekubRaw = row['ekub_name']?.toString() ?? '';
    if (ekubRaw.isEmpty) {
      return [Map<String, dynamic>.from(row)];
    }
    final ekubs = ekubRaw
        .split('|')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    if (ekubs.isEmpty) {
      return [Map<String, dynamic>.from(row)];
    }
    return ekubs
        .map((ekub) => Map<String, dynamic>.from(row)..['ekub_name'] = ekub)
        .toList();
  }

  String _extractDate(String dateTimeStr) {
    if (dateTimeStr.isEmpty) return '';
    try {
      final dt = DateTime.parse(dateTimeStr);
      return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
    } catch (_) {
      if (dateTimeStr.length >= 10) return dateTimeStr.substring(0, 10);
      return dateTimeStr;
    }
  }

  String _fmtDateDb(DateTime dt) =>
      '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';

  String _fmtDateDisplay(DateTime dt) =>
      '${dt.month.toString().padLeft(2, '0')}/${dt.day.toString().padLeft(2, '0')}/${dt.year}';

  Future<void> _pickDate(bool isFrom) async {
    final initial = isFrom
        ? (_dateFrom ?? DateTime.now())
        : (_dateTo ?? DateTime.now());
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2024),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      builder: (ctx, child) => Theme(
        data: Theme.of(ctx).copyWith(
          colorScheme: const ColorScheme.light(primary: AppTheme.primary),
        ),
        child: child!,
      ),
    );
    if (picked != null && mounted) {
      setState(() {
        if (isFrom) {
          _dateFrom = picked;
        } else {
          _dateTo = picked;
        }
      });
    }
  }

  Future<void> _takeScreenshot() async {
    if (!_hasGenerated) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please generate a report first')),
      );
      return;
    }
    setState(() => _isSharing = true);
    try {
      // Render the full report content off-screen at full size for complete capture
      final screenWidth = MediaQuery.of(context).size.width;
      final captureWidth = screenWidth > 700 ? screenWidth : 700.0;

      final repaintKey = GlobalKey();
      final fullWidget = RepaintBoundary(
        key: repaintKey,
        child: Material(
          color: Colors.white,
          child: SizedBox(width: captureWidth, child: _buildReportCard()),
        ),
      );

      // Insert into overlay to render off-screen
      final overlayEntry = OverlayEntry(
        builder: (_) =>
            Positioned(left: -10000, top: -10000, child: fullWidget),
      );
      Overlay.of(context).insert(overlayEntry);

      // Wait for layout
      await Future.delayed(const Duration(milliseconds: 300));

      Uint8List? bytes;
      try {
        final boundary =
            repaintKey.currentContext?.findRenderObject()
                as RenderRepaintBoundary?;
        if (boundary != null) {
          final image = await boundary.toImage(pixelRatio: 3.0);
          final byteData = await image.toByteData(
            format: ui.ImageByteFormat.png,
          );
          bytes = byteData?.buffer.asUint8List();
        }
      } finally {
        overlayEntry.remove();
      }

      if (bytes == null || bytes.isEmpty) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Screenshot failed. Please try again.'),
            ),
          );
        }
        setState(() => _isSharing = false);
        return;
      }

      final xFile = XFile.fromData(
        bytes,
        mimeType: 'image/png',
        name: 'Task_Assignment_Report.png',
      );
      await SharePlus.instance.share(
        ShareParams(
          files: [xFile],
          text:
              'Task Assignment Report - ${SupabaseService.instance.currentUser?.branch ?? 'Branch'}',
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Screenshot failed: $e')));
      }
    }
    if (mounted) setState(() => _isSharing = false);
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'Completed':
        return const Color(0xFF1B5E20);
      case 'In Progress':
        return AppTheme.primary;
      case 'Pending':
        return const Color(0xFFF57F17);
      case 'Expired':
        return const Color(0xFFC62828);
      default:
        return const Color(0xFF9E9E9E);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.backgroundLight,
      appBar: AppBar(
        backgroundColor: AppTheme.primary,
        foregroundColor: Colors.white,
        iconTheme: const IconThemeData(color: Colors.white),
        title: Text(
          'Task Assignment Report',
          style: GoogleFonts.ibmPlexSans(
            color: Colors.white,
            fontWeight: FontWeight.w700,
            fontSize: 16,
          ),
        ),
        actions: [
          if (_hasGenerated && _filteredRows.isNotEmpty)
            PopupMenuButton<String>(
              icon: const Icon(Icons.download_rounded, color: Colors.white),
              tooltip: 'Export',
              onSelected: (v) {
                if (v == 'screenshot') _takeScreenshot();
              },
              itemBuilder: (_) => [
                const PopupMenuItem(
                  value: 'screenshot',
                  child: Row(
                    children: [
                      Icon(Icons.share_outlined, size: 18),
                      SizedBox(width: 8),
                      Text('Screenshot / Share'),
                    ],
                  ),
                ),
              ],
            ),
        ],
      ),
      body: SingleChildScrollView(
        controller: _scrollController,
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildFilterCard(),
            const SizedBox(height: 12),
            // Generate button
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _isLoading ? null : _generateReport,
                icon: _isLoading
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2,
                        ),
                      )
                    : const Icon(Icons.assignment_rounded, size: 20),
                label: Text(
                  _isLoading ? 'Generating...' : 'Generate Report',
                  style: GoogleFonts.ibmPlexSans(
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  elevation: 2,
                ),
              ),
            ),
            // Screenshot/Share buttons
            if (_hasGenerated && !_isLoading) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _isSharing ? null : _takeScreenshot,
                      icon: _isSharing
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.camera_alt_outlined, size: 18),
                      label: Text(
                        'Take Screenshot',
                        style: GoogleFonts.ibmPlexSans(
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppTheme.primary,
                        side: BorderSide(color: AppTheme.primary),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: _isSharing ? null : _takeScreenshot,
                      icon: const Icon(Icons.share_outlined, size: 18),
                      label: Text(
                        'Share Screenshot',
                        style: GoogleFonts.ibmPlexSans(
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFFF8C00),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 12),
            if (_hasGenerated)
              RepaintBoundary(key: _reportKey, child: _buildReportCard()),
          ],
        ),
      ),
    );
  }

  Widget _buildFilterCard() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE5E7EB)),
        boxShadow: [
          BoxShadow(
            color: AppTheme.cardShadowColor,
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Report Filters',
            style: GoogleFonts.ibmPlexSans(
              fontWeight: FontWeight.w700,
              fontSize: 14,
              color: AppTheme.textPrimary,
            ),
          ),
          const SizedBox(height: 12),
          // Date range
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _filterLabel('From Date'),
                    const SizedBox(height: 4),
                    _dateButton(
                      _dateFrom != null
                          ? _fmtDateDisplay(_dateFrom!)
                          : 'Select',
                      () => _pickDate(true),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _filterLabel('To Date'),
                    const SizedBox(height: 4),
                    _dateButton(
                      _dateTo != null ? _fmtDateDisplay(_dateTo!) : 'Select',
                      () => _pickDate(false),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          // Employee filter
          _filterLabel('Employee'),
          const SizedBox(height: 4),
          DropdownButtonFormField<String>(
            initialValue: _selectedEmployee,
            decoration: _inputDec('All Employees'),
            isExpanded: true,
            items: [
              const DropdownMenuItem(value: null, child: Text('All Employees')),
              ..._employeeNames.map(
                (n) => DropdownMenuItem(
                  value: n,
                  child: Text(n, overflow: TextOverflow.ellipsis),
                ),
              ),
            ],
            onChanged: (v) => setState(() => _selectedEmployee = v),
          ),
          const SizedBox(height: 10),
          // Status filter
          _filterLabel('Task Status'),
          const SizedBox(height: 4),
          DropdownButtonFormField<String>(
            initialValue: _selectedStatus ?? 'All',
            decoration: _inputDec('All Statuses'),
            isExpanded: true,
            items: _statusOptions
                .map(
                  (s) => DropdownMenuItem(
                    value: s,
                    child: Text(s, overflow: TextOverflow.ellipsis),
                  ),
                )
                .toList(),
            onChanged: (v) => setState(() => _selectedStatus = v),
          ),
        ],
      ),
    );
  }

  Widget _buildReportCard() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.primary, width: 2),
        boxShadow: [
          BoxShadow(
            color: AppTheme.cardShadowColor,
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildReportHeader(),
          _isLoading
              ? const Padding(
                  padding: EdgeInsets.all(32),
                  child: Center(
                    child: CircularProgressIndicator(color: AppTheme.primary),
                  ),
                )
              : _buildReportTable(),
        ],
      ),
    );
  }

  Widget _buildReportHeader() {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(10)),
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              flex: 3,
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  border: Border(right: BorderSide(color: AppTheme.primary)),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Image.asset(
                      'assets/images/awash_logo-1784852610292.png',
                      height: 48,
                      fit: BoxFit.contain,
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              flex: 4,
              child: Column(
                children: [
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    color: AppTheme.primary,
                    child: Text(
                      'Awash Bank S.C',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.ibmPlexSans(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    color: const Color(0xFFFF8C00),
                    child: Text(
                      SupabaseService.instance.currentUser?.branch ?? 'Branch',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.ibmPlexSans(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                      ),
                    ),
                  ),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    color: AppTheme.primary,
                    child: Text(
                      'Task Assignment Report',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.ibmPlexSans(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              flex: 3,
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  border: Border(left: BorderSide(color: AppTheme.primary)),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      'Date Range',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.ibmPlexSans(
                        color: AppTheme.textSecondary,
                        fontSize: 9,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _dateFrom != null ? _fmtDateDisplay(_dateFrom!) : 'All',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.ibmPlexSans(
                        color: const Color(0xFFFF8C00),
                        fontWeight: FontWeight.w700,
                        fontSize: 9,
                      ),
                    ),
                    Text(
                      'to',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.ibmPlexSans(
                        color: AppTheme.textSecondary,
                        fontSize: 8,
                      ),
                    ),
                    Text(
                      _dateTo != null ? _fmtDateDisplay(_dateTo!) : 'All',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.ibmPlexSans(
                        color: const Color(0xFFFF8C00),
                        fontWeight: FontWeight.w700,
                        fontSize: 9,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildReportTable() {
    if (_filteredRows.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            const Icon(
              Icons.assignment_outlined,
              size: 48,
              color: Color(0xFFBDBDBD),
            ),
            const SizedBox(height: 8),
            Text(
              'No task assignments found for the selected filters.',
              textAlign: TextAlign.center,
              style: GoogleFonts.ibmPlexSans(
                color: AppTheme.textSecondary,
                fontSize: 13,
              ),
            ),
          ],
        ),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Summary chips
        Container(
          color: const Color(0xFFF0F4FF),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            children: [
              _summaryChip(
                'Total',
                '${_filteredRows.length}',
                AppTheme.primary,
              ),
              const SizedBox(width: 6),
              _summaryChip(
                'Pending',
                '${_filteredRows.where((r) => r['assignment_status'] == 'Pending' || r['task_status'] == 'Pending').length}',
                const Color(0xFFF57F17),
              ),
              const SizedBox(width: 6),
              _summaryChip(
                'Active',
                '${_filteredRows.where((r) => r['assignment_status'] == 'In Progress' || r['task_status'] == 'In Progress').length}',
                AppTheme.primary,
              ),
              const SizedBox(width: 6),
              _summaryChip(
                'Done',
                '${_filteredRows.where((r) => r['assignment_status'] == 'Completed' || r['task_status'] == 'Completed').length}',
                const Color(0xFF1B5E20),
              ),
            ],
          ),
        ),
        // Table
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 600),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Header row
                Container(
                  color: Colors.black,
                  child: Row(
                    children: [
                      _hCell('S.No', width: 44),
                      _hCell('Assigned Staff', width: 160),
                      _hCell('Task Type', width: 120),
                      _hCell('Date of Assignment', width: 130),
                      _hCell('Ekub Name', width: 160),
                    ],
                  ),
                ),
                // Data rows
                ...List.generate(_filteredRows.length, (i) {
                  final row = _filteredRows[i];
                  final isEven = i % 2 == 0;
                  final taskType = row['task_type']?.toString() ?? '';
                  final isEkub = taskType == 'Ekub';
                  final ekubName = isEkub
                      ? (row['ekub_name']?.toString() ?? '')
                      : '';
                  // Format assigned_date as MM/DD/YYYY for display
                  final assignedDateRaw =
                      row['assigned_date']?.toString() ?? '';
                  final assignedDateDisplay = _formatDateForDisplay(
                    assignedDateRaw,
                  );
                  return Container(
                    color: isEven ? Colors.white : const Color(0xFFF0F4FF),
                    child: Row(
                      children: [
                        _dCell('${i + 1}', width: 44, center: true),
                        _dCell(
                          row['employee_name']?.toString() ?? '',
                          width: 160,
                          color: AppTheme.primary,
                          bold: true,
                        ),
                        _dCell(taskType, width: 120),
                        _dCell(assignedDateDisplay, width: 130, center: true),
                        _dCell(ekubName, width: 160),
                      ],
                    ),
                  );
                }),
              ],
            ),
          ),
        ),
        // Footer
        Container(
          width: double.infinity,
          color: AppTheme.primary,
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 12),
          child: Text(
            'Total Assignments: ${_filteredRows.length}  |  Generated: ${_fmtDateDisplay(DateTime.now())}',
            textAlign: TextAlign.center,
            style: GoogleFonts.ibmPlexSans(
              color: Colors.white,
              fontWeight: FontWeight.w600,
              fontSize: 11,
            ),
          ),
        ),
        const SizedBox(height: 8),
      ],
    );
  }

  /// Formats a yyyy-MM-dd string to MM/DD/YYYY for display.
  String _formatDateForDisplay(String dateStr) {
    if (dateStr.isEmpty) return '';
    try {
      final dt = DateTime.parse(dateStr);
      return '${dt.month.toString().padLeft(2, '0')}/${dt.day.toString().padLeft(2, '0')}/${dt.year}';
    } catch (_) {
      return dateStr;
    }
  }

  Widget _summaryChip(String label, String value, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withAlpha(26),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withAlpha(77)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: GoogleFonts.ibmPlexSans(
              color: color,
              fontSize: 10,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(width: 4),
          Text(
            value,
            style: GoogleFonts.ibmPlexSans(
              color: color,
              fontSize: 11,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }

  Widget _hCell(String text, {required double width}) {
    return SizedBox(
      width: width,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 4),
        decoration: const BoxDecoration(
          border: Border(
            right: BorderSide(color: Color(0xFF333333), width: 0.5),
          ),
        ),
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: GoogleFonts.ibmPlexSans(
            color: Colors.white,
            fontWeight: FontWeight.w700,
            fontSize: 10,
          ),
        ),
      ),
    );
  }

  Widget _dCell(
    String text, {
    required double width,
    Color? color,
    bool bold = false,
    bool center = false,
  }) {
    return SizedBox(
      width: width,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        decoration: const BoxDecoration(
          border: Border(
            bottom: BorderSide(color: Color(0xFFE5E7EB), width: 0.5),
            right: BorderSide(color: Color(0xFFE5E7EB), width: 0.5),
          ),
        ),
        child: Text(
          text,
          textAlign: center ? TextAlign.center : TextAlign.left,
          overflow: TextOverflow.ellipsis,
          maxLines: 1,
          softWrap: false,
          style: GoogleFonts.ibmPlexSans(
            color: color ?? AppTheme.textPrimary,
            fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
            fontSize: 10,
          ),
        ),
      ),
    );
  }

  Widget _statusDCell(String status, {required double width}) {
    final color = _statusColor(status);
    return SizedBox(
      width: width,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        decoration: const BoxDecoration(
          border: Border(
            bottom: BorderSide(color: Color(0xFFE5E7EB), width: 0.5),
            right: BorderSide(color: Color(0xFFE5E7EB), width: 0.5),
          ),
        ),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
          decoration: BoxDecoration(
            color: color.withAlpha(26),
            borderRadius: BorderRadius.circular(4),
            border: Border.all(color: color.withAlpha(77)),
          ),
          child: Text(
            status,
            textAlign: TextAlign.center,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.ibmPlexSans(
              color: color,
              fontWeight: FontWeight.w700,
              fontSize: 9,
            ),
          ),
        ),
      ),
    );
  }

  Widget _filterLabel(String text) {
    return Text(
      text,
      style: GoogleFonts.ibmPlexSans(
        fontWeight: FontWeight.w600,
        fontSize: 12,
        color: AppTheme.textSecondary,
      ),
    );
  }

  InputDecoration _inputDec(String hint) {
    return InputDecoration(
      hintText: hint,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: Color(0xFFD1D5DB)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: AppTheme.primary, width: 2),
      ),
    );
  }

  Widget _dateButton(String label, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          border: Border.all(color: const Color(0xFFD1D5DB)),
          borderRadius: BorderRadius.circular(8),
          color: const Color(0xFFF0F4FF),
        ),
        child: Row(
          children: [
            const Icon(
              Icons.calendar_today_outlined,
              size: 14,
              color: AppTheme.primary,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                label,
                style: GoogleFonts.ibmPlexSans(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: AppTheme.textPrimary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
