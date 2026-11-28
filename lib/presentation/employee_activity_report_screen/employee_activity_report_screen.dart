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

import 'employee_activity_report_export_web.dart'
    if (dart.library.io) 'employee_activity_report_export_io.dart';

class EmployeeActivityReportScreen extends StatefulWidget {
  const EmployeeActivityReportScreen({super.key});

  @override
  State<EmployeeActivityReportScreen> createState() =>
      _EmployeeActivityReportScreenState();
}

class _EmployeeActivityReportScreenState
    extends State<EmployeeActivityReportScreen> {
  // ── Filters ──────────────────────────────────────────────────────────────
  StaffUser? _selectedEmployee;
  bool _isTotalBranch = false; // NEW: Total Branch mode
  DateTime _fromDate = DateTime.now();
  DateTime _toDate = DateTime.now();
  DateTime _rateDate = DateTime.now(); // Date used for Rate column calculation

  // ── State ─────────────────────────────────────────────────────────────────
  bool _isLoading = false;
  bool _isCapturing = false;
  List<StaffUser> _staffList = [];
  List<Map<String, dynamic>> _reportRows = [];
  bool _hasSearched = false;
  String? _error;
  int _branchEmployeeCount = 0; // for Total Branch threshold scaling

  final GlobalKey _reportKey = GlobalKey();
  RealtimeChannel? _realtimeChannel;

  bool get _isManager =>
      SupabaseService.instance.currentUser?.isManager ?? false;

  bool get _isDirector =>
      SupabaseService.instance.currentUser?.isDirector ?? false;

  bool get _isAreaManager =>
      SupabaseService.instance.currentUser?.isAreaManager ?? false;

  bool get _isSuperAdmin =>
      SupabaseService.instance.currentUser?.isSuperAdmin ?? false;

  bool get _isDirectorOrAreaManager => _isDirector || _isAreaManager;

  bool get _isManagerOrDirector =>
      _isManager || _isDirectorOrAreaManager || _isSuperAdmin;

  /// Returns true if the given user is an exception user (no 7-char limit)
  bool _isExceptionUser(StaffUser? user) {
    if (user == null) return false;
    return user.isGirdeg ||
        user.isRedgir ||
        user.isBinmar ||
        user.isAsnwor ||
        user.isAshada;
  }

  @override
  void initState() {
    super.initState();
    _loadStaffList();
    _subscribeRealtime();
  }

  @override
  void dispose() {
    _realtimeChannel?.unsubscribe();
    super.dispose();
  }

  void _subscribeRealtime() {
    _realtimeChannel = SupabaseService.instance.subscribeToActivityLogs(() {
      if (_hasSearched && _selectedEmployee != null) {
        _loadReport();
      }
    });
  }

  Future<void> _loadStaffList() async {
    if (_isManagerOrDirector) {
      final list = await SupabaseService.instance.getActiveStaffList();
      if (mounted) {
        setState(() {
          _staffList = list;
        });
      }
    } else {
      // Staff can only see themselves
      final me = SupabaseService.instance.currentUser;
      if (me != null) {
        setState(() {
          _staffList = [me];
          _selectedEmployee = me;
        });
      }
    }
  }

  String _toDateKey(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Future<void> _pickFromDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _fromDate,
      firstDate: DateTime(2024),
      lastDate: DateTime.now(),
      builder: (context, child) => Theme(
        data: Theme.of(
          context,
        ).copyWith(colorScheme: ColorScheme.light(primary: AppTheme.primary)),
        child: child!,
      ),
    );
    if (picked != null) {
      setState(() {
        _fromDate = picked;
        if (_toDate.isBefore(_fromDate)) _toDate = _fromDate;
      });
    }
  }

  Future<void> _pickToDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _toDate,
      firstDate: _fromDate,
      lastDate: DateTime.now(),
      builder: (context, child) => Theme(
        data: Theme.of(
          context,
        ).copyWith(colorScheme: ColorScheme.light(primary: AppTheme.primary)),
        child: child!,
      ),
    );
    if (picked != null) {
      setState(() => _toDate = picked);
    }
  }

  Future<void> _pickRateDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _rateDate,
      firstDate: DateTime(2024),
      lastDate: DateTime.now(),
      helpText: 'Select Date for Rate',
      builder: (context, child) => Theme(
        data: Theme.of(
          context,
        ).copyWith(colorScheme: ColorScheme.light(primary: AppTheme.primary)),
        child: child!,
      ),
    );
    if (picked != null) {
      setState(() => _rateDate = picked);
    }
  }

  Future<void> _loadReport() async {
    if (!_isTotalBranch && _selectedEmployee == null) return;
    setState(() {
      _isLoading = true;
      _error = null;
      _hasSearched = true;
    });
    try {
      List<Map<String, dynamic>> rows;
      if (_isTotalBranch) {
        // Load all active employees' data and aggregate
        rows = await SupabaseService.instance
            .getEmployeeActivityReportForBranch(
              fromDate: _toDateKey(_fromDate),
              toDate: _toDateKey(_toDate),
            );
        // Fetch active employee count dynamically for threshold scaling
        final empCount = await SupabaseService.instance
            .getActiveEmployeeCount();
        if (mounted) setState(() => _branchEmployeeCount = empCount);
      } else {
        rows = await SupabaseService.instance.getEmployeeActivityReport(
          employeeUsername: _selectedEmployee!.username,
          fromDate: _toDateKey(_fromDate),
          toDate: _toDateKey(_toDate),
        );
        if (mounted) setState(() => _branchEmployeeCount = 0);
      }
      if (mounted) {
        setState(() {
          _reportRows = rows;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = 'Failed to load report';
          _isLoading = false;
        });
      }
    }
  }

  // ── Formatting helpers ────────────────────────────────────────────────────
  /// Format a number as comma-separated whole number (no decimal places)
  String _fmtNum(dynamic value) {
    if (value == null) return 'NV';
    final v = (value is num)
        ? value.toDouble()
        : double.tryParse(value.toString()) ?? 0.0;
    if (v == 0) return 'NV';
    final intVal = v.toInt();
    final abs = intVal.abs();
    final formatted = abs.toString().replaceAllMapped(
      RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
      (m) => '${m[1]},',
    );
    return intVal < 0 ? '-$formatted' : formatted;
  }

  /// Format a number as comma-separated whole number, returning '0' for zero
  String _fmtNumOrZero(dynamic value) {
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

  String _displayDate(DateTime d) {
    return '${d.month}/${d.day}/${d.year}';
  }

  String _displayDateLong(DateTime d) {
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
    return '${months[d.month]} ${d.day}, ${d.year}';
  }

  // ── KPI totals across all rows ────────────────────────────────────────────
  Map<String, double> _computeTotals() {
    final totals = <String, double>{
      'incremental_deposit': 0,
      'cash_collection': 0,
      'customer_base': 0,
      // A-Birr: combine a_birr_pro_activation + a_birr_activation → A-Birr Recruitment
      'a_birr_recruitment_combined': 0,
      // A-Birr Activation: combine a_birr_activation + any other variant → A-Birr Activation
      'a_birr_activation_combined': 0,
      'atm_card_activation': 0,
      'card_activation': 0,
      'biller_recruitment': 0,
      'biller_activation': 0,
      'agent_activation': 0,
      'pos_activation': 0,
      'e_school': 0,
      'daily_incremental': 0,
    };
    for (final row in _reportRows) {
      totals['incremental_deposit'] =
          (totals['incremental_deposit'] ?? 0) +
          (row['incremental_deposit'] ?? 0).toDouble();
      totals['cash_collection'] =
          (totals['cash_collection'] ?? 0) +
          (row['cash_collection'] ?? 0).toDouble();
      totals['customer_base'] =
          (totals['customer_base'] ?? 0) +
          (row['customer_base'] ?? 0).toDouble();
      // A-Birr Recruitment = a_birr_pro_activation (stored as recruitment) combined
      totals['a_birr_recruitment_combined'] =
          (totals['a_birr_recruitment_combined'] ?? 0) +
          (row['a_birr_pro_activation'] ?? 0).toDouble();
      // A-Birr Activation = a_birr_activation combined
      totals['a_birr_activation_combined'] =
          (totals['a_birr_activation_combined'] ?? 0) +
          (row['a_birr_activation'] ?? 0).toDouble();
      totals['atm_card_activation'] =
          (totals['atm_card_activation'] ?? 0) +
          (row['atm_card_activation'] ?? 0).toDouble();
      totals['card_activation'] =
          (totals['card_activation'] ?? 0) +
          (row['card_activation'] ?? 0).toDouble();
      totals['biller_recruitment'] =
          (totals['biller_recruitment'] ?? 0) +
          (row['biller_recruitment'] ?? 0).toDouble();
      totals['biller_activation'] =
          (totals['biller_activation'] ?? 0) +
          (row['biller_activation'] ?? 0).toDouble();
      totals['agent_activation'] =
          (totals['agent_activation'] ?? 0) +
          (row['agent_activation'] ?? 0).toDouble();
      totals['pos_activation'] =
          (totals['pos_activation'] ?? 0) +
          (row['pos_activation'] ?? 0).toDouble();
      totals['e_school'] =
          (totals['e_school'] ?? 0) + (row['e_school'] ?? 0).toDouble();
      totals['daily_incremental'] =
          (totals['daily_incremental'] ?? 0) +
          (row['daily_incremental'] ?? 0).toDouble();
    }
    return totals;
  }

  // ── Screenshot / Export ───────────────────────────────────────────────────
  Future<Uint8List?> _captureReport() async {
    if (!mounted) return null;
    try {
      // Render the full report content off-screen via overlay for complete capture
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

      // Wait for 3 frames: layout → paint → raster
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
          final image = await boundary.toImage(pixelRatio: 3.0);
          final byteData = await image.toByteData(
            format: ui.ImageByteFormat.png,
          );
          bytes = byteData?.buffer.asUint8List();
        }
      } finally {
        overlayEntry.remove();
      }
      return bytes;
    } catch (_) {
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
              child: SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () {
                    Navigator.pop(ctx);
                    _shareBytes(
                      bytes,
                      'image/png',
                      'employee_activity_report.png',
                    );
                  },
                  icon: const Icon(Icons.share),
                  label: const Text('Share'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.primary,
                    foregroundColor: Colors.white,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _shareBytes(
    Uint8List bytes,
    String mimeType,
    String fileName,
  ) async {
    try {
      final xFile = XFile.fromData(bytes, mimeType: mimeType, name: fileName);
      await SharePlus.instance.share(
        ShareParams(
          files: [xFile],
          text:
              'Employee Activity Report - ${_selectedEmployee?.fullName ?? ''}',
        ),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Report ready to share')));
      }
    }
  }

  Future<void> _exportPng() async {
    setState(() => _isCapturing = true);
    await Future.delayed(const Duration(milliseconds: 200));
    final bytes = await _captureReport();
    if (!mounted) return;
    setState(() => _isCapturing = false);
    if (bytes == null) return;
    final name =
        'employee_report_${_selectedEmployee?.username ?? 'report'}_${_toDateKey(_fromDate)}_${_toDateKey(_toDate)}.png';
    await saveOrShareEmployeeFile(
      bytes: bytes,
      fileName: name,
      mimeType: 'image/png',
      shareText: 'Employee Activity Report',
    );
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('PNG exported successfully')),
      );
    }
  }

  Future<void> _exportPdf() async {
    setState(() => _isCapturing = true);
    await Future.delayed(const Duration(milliseconds: 200));
    final bytes = await _captureReport();
    if (!mounted) return;
    setState(() => _isCapturing = false);
    if (bytes == null) return;
    final name =
        'employee_report_${_selectedEmployee?.username ?? 'report'}_${_toDateKey(_fromDate)}_${_toDateKey(_toDate)}.pdf';
    await saveOrShareEmployeeFile(
      bytes: bytes,
      fileName: name,
      mimeType: 'application/pdf',
      shareText: 'Employee Activity Report PDF',
    );
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('PDF exported successfully')),
      );
    }
  }

  Future<void> _exportExcel() async {
    final csv = _buildCsv();
    final bytes = Uint8List.fromList(utf8.encode(csv));
    final name =
        'employee_report_${_selectedEmployee?.username ?? 'report'}_${_toDateKey(_fromDate)}_${_toDateKey(_toDate)}.csv';
    await saveOrShareEmployeeFile(
      bytes: bytes,
      fileName: name,
      mimeType: 'text/csv',
      shareText: 'Employee Activity Report Excel',
    );
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Excel (CSV) exported successfully')),
      );
    }
  }

  String _buildCsv() {
    final branch = SupabaseService.instance.currentUser?.branch ?? 'Branch';
    final sb = StringBuffer();
    sb.writeln('South Region,$branch,Daily Activity Report Summary');
    sb.writeln(
      'Employee,${_selectedEmployee?.fullName ?? ''},From,${_toDateKey(_fromDate)},To,${_toDateKey(_toDate)}',
    );
    sb.writeln(
      'KPI,Since Feb 2026,${_displayDate(_fromDate)} - ${_displayDate(_toDate)},${_displayDateLong(_toDate)},Rate',
    );
    final totals = _computeTotals();
    final kpis = _buildKpiDefs();
    for (final kpi in kpis) {
      final sinceVal = totals[kpi.key] ?? 0;
      sb.writeln('"${kpi.label}",${_fmtNumOrZero(sinceVal)},,');
    }
    return sb.toString();
  }

  // ── Build ─────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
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
              'Activity Report',
              style: GoogleFonts.inter(
                fontWeight: FontWeight.w700,
                color: AppTheme.textPrimary,
                fontSize: 17,
              ),
            ),
            if (_isDirectorOrAreaManager)
              Text(
                SupabaseService.instance.directorSelectedBranch ??
                    'All Branches',
                style: GoogleFonts.inter(fontSize: 11, color: Colors.white70),
              ),
          ],
        ),
        actions: [
          if (_isDirectorOrAreaManager)
            IconButton(
              onPressed: () => _showDirectorBranchSelector(context),
              icon: const Icon(Icons.filter_list_rounded, color: Colors.white),
              tooltip: 'Select Branch',
            ),
          IconButton(
            onPressed: _hasSearched ? _loadReport : null,
            icon: const Icon(Icons.refresh_rounded, color: AppTheme.primary),
            tooltip: 'Refresh',
          ),
        ],
      ),
      body: Column(
        children: [
          _buildFilterPanel(),
          if (_hasSearched) _buildExportBar(),
          Expanded(child: _buildBody()),
        ],
      ),
    );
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
      // Reload staff list for the new branch selection
      setState(() {
        _selectedEmployee = null;
        _staffList = [];
      });
      await _loadStaffList();
      setState(() {});
    }
  }

  Widget _buildFilterPanel() {
    return Container(
      color: const Color(0xFF1A237E),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ── Dynamic selector: Branch or Employee ──────────────────────
          if (_isManagerOrDirector)
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(4),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: _isTotalBranch
                      ? '__branch__'
                      : (_selectedEmployee?.username),
                  hint: Text(
                    'Select Branch or Employee',
                    style: GoogleFonts.inter(
                      fontSize: 13,
                      color: Colors.black54,
                    ),
                  ),
                  isExpanded: true,
                  items: [
                    // Branch option at top
                    DropdownMenuItem<String>(
                      value: '__branch__',
                      child: Row(
                        children: [
                          Icon(
                            Icons.account_balance_rounded,
                            size: 16,
                            color: AppTheme.primary,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '${SupabaseService.instance.currentUser?.branch ?? 'Branch'} (Total)',
                              style: GoogleFonts.inter(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.primary,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                    // Individual employees
                    ..._staffList.map((s) {
                      return DropdownMenuItem<String>(
                        value: s.username,
                        child: Text(
                          '${s.fullName} (${s.username})',
                          style: GoogleFonts.inter(fontSize: 13),
                          overflow: TextOverflow.ellipsis,
                        ),
                      );
                    }),
                  ],
                  onChanged: (val) {
                    if (val == null) return;
                    setState(() {
                      if (val == '__branch__') {
                        _isTotalBranch = true;
                        _selectedEmployee = null;
                      } else {
                        _isTotalBranch = false;
                        _selectedEmployee = _staffList.firstWhere(
                          (s) => s.username == val,
                          orElse: () => _staffList.first,
                        );
                      }
                    });
                  },
                ),
              ),
            )
          else
            // Non-manager: show own name only (read-only)
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(4),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
              child: Text(
                _selectedEmployee != null
                    ? '${_selectedEmployee!.fullName} (${_selectedEmployee!.username})'
                    : 'Loading...',
                style: GoogleFonts.inter(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          const SizedBox(height: 8),
          // From / To date row
          Row(
            children: [
              Expanded(
                child: GestureDetector(
                  onTap: _pickFromDate,
                  child: Container(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 10,
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.calendar_today,
                          size: 14,
                          color: Colors.black54,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'From Date',
                                style: GoogleFonts.inter(
                                  fontSize: 10,
                                  color: Colors.black45,
                                ),
                              ),
                              Text(
                                _displayDate(_fromDate),
                                style: GoogleFonts.inter(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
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
              const SizedBox(width: 8),
              Expanded(
                child: GestureDetector(
                  onTap: _pickToDate,
                  child: Container(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 10,
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.calendar_today,
                          size: 14,
                          color: Colors.black54,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'To Date',
                                style: GoogleFonts.inter(
                                  fontSize: 10,
                                  color: Colors.black45,
                                ),
                              ),
                              Text(
                                _displayDate(_toDate),
                                style: GoogleFonts.inter(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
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
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: (_isTotalBranch || _selectedEmployee != null)
                  ? _loadReport
                  : null,
              icon: const Icon(Icons.search, size: 18),
              label: Text(
                _isTotalBranch ? 'Generate Branch Report' : 'Generate Report',
                style: GoogleFonts.inter(fontWeight: FontWeight.w600),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFFF6F00),
                foregroundColor: Colors.white,
                disabledBackgroundColor: Colors.grey.shade400,
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildExportBar() {
    return Container(
      color: Colors.grey.shade100,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      child: Row(
        children: [
          _exportBtn(
            icon: Icons.camera_alt_outlined,
            label: 'Screenshot',
            color: AppTheme.primary,
            onTap: _isCapturing ? null : _takeScreenshot,
          ),
          const SizedBox(width: 4),
          _exportBtn(
            icon: Icons.image_outlined,
            label: 'PNG',
            color: Colors.green.shade700,
            onTap: _isCapturing ? null : _exportPng,
          ),
          const SizedBox(width: 4),
          _exportBtn(
            icon: Icons.picture_as_pdf_outlined,
            label: 'PDF',
            color: Colors.red.shade700,
            onTap: _isCapturing ? null : _exportPdf,
          ),
          const SizedBox(width: 4),
          _exportBtn(
            icon: Icons.table_chart_outlined,
            label: 'Excel',
            color: Colors.teal.shade700,
            onTap: _exportExcel,
          ),
          const SizedBox(width: 4),
          _exportBtn(
            icon: Icons.share_outlined,
            label: 'Share',
            color: Colors.indigo.shade700,
            onTap: _isCapturing
                ? null
                : () async {
                    setState(() => _isCapturing = true);
                    await Future.delayed(const Duration(milliseconds: 200));
                    final bytes = await _captureReport();
                    if (mounted) {
                      setState(() => _isCapturing = false);
                      if (bytes != null) {
                        _shareBytes(
                          bytes,
                          'image/png',
                          'employee_activity_report.png',
                        );
                      }
                    }
                  },
          ),
        ],
      ),
    );
  }

  Widget _exportBtn({
    required IconData icon,
    required String label,
    required Color color,
    VoidCallback? onTap,
  }) {
    return Expanded(
      child: OutlinedButton.icon(
        onPressed: onTap,
        icon: Icon(icon, size: 13),
        label: Text(label, style: const TextStyle(fontSize: 10)),
        style: OutlinedButton.styleFrom(
          foregroundColor: color,
          side: BorderSide(color: color),
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
          minimumSize: const Size(0, 32),
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return const Center(
        child: CircularProgressIndicator(color: AppTheme.primary),
      );
    }
    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.error_outline_rounded, color: AppTheme.error, size: 48),
            const SizedBox(height: 12),
            Text(_error!),
            const SizedBox(height: 16),
            ElevatedButton(onPressed: _loadReport, child: const Text('Retry')),
          ],
        ),
      );
    }
    if (!_hasSearched) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.filter_alt_outlined,
              size: 64,
              color: Colors.grey.shade400,
            ),
            const SizedBox(height: 16),
            Text(
              'Select an employee and date range\nthen tap Generate Report',
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(
                fontSize: 14,
                color: Colors.grey.shade500,
              ),
            ),
          ],
        ),
      );
    }
    if (_reportRows.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.inbox_outlined, size: 64, color: Colors.grey.shade400),
            const SizedBox(height: 16),
            Text(
              'No activities found for the selected\nemployee and date range.',
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(
                fontSize: 14,
                color: Colors.grey.shade500,
              ),
            ),
          ],
        ),
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(8),
      child: RepaintBoundary(
        key: _reportKey,
        child: Container(color: Colors.white, child: _buildReportContent()),
      ),
    );
  }

  // ── Reference-matching report layout ─────────────────────────────────────
  Widget _buildReportContent() {
    final totals = _computeTotals();
    final kpis = _buildKpiDefs();
    final employee = _selectedEmployee;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // ── Header block (dark blue) ──────────────────────────────────────
        _headerBlock('South Region'),
        _headerBlock(
          SupabaseService.instance.currentUser?.branch ?? 'Branch',
          bgColor: const Color(0xFFFF6F00),
        ),
        _headerBlock(
          'Daily Activity Report Summary',
          bgColor: const Color(0xFF1A237E),
          fontSize: 13,
        ),

        // ── Filter info row ───────────────────────────────────────────────
        _buildFilterInfoRow(employee),

        // ── KPI table ────────────────────────────────────────────────────
        _buildKpiTable(kpis, totals),

        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Text(
            'Total submissions: ${_reportRows.length} day(s)  |  Period: ${_displayDate(_fromDate)} – ${_displayDate(_toDate)}',
            style: GoogleFonts.inter(fontSize: 10, color: Colors.grey.shade600),
          ),
        ),
        const SizedBox(height: 4),
      ],
    );
  }

  Widget _headerBlock(
    String text, {
    Color bgColor = const Color(0xFF1A237E),
    double fontSize = 14,
  }) {
    return Container(
      width: double.infinity,
      color: bgColor,
      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontFamily: 'serif',
          fontSize: fontSize + 2,
          fontWeight: FontWeight.w900,
          color: Colors.white,
        ),
      ),
    );
  }

  Widget _buildFilterInfoRow(StaffUser? employee) {
    return Table(
      border: TableBorder.all(color: Colors.black, width: 0.5),
      columnWidths: const {
        0: FlexColumnWidth(1.5),
        1: FlexColumnWidth(2),
        2: FlexColumnWidth(0.8),
        3: FlexColumnWidth(2),
        4: FlexColumnWidth(2.5),
      },
      children: [
        TableRow(
          decoration: const BoxDecoration(color: Color(0xFFFFF9C4)),
          children: [
            _infoCell('From Date', bold: true, center: true),
            _infoCell(_displayDate(_fromDate), center: true),
            _infoCell('To', bold: true, center: true),
            _infoCell(_displayDate(_toDate), center: true),
            // Selected name — contained with ellipsis, never overflows
            TableCell(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                child: Text(
                  _isTotalBranch
                      ? '${SupabaseService.instance.currentUser?.branch ?? 'Branch'} (Total)'
                      : (employee?.fullName ?? ''),
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                  maxLines: 2,
                  style: const TextStyle(
                    fontFamily: 'serif',
                    fontSize: 13.0,
                    fontWeight: FontWeight.w900,
                    color: Colors.black,
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildKpiTable(List<_KpiDef> kpis, Map<String, double> totals) {
    // Determine single-day report: if fromDate == toDate, show that day's value
    final isSingleDay =
        _fromDate.year == _toDate.year &&
        _fromDate.month == _toDate.month &&
        _fromDate.day == _toDate.day;

    // For single day, find that row
    Map<String, dynamic>? singleDayRow;
    if (isSingleDay && _reportRows.isNotEmpty) {
      singleDayRow = _reportRows.first;
    }

    // Find the row matching _rateDate for the Rate column calculation
    final rateDateKey = _toDateKey(_rateDate);
    Map<String, dynamic>? rateDateRow;
    for (final row in _reportRows) {
      final rowDate = (row['date'] ?? row['report_date'] ?? '').toString();
      if (rowDate == rateDateKey) {
        rateDateRow = row;
        break;
      }
    }

    // When Branch is selected, add a narrow spacing column between Date and Rate.
    // When an employee is selected, no spacing column.
    final Map<int, TableColumnWidth> columnWidths = _isTotalBranch
        ? const {
            0: FlexColumnWidth(2.8),
            1: FlexColumnWidth(2.2),
            2: FlexColumnWidth(1.6),
            3: FlexColumnWidth(2.4),
            4: FixedColumnWidth(6), // spacing column
            5: FlexColumnWidth(2.0),
          }
        : const {
            0: FlexColumnWidth(2.8),
            1: FlexColumnWidth(2.2),
            2: FlexColumnWidth(1.6),
            3: FlexColumnWidth(2.4),
            4: FlexColumnWidth(2.0),
          };

    // Build header row
    final headerChildren = <Widget>[
      _thCell('KPI'),
      _thCell('Since Feb,\n2026'),
      _thCell(
        _displayDate(_fromDate).split('/')[0] ==
                _displayDate(_toDate).split('/')[0]
            ? _monthName(_fromDate.month)
            : '${_monthName(_fromDate.month)}-${_monthName(_toDate.month)}',
      ),
      // 4th column: selectable Date header
      TableCell(
        child: GestureDetector(
          onTap: _pickRateDate,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    _displayDate(_rateDate),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontFamily: 'serif',
                      fontSize: 13.0,
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                    ),
                  ),
                ),
                const SizedBox(width: 3),
                const Icon(
                  Icons.calendar_today,
                  size: 11,
                  color: Color(0xFFFFCC80),
                ),
              ],
            ),
          ),
        ),
      ),
    ];

    if (_isTotalBranch) {
      // Spacing column header
      headerChildren.add(
        TableCell(child: Container(color: const Color(0xFF1A237E), width: 6)),
      );
    }

    headerChildren.add(_thCell('Rate'));

    return Table(
      border: TableBorder.all(color: Colors.black, width: 0.5),
      columnWidths: columnWidths,
      children: [
        // ── Column header row ─────────────────────────────────────────────
        TableRow(
          decoration: const BoxDecoration(color: Color(0xFF1A237E)),
          children: headerChildren,
        ),
        // ── KPI rows ──────────────────────────────────────────────────────
        ...kpis.asMap().entries.map((entry) {
          final i = entry.key;
          final kpi = entry.value;
          final sinceVal = totals[kpi.key] ?? 0;

          // Get the single-day value for the To-date (4th column display)
          double? oneDayVal;
          if (singleDayRow != null) {
            if (kpi.key == 'a_birr_recruitment_combined') {
              oneDayVal = (singleDayRow['a_birr_pro_activation'] ?? 0)
                  .toDouble();
            } else if (kpi.key == 'a_birr_activation_combined') {
              oneDayVal = (singleDayRow['a_birr_activation'] ?? 0).toDouble();
            } else {
              oneDayVal = (singleDayRow[kpi.key] ?? 0).toDouble();
            }
          }

          // Get the _rateDate row's value for Rate calculation
          double rateDayVal = 0.0;
          if (rateDateRow != null) {
            if (kpi.key == 'a_birr_recruitment_combined') {
              rateDayVal = (rateDateRow['a_birr_pro_activation'] ?? 0)
                  .toDouble();
            } else if (kpi.key == 'a_birr_activation_combined') {
              rateDayVal = (rateDateRow['a_birr_activation'] ?? 0).toDouble();
            } else {
              rateDayVal = (rateDateRow[kpi.key] ?? 0).toDouble();
            }
          }

          // Compute rating from _rateDate's value only
          final thresholdKey = kpi.thresholdKey;
          // For branch total mode: scale down to per-employee equivalent for rating
          final scaledRateDayVal = _isTotalBranch
              ? ((_branchEmployeeCount > 0)
                    ? rateDayVal / _branchEmployeeCount
                    : rateDayVal)
              : rateDayVal;
          final rating = SupabaseService.computeKpiRating(
            scaledRateDayVal,
            0,
            kpiKey: thresholdKey,
          );

          final isOrange = i % 2 == 0;
          final rowBg = isOrange ? const Color(0xFFFFF3E0) : Colors.white;
          final labelColor = isOrange ? const Color(0xFFE65100) : Colors.black;

          final rowChildren = <Widget>[
            // KPI label
            TableCell(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                child: Text(
                  kpi.label,
                  style: GoogleFonts.playfairDisplay(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: labelColor,
                  ),
                ),
              ),
            ),
            // Since Feb 2026 (cumulative total for period)
            _tdCell(
              _fmtNum(sinceVal),
              bold: true,
              color: const Color(0xFF1565C0),
            ),
            // Month column (period total)
            _tdCell(_fmtNum(sinceVal), color: const Color(0xFF1565C0)),
            // Date column (single-day value for To-date)
            _tdCell(
              oneDayVal != null ? _fmtNumOrZero(oneDayVal) : 'NV',
              color: const Color(0xFF1565C0),
            ),
          ];

          if (_isTotalBranch) {
            // Narrow spacing cell between Date and Rate
            rowChildren.add(
              TableCell(
                child: Container(color: Colors.grey.shade300, width: 6),
              ),
            );
          }

          rowChildren.add(_ratingCell(rating));

          return TableRow(
            decoration: BoxDecoration(color: rowBg),
            children: rowChildren,
          );
        }),
      ],
    );
  }

  /// Build a rating cell with colored background and label
  TableCell _ratingCell(KpiRating rating) {
    return TableCell(
      child: Container(
        color: rating.color,
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
        child: Text(
          rating.label,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: 'serif',
            fontSize: 12.0,
            fontWeight: FontWeight.w900,
            color: rating.textColor,
          ),
        ),
      ),
    );
  }

  String _monthName(int month) {
    const names = [
      '',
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
    return names[month];
  }

  // ── Table cell helpers ────────────────────────────────────────────────────
  TableCell _thCell(String text) {
    return TableCell(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontFamily: 'serif',
            fontSize: 13.0,
            fontWeight: FontWeight.w900,
            color: Colors.white,
          ),
        ),
      ),
    );
  }

  TableCell _tdCell(
    String text, {
    bool bold = false,
    Color? color,
    Color? bgColor,
  }) {
    final isNegative = text.startsWith('-');
    return TableCell(
      child: Container(
        color: bgColor,
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
        child: Text(
          text,
          textAlign: TextAlign.center,
          // No overflow ellipsis — show full number
          style: TextStyle(
            fontFamily: 'serif',
            fontSize: 13.0,
            fontWeight: FontWeight.w900,
            color: isNegative ? Colors.red : (color ?? Colors.black),
          ),
        ),
      ),
    );
  }

  TableCell _infoCell(String text, {bool bold = false, bool center = false}) {
    return TableCell(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
        child: Text(
          text,
          textAlign: center ? TextAlign.center : TextAlign.left,
          style: const TextStyle(
            fontFamily: 'serif',
            fontSize: 13.0,
            fontWeight: FontWeight.w900,
            color: Colors.black,
          ),
        ),
      ),
    );
  }

  // ── KPI definitions ───────────────────────────────────────────────────────
  /// KPI definitions — A-Birr Pro Recruitment and A-Birr Pro Activation are
  /// standardized to "A-Birr Recruitment" and "A-Birr Activation" per spec §5-6.
  List<_KpiDef> _buildKpiDefs() {
    return [
      _KpiDef(
        'incremental_deposit',
        'Deposit',
        thresholdKey: 'incremental_deposit',
      ),
      _KpiDef(
        'cash_collection',
        'Cash Collection',
        thresholdKey: 'cash_collection',
      ),
      _KpiDef('customer_base', 'Customer Base', thresholdKey: 'customer_base'),
      // A-Birr Recruitment = a_birr_pro_activation field (standardized display name)
      _KpiDef(
        'a_birr_recruitment_combined',
        'A-Birr Recruitment',
        thresholdKey: 'a_birr_pro_activation',
      ),
      // A-Birr Activation = a_birr_activation field (standardized display name)
      _KpiDef(
        'a_birr_activation_combined',
        'A-Birr Activation',
        thresholdKey: 'a_birr_activation',
      ),
      _KpiDef(
        'atm_card_activation',
        'Card Recruitment',
        thresholdKey: 'atm_card_activation',
      ),
      _KpiDef(
        'card_activation',
        'Card Activation',
        thresholdKey: 'card_activation',
      ),
      _KpiDef(
        'biller_recruitment',
        'Biller Recruitment',
        thresholdKey: 'biller_recruitment',
      ),
      _KpiDef(
        'biller_activation',
        'Biller Activation',
        thresholdKey: 'biller_activation',
      ),
      _KpiDef(
        'agent_activation',
        'Agent Activated',
        thresholdKey: 'agent_activation',
      ),
      _KpiDef('pos_activation', 'POS', thresholdKey: 'pos_activation'),
      _KpiDef('e_school', 'School', thresholdKey: 'e_school'),
      _KpiDef(
        'daily_incremental',
        'Transaction',
        thresholdKey: 'daily_incremental',
      ),
    ];
  }
}

class _KpiDef {
  final String key;
  final String label;
  final String? thresholdKey;
  _KpiDef(this.key, this.label, {this.thresholdKey});
}
