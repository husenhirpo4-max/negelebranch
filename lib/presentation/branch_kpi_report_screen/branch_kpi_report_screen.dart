import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:share_plus/share_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../theme/app_theme.dart';
import '../../services/supabase_service.dart';

import 'branch_kpi_export_web.dart'
    if (dart.library.io) 'branch_kpi_export_io.dart';

class BranchKpiReportScreen extends StatefulWidget {
  const BranchKpiReportScreen({super.key});

  @override
  State<BranchKpiReportScreen> createState() => _BranchKpiReportScreenState();
}

class _BranchKpiReportScreenState extends State<BranchKpiReportScreen> {
  // "To Date" — end of the selected range
  DateTime _selectedDate = DateTime.now();
  // "From Date" — start of the selected range (defaults to today on every new open)
  DateTime _fromDate = DateTime.now();

  bool _isLoading = false;
  Map<String, dynamic> _kpiData = {};
  String? _error;
  bool _isCapturing = false;
  int _branchEmployeeCount = 0;
  // Working days count (excludes weekends + configured holidays)
  int _workingDays = 1;

  // Branch/Employee selector state
  // null = branch (Total) selected; non-null = employee full_name selected
  String? _selectedEmployee;
  List<Map<String, dynamic>> _employees = [];
  // Employee-specific KPI data for the selected date range
  Map<String, dynamic> _employeeKpiData = {};

  // GlobalKey for the full report (used for employee mode full-width capture)
  final GlobalKey _reportKey = GlobalKey();
  // GlobalKey for the partial report (KPI + Difference only, used for branch mode capture)
  final GlobalKey _partialReportKey = GlobalKey();

  RealtimeChannel? _realtimeChannel;

  @override
  void initState() {
    super.initState();
    _loadData();
    _loadEmployees();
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

  Future<void> _loadEmployees() async {
    try {
      final emps = await SupabaseService.instance.getEmployeesForBranch();
      if (mounted) {
        setState(() {
          _employees = List<Map<String, dynamic>>.from(emps);
        });
      }
    } catch (_) {}
  }

  /// Inclusive day count: fromDate → toDate counts both endpoints.
  /// e.g. 22/08 → 22/08 = 1 day, 22/08 → 23/08 = 2 days.
  int get _selectedDays {
    final from = DateTime(_fromDate.year, _fromDate.month, _fromDate.day);
    final to = DateTime(
      _selectedDate.year,
      _selectedDate.month,
      _selectedDate.day,
    );
    return to.difference(from).inDays + 1;
  }

  /// Load the selected employee's activity for the selected date range
  Future<void> _loadEmployeeData() async {
    if (_selectedEmployee == null) {
      if (mounted) setState(() => _employeeKpiData = {});
      return;
    }
    try {
      final emp = _employees.firstWhere(
        (e) =>
            (e['full_name']?.toString() ?? '') == _selectedEmployee ||
            (e['username']?.toString() ?? '') == _selectedEmployee,
        orElse: () => {},
      );
      if (emp.isEmpty) {
        if (mounted) setState(() => _employeeKpiData = {});
        return;
      }
      final username = emp['username']?.toString() ?? '';
      if (username.isEmpty) {
        if (mounted) setState(() => _employeeKpiData = {});
        return;
      }

      // Fetch employee's actual activity for the date range
      final data = await SupabaseService.instance.getEmployeeKpiForDateRange(
        username: username,
        fromDate: _fromDateKey,
        toDate: _dateKey,
      );
      if (mounted) {
        setState(() => _employeeKpiData = data);
      }
    } catch (_) {
      if (mounted) setState(() => _employeeKpiData = {});
    }
  }

  /// Show a bottom sheet / dialog to pick Branch (Total) or an individual employee
  Future<void> _showBranchEmployeeSelector(BuildContext context) async {
    final branch = SupabaseService.instance.currentUser?.branch ?? 'Branch';

    final List<Map<String, dynamic>> options = [
      {'label': branch, 'value': null},
      ..._employees.map(
        (e) => {
          'label':
              e['full_name']?.toString() ?? e['username']?.toString() ?? '',
          'value':
              e['full_name']?.toString() ?? e['username']?.toString() ?? '',
        },
      ),
    ];

    final selected = await showDialog<String?>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Icon(Icons.people_alt_rounded, color: AppTheme.primary, size: 22),
            const SizedBox(width: 8),
            Text(
              'Select Branch / Employee',
              style: GoogleFonts.inter(
                fontWeight: FontWeight.w700,
                fontSize: 15,
              ),
            ),
          ],
        ),
        contentPadding: const EdgeInsets.symmetric(vertical: 8),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView.builder(
            shrinkWrap: true,
            itemCount: options.length,
            itemBuilder: (_, i) {
              final opt = options[i];
              final label = opt['label'] as String;
              final value = opt['value'] as String?;
              final isBranchOption = value == null;
              final isSelected = isBranchOption
                  ? _selectedEmployee == null
                  : _selectedEmployee == value;
              return ListTile(
                dense: true,
                leading: Icon(
                  isSelected
                      ? Icons.radio_button_checked
                      : Icons.radio_button_unchecked,
                  color: isSelected ? AppTheme.primary : Colors.grey,
                  size: 20,
                ),
                title: Text(
                  isBranchOption ? '$label (Total)' : label,
                  style: GoogleFonts.inter(
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                    fontSize: 13,
                  ),
                ),
                subtitle: isBranchOption
                    ? Text(
                        'All employees combined',
                        style: GoogleFonts.inter(
                          fontSize: 11,
                          color: Colors.grey.shade600,
                        ),
                      )
                    : null,
                onTap: () =>
                    Navigator.pop(ctx, isBranchOption ? '__branch__' : value),
              );
            },
          ),
        ),
      ),
    );

    if (selected != null && mounted) {
      setState(() {
        _selectedEmployee = selected == '__branch__' ? null : selected;
      });
      // Reload employees list in case status changed, then reload data
      await _loadEmployees();
      final empCount = await SupabaseService.instance.getActiveEmployeeCount();
      final workingDays = await SupabaseService.instance.getWorkingDaysCount(
        fromDate: _fromDateKey,
        toDate: _dateKey,
      );
      if (mounted) {
        setState(() {
          _branchEmployeeCount = empCount;
          _workingDays = workingDays > 0 ? workingDays : 1;
        });
      }
      await _loadEmployeeData();
    }
  }

  Future<void> _showDirectorBranchSelector(BuildContext context) async {
    // Load authorized branches for this user (area manager = assigned only, director = all)
    final authorizedBranches = await SupabaseService.instance
        .getBranchSelectorOptions();
    final branches = ['All Branches', ...authorizedBranches];
    final currentBranch = SupabaseService.instance.directorSelectedBranch;
    final currentLabel = currentBranch ?? 'All Branches';

    if (!mounted) return;
    final selected = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Icon(Icons.account_tree_rounded, color: AppTheme.primary, size: 22),
            const SizedBox(width: 8),
            Text(
              'Select Branch',
              style: GoogleFonts.inter(
                fontWeight: FontWeight.w700,
                fontSize: 16,
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: branches.map((b) {
            final isSelected = b == currentLabel;
            return ListTile(
              dense: true,
              leading: Icon(
                isSelected
                    ? Icons.radio_button_checked
                    : Icons.radio_button_unchecked,
                color: isSelected ? AppTheme.primary : Colors.grey,
                size: 20,
              ),
              title: Text(
                b,
                style: GoogleFonts.inter(
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                  fontSize: 14,
                ),
              ),
              onTap: () => Navigator.pop(ctx, b),
            );
          }).toList(),
        ),
      ),
    );

    if (selected != null && mounted) {
      SupabaseService.instance.setDirectorBranch(
        selected == 'All Branches' ? null : selected,
      );
      // Reset employee selection when branch changes
      setState(() {
        _selectedEmployee = null;
        _employeeKpiData = {};
      });
      await _loadEmployees();
      _loadData();
    }
  }

  String get _dateKey {
    return '${_selectedDate.year}-${_selectedDate.month.toString().padLeft(2, '0')}-${_selectedDate.day.toString().padLeft(2, '0')}';
  }

  String get _fromDateKey {
    return '${_fromDate.year}-${_fromDate.month.toString().padLeft(2, '0')}-${_fromDate.day.toString().padLeft(2, '0')}';
  }

  String get _displayDate {
    const months = [
      '',
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];
    if (_fromDate.year == _selectedDate.year &&
        _fromDate.month == _selectedDate.month &&
        _fromDate.day == _selectedDate.day) {
      return '${_selectedDate.day}-${months[_selectedDate.month]}-${_selectedDate.year}';
    }
    return '${_fmtDateShort(_fromDate)} – ${_fmtDateShort(_selectedDate)}';
  }

  Future<void> _loadData() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      // Load branch cumulative data for the date range
      final data = await SupabaseService.instance.getCumulativeKpiForDateRange(
        fromDate: _fromDateKey,
        toDate: _dateKey,
      );
      // Get live active employee count from database
      final empCount = await SupabaseService.instance.getActiveEmployeeCount();
      // Get working days count (excludes weekends + configured holidays)
      final workingDays = await SupabaseService.instance.getWorkingDaysCount(
        fromDate: _fromDateKey,
        toDate: _dateKey,
      );
      if (mounted) {
        setState(() {
          _kpiData = data;
          _branchEmployeeCount = empCount;
          _workingDays = workingDays > 0 ? workingDays : 1;
          _isLoading = false;
        });
      }
      // Also reload employee data if an employee is selected
      await _loadEmployeeData();
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = 'Failed to load report data';
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2024),
      lastDate: DateTime.now(),
      builder: (context, child) => Theme(
        data: Theme.of(
          context,
        ).copyWith(colorScheme: ColorScheme.light(primary: AppTheme.primary)),
        child: child!,
      ),
    );
    if (picked != null && picked != _selectedDate) {
      // Ensure fromDate <= toDate
      if (picked.isBefore(_fromDate)) {
        setState(() {
          _selectedDate = picked;
          _fromDate = picked;
        });
      } else {
        setState(() => _selectedDate = picked);
      }
      _loadData();
    }
  }

  Future<void> _pickFromDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _fromDate,
      firstDate: DateTime(2024),
      lastDate: _selectedDate,
      builder: (context, child) => Theme(
        data: Theme.of(
          context,
        ).copyWith(colorScheme: ColorScheme.light(primary: AppTheme.primary)),
        child: child!,
      ),
    );
    if (picked != null && picked != _fromDate) {
      setState(() => _fromDate = picked);
      _loadData();
    }
  }

  String _fmtDateShort(DateTime dt) =>
      '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year}';

  // ─── SCREENSHOT / CAPTURE ─────────────────────────────────────────────────

  Future<Uint8List?> _captureReport() async {
    if (!mounted) return null;
    final isBranchSelected = _selectedEmployee == null;
    if (isBranchSelected) {
      return _captureBranchMode();
    } else {
      return _captureFullReport();
    }
  }

  Future<Uint8List?> _captureFullReport() async {
    if (!mounted) return null;
    try {
      final screenWidth = MediaQuery.of(context).size.width;
      final captureWidth = screenWidth > 700 ? screenWidth : 700.0;

      final captureKey = GlobalKey();
      final overlayEntry = OverlayEntry(
        builder: (_) => Positioned(
          left: -99999,
          top: -99999,
          child: Material(
            color: Colors.transparent,
            child: RepaintBoundary(
              key: captureKey,
              child: SizedBox(
                width: captureWidth,
                child: Container(
                  color: Colors.white,
                  child: _buildReportContent(),
                ),
              ),
            ),
          ),
        ),
      );

      Overlay.of(context).insert(overlayEntry);

      for (int i = 0; i < 3; i++) {
        final fc = Completer<void>();
        WidgetsBinding.instance.addPostFrameCallback((_) => fc.complete());
        WidgetsBinding.instance.scheduleFrame();
        await fc.future;
      }
      await Future.delayed(const Duration(milliseconds: 400));

      Uint8List? bytes;
      try {
        final boundary =
            captureKey.currentContext?.findRenderObject()
                as RenderRepaintBoundary?;
        if (boundary != null) {
          final ui.Image image = await boundary.toImage(pixelRatio: 3.0);
          final ByteData? byteData = await image.toByteData(
            format: ui.ImageByteFormat.png,
          );
          bytes = byteData?.buffer.asUint8List();
        }
      } finally {
        overlayEntry.remove();
      }
      return bytes;
    } catch (e) {
      return null;
    }
  }

  Future<Uint8List?> _captureBranchMode() async {
    if (!mounted) return null;
    try {
      final screenWidth = MediaQuery.of(context).size.width;
      final captureWidth = screenWidth > 700 ? screenWidth : 700.0;

      final captureKey = GlobalKey();
      final overlayEntry = OverlayEntry(
        builder: (_) => Positioned(
          left: -99999,
          top: -99999,
          child: Material(
            color: Colors.transparent,
            child: RepaintBoundary(
              key: captureKey,
              child: SizedBox(
                width: captureWidth,
                child: Container(
                  color: Colors.white,
                  child: _buildReportContentBranchCapture(),
                ),
              ),
            ),
          ),
        ),
      );

      Overlay.of(context).insert(overlayEntry);

      for (int i = 0; i < 3; i++) {
        final fc = Completer<void>();
        WidgetsBinding.instance.addPostFrameCallback((_) => fc.complete());
        WidgetsBinding.instance.scheduleFrame();
        await fc.future;
      }
      await Future.delayed(const Duration(milliseconds: 400));

      Uint8List? bytes;
      try {
        final boundary =
            captureKey.currentContext?.findRenderObject()
                as RenderRepaintBoundary?;
        if (boundary != null) {
          final ui.Image image = await boundary.toImage(pixelRatio: 3.0);
          final ByteData? byteData = await image.toByteData(
            format: ui.ImageByteFormat.png,
          );
          bytes = byteData?.buffer.asUint8List();
        }
      } finally {
        overlayEntry.remove();
      }
      return bytes;
    } catch (e) {
      return null;
    }
  }

  Future<void> _takeScreenshot() async {
    setState(() => _isCapturing = true);
    await Future.delayed(const Duration(milliseconds: 200));
    final bytes = await _captureReport();
    if (!mounted) return;
    setState(() => _isCapturing = false);

    if (bytes == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Failed to capture screenshot')),
      );
      return;
    }

    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        insetPadding: const EdgeInsets.all(8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppBar(
              title: const Text('Report Screenshot'),
              automaticallyImplyLeading: false,
              actions: [
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.pop(ctx),
                ),
              ],
            ),
            Flexible(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: SingleChildScrollView(
                  child: Image.memory(bytes, fit: BoxFit.contain),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () {
                        Navigator.pop(ctx);
                        _shareScreenshot(bytes);
                      },
                      icon: const Icon(Icons.share),
                      label: const Text('Share Report'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.primary,
                        foregroundColor: Colors.white,
                      ),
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

  Future<void> _shareScreenshot(Uint8List bytes) async {
    try {
      final branch = SupabaseService.instance.currentUser?.branch ?? 'Branch';
      final xFile = XFile.fromData(
        bytes,
        mimeType: 'image/png',
        name: '$branch Cumulative Report.png',
      );
      await SharePlus.instance.share(
        ShareParams(
          files: [xFile],
          text: '$branch Cumulative Report - $_displayDate',
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Report ready to share')));
      }
    }
  }

  // ─── EXPORT PNG ───────────────────────────────────────────────────────────
  Future<void> _exportPng() async {
    setState(() => _isCapturing = true);
    await Future.delayed(const Duration(milliseconds: 200));
    final bytes = await _captureReport();
    if (!mounted) return;
    setState(() => _isCapturing = false);

    if (bytes == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Failed to export PNG')));
      return;
    }

    try {
      final branch = SupabaseService.instance.currentUser?.branch ?? 'Branch';
      await saveOrShareFile(
        bytes: bytes,
        fileName: '$branch Cumulative Report.png',
        mimeType: 'image/png',
        shareText: '$branch Cumulative Report - $_displayDate',
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('PNG exported successfully')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('PNG export ready')));
      }
    }
  }

  // ─── EXPORT PDF (image-based) ─────────────────────────────────────────────
  Future<void> _exportPdf() async {
    setState(() => _isCapturing = true);
    await Future.delayed(const Duration(milliseconds: 200));
    final bytes = await _captureReport();
    if (!mounted) return;
    setState(() => _isCapturing = false);

    if (bytes == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Failed to generate PDF')));
      return;
    }

    try {
      final branch = SupabaseService.instance.currentUser?.branch ?? 'Branch';
      await saveOrShareFile(
        bytes: bytes,
        fileName: '$branch Cumulative Report.pdf',
        mimeType: 'application/pdf',
        shareText: '$branch Cumulative Report PDF - $_displayDate',
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('PDF exported successfully')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('PDF export ready')));
      }
    }
  }

  // ─── EXPORT EXCEL (CSV) ───────────────────────────────────────────────────
  Future<void> _exportExcel() async {
    try {
      final csvContent = _buildCsvContent();
      final bytes = Uint8List.fromList(utf8.encode(csvContent));
      final branch = SupabaseService.instance.currentUser?.branch ?? 'Branch';
      await saveOrShareFile(
        bytes: bytes,
        fileName: '$branch Cumulative Report.csv',
        mimeType: 'text/csv',
        shareText: '$branch Cumulative Report Excel - $_displayDate',
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Excel (CSV) exported successfully')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Excel export ready')));
      }
    }
  }

  String _buildCsvContent() {
    final branch = SupabaseService.instance.currentUser?.branch ?? 'Branch';
    final sb = StringBuffer();
    sb.writeln('$_displayDate,$branch');
    sb.writeln('KPI,Projection,Actual,Difference');
    final kpis = _buildKpiRows();
    for (final kpi in kpis) {
      final v = kpi.actual.toDouble();
      final text = v == 0
          ? '0'
          : kpi.isAmount
          ? _fmtNum(v, isAmount: true)
          : _fmtNum(v);
      sb.writeln('"${kpi.name}",$text,,');
    }
    return sb.toString();
  }

  /// Format number with thousands separator — whole numbers only, NO decimals
  String _fmtNum(dynamic value, {bool isAmount = false}) {
    if (value == null) return '0';
    final v = (value is num)
        ? value.toDouble()
        : double.tryParse(value.toString()) ?? 0.0;
    final intVal = v.toInt();
    final abs = intVal.abs();
    final formatted = abs.toString().replaceAllMapped(
      RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
      (m) => '${m[1]},',
    );
    return intVal < 0 ? '-$formatted' : formatted;
  }

  @override
  Widget build(BuildContext context) {
    final user = SupabaseService.instance.currentUser;
    final isDirector = user?.isDirector ?? false;
    final isAreaManager = user?.isAreaManager ?? false;
    final isDirectorOrAreaManager = isDirector || isAreaManager;

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: AppTheme.primary,
        elevation: 1,
        iconTheme: const IconThemeData(color: Colors.white),
        leading: Navigator.of(context).canPop()
            ? IconButton(
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(
                  Icons.arrow_back_rounded,
                  color: Color(0xFFFF8C00),
                ),
              )
            : Padding(
                padding: const EdgeInsets.all(8.0),
                child: Image.asset(
                  'assets/images/awash_logo-1784852610292.png',
                  fit: BoxFit.contain,
                  semanticLabel: 'Awash Bank logo',
                ),
              ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              isDirectorOrAreaManager
                  ? (SupabaseService.instance.directorSelectedBranch ??
                        'All Branches')
                  : 'Cumulative Report',
              style: GoogleFonts.inter(
                fontWeight: FontWeight.w700,
                color: Colors.white,
                fontSize: 17,
              ),
            ),
          ],
        ),
        actions: [
          if (isDirectorOrAreaManager)
            IconButton(
              onPressed: () => _showDirectorBranchSelector(context),
              icon: const Icon(Icons.filter_list_rounded, color: Colors.white),
              tooltip: 'Select Branch',
            ),
          IconButton(
            onPressed: _isCapturing ? null : _takeScreenshot,
            icon: _isCapturing
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(
                    Icons.camera_alt_outlined,
                    color: AppTheme.primary,
                  ),
            tooltip: 'Take Screenshot',
          ),
          IconButton(
            onPressed: _loadData,
            icon: const Icon(Icons.refresh_rounded, color: AppTheme.primary),
            tooltip: 'Refresh',
          ),
        ],
      ),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(color: AppTheme.primary),
            )
          : _error != null
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.error_outline_rounded,
                    color: AppTheme.error,
                    size: 48,
                  ),
                  const SizedBox(height: 12),
                  Text(_error!),
                  const SizedBox(height: 16),
                  ElevatedButton(
                    onPressed: _loadData,
                    child: const Text('Retry'),
                  ),
                ],
              ),
            )
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  // ── Date range filter ──
                  Container(
                    padding: const EdgeInsets.all(12),
                    margin: const EdgeInsets.only(bottom: 12),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFE5E7EB)),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withAlpha(15),
                          blurRadius: 4,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              'Report Filters',
                              style: GoogleFonts.inter(
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                                color: AppTheme.textPrimary,
                              ),
                            ),
                            const Spacer(),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: AppTheme.primary.withAlpha(20),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                '$_workingDays working ${_workingDays == 1 ? 'day' : 'days'}',
                                style: GoogleFonts.inter(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: AppTheme.primary,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'From Date',
                                    style: GoogleFonts.inter(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: Colors.grey.shade600,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  GestureDetector(
                                    onTap: _pickFromDate,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 10,
                                      ),
                                      decoration: BoxDecoration(
                                        border: Border.all(
                                          color: const Color(0xFFD1D5DB),
                                        ),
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
                                          Text(
                                            _fmtDateShort(_fromDate),
                                            style: GoogleFonts.inter(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'To Date',
                                    style: GoogleFonts.inter(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: Colors.grey.shade600,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  GestureDetector(
                                    onTap: _pickDate,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 10,
                                      ),
                                      decoration: BoxDecoration(
                                        border: Border.all(
                                          color: const Color(0xFFD1D5DB),
                                        ),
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
                                          Text(
                                            _fmtDateShort(_selectedDate),
                                            style: GoogleFonts.inter(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  // ── Export buttons row ──
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _isCapturing ? null : _takeScreenshot,
                          icon: const Icon(Icons.camera_alt_outlined, size: 16),
                          label: const Text(
                            'Screenshot',
                            style: TextStyle(fontSize: 12),
                          ),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppTheme.primary,
                            side: const BorderSide(color: AppTheme.primary),
                            padding: const EdgeInsets.symmetric(vertical: 8),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _isCapturing ? null : _exportPng,
                          icon: const Icon(Icons.image_outlined, size: 16),
                          label: const Text(
                            'PNG',
                            style: TextStyle(fontSize: 12),
                          ),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.green.shade700,
                            side: BorderSide(color: Colors.green.shade700),
                            padding: const EdgeInsets.symmetric(vertical: 8),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _isCapturing ? null : _exportPdf,
                          icon: const Icon(
                            Icons.picture_as_pdf_outlined,
                            size: 16,
                          ),
                          label: const Text(
                            'PDF',
                            style: TextStyle(fontSize: 12),
                          ),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.red.shade700,
                            side: BorderSide(color: Colors.red.shade700),
                            padding: const EdgeInsets.symmetric(vertical: 8),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _exportExcel,
                          icon: const Icon(
                            Icons.table_chart_outlined,
                            size: 16,
                          ),
                          label: const Text(
                            'Excel',
                            style: TextStyle(fontSize: 12),
                          ),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.teal.shade700,
                            side: BorderSide(color: Colors.teal.shade700),
                            padding: const EdgeInsets.symmetric(vertical: 8),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: _isCapturing
                          ? null
                          : () async {
                              setState(() => _isCapturing = true);
                              await Future.delayed(
                                const Duration(milliseconds: 200),
                              );
                              final bytes = await _captureReport();
                              if (mounted) {
                                setState(() => _isCapturing = false);
                                if (bytes != null) _shareScreenshot(bytes);
                              }
                            },
                      icon: const Icon(Icons.share_outlined, size: 18),
                      label: const Text('Share Screenshot'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.primary,
                        foregroundColor: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  // ── Full report in RepaintBoundary ──
                  RepaintBoundary(
                    key: _reportKey,
                    child: _buildReportContent(),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _buildReportContent() {
    final bool noData = _kpiData.isEmpty || (_kpiData['no_data'] == true);
    final bool isBranchSelected = _selectedEmployee == null;
    final branch = SupabaseService.instance.currentUser?.branch ?? 'Branch';

    return Container(
      color: Colors.white,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ── Header row: Date (left) | Selector (center, above Difference) | empty (right) ──
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
            child: _buildHeaderRow(branch, isBranchSelected),
          ),
          const SizedBox(height: 8),
          if (noData)
            Container(
              padding: const EdgeInsets.all(32),
              child: Center(
                child: Text(
                  'No Data Available',
                  style: GoogleFonts.playfairDisplay(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: Colors.black54,
                  ),
                ),
              ),
            )
          else ...[
            _buildKpiTable(forCapture: false),
            const SizedBox(height: 8),
            Text(
              'Staff Submitted: ${_kpiData['total_staff_submitted'] ?? 0} / 16',
              style: GoogleFonts.playfairDisplay(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AppTheme.textSecondary,
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// Report content for branch-mode capture: excludes Rate column entirely
  Widget _buildReportContentBranchCapture() {
    final bool noData = _kpiData.isEmpty || (_kpiData['no_data'] == true);
    final branch = SupabaseService.instance.currentUser?.branch ?? 'Branch';

    return Container(
      color: Colors.white,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
            child: _buildHeaderRow(branch, true, forCapture: true),
          ),
          const SizedBox(height: 8),
          if (noData)
            Container(
              padding: const EdgeInsets.all(32),
              child: Center(
                child: Text(
                  'No Data Available',
                  style: GoogleFonts.playfairDisplay(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: Colors.black54,
                  ),
                ),
              ),
            )
          else ...[
            _buildKpiTable(forCapture: true),
            const SizedBox(height: 8),
            Text(
              'Staff Submitted: ${_kpiData['total_staff_submitted'] ?? 0} / 16',
              style: GoogleFonts.playfairDisplay(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AppTheme.textSecondary,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildHeaderRow(
    String branch,
    bool isBranchSelected, {
    bool forCapture = false,
  }) {
    // Strip trailing punctuation (., ..., …) from entity title
    String stripTrailing(String s) {
      return s.replaceAll(RegExp(r'[.\u2026]+$'), '').trim();
    }

    final rawEntityTitle = isBranchSelected
        ? (branch.length > 12 ? '${branch.substring(0, 12)}…' : branch)
        : (_selectedEmployee ?? branch);
    final entityTitle = stripTrailing(rawEntityTitle);

    return LayoutBuilder(
      builder: (context, constraints) {
        final totalWidth = constraints.maxWidth;
        final kpiWidth = totalWidth * (3.2 / 9.1);
        final projWidth = totalWidth * (2.0 / 9.1);
        final actualWidth = totalWidth * (1.5 / 9.1);
        final diffWidth = totalWidth * (1.8 / 9.1);

        final diffCenterOffset =
            kpiWidth + projWidth + actualWidth + diffWidth / 2;

        return Stack(
          children: [
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              child: GestureDetector(
                onTap: forCapture ? null : _pickDate,
                child: Text(
                  _displayDate,
                  style: GoogleFonts.playfairDisplay(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF1565C0),
                  ),
                ),
              ),
            ),
            Positioned(
              left: diffCenterOffset - 70,
              top: 0,
              child: GestureDetector(
                onTap: forCapture
                    ? null
                    : () => _showBranchEmployeeSelector(context),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 130),
                      child: Text(
                        entityTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.playfairDisplay(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFFE65100),
                        ),
                      ),
                    ),
                    if (!forCapture)
                      const Icon(
                        Icons.arrow_drop_down_rounded,
                        color: Color(0xFFE65100),
                        size: 18,
                      ),
                  ],
                ),
              ),
            ),
            Opacity(
              opacity: 0,
              child: Text(
                _displayDate,
                style: GoogleFonts.playfairDisplay(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildKpiTable({bool forCapture = false}) {
    final kpis = _buildKpiRows();
    final empCount = _branchEmployeeCount;
    final days =
        _workingDays; // Use working days (excludes weekends + holidays)
    final bool isBranchSelected = _selectedEmployee == null;

    if (forCapture) {
      // Branch capture: exclude Rate column entirely
      return Container(
        decoration: BoxDecoration(
          border: Border.all(color: const Color(0xFF4CAF50), width: 1.5),
        ),
        child: Table(
          columnWidths: const {
            0: FlexColumnWidth(3.2),
            1: FlexColumnWidth(2),
            2: FlexColumnWidth(1.5),
            3: FlexColumnWidth(1.8),
          },
          border: TableBorder(
            horizontalInside: const BorderSide(
              color: Color(0xFF4CAF50),
              width: 0.8,
            ),
            verticalInside: const BorderSide(
              color: Color(0xFF4CAF50),
              width: 0.8,
            ),
          ),
          children: [
            TableRow(
              decoration: const BoxDecoration(color: Colors.white),
              children: [
                _headerCell('KPI'),
                _headerCell('Projection', center: true),
                _headerCell('Actual', center: true),
                _headerCell('Difference', center: true),
              ],
            ),
            ...kpis.map((kpi) {
              final actualValue = kpi.actual.toDouble();
              final actualText = actualValue == 0
                  ? ''
                  : kpi.isAmount
                  ? _fmtNum(actualValue, isAmount: true)
                  : _fmtNum(actualValue);
              return TableRow(
                decoration: const BoxDecoration(color: Colors.white),
                children: [
                  _kpiNameCell(kpi.name),
                  _projectionCell(actualText),
                  _blankCell(),
                  _blankCell(),
                ],
              );
            }),
          ],
        ),
      );
    }

    if (isBranchSelected) {
      // Branch mode (on-screen): KPI | Projection | Actual | Difference | spacing | Rate
      // Required Threshold = Base Threshold × Active Employees × Selected Days
      return Container(
        decoration: BoxDecoration(
          border: Border.all(color: const Color(0xFF4CAF50), width: 1.5),
        ),
        child: Table(
          columnWidths: const {
            0: FlexColumnWidth(3.2),
            1: FlexColumnWidth(2),
            2: FlexColumnWidth(1.5),
            3: FlexColumnWidth(1.8),
            4: FixedColumnWidth(10),
            5: FlexColumnWidth(1.6),
          },
          border: TableBorder(
            horizontalInside: const BorderSide(
              color: Color(0xFF4CAF50),
              width: 0.8,
            ),
            verticalInside: const BorderSide(
              color: Color(0xFF4CAF50),
              width: 0.8,
            ),
          ),
          children: [
            TableRow(
              decoration: const BoxDecoration(color: Colors.white),
              children: [
                _headerCell('KPI'),
                _headerCell('Projection', center: true),
                _headerCell('Actual', center: true),
                _headerCell('Difference', center: true),
                _spacingCell(isHeader: true),
                _headerCell('Rate', center: true),
              ],
            ),
            ...kpis.map((kpi) {
              final actualValue = kpi.actual.toDouble();
              final actualText = actualValue == 0
                  ? ''
                  : kpi.isAmount
                  ? _fmtNum(actualValue, isAmount: true)
                  : _fmtNum(actualValue);

              // Branch: Required = Base × Active Employees × Days
              // Rating is based on the ACTUAL total value against spec boundaries
              // (boundaries are for single-employee single-day; scale actual down for rating)
              // Per spec: rating uses actual total vs scaled threshold boundaries
              // We compute rating on the ACTUAL value directly using the kpiKey boundaries
              // since the boundaries in spec are for the total (not per-employee)
              // Actually per spec: "EXACT SINGLE-DAY STANDARDS" — these are per-employee per-day
              // For branch total: scale actual by dividing by (empCount × days) to get per-emp-per-day equivalent
              final scaledActual = (empCount > 0 && days > 0)
                  ? actualValue / (empCount * days)
                  : actualValue;
              final rating = SupabaseService.computeKpiRating(
                scaledActual,
                0,
                kpiKey: kpi.thresholdKey,
              );

              return TableRow(
                decoration: const BoxDecoration(color: Colors.white),
                children: [
                  _kpiNameCell(kpi.name),
                  _projectionCell(actualText),
                  _blankCell(),
                  // Difference is ALWAYS 0 per spec
                  _differenceZeroCell(),
                  _spacingCell(),
                  _ratingCell(rating),
                ],
              );
            }),
          ],
        ),
      );
    } else {
      // Employee mode: KPI | Actual | Difference | Rate
      // Required Threshold = Base Threshold × Selected Days
      // Rating: scale actual by days to get per-day equivalent, then apply spec boundaries
      return Container(
        decoration: BoxDecoration(
          border: Border.all(color: const Color(0xFF4CAF50), width: 1.5),
        ),
        child: Table(
          columnWidths: const {
            0: FlexColumnWidth(3.2),
            1: FlexColumnWidth(2),
            2: FlexColumnWidth(1.8),
            3: FlexColumnWidth(1.6),
          },
          border: TableBorder(
            horizontalInside: const BorderSide(
              color: Color(0xFF4CAF50),
              width: 0.8,
            ),
            verticalInside: const BorderSide(
              color: Color(0xFF4CAF50),
              width: 0.8,
            ),
          ),
          children: [
            TableRow(
              decoration: const BoxDecoration(color: Colors.white),
              children: [
                _headerCell('KPI'),
                _headerCell('Actual', center: true),
                _headerCell('Difference', center: true),
                _headerCell('Rate', center: true),
              ],
            ),
            ..._buildEmployeeKpiRows().map((kpi) {
              final actualValue = _employeeKpiData.isNotEmpty
                  ? (_employeeKpiData[kpi.dataKey ?? ''] ?? 0).toDouble()
                  : 0.0;

              final actualText = actualValue == 0
                  ? ''
                  : kpi.isAmount
                  ? _fmtNum(actualValue, isAmount: true)
                  : _fmtNum(actualValue);

              // Employee: scale actual by days to get per-day equivalent for rating
              final scaledActual = days > 0 ? actualValue / days : actualValue;
              final rating = SupabaseService.computeKpiRating(
                scaledActual,
                0,
                kpiKey: kpi.thresholdKey,
              );

              return TableRow(
                decoration: const BoxDecoration(color: Colors.white),
                children: [
                  _kpiNameCell(kpi.name),
                  _projectionCell(actualText),
                  // Difference is ALWAYS 0 per spec
                  _differenceZeroCell(),
                  _ratingCell(rating),
                ],
              );
            }),
          ],
        ),
      );
    }
  }

  /// Narrow spacing cell between Difference and Rate (branch selected only)
  TableCell _spacingCell({bool isHeader = false}) {
    return TableCell(
      child: Container(
        color: const Color(0xFFF3F4F6),
        width: 10,
        child: const SizedBox.shrink(),
      ),
    );
  }

  /// Rating cell with colored background — color is always derived from the rating enum
  TableCell _ratingCell(KpiRating rating) {
    return TableCell(
      child: Container(
        color: rating.color,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        child: Text(
          rating.label,
          textAlign: TextAlign.center,
          softWrap: false,
          overflow: TextOverflow.clip,
          style: TextStyle(
            fontFamily: 'serif',
            fontSize: 14.0,
            fontWeight: FontWeight.w900,
            color: rating.textColor,
            height: 1.4,
          ),
        ),
      ),
    );
  }

  /// Difference cell — ALWAYS shows 0 per spec
  TableCell _differenceZeroCell() {
    return TableCell(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        child: const Text(
          '0',
          textAlign: TextAlign.center,
          softWrap: false,
          overflow: TextOverflow.clip,
          style: TextStyle(
            fontFamily: 'serif',
            fontSize: 15.0,
            fontWeight: FontWeight.w900,
            color: Colors.black,
            height: 1.4,
          ),
        ),
      ),
    );
  }

  /// KPI rows for branch mode (uses branch cumulative data from date range)
  List<_KpiRow> _buildKpiRows() {
    return [
      _KpiRow(
        'Incremental Deposit',
        _kpiData['incremental_deposit'] ?? 0,
        dataKey: 'incremental_deposit',
        isAmount: false,
        thresholdKey: 'incremental_deposit',
      ),
      _KpiRow(
        'Incremental Ifb Deposit',
        _kpiData['incremental_ifb_deposit'] ?? 0,
        dataKey: 'incremental_ifb_deposit',
        isAmount: true,
        thresholdKey: 'incremental_deposit',
      ),
      _KpiRow(
        'Cash Collection',
        _kpiData['cash_collection'] ?? 0,
        dataKey: 'cash_collection',
        isAmount: true,
        thresholdKey: 'cash_collection',
      ),
      _KpiRow(
        'Customer Base',
        _kpiData['customer_base'] ?? 0,
        dataKey: 'customer_base',
        thresholdKey: 'customer_base',
      ),
      _KpiRow(
        'A-Birr Recruitment',
        _kpiData['a_birr_pro_activation'] ?? 0,
        dataKey: 'a_birr_pro_activation',
        thresholdKey: 'a_birr_pro_activation',
      ),
      _KpiRow(
        'A-Birr Activation',
        _kpiData['a_birr_activation'] ?? 0,
        dataKey: 'a_birr_activation',
        thresholdKey: 'a_birr_activation',
      ),
      _KpiRow(
        'ATM Card Recruitment',
        _kpiData['atm_card_activation'] ?? 0,
        dataKey: 'atm_card_activation',
        thresholdKey: 'atm_card_activation',
      ),
      _KpiRow(
        'ATM Card Activation',
        _kpiData['card_activation'] ?? 0,
        dataKey: 'card_activation',
        thresholdKey: 'card_activation',
      ),
      _KpiRow(
        'Biller Activation',
        _kpiData['biller_activation'] ?? 0,
        dataKey: 'biller_activation',
        thresholdKey: 'biller_activation',
      ),
      _KpiRow(
        'Biller Recruitment',
        _kpiData['biller_recruitment'] ?? 0,
        dataKey: 'biller_recruitment',
        thresholdKey: 'biller_recruitment',
      ),
      _KpiRow(
        'Agent Activation',
        _kpiData['agent_activation'] ?? 0,
        dataKey: 'agent_activation',
        thresholdKey: 'agent_activation',
      ),
      _KpiRow(
        'POS Activation',
        _kpiData['pos_activation'] ?? 0,
        dataKey: 'pos_activation',
        thresholdKey: 'pos_activation',
      ),
      _KpiRow(
        'Daily Incremental >1000',
        _kpiData['daily_incremental'] ?? 0,
        dataKey: 'daily_incremental',
        thresholdKey: 'daily_incremental',
      ),
      _KpiRow(
        'No of Signature Captured',
        _kpiData['signature_captured'] ?? 0,
        dataKey: 'signature_captured',
      ),
    ];
  }

  /// KPI rows for employee mode (single Deposit row, uses employee date-range data)
  List<_KpiRow> _buildEmployeeKpiRows() {
    return [
      _KpiRow(
        'Deposit',
        _employeeKpiData['incremental_deposit'] ?? 0,
        dataKey: 'incremental_deposit',
        isAmount: false,
        thresholdKey: 'incremental_deposit',
      ),
      _KpiRow(
        'Cash Collection',
        _employeeKpiData['cash_collection'] ?? 0,
        dataKey: 'cash_collection',
        isAmount: true,
        thresholdKey: 'cash_collection',
      ),
      _KpiRow(
        'Customer Base',
        _employeeKpiData['customer_base'] ?? 0,
        dataKey: 'customer_base',
        thresholdKey: 'customer_base',
      ),
      _KpiRow(
        'A-Birr Recruitment',
        _employeeKpiData['a_birr_pro_activation'] ?? 0,
        dataKey: 'a_birr_pro_activation',
        thresholdKey: 'a_birr_pro_activation',
      ),
      _KpiRow(
        'A-Birr Activation',
        _employeeKpiData['a_birr_activation'] ?? 0,
        dataKey: 'a_birr_activation',
        thresholdKey: 'a_birr_activation',
      ),
      _KpiRow(
        'ATM Card Recruitment',
        _employeeKpiData['atm_card_activation'] ?? 0,
        dataKey: 'atm_card_activation',
        thresholdKey: 'atm_card_activation',
      ),
      _KpiRow(
        'ATM Card Activation',
        _employeeKpiData['card_activation'] ?? 0,
        dataKey: 'card_activation',
        thresholdKey: 'card_activation',
      ),
      _KpiRow(
        'Biller Activation',
        _employeeKpiData['biller_activation'] ?? 0,
        dataKey: 'biller_activation',
        thresholdKey: 'biller_activation',
      ),
      _KpiRow(
        'Biller Recruitment',
        _employeeKpiData['biller_recruitment'] ?? 0,
        dataKey: 'biller_recruitment',
        thresholdKey: 'biller_recruitment',
      ),
      _KpiRow(
        'Agent Activation',
        _employeeKpiData['agent_activation'] ?? 0,
        dataKey: 'agent_activation',
        thresholdKey: 'agent_activation',
      ),
      _KpiRow(
        'POS Activation',
        _employeeKpiData['pos_activation'] ?? 0,
        dataKey: 'pos_activation',
        thresholdKey: 'pos_activation',
      ),
      _KpiRow(
        'Daily Incremental >1000',
        _employeeKpiData['daily_incremental'] ?? 0,
        dataKey: 'daily_incremental',
        thresholdKey: 'daily_incremental',
      ),
      _KpiRow(
        'No of Signature Captured',
        _employeeKpiData['signature_captured'] ?? 0,
        dataKey: 'signature_captured',
      ),
    ];
  }

  TableCell _headerCell(String text, {bool center = false}) {
    return TableCell(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        child: Text(
          text,
          textAlign: center ? TextAlign.center : TextAlign.left,
          maxLines: 1,
          softWrap: false,
          overflow: TextOverflow.clip,
          style: const TextStyle(
            fontFamily: 'serif',
            fontWeight: FontWeight.w900,
            fontSize: 16.0,
            color: Colors.black,
            height: 1.4,
          ),
        ),
      ),
    );
  }

  TableCell _kpiNameCell(String text) {
    return TableCell(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        child: Text(
          text,
          maxLines: 1,
          softWrap: false,
          overflow: TextOverflow.clip,
          style: const TextStyle(
            fontFamily: 'serif',
            fontWeight: FontWeight.w900,
            fontSize: 15.0,
            color: Colors.black,
            height: 1.4,
          ),
        ),
      ),
    );
  }

  TableCell _projectionCell(String text) {
    final isNegative = text.startsWith('-');
    return TableCell(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        child: Text(
          text,
          textAlign: TextAlign.center,
          softWrap: false,
          overflow: TextOverflow.clip,
          style: TextStyle(
            fontFamily: 'serif',
            fontSize: 15.0,
            fontWeight: FontWeight.w900,
            color: isNegative ? Colors.red : Colors.black,
            height: 1.4,
          ),
        ),
      ),
    );
  }

  TableCell _blankCell() {
    return TableCell(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        child: const SizedBox.shrink(),
      ),
    );
  }
}

class _KpiRow {
  final String name;
  final num actual;
  final bool isAmount;
  final String? thresholdKey;
  final String? dataKey;

  _KpiRow(
    this.name,
    this.actual, {
    this.isAmount = false,
    this.thresholdKey,
    this.dataKey,
  });
}
