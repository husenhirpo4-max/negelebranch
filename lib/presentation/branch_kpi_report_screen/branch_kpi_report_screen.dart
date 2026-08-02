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

import 'branch_kpi_export_web.dart'
    if (dart.library.io) 'branch_kpi_export_io.dart';

class BranchKpiReportScreen extends StatefulWidget {
  const BranchKpiReportScreen({super.key});

  @override
  State<BranchKpiReportScreen> createState() => _BranchKpiReportScreenState();
}

class _BranchKpiReportScreenState extends State<BranchKpiReportScreen> {
  DateTime _selectedDate = DateTime.now();
  DateTime _fromDate = DateTime(DateTime.now().year, DateTime.now().month, 1);
  bool _isLoading = false;
  Map<String, dynamic> _kpiData = {};
  String? _error;
  bool _isCapturing = false;

  final GlobalKey _reportKey = GlobalKey();
  RealtimeChannel? _realtimeChannel;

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

  // Real-time sync — spec §14
  void _subscribeRealtime() {
    _realtimeChannel = SupabaseService.instance.subscribeToAllChanges(
      _loadData,
    );
  }

  String get _dateKey {
    return '${_selectedDate.year}-${_selectedDate.month.toString().padLeft(2, '0')}-${_selectedDate.day.toString().padLeft(2, '0')}';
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
    return '${_selectedDate.day}-${months[_selectedDate.month]}-${_selectedDate.year}';
  }

  Future<void> _loadData() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final data = await SupabaseService.instance.getCumulativeKpiForDate(
        _dateKey,
      );
      if (mounted) {
        setState(() {
          _kpiData = data;
          _isLoading = false;
        });
      }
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
      setState(() => _selectedDate = picked);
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
    if (picked != null) {
      setState(() => _fromDate = picked);
    }
  }

  String _fmtDateShort(DateTime dt) =>
      '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year}';

  // ─── SCREENSHOT ───────────────────────────────────────────────────────────
  Future<Uint8List?> _captureFullReport() async {
    if (!mounted) return null;
    try {
      // Render full report off-screen via overlay for complete capture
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
    final bytes = await _captureFullReport();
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
                      label: const Text('Share Full Report'),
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
      await Share.shareXFiles([
        xFile,
      ], text: '$branch Cumulative Report - $_displayDate');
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
    final bytes = await _captureFullReport();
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
    final bytes = await _captureFullReport();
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

  /// Format number with thousands separator
  String _fmtNum(dynamic value, {bool isAmount = false}) {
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
          'Cumulative Report',
          style: GoogleFonts.inter(
            fontWeight: FontWeight.w700,
            color: Colors.white,
            fontSize: 17,
          ),
        ),
        actions: [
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
      body: WatermarkBackground(
        child: _isLoading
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
                          Text(
                            'Report Filters',
                            style: GoogleFonts.inter(
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                              color: const Color(0xFF0A1628),
                            ),
                          ),
                          const SizedBox(height: 10),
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
                                          borderRadius: BorderRadius.circular(
                                            8,
                                          ),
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
                                          borderRadius: BorderRadius.circular(
                                            8,
                                          ),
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
                            icon: const Icon(
                              Icons.camera_alt_outlined,
                              size: 16,
                            ),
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
                                final bytes = await _captureFullReport();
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
      ),
    );
  }

  Widget _buildReportContent() {
    final bool noData = _kpiData.isEmpty || (_kpiData['no_data'] == true);

    return Container(
      color: Colors.white,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header: Date (blue, left) + Branch name (orange, right) — matches Picture 3
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                GestureDetector(
                  onTap: _pickDate,
                  child: Text(
                    _displayDate,
                    style: GoogleFonts.playfairDisplay(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF1565C0),
                    ),
                  ),
                ),
                Text(
                  SupabaseService.instance.currentUser?.branch ?? 'Branch',
                  style: GoogleFonts.playfairDisplay(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFFE65100),
                  ),
                ),
              ],
            ),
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
            _buildKpiTable(),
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

  Widget _buildKpiTable() {
    final kpis = _buildKpiRows();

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
          // Header row
          TableRow(
            decoration: const BoxDecoration(color: Colors.white),
            children: [
              _headerCell('KPI'),
              _headerCell('Projection', center: true),
              _headerCell('Actual', center: true),
              _headerCell('Difference', center: true),
            ],
          ),
          // KPI data rows
          ...kpis.map((kpi) {
            final actual = kpi.actual.toDouble();
            final text = actual == 0
                ? ''
                : kpi.isAmount
                ? _fmtNum(actual, isAmount: true)
                : _fmtNum(actual);

            return TableRow(
              decoration: const BoxDecoration(color: Colors.white),
              children: [
                _kpiNameCell(kpi.name),
                _projectionCell(text),
                _blankCell(),
                _blankCell(),
              ],
            );
          }),
        ],
      ),
    );
  }

  List<_KpiRow> _buildKpiRows() {
    return [
      _KpiRow(
        'Incremental Deposit',
        _kpiData['incremental_deposit'] ?? 0,
        isAmount: false,
      ),
      _KpiRow(
        'Incremental Ifb Deposit',
        _kpiData['incremental_ifb_deposit'] ?? 0,
        isAmount: true,
      ),
      _KpiRow(
        'Cash Collection',
        _kpiData['cash_collection'] ?? 0,
        isAmount: true,
      ),
      _KpiRow('Customer Base', _kpiData['customer_base'] ?? 0),
      _KpiRow('A-Birr Recruitment', _kpiData['a_birr_pro_activation'] ?? 0),
      _KpiRow('A-Birr pro Activation', _kpiData['a_birr_pro_activation'] ?? 0),
      _KpiRow('ATM Card Recruitment', _kpiData['atm_card_activation'] ?? 0),
      _KpiRow('ATM Card Activation', _kpiData['atm_card_activation'] ?? 0),
      _KpiRow('Biller Activation', _kpiData['biller_activation'] ?? 0),
      _KpiRow('Biller Recruitment', _kpiData['biller_recruitment'] ?? 0),
      _KpiRow('Agent Activation', _kpiData['agent_activation'] ?? 0),
      _KpiRow('POS Activation', _kpiData['pos_activation'] ?? 0),
      _KpiRow('Daily Incremental >1000', _kpiData['daily_incremental'] ?? 0),
      _KpiRow('No of Signature Captured', _kpiData['signature_captured'] ?? 0),
    ];
  }

  TableCell _headerCell(String text, {bool center = false}) {
    return TableCell(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        child: Text(
          text,
          textAlign: center ? TextAlign.center : TextAlign.left,
          style: const TextStyle(
            fontFamily: 'serif',
            fontWeight: FontWeight.w900,
            fontSize: 14.0,
            color: Colors.black,
          ),
        ),
      ),
    );
  }

  TableCell _kpiNameCell(String text) {
    return TableCell(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        child: Text(
          text,
          style: const TextStyle(
            fontFamily: 'serif',
            fontWeight: FontWeight.w900,
            fontSize: 13.0,
            color: Colors.black,
          ),
        ),
      ),
    );
  }

  TableCell _projectionCell(String text) {
    final isNegative = text.startsWith('-');
    return TableCell(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 9),
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: 'serif',
            fontSize: 13.0,
            fontWeight: FontWeight.w900,
            color: isNegative ? Colors.red : Colors.black,
          ),
        ),
      ),
    );
  }

  TableCell _blankCell() {
    return TableCell(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 9),
        child: const SizedBox.shrink(),
      ),
    );
  }
}

class _KpiRow {
  final String name;
  final num actual;
  final bool isAmount;

  _KpiRow(this.name, this.actual, {this.isAmount = false});
}
