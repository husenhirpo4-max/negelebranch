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
import '../../widgets/watermark_background.dart';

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

  // ── State ─────────────────────────────────────────────────────────────────
  bool _isLoading = false;
  bool _isCapturing = false;
  List<StaffUser> _staffList = [];
  List<Map<String, dynamic>> _reportRows = [];
  bool _hasSearched = false;
  String? _error;

  final GlobalKey _reportKey = GlobalKey();
  RealtimeChannel? _realtimeChannel;

  bool get _isManager =>
      SupabaseService.instance.currentUser?.isManager ?? false;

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
    if (_isManager) {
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
      } else {
        rows = await SupabaseService.instance.getEmployeeActivityReport(
          employeeUsername: _selectedEmployee!.username,
          fromDate: _toDateKey(_fromDate),
          toDate: _toDateKey(_toDate),
        );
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
  String _fmtNum(dynamic value, {bool isAmount = false}) {
    if (value == null) return 'NV';
    final v = (value is num)
        ? value.toDouble()
        : double.tryParse(value.toString()) ?? 0.0;
    if (v == 0) return 'NV';
    if (isAmount) {
      final parts = v.toStringAsFixed(2).split('.');
      final intPart = parts[0].replaceAllMapped(
        RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
        (m) => '${m[1]},',
      );
      return '$intPart.${parts[1]}';
    } else {
      final intVal = v.toInt();
      return intVal.toString().replaceAllMapped(
        RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
        (m) => '${m[1]},',
      );
    }
  }

  String _fmtNumOrZero(dynamic value, {bool isAmount = false}) {
    if (value == null) return '0';
    final v = (value is num)
        ? value.toDouble()
        : double.tryParse(value.toString()) ?? 0.0;
    if (isAmount) {
      final parts = v.toStringAsFixed(2).split('.');
      final intPart = parts[0].replaceAllMapped(
        RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
        (m) => '${m[1]},',
      );
      return '$intPart.${parts[1]}';
    } else {
      final intVal = v.toInt();
      return intVal.toString().replaceAllMapped(
        RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
        (m) => '${m[1]},',
      );
    }
  }

  String _displayDate(DateTime d) {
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
      'a_birr_pro_activation': 0,
      'atm_card_activation': 0,
      'biller_recruitment': 0,
      'biller_activation': 0,
      'agent_activation': 0,
      'pos_activation': 0,
      'e_school': 0,
      'daily_incremental': 0,
    };
    for (final row in _reportRows) {
      for (final key in totals.keys) {
        totals[key] = (totals[key] ?? 0) + (row[key] ?? 0).toDouble();
      }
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
      await Share.shareXFiles(
        [xFile],
        text: 'Employee Activity Report - ${_selectedEmployee?.fullName ?? ''}',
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
      'KPI,Since Feb 2026,${_displayDate(_fromDate)} - ${_displayDate(_toDate)},1 Day Report,${_displayDateLong(_toDate)},Rate/KPI,%age,NA Total',
    );
    final totals = _computeTotals();
    final kpis = _buildKpiDefs();
    for (final kpi in kpis) {
      final sinceVal = totals[kpi.key] ?? 0;
      sb.writeln(
        '"${kpi.label}",${_fmtNumOrZero(sinceVal, isAmount: kpi.isAmount)},,,,,,',
      );
    }
    return sb.toString();
  }

  // ── Build ─────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: const Color(0xFF0A1628),
        elevation: 1,
        iconTheme: const IconThemeData(color: Color(0xFFFF8C00)),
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
        title: Text(
          'Activity Report',
          style: GoogleFonts.inter(
            fontWeight: FontWeight.w700,
            color: AppTheme.textPrimary,
            fontSize: 17,
          ),
        ),
        actions: [
          IconButton(
            onPressed: _hasSearched ? _loadReport : null,
            icon: const Icon(Icons.refresh_rounded, color: AppTheme.primary),
            tooltip: 'Refresh',
          ),
        ],
      ),
      body: WatermarkBackground(
        child: Column(
          children: [
            _buildFilterPanel(),
            if (_hasSearched) _buildExportBar(),
            Expanded(child: _buildBody()),
          ],
        ),
      ),
    );
  }

  Widget _buildFilterPanel() {
    return Container(
      color: const Color(0xFF1A237E),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Employee dropdown — only shown when not in Total Branch mode
          if (!_isTotalBranch)
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(4),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<StaffUser>(
                  value: _selectedEmployee,
                  hint: Text(
                    'Select Employee',
                    style: GoogleFonts.inter(
                      fontSize: 13,
                      color: Colors.black54,
                    ),
                  ),
                  isExpanded: true,
                  items: _staffList.map((s) {
                    return DropdownMenuItem<StaffUser>(
                      value: s,
                      child: Text(
                        '${s.fullName} (${s.username})',
                        style: GoogleFonts.inter(fontSize: 13),
                        overflow: TextOverflow.ellipsis,
                      ),
                    );
                  }).toList(),
                  onChanged: _isManager
                      ? (val) => setState(() => _selectedEmployee = val)
                      : null,
                ),
              ),
            ),
          // Total Branch toggle (manager only)
          if (_isManager) ...[
            const SizedBox(height: 6),
            GestureDetector(
              onTap: () => setState(() {
                _isTotalBranch = !_isTotalBranch;
                if (_isTotalBranch) _selectedEmployee = null;
              }),
              child: Container(
                decoration: BoxDecoration(
                  color: _isTotalBranch
                      ? const Color(0xFFFF6F00)
                      : Colors.white.withAlpha(30),
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(
                    color: _isTotalBranch
                        ? const Color(0xFFFF6F00)
                        : Colors.white.withAlpha(80),
                  ),
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                child: Row(
                  children: [
                    Icon(
                      _isTotalBranch
                          ? Icons.check_box_rounded
                          : Icons.check_box_outline_blank_rounded,
                      color: Colors.white,
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Total Branch (All Active Employees)',
                      style: GoogleFonts.inter(
                        fontSize: 13,
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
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
            _infoCell(
              _isTotalBranch ? 'Total Branch' : (employee?.fullName ?? ''),
              bold: true,
              center: true,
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

    return Table(
      border: TableBorder.all(color: Colors.black, width: 0.5),
      columnWidths: const {
        0: FlexColumnWidth(2.8),
        1: FlexColumnWidth(1.8),
        2: FlexColumnWidth(1.4),
        3: FlexColumnWidth(1.6),
        4: FlexColumnWidth(2.0),
        5: FlexColumnWidth(1.4),
        6: FlexColumnWidth(1.0),
        7: FlexColumnWidth(1.0),
      },
      children: [
        // ── Column header row ─────────────────────────────────────────────
        TableRow(
          decoration: const BoxDecoration(color: Color(0xFF1A237E)),
          children: [
            _thCell('KPI'),
            _thCell('Since Feb,\n2026'),
            _thCell(
              _displayDate(_fromDate).split('/')[0] ==
                      _displayDate(_toDate).split('/')[0]
                  ? _monthName(_fromDate.month)
                  : '${_monthName(_fromDate.month)}-${_monthName(_toDate.month)}',
            ),
            _thCell('1 Day\nReport'),
            _thCell(_displayDateLong(_toDate)),
            _thCell('Rate/KPI'),
            _thCell('%age'),
            _thCell('NA\nTotal'),
          ],
        ),
        // ── KPI rows ──────────────────────────────────────────────────────
        ...kpis.asMap().entries.map((entry) {
          final i = entry.key;
          final kpi = entry.value;
          final sinceVal = totals[kpi.key] ?? 0;
          final oneDayVal = singleDayRow != null
              ? (singleDayRow[kpi.key] ?? 0).toDouble()
              : null;

          final isOrange = i % 2 == 0;
          final rowBg = isOrange ? const Color(0xFFFFF3E0) : Colors.white;
          final labelColor = isOrange ? const Color(0xFFE65100) : Colors.black;

          return TableRow(
            decoration: BoxDecoration(color: rowBg),
            children: [
              // KPI label
              TableCell(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 5,
                  ),
                  child: Text(
                    kpi.label,
                    style: GoogleFonts.playfairDisplay(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: labelColor,
                    ),
                  ),
                ),
              ),
              // Since Feb 2026 (cumulative total for period)
              _tdCell(
                _fmtNum(sinceVal, isAmount: kpi.isAmount),
                bold: true,
                color: const Color(0xFF1565C0),
              ),
              // Month column (same as since for simplicity — period total)
              _tdCell(
                _fmtNum(sinceVal, isAmount: kpi.isAmount),
                color: const Color(0xFF1565C0),
              ),
              // 1 Day Report
              _tdCell(
                oneDayVal != null
                    ? _fmtNumOrZero(oneDayVal, isAmount: kpi.isAmount)
                    : '0',
              ),
              // Date column (same as 1 day if single day, else NV)
              _tdCell(
                oneDayVal != null
                    ? _fmtNumOrZero(oneDayVal, isAmount: kpi.isAmount)
                    : 'NV',
                color: const Color(0xFF1565C0),
              ),
              // Rate/KPI — placeholder
              _tdCell('', bgColor: const Color(0xFFE91E63).withAlpha(38)),
              // %age — placeholder
              _tdCell(''),
              // NA Total — placeholder
              _tdCell(''),
            ],
          );
        }),
      ],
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
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 5),
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontFamily: 'serif',
            fontSize: 12.0,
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
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 5),
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: 'serif',
            fontSize: 12.0,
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
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
        child: Text(
          text,
          textAlign: center ? TextAlign.center : TextAlign.left,
          style: const TextStyle(
            fontFamily: 'serif',
            fontSize: 12.0,
            fontWeight: FontWeight.w900,
            color: Colors.black,
          ),
          overflow: TextOverflow.ellipsis,
        ),
      ),
    );
  }

  // ── KPI definitions ───────────────────────────────────────────────────────
  List<_KpiDef> _buildKpiDefs() {
    return [
      _KpiDef('incremental_deposit', 'Deposit', isAmount: true),
      _KpiDef('cash_collection', 'Cash Collection', isAmount: true),
      _KpiDef('customer_base', 'Customer Base'),
      _KpiDef('a_birr_pro_activation', 'A-Birr Activated'),
      _KpiDef('atm_card_activation', 'ATM Activated'),
      _KpiDef('biller_recruitment', 'Biller Recruitment'),
      _KpiDef('biller_activation', 'Biller Activation'),
      _KpiDef('agent_activation', 'Agent Activated'),
      _KpiDef('pos_activation', 'POS'),
      _KpiDef('e_school', 'School'),
      _KpiDef('daily_incremental', 'Transaction'),
    ];
  }
}

class _KpiDef {
  final String key;
  final String label;
  final bool isAmount;
  _KpiDef(this.key, this.label, {this.isAmount = false});
}
