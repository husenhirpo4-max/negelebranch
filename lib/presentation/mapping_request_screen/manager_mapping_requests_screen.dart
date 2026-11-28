import 'dart:async';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../services/supabase_service.dart';
import '../../theme/app_theme.dart';

import 'mapping_request_export_web.dart'
    if (dart.library.io) 'mapping_request_export_io.dart';

class ManagerMappingRequestsScreen extends StatefulWidget {
  const ManagerMappingRequestsScreen({super.key});

  @override
  State<ManagerMappingRequestsScreen> createState() =>
      _ManagerMappingRequestsScreenState();
}

class _ManagerMappingRequestsScreenState
    extends State<ManagerMappingRequestsScreen> {
  List<Map<String, dynamic>> _allRequests = [];
  List<Map<String, dynamic>> _filtered = [];
  bool _isLoading = false;
  String? _error;
  bool _isCapturing = false;

  // Date-based display — default to today
  late DateTime _selectedDate;
  bool _showAllDates = false;

  // Filters
  String _searchStaff = '';
  String _filterActivity = 'All';
  String _filterStatus = 'All';
  String _filterBranch = 'All';
  final String _filterEmployee = 'All';
  String _filterTeam = 'All';

  final GlobalKey _reportKey = GlobalKey();
  OverlayEntry? _overlayEntry;
  dynamic _realtimeChannel;

  final TextEditingController _searchController = TextEditingController();

  StaffUser? get _currentUser => SupabaseService.instance.currentUser;
  bool get _isManager =>
      (_currentUser?.isManager ?? false) ||
      (_currentUser?.isSuperAdmin ?? false);

  @override
  void initState() {
    super.initState();
    _selectedDate = DateTime.now();
    _loadData();
    _subscribeRealtime();
  }

  @override
  void dispose() {
    _removeOverlay();
    _realtimeChannel?.unsubscribe();
    _searchController.dispose();
    super.dispose();
  }

  void _removeOverlay() {
    _overlayEntry?.remove();
    _overlayEntry = null;
  }

  void _subscribeRealtime() {
    _realtimeChannel = SupabaseService.instance.subscribeToAllChanges(
      _loadData,
    );
  }

  Future<void> _loadData() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final data = await SupabaseService.instance.getMappingRequests();
      if (mounted) {
        setState(() {
          _allRequests = data;
          _isLoading = false;
          _applyFilters();
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = 'Failed to load mapping reports';
          _isLoading = false;
        });
      }
    }
  }

  String get _selectedDateStr {
    return '${_selectedDate.year}-${_selectedDate.month.toString().padLeft(2, '0')}-${_selectedDate.day.toString().padLeft(2, '0')}';
  }

  void _applyFilters() {
    _filtered = _allRequests.where((r) {
      final name = (r['employee_name'] ?? '').toString().toLowerCase();
      final activity = (r['activity_type'] ?? '').toString();
      final status = (r['status'] ?? '').toString();
      final dateStr = (r['submission_date'] ?? '').toString();
      final branch = (r['branch'] ?? '').toString();
      final team = (r['team'] ?? '').toString();

      // Date filter — show only selected date unless "show all" is toggled
      if (!_showAllDates) {
        if (dateStr != _selectedDateStr) return false;
      }

      if (_searchStaff.isNotEmpty &&
          !name.contains(_searchStaff.toLowerCase())) {
        return false;
      }
      if (_filterActivity != 'All' && activity != _filterActivity) {
        return false;
      }
      if (_filterStatus != 'All' && status != _filterStatus) {
        return false;
      }
      if (_filterBranch != 'All' && branch != _filterBranch) {
        return false;
      }
      if (_filterEmployee != 'All' &&
          !name.contains(_filterEmployee.toLowerCase())) {
        return false;
      }
      if (_filterTeam != 'All' && team != _filterTeam) {
        return false;
      }
      return true;
    }).toList();
  }

  List<String> get _activityOptions {
    final types =
        _allRequests
            .map((r) => r['activity_type']?.toString() ?? '')
            .where((s) => s.isNotEmpty)
            .toSet()
            .toList()
          ..sort();
    return ['All', ...types];
  }

  List<String> get _branchOptions {
    final branches =
        _allRequests
            .map((r) => r['branch']?.toString() ?? '')
            .where((s) => s.isNotEmpty)
            .toSet()
            .toList()
          ..sort();
    return ['All', ...branches];
  }

  List<String> get _teamOptions {
    final teams =
        _allRequests
            .map((r) => r['team']?.toString() ?? '')
            .where((s) => s.isNotEmpty)
            .toSet()
            .toList()
          ..sort();
    return ['All', ...teams];
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2024),
      lastDate: DateTime.now().add(const Duration(days: 1)),
      builder: (ctx, child) => Theme(
        data: Theme.of(ctx).copyWith(
          colorScheme: const ColorScheme.light(primary: AppTheme.primary),
        ),
        child: child!,
      ),
    );
    if (picked != null && mounted) {
      setState(() {
        _selectedDate = picked;
        _showAllDates = false;
        _applyFilters();
      });
    }
  }

  void _goToPreviousDay() {
    setState(() {
      _selectedDate = _selectedDate.subtract(const Duration(days: 1));
      _showAllDates = false;
      _applyFilters();
    });
  }

  void _goToNextDay() {
    final tomorrow = DateTime.now().add(const Duration(days: 1));
    if (_selectedDate.isBefore(tomorrow)) {
      setState(() {
        _selectedDate = _selectedDate.add(const Duration(days: 1));
        _showAllDates = false;
        _applyFilters();
      });
    }
  }

  void _goToToday() {
    setState(() {
      _selectedDate = DateTime.now();
      _showAllDates = false;
      _applyFilters();
    });
  }

  String _formatDate(String? dateStr) {
    if (dateStr == null || dateStr.isEmpty) return '-';
    try {
      final d = DateTime.parse(dateStr);
      return '${d.month}/${d.day}/${d.year}';
    } catch (_) {
      return dateStr;
    }
  }

  String _formatDetails(dynamic details) {
    if (details == null) return '-';
    if (details is Map) {
      return details.entries
          .map((e) => '${_camelLabel(e.key.toString())}: ${e.value}')
          .join(', ');
    }
    return details.toString();
  }

  String _camelLabel(String key) {
    return key
        .replaceAll('_', ' ')
        .split(' ')
        .map((w) => w.isEmpty ? '' : '${w[0].toUpperCase()}${w.substring(1)}')
        .join(' ');
  }

  // ─── Edit Mapping Report ─────────────────────────────────────────────────

  Future<void> _editMappingReport(Map<String, dynamic> record) async {
    if (!_isManager) return;
    final statusCtrl = TextEditingController(
      text: record['status']?.toString() ?? 'pending',
    );
    String selectedStatus = record['status']?.toString() ?? 'pending';
    final reasonCtrl = TextEditingController();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Row(
            children: [
              const Icon(Icons.edit_rounded, color: AppTheme.primary, size: 20),
              const SizedBox(width: 8),
              const Text('Edit Mapping Report'),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _infoRow(
                  'Employee',
                  record['employee_name']?.toString() ?? '-',
                ),
                _infoRow(
                  'Activity',
                  record['activity_type']?.toString() ?? '-',
                ),
                _infoRow('Date', record['submission_date']?.toString() ?? '-'),
                const SizedBox(height: 12),
                const Text(
                  'Status',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                ),
                const SizedBox(height: 6),
                DropdownButtonFormField<String>(
                  initialValue: selectedStatus,
                  decoration: const InputDecoration(
                    border: OutlineInputBorder(),
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                  ),
                  items: const [
                    DropdownMenuItem(value: 'pending', child: Text('Pending')),
                    DropdownMenuItem(
                      value: 'approved',
                      child: Text('Approved'),
                    ),
                    DropdownMenuItem(
                      value: 'rejected',
                      child: Text('Rejected'),
                    ),
                  ],
                  onChanged: (v) {
                    setDialogState(() => selectedStatus = v ?? 'pending');
                  },
                ),
                const SizedBox(height: 12),
                const Text(
                  'Reason for Edit',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: reasonCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    hintText: 'Enter reason for editing...',
                    border: OutlineInputBorder(),
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(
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
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primary,
              ),
              child: const Text(
                'Save Changes',
                style: TextStyle(color: Colors.white),
              ),
            ),
          ],
        ),
      ),
    );

    if (confirmed == true && mounted) {
      try {
        final recordId = record['id']?.toString() ?? '';
        if (recordId.isEmpty) return;

        final manager = _currentUser!;
        final now = DateTime.now();

        // Update the mapping request record
        await SupabaseService.instance.client
            .from('mapping_requests')
            .update({
              'status': selectedStatus,
              'updated_at': now.toIso8601String(),
              'updated_by': manager.username,
            })
            .eq('id', recordId);

        // Write audit trail
        await SupabaseService.instance.client.from('audit_log').insert({
          'action': 'edit_mapping_report',
          'table_name': 'mapping_requests',
          'record_id': recordId,
          'manager_username': manager.username,
          'manager_name': manager.fullName,
          'branch_name': manager.branch,
          'employee_name': record['employee_name']?.toString() ?? '',
          'original_values': {'status': record['status']},
          'new_values': {'status': selectedStatus},
          'reason': reasonCtrl.text.trim().isEmpty
              ? 'Status updated by manager'
              : reasonCtrl.text.trim(),
        });

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Mapping report updated successfully'),
              backgroundColor: AppTheme.success,
            ),
          );
          _loadData();
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Failed to update: $e'),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    }
    statusCtrl.dispose();
    reasonCtrl.dispose();
  }

  // ─── Delete Mapping Report ───────────────────────────────────────────────

  Future<void> _deleteMappingReport(Map<String, dynamic> record) async {
    if (!_isManager) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.delete_outline_rounded, color: Colors.red, size: 20),
            SizedBox(width: 8),
            Text('Delete Mapping Report'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Are you sure you want to delete this Mapping Report?',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            _infoRow('Employee', record['employee_name']?.toString() ?? '-'),
            _infoRow('Activity', record['activity_type']?.toString() ?? '-'),
            _infoRow('Date', record['submission_date']?.toString() ?? '-'),
            const SizedBox(height: 8),
            const Text(
              'This action cannot be undone.',
              style: TextStyle(color: Colors.red, fontSize: 12),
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
        final recordId = record['id']?.toString() ?? '';
        if (recordId.isEmpty) return;

        final manager = _currentUser!;
        final now = DateTime.now();

        // Write audit trail before deletion
        await SupabaseService.instance.client.from('audit_log').insert({
          'action': 'delete_mapping_report',
          'table_name': 'mapping_requests',
          'record_id': recordId,
          'manager_username': manager.username,
          'manager_name': manager.fullName,
          'branch_name': manager.branch,
          'employee_name': record['employee_name']?.toString() ?? '',
          'original_values': record,
          'new_values': null,
          'reason': 'Mapping report deleted by manager',
        });

        // Delete the record
        await SupabaseService.instance.client
            .from('mapping_requests')
            .delete()
            .eq('id', recordId);

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Mapping report deleted successfully'),
              backgroundColor: AppTheme.success,
            ),
          );
          _loadData();
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Failed to delete: $e'),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    }
  }

  Widget _infoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 80,
            child: Text(
              '$label:',
              style: const TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 12,
                color: Colors.grey,
              ),
            ),
          ),
          Expanded(child: Text(value, style: const TextStyle(fontSize: 12))),
        ],
      ),
    );
  }

  // ─── Screenshot ──────────────────────────────────────────────────────────

  Future<void> _captureScreenshot() async {
    if (_isCapturing) return;
    setState(() => _isCapturing = true);

    try {
      final boundary =
          _reportKey.currentContext?.findRenderObject()
              as RenderRepaintBoundary?;
      if (boundary == null) {
        setState(() => _isCapturing = false);
        return;
      }
      final image = await boundary.toImage(pixelRatio: 2.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) {
        setState(() => _isCapturing = false);
        return;
      }
      final bytes = byteData.buffer.asUint8List();
      final fileName =
          'mapping_reports_${DateTime.now().millisecondsSinceEpoch}.png';
      await saveOrShareFile(
        bytes: bytes,
        fileName: fileName,
        mimeType: 'image/png',
        shareText: 'Mapping Reports',
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Screenshot failed: $e')));
      }
    } finally {
      if (mounted) setState(() => _isCapturing = false);
    }
  }

  Future<void> _exportPdf() async {
    try {
      final bytes = await SupabaseService.instance.generateMappingRequestsPdf(
        _filtered,
      );
      final fileName =
          'mapping_reports_${DateTime.now().millisecondsSinceEpoch}.pdf';
      await saveOrShareFile(
        bytes: bytes,
        fileName: fileName,
        mimeType: 'application/pdf',
        shareText: 'Mapping Reports',
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('PDF export failed: $e')));
      }
    }
  }

  Future<void> _exportExcel() async {
    try {
      final bytes = await SupabaseService.instance.generateMappingRequestsExcel(
        _filtered,
      );
      final fileName =
          'mapping_reports_${DateTime.now().millisecondsSinceEpoch}.xlsx';
      await saveOrShareFile(
        bytes: bytes,
        fileName: fileName,
        mimeType:
            'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
        shareText: 'Mapping Reports',
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Excel export failed: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    // RBAC: only managers can access this screen
    if (!_isManager) {
      return Scaffold(
        backgroundColor: AppTheme.backgroundLight,
        appBar: AppBar(
          backgroundColor: AppTheme.primary,
          title: const Text(
            'Mapping Reports',
            style: TextStyle(color: Colors.white),
          ),
          iconTheme: const IconThemeData(color: Colors.white),
        ),
        body: const Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.lock_outline_rounded, size: 48, color: Colors.grey),
              SizedBox(height: 12),
              Text(
                'Access Restricted',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 16,
                  color: Colors.grey,
                ),
              ),
              SizedBox(height: 4),
              Text(
                'Only Managers can access Mapping Reports.',
                style: TextStyle(color: Colors.grey, fontSize: 13),
              ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: AppTheme.backgroundLight,
      appBar: AppBar(
        backgroundColor: AppTheme.primary,
        title: Text(
          'Mapping Reports',
          style: GoogleFonts.inter(
            color: Colors.white,
            fontWeight: FontWeight.w600,
            fontSize: 16,
          ),
        ),
        iconTheme: const IconThemeData(color: Colors.white),
        actions: [
          IconButton(
            onPressed: _loadData,
            icon: const Icon(Icons.refresh_rounded, color: Colors.white),
            tooltip: 'Refresh',
          ),
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert, color: Colors.white),
            onSelected: (v) {
              if (v == 'screenshot') _captureScreenshot();
              if (v == 'pdf') _exportPdf();
              if (v == 'excel') _exportExcel();
              if (v == 'all_dates') {
                setState(() {
                  _showAllDates = !_showAllDates;
                  _applyFilters();
                });
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'all_dates',
                child: Row(
                  children: [
                    Icon(
                      _showAllDates
                          ? Icons.calendar_today_rounded
                          : Icons.date_range_rounded,
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      _showAllDates ? 'Show Selected Date' : 'Show All Dates',
                    ),
                  ],
                ),
              ),
              const PopupMenuItem(
                value: 'screenshot',
                child: Row(
                  children: [
                    Icon(Icons.screenshot_monitor_rounded, size: 18),
                    SizedBox(width: 8),
                    Text('Screenshot'),
                  ],
                ),
              ),
              const PopupMenuItem(
                value: 'pdf',
                child: Row(
                  children: [
                    Icon(Icons.picture_as_pdf_rounded, size: 18),
                    SizedBox(width: 8),
                    Text('Export PDF'),
                  ],
                ),
              ),
              const PopupMenuItem(
                value: 'excel',
                child: Row(
                  children: [
                    Icon(Icons.table_chart_rounded, size: 18),
                    SizedBox(width: 8),
                    Text('Export Excel'),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            _buildDateNavigator(),
            _buildFilters(),
            _buildSummaryBar(),
            Expanded(
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null
                  ? _buildError()
                  : _filtered.isEmpty
                  ? _buildEmpty()
                  : _buildTable(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDateNavigator() {
    final isToday =
        _selectedDate.year == DateTime.now().year &&
        _selectedDate.month == DateTime.now().month &&
        _selectedDate.day == DateTime.now().day;

    return Container(
      color: const Color(0xFF0F2040),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(
        children: [
          IconButton(
            onPressed: _goToPreviousDay,
            icon: const Icon(
              Icons.chevron_left_rounded,
              color: Colors.white,
              size: 22,
            ),
            tooltip: 'Previous Day',
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
          ),
          Expanded(
            child: GestureDetector(
              onTap: _pickDate,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  vertical: 8,
                  horizontal: 12,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withAlpha(20),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
                      Icons.calendar_today_outlined,
                      color: Color(0xFFFF8C00),
                      size: 14,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      _showAllDates
                          ? 'All Dates'
                          : '${_selectedDate.day}/${_selectedDate.month}/${_selectedDate.year}',
                      style: GoogleFonts.inter(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
                    if (isToday && !_showAllDates) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFF8C00),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          'Today',
                          style: GoogleFonts.inter(
                            color: Colors.white,
                            fontSize: 9,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          IconButton(
            onPressed: _goToNextDay,
            icon: const Icon(
              Icons.chevron_right_rounded,
              color: Colors.white,
              size: 22,
            ),
            tooltip: 'Next Day',
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
          ),
          if (!isToday)
            TextButton(
              onPressed: _goToToday,
              child: Text(
                'Today',
                style: GoogleFonts.inter(
                  color: const Color(0xFFFF8C00),
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildFilters() {
    return Container(
      color: AppTheme.primary,
      padding: const EdgeInsets.all(12),
      child: Column(
        children: [
          // Search
          TextField(
            controller: _searchController,
            onChanged: (v) {
              setState(() {
                _searchStaff = v;
                _applyFilters();
              });
            },
            style: GoogleFonts.inter(color: Colors.white, fontSize: 13),
            decoration: InputDecoration(
              hintText: 'Search by employee name...',
              hintStyle: GoogleFonts.inter(color: Colors.white38, fontSize: 12),
              prefixIcon: const Icon(
                Icons.search,
                color: Colors.white38,
                size: 18,
              ),
              suffixIcon: _searchStaff.isNotEmpty
                  ? IconButton(
                      icon: const Icon(
                        Icons.clear,
                        color: Colors.white38,
                        size: 16,
                      ),
                      onPressed: () {
                        _searchController.clear();
                        setState(() {
                          _searchStaff = '';
                          _applyFilters();
                        });
                      },
                    )
                  : null,
              filled: true,
              fillColor: Colors.white.withAlpha(20),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: BorderSide.none,
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 10,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _buildDropdownFilter(
                  value: _filterActivity,
                  items: _activityOptions,
                  onChanged: (v) {
                    setState(() {
                      _filterActivity = v ?? 'All';
                      _applyFilters();
                    });
                  },
                  hint: 'Activity',
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildDropdownFilter(
                  value: _filterStatus,
                  items: const ['All', 'pending', 'approved', 'rejected'],
                  onChanged: (v) {
                    setState(() {
                      _filterStatus = v ?? 'All';
                      _applyFilters();
                    });
                  },
                  hint: 'Status',
                ),
              ),
            ],
          ),
          if (_branchOptions.length > 2 || _teamOptions.length > 2) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                if (_branchOptions.length > 2)
                  Expanded(
                    child: _buildDropdownFilter(
                      value: _filterBranch,
                      items: _branchOptions,
                      onChanged: (v) {
                        setState(() {
                          _filterBranch = v ?? 'All';
                          _applyFilters();
                        });
                      },
                      hint: 'Branch',
                    ),
                  ),
                if (_branchOptions.length > 2 && _teamOptions.length > 2)
                  const SizedBox(width: 8),
                if (_teamOptions.length > 2)
                  Expanded(
                    child: _buildDropdownFilter(
                      value: _filterTeam,
                      items: _teamOptions,
                      onChanged: (v) {
                        setState(() {
                          _filterTeam = v ?? 'All';
                          _applyFilters();
                        });
                      },
                      hint: 'Team',
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildDropdownFilter({
    required String value,
    required List<String> items,
    required ValueChanged<String?> onChanged,
    required String hint,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: Colors.white.withAlpha(20),
        borderRadius: BorderRadius.circular(8),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: value,
          isExpanded: true,
          dropdownColor: AppTheme.primary,
          style: GoogleFonts.inter(color: Colors.white, fontSize: 12),
          icon: const Icon(
            Icons.keyboard_arrow_down,
            color: Colors.white54,
            size: 18,
          ),
          items: items
              .map(
                (s) => DropdownMenuItem(
                  value: s,
                  child: Text(
                    s,
                    style: GoogleFonts.inter(color: Colors.white, fontSize: 12),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              )
              .toList(),
          onChanged: onChanged,
        ),
      ),
    );
  }

  Widget _buildSummaryBar() {
    return Container(
      color: const Color(0xFF0F2040),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          Text(
            '${_filtered.length} record${_filtered.length != 1 ? 's' : ''}',
            style: GoogleFonts.inter(
              color: Colors.white70,
              fontSize: 12,
              fontWeight: FontWeight.w500,
            ),
          ),
          if (!_showAllDates) ...[
            const SizedBox(width: 8),
            Text(
              '· ${_selectedDate.day}/${_selectedDate.month}/${_selectedDate.year}',
              style: GoogleFonts.inter(
                color: const Color(0xFFFF8C00),
                fontSize: 12,
              ),
            ),
          ],
          const Spacer(),
          if (_isCapturing)
            const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Color(0xFFFF8C00),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildError() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.error_outline, color: Colors.red, size: 40),
          const SizedBox(height: 12),
          Text(
            _error ?? 'Error',
            style: GoogleFonts.inter(color: Colors.red, fontSize: 14),
          ),
          const SizedBox(height: 12),
          ElevatedButton(onPressed: _loadData, child: const Text('Retry')),
        ],
      ),
    );
  }

  Widget _buildEmpty() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.map_outlined, color: Colors.grey.shade400, size: 48),
          const SizedBox(height: 12),
          Text(
            _showAllDates
                ? 'No Mapping Reports Found'
                : 'No Mapping Reports Found for the Selected Date.',
            style: GoogleFonts.inter(
              color: Colors.grey.shade600,
              fontSize: 14,
              fontWeight: FontWeight.w500,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 4),
          Text(
            _showAllDates
                ? 'No records match the current filters.'
                : 'Try selecting a different date or adjust filters.',
            style: GoogleFonts.inter(color: Colors.grey.shade400, fontSize: 12),
            textAlign: TextAlign.center,
          ),
          if (!_showAllDates) ...[
            const SizedBox(height: 12),
            TextButton.icon(
              onPressed: () {
                setState(() {
                  _showAllDates = true;
                  _applyFilters();
                });
              },
              icon: const Icon(Icons.date_range_rounded, size: 16),
              label: const Text('Show All Dates'),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildTable() {
    return RepaintBoundary(
      key: _reportKey,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Report title
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 14),
              decoration: BoxDecoration(
                color: AppTheme.primary,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Mapping Reports${_showAllDates ? '' : ' — ${_selectedDate.day}/${_selectedDate.month}/${_selectedDate.year}'}',
                      style: GoogleFonts.inter(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                  ),
                  Text(
                    '${_filtered.length} record${_filtered.length != 1 ? 's' : ''}',
                    style: GoogleFonts.inter(
                      color: Colors.white70,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            // Table
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                headingRowColor: WidgetStateProperty.all(AppTheme.primary),
                dataRowColor: WidgetStateProperty.resolveWith((states) {
                  if (states.contains(WidgetState.selected)) {
                    return const Color(0xFFF0F4FF);
                  }
                  return Colors.white;
                }),
                border: TableBorder.all(
                  color: const Color(0xFFE0E4EF),
                  width: 1,
                ),
                columnSpacing: 16,
                headingTextStyle: GoogleFonts.inter(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                  fontSize: 12,
                ),
                dataTextStyle: GoogleFonts.inter(
                  color: AppTheme.textPrimary,
                  fontSize: 12,
                ),
                columns: const [
                  DataColumn(label: Text('#')),
                  DataColumn(label: Text('Employee Name')),
                  DataColumn(label: Text('Branch')),
                  DataColumn(label: Text('Activity Type')),
                  DataColumn(label: Text('Activity Details')),
                  DataColumn(label: Text('Date')),
                  DataColumn(label: Text('Time')),
                  DataColumn(label: Text('Status')),
                  DataColumn(label: Text('Actions')),
                ],
                rows: _filtered.asMap().entries.map((entry) {
                  final i = entry.key;
                  final r = entry.value;
                  return DataRow(
                    cells: [
                      DataCell(Text('${i + 1}')),
                      DataCell(
                        Text(
                          r['employee_name']?.toString() ?? '-',
                          overflow: TextOverflow.clip,
                          softWrap: false,
                        ),
                      ),
                      DataCell(
                        Text(
                          r['branch']?.toString() ?? '-',
                          overflow: TextOverflow.clip,
                          softWrap: false,
                        ),
                      ),
                      DataCell(
                        Text(
                          r['activity_type']?.toString() ?? '-',
                          overflow: TextOverflow.clip,
                          softWrap: false,
                        ),
                      ),
                      DataCell(
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 220),
                          child: Text(
                            _formatDetails(r['activity_details']),
                            overflow: TextOverflow.ellipsis,
                            softWrap: false,
                            maxLines: 1,
                          ),
                        ),
                      ),
                      DataCell(
                        Text(
                          _formatDate(r['submission_date']?.toString()),
                          overflow: TextOverflow.clip,
                          softWrap: false,
                        ),
                      ),
                      DataCell(
                        Text(
                          r['submission_time']?.toString() ?? '-',
                          overflow: TextOverflow.clip,
                          softWrap: false,
                        ),
                      ),
                      DataCell(
                        _buildStatusBadge(r['status']?.toString() ?? 'pending'),
                      ),
                      DataCell(
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              onPressed: () => _editMappingReport(r),
                              icon: const Icon(
                                Icons.edit_rounded,
                                size: 16,
                                color: AppTheme.primary,
                              ),
                              tooltip: 'Edit',
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(
                                minWidth: 28,
                                minHeight: 28,
                              ),
                            ),
                            IconButton(
                              onPressed: () => _deleteMappingReport(r),
                              icon: const Icon(
                                Icons.delete_outline_rounded,
                                size: 16,
                                color: Colors.red,
                              ),
                              tooltip: 'Delete',
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(
                                minWidth: 28,
                                minHeight: 28,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                }).toList(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusBadge(String status) {
    Color bg;
    Color fg;
    switch (status.toLowerCase()) {
      case 'approved':
        bg = Colors.green.shade50;
        fg = Colors.green.shade700;
        break;
      case 'rejected':
        bg = Colors.red.shade50;
        fg = Colors.red.shade700;
        break;
      default:
        bg = Colors.orange.shade50;
        fg = Colors.orange.shade700;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        status,
        style: GoogleFonts.inter(
          color: fg,
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
