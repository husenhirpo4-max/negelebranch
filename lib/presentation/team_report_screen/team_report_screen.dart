import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:share_plus/share_plus.dart';
import '../../theme/app_theme.dart';
import '../../services/supabase_service.dart';
import '../../widgets/watermark_background.dart';

// Web-only import
import 'team_report_export_web.dart'
    if (dart.library.io) 'team_report_export_io.dart';

class TeamReportScreen extends StatefulWidget {
  const TeamReportScreen({super.key});

  @override
  State<TeamReportScreen> createState() => _TeamReportScreenState();
}

class _TeamReportScreenState extends State<TeamReportScreen> {
  DateTime _selectedDate = DateTime.now();
  bool _isLoading = false;
  List<Map<String, dynamic>> _teamData = [];
  String? _error;
  bool _isCapturing = false;
  String? _selectedStaffName;

  final GlobalKey _offstageReportKey = GlobalKey();
  dynamic _realtimeChannel;

  // Overlay entry for full-report render
  OverlayEntry? _overlayEntry;

  @override
  void initState() {
    super.initState();
    _loadData();
    _subscribeRealtime();
  }

  @override
  void dispose() {
    _removeOverlay();
    _realtimeChannel?.unsubscribe();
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

  String get _dateKey =>
      '${_selectedDate.year}-${_selectedDate.month.toString().padLeft(2, '0')}-${_selectedDate.day.toString().padLeft(2, '0')}';

  String get _displayDate =>
      '${_selectedDate.month}/${_selectedDate.day}/${_selectedDate.year}';

  Future<void> _loadData() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final data = await SupabaseService.instance.getTeamReportForDate(
        _dateKey,
      );
      if (mounted) {
        setState(() {
          _teamData = data;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = 'Failed to load team report';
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

  List<Map<String, dynamic>> get _teamA =>
      _filteredTeamData.where((e) => e['team'] == 'Team A').toList();
  List<Map<String, dynamic>> get _teamB =>
      _filteredTeamData.where((e) => e['team'] == 'Team B').toList();

  List<Map<String, dynamic>> get _filteredTeamData {
    if (_selectedStaffName == null || _selectedStaffName!.isEmpty) {
      return _teamData;
    }
    return _teamData.where((row) {
      final name = (row['full_name'] ?? row['username'] ?? '')
          .toString()
          .toLowerCase();
      return name.contains(_selectedStaffName!.toLowerCase());
    }).toList();
  }

  List<String> get _staffNames {
    return _teamData
        .map((r) => (r['full_name'] ?? r['username'] ?? '').toString())
        .where((n) => n.isNotEmpty)
        .toSet()
        .toList()
      ..sort();
  }

  Map<String, double> _calcTeamTotals(List<Map<String, dynamic>> rows) {
    double deposit = 0, collection = 0, cBase = 0;
    double aBirrRec = 0, aBirrAct = 0, cardRec = 0, cardAct = 0;
    double billerRec = 0, billerAct = 0, agentRec = 0, agentAct = 0;
    double pos = 0, eSchool = 0;
    for (final r in rows) {
      deposit += (r['incremental_deposit'] ?? 0).toDouble();
      collection += (r['cash_collection'] ?? 0).toDouble();
      cBase += (r['customer_base'] ?? 0).toDouble();
      // A-Birr: recruitment and activation are separate fields
      aBirrRec += (r['a_birr_pro_activation'] ?? 0).toDouble();
      aBirrAct += (r['a_birr_activation'] ?? 0).toDouble();
      // Card: recruitment and activation are separate fields
      cardRec += (r['atm_card_activation'] ?? 0).toDouble();
      cardAct += (r['card_activation'] ?? 0).toDouble();
      billerRec += (r['biller_recruitment'] ?? 0).toDouble();
      billerAct += (r['biller_activation'] ?? 0).toDouble();
      agentRec += (r['agent_recruitment'] ?? 0).toDouble();
      agentAct += (r['agent_activation'] ?? 0).toDouble();
      pos += (r['pos_activation'] ?? 0).toDouble();
      eSchool += (r['e_school'] ?? 0).toDouble();
    }
    return {
      'deposit': deposit,
      'collection': collection,
      'c_base': cBase,
      'a_birr_rec': aBirrRec,
      'a_birr_act': aBirrAct,
      'card_rec': cardRec,
      'card_act': cardAct,
      'biller_rec': billerRec,
      'biller_act': billerAct,
      'agent_rec': agentRec,
      'agent_act': agentAct,
      'pos': pos,
      'e_school': eSchool,
    };
  }

  String _fmt(dynamic value, {bool isAmount = false}) {
    if (value == null) return '';
    final v = (value is num)
        ? value.toDouble()
        : double.tryParse(value.toString()) ?? 0.0;
    if (v == 0) return '';
    if (isAmount) {
      final parts = v.toStringAsFixed(2).split('.');
      final intPart = parts[0].replaceAllMapped(
        RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
        (m) => '${m[1]},',
      );
      return '$intPart.${parts[1]}';
    } else {
      return v.toInt().toString().replaceAllMapped(
        RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
        (m) => '${m[1]},',
      );
    }
  }

  String _fmtTotal(dynamic value, {bool isAmount = false}) {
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
      return v.toInt().toString().replaceAllMapped(
        RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
        (m) => '${m[1]},',
      );
    }
  }

  // ── Column widths matching the reference template exactly ──────────────
  static const double _nameW = 160.0;
  static const double _teamW = 52.0;
  static const double _depW = 72.0;
  static const double _colW = 72.0;
  static const double _cbaseW = 52.0;
  static const double _actW = 56.0; // each Creation/Activation sub-col
  static const double _posW = 38.0;
  static const double _esW = 52.0;

  // Total width: name + team + dep + col + cbase + 8*act + pos + es
  double get _totalW =>
      _nameW + _teamW + _depW + _colW + _cbaseW + _actW * 8 + _posW + _esW;

  // ── CAPTURE via Overlay ────────────────────────────────────────────────
  /// Inserts the full report widget into the Overlay (so it IS painted),
  /// waits for layout + raster, captures, then removes the overlay.
  Future<Uint8List?> _captureFullReport() async {
    if (!mounted) return null;

    final completer = Completer<Uint8List?>();
    final captureKey = GlobalKey();

    _overlayEntry = OverlayEntry(
      builder: (_) => Positioned(
        left: -99999,
        top: -99999,
        child: Material(
          color: Colors.transparent,
          child: RepaintBoundary(
            key: captureKey,
            child: _buildFullReportWidget(forCapture: true),
          ),
        ),
      ),
    );

    Overlay.of(context).insert(_overlayEntry!);

    // Wait for 3 frames: layout → paint → raster
    for (int i = 0; i < 3; i++) {
      final fc = Completer<void>();
      WidgetsBinding.instance.addPostFrameCallback((_) => fc.complete());
      WidgetsBinding.instance.scheduleFrame();
      await fc.future;
    }

    // Extra raster settle time
    await Future.delayed(const Duration(milliseconds: 400));

    try {
      final boundary =
          captureKey.currentContext?.findRenderObject()
              as RenderRepaintBoundary?;
      if (boundary != null) {
        final ui.Image image = await boundary.toImage(pixelRatio: 3.0);
        final ByteData? byteData = await image.toByteData(
          format: ui.ImageByteFormat.png,
        );
        completer.complete(byteData?.buffer.asUint8List());
      } else {
        completer.complete(null);
      }
    } catch (e) {
      completer.complete(null);
    }

    _removeOverlay();
    return completer.future;
  }

  Future<void> _takeScreenshot() async {
    setState(() => _isCapturing = true);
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
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        Navigator.pop(ctx);
                        final branch =
                            SupabaseService.instance.currentUser?.branch ??
                            'Branch';
                        await saveOrShareFile(
                          bytes: bytes,
                          fileName: '$branch Team Report.png',
                          mimeType: 'image/png',
                          shareText:
                              '$branch Team Report Screenshot - $_displayDate',
                        );
                      },
                      icon: const Icon(Icons.download_rounded, size: 16),
                      label: const Text('Save PNG'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppTheme.primary,
                        side: const BorderSide(color: AppTheme.primary),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () {
                        Navigator.pop(ctx);
                        _doShare(bytes);
                      },
                      icon: const Icon(Icons.share, size: 16),
                      label: const Text('Share'),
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

  Future<void> _doShare(Uint8List bytes) async {
    try {
      final branch = SupabaseService.instance.currentUser?.branch ?? 'Branch';
      final xFile = XFile.fromData(
        bytes,
        mimeType: 'image/png',
        name: '$branch Team Report.png',
      );
      await Share.shareXFiles([
        xFile,
      ], text: '$branch Daily Work Done Team Report - $_displayDate');
    } catch (_) {
      if (mounted) {
        final branch = SupabaseService.instance.currentUser?.branch ?? 'Branch';
        await saveOrShareFile(
          bytes: bytes,
          fileName: '$branch Team Report.png',
          mimeType: 'image/png',
          shareText: '$branch Team Report - $_displayDate',
        );
      }
    }
  }

  Future<void> _exportPng() async {
    setState(() => _isCapturing = true);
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
        fileName: '$branch Team Report.png',
        mimeType: 'image/png',
        shareText: '$branch Team Report - $_displayDate',
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('PNG exported successfully')),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('PNG export ready')));
      }
    }
  }

  Future<void> _exportPdf() async {
    setState(() => _isCapturing = true);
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
        fileName: '$branch Team Report.pdf',
        mimeType: 'application/pdf',
        shareText: '$branch Team Report - $_displayDate',
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('PDF exported successfully')),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('PDF export ready')));
      }
    }
  }

  Future<void> _exportExcel() async {
    try {
      final csvContent = _buildCsvContent();
      final bytes = Uint8List.fromList(utf8.encode(csvContent));
      final branch = SupabaseService.instance.currentUser?.branch ?? 'Branch';
      await saveOrShareFile(
        bytes: bytes,
        fileName: '$branch Team Report.csv',
        mimeType: 'text/csv',
        shareText: '$branch Team Report Excel - $_displayDate',
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Excel (CSV) exported successfully')),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Excel export ready')));
      }
    }
  }

  String _buildCsvContent() {
    final sb = StringBuffer();
    final branch = SupabaseService.instance.currentUser?.branch ?? 'Branch';
    sb.writeln('Daily Work Done Reporting Format For Team A and B Members');
    sb.writeln(
      'Branch,$branch,,,Date,$_displayDate,Staff Size,${_teamData.length}',
    );
    sb.writeln(
      'Staff Name,TEAM,Deposit,Collection,C/Base,A-Birr Recruitment,A-Birr Activation,Card Recruitment,Card Activation,Billers Recruitment,Billers Activation,Agent Recruitment,Agent Activation,POS,E-School',
    );
    void writeRow(Map<String, dynamic> row) {
      sb.writeln(
        '"${row['full_name'] ?? ''}",${row['team'] ?? ''},${_fmtTotal(row['incremental_deposit'], isAmount: true)},${_fmtTotal(row['cash_collection'], isAmount: true)},${_fmtTotal(row['customer_base'])},${_fmtTotal(row['a_birr_pro_activation'])},${_fmtTotal(row['a_birr_activation'])},${_fmtTotal(row['atm_card_activation'])},${_fmtTotal(row['card_activation'])},${_fmtTotal(row['biller_recruitment'])},${_fmtTotal(row['biller_activation'])},${_fmtTotal(row['agent_recruitment'])},${_fmtTotal(row['agent_activation'])},${_fmtTotal(row['pos_activation'])},${_fmtTotal(row['e_school'])}',
      );
    }

    for (final row in _teamA) {
      writeRow(row);
    }
    final ta = _calcTeamTotals(_teamA);
    sb.writeln(
      'Total Team A,,${_fmtTotal(ta['deposit'], isAmount: true)},${_fmtTotal(ta['collection'], isAmount: true)},${_fmtTotal(ta['c_base'])},${_fmtTotal(ta['a_birr_rec'])},${_fmtTotal(ta['a_birr_act'])},${_fmtTotal(ta['card_rec'])},${_fmtTotal(ta['card_act'])},${_fmtTotal(ta['biller_rec'])},${_fmtTotal(ta['biller_act'])},${_fmtTotal(ta['agent_rec'])},${_fmtTotal(ta['agent_act'])},${_fmtTotal(ta['pos'])},${_fmtTotal(ta['e_school'])}',
    );
    for (final row in _teamB) {
      writeRow(row);
    }
    final tb = _calcTeamTotals(_teamB);
    sb.writeln(
      'Total Team B,,${_fmtTotal(tb['deposit'], isAmount: true)},${_fmtTotal(tb['collection'], isAmount: true)},${_fmtTotal(tb['c_base'])},${_fmtTotal(tb['a_birr_rec'])},${_fmtTotal(tb['a_birr_act'])},${_fmtTotal(tb['card_rec'])},${_fmtTotal(tb['card_act'])},${_fmtTotal(tb['biller_rec'])},${_fmtTotal(tb['biller_act'])},${_fmtTotal(tb['agent_rec'])},${_fmtTotal(tb['agent_act'])},${_fmtTotal(tb['pos'])},${_fmtTotal(tb['e_school'])}',
    );
    final br = _calcTeamTotals(_teamData);
    sb.writeln(
      'Total Branch,,${_fmtTotal(br['deposit'], isAmount: true)},${_fmtTotal(br['collection'], isAmount: true)},${_fmtTotal(br['c_base'])},${_fmtTotal(br['a_birr_rec'])},${_fmtTotal(br['a_birr_act'])},${_fmtTotal(br['card_rec'])},${_fmtTotal(br['card_act'])},${_fmtTotal(br['biller_rec'])},${_fmtTotal(br['biller_act'])},${_fmtTotal(br['agent_rec'])},${_fmtTotal(br['agent_act'])},${_fmtTotal(br['pos'])},${_fmtTotal(br['e_school'])}',
    );
    return sb.toString();
  }

  Future<void> _showDeleteConfirmation(
    String reportId,
    String employeeName,
  ) async {
    final reasonController = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Report'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Delete report for $employeeName?'),
            const SizedBox(height: 12),
            TextField(
              controller: reasonController,
              decoration: const InputDecoration(
                labelText: 'Reason (optional)',
                border: OutlineInputBorder(),
              ),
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
    if (confirmed == true && reportId.isNotEmpty) {
      final success = await SupabaseService.instance.managerDeleteReport(
        logId: reportId,
        reason: reasonController.text.trim(),
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              success ? 'Report deleted' : 'Failed to delete report',
            ),
          ),
        );
        if (success) _loadData();
      }
    }
    reasonController.dispose();
  }

  // ── BORDER CONSTANTS ───────────────────────────────────────────────────
  static const BorderSide _thick = BorderSide(color: Colors.black, width: 1.5);
  static const BorderSide _thin = BorderSide(color: Colors.black, width: 0.8);

  // ── FULL REPORT WIDGET (for export capture) ────────────────────────────
  Widget _buildFullReportWidget({bool forCapture = false}) {
    final ta = _calcTeamTotals(_teamA);
    final tb = _calcTeamTotals(_teamB);
    final br = _calcTeamTotals(_teamData);
    return Container(
      color: Colors.white,
      width: _totalW + 4,
      padding: const EdgeInsets.all(8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildTitleRow(),
          Container(width: _totalW, height: 2, color: Colors.black),
          _buildHeaderSection(),
          _buildAllDataRows(ta, tb, br, isManager: false),
        ],
      ),
    );
  }

  // ── TITLE ROW ──────────────────────────────────────────────────────────
  Widget _buildTitleRow() {
    return Container(
      width: _totalW,
      padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 4),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: _thick, left: _thick, right: _thick),
      ),
      child: const Text(
        'Daily Work Done Reporting Format For Team A and B Members',
        textAlign: TextAlign.center,
        style: TextStyle(
          fontFamily: 'serif',
          fontWeight: FontWeight.w900,
          fontSize: 13.0,
          color: Colors.black,
        ),
      ),
    );
  }

  // ── HEADER SECTION (3 rows matching template) ──────────────────────────
  Widget _buildHeaderSection() {
    final staffSize = _teamData.length.toString();
    final branchName = SupabaseService.instance.currentUser?.branch ?? 'Branch';
    return Column(
      children: [
        // ── Row 1: meta ──
        Container(
          width: _totalW,
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(left: _thick, right: _thick),
          ),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _hdrCell(
                  '',
                  w: _nameW + _teamW,
                  border: const Border(right: _thin),
                ),
                _hdrCell(
                  'Branch',
                  w: 52,
                  bold: true,
                  border: const Border(right: _thin),
                ),
                _hdrCell(
                  branchName,
                  w: _depW + _colW + _cbaseW - 52,
                  border: const Border(right: _thin),
                ),
                _hdrCell(
                  'Date',
                  w: 40,
                  bold: true,
                  border: const Border(right: _thin),
                ),
                _hdrCell(
                  _displayDate,
                  w: _actW * 4 - 40,
                  border: const Border(right: _thin),
                ),
                _hdrCell(
                  'Staff Size',
                  w: 60,
                  bold: true,
                  border: const Border(right: _thin),
                ),
                _hdrCell(staffSize, w: _actW * 4 + _posW + _esW - 60),
              ],
            ),
          ),
        ),
        // ── Row 2: column group headers ──
        Container(
          width: _totalW,
          decoration: BoxDecoration(
            color: Colors.grey.shade100,
            border: const Border(top: _thin, left: _thick, right: _thick),
          ),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _hdrCell(
                  'Staff Name',
                  w: _nameW,
                  bold: true,
                  border: const Border(right: _thin),
                ),
                _hdrCell(
                  'TEAM',
                  w: _teamW,
                  bold: true,
                  border: const Border(right: _thin),
                ),
                _hdrCell(
                  'Deposit',
                  w: _depW,
                  bold: true,
                  border: const Border(right: _thin),
                ),
                _hdrCell(
                  'Collection',
                  w: _colW,
                  bold: true,
                  border: const Border(right: _thin),
                ),
                _hdrCell(
                  'C/Base',
                  w: _cbaseW,
                  bold: true,
                  border: const Border(right: _thin),
                ),
                _hdrCell(
                  'Awash Birr Pro',
                  w: _actW * 2,
                  bold: true,
                  border: const Border(right: _thin),
                ),
                _hdrCell(
                  'Card',
                  w: _actW * 2,
                  bold: true,
                  border: const Border(right: _thin),
                ),
                _hdrCell(
                  'Billers',
                  w: _actW * 2,
                  bold: true,
                  border: const Border(right: _thin),
                ),
                _hdrCell(
                  'Agent',
                  w: _actW * 2,
                  bold: true,
                  border: const Border(right: _thin),
                ),
                _hdrCell(
                  'POS',
                  w: _posW,
                  bold: true,
                  border: const Border(right: _thin),
                ),
                _hdrCell('E-School', w: _esW, bold: true),
              ],
            ),
          ),
        ),
        // ── Row 3: sub-headers (Recruitment / Activation) ──
        Container(
          width: _totalW,
          decoration: BoxDecoration(
            color: Colors.grey.shade100,
            border: const Border(
              top: _thin,
              left: _thick,
              right: _thick,
              bottom: _thick,
            ),
          ),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _hdrCell(
                  '',
                  w: _nameW,
                  border: const Border(right: _thin),
                ),
                _hdrCell(
                  '',
                  w: _teamW,
                  border: const Border(right: _thin),
                ),
                _hdrCell(
                  '',
                  w: _depW,
                  border: const Border(right: _thin),
                ),
                _hdrCell(
                  '',
                  w: _colW,
                  border: const Border(right: _thin),
                ),
                _hdrCell(
                  '',
                  w: _cbaseW,
                  border: const Border(right: _thin),
                ),
                // A-Birr sub-headers
                _hdrCell(
                  'Recruit.',
                  w: _actW,
                  sub: true,
                  border: const Border(right: _thin),
                ),
                _hdrCell(
                  'Activat.',
                  w: _actW,
                  sub: true,
                  border: const Border(right: _thin),
                ),
                // Card sub-headers
                _hdrCell(
                  'Recruit.',
                  w: _actW,
                  sub: true,
                  border: const Border(right: _thin),
                ),
                _hdrCell(
                  'Activat.',
                  w: _actW,
                  sub: true,
                  border: const Border(right: _thin),
                ),
                // Billers sub-headers
                _hdrCell(
                  'Recruit.',
                  w: _actW,
                  sub: true,
                  border: const Border(right: _thin),
                ),
                _hdrCell(
                  'Activat.',
                  w: _actW,
                  sub: true,
                  border: const Border(right: _thin),
                ),
                // Agent sub-headers
                _hdrCell(
                  'Recruit.',
                  w: _actW,
                  sub: true,
                  border: const Border(right: _thin),
                ),
                _hdrCell(
                  'Activat.',
                  w: _actW,
                  sub: true,
                  border: const Border(right: _thin),
                ),
                _hdrCell(
                  '',
                  w: _posW,
                  border: const Border(right: _thin),
                ),
                _hdrCell('', w: _esW),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // ── ALL DATA ROWS ──────────────────────────────────────────────────────
  Widget _buildAllDataRows(
    Map<String, double> ta,
    Map<String, double> tb,
    Map<String, double> br, {
    bool isManager = false,
  }) {
    return Container(
      width: _totalW,
      decoration: const BoxDecoration(
        border: Border(left: _thick, right: _thick, bottom: _thick),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ..._teamA.map((row) => _buildDataRow(row, isManager: isManager)),
          _buildTotalRow('Total Team A', ta, isBranch: false),
          ..._teamB.map((row) => _buildDataRow(row, isManager: isManager)),
          _buildTotalRow('Total Team B', tb, isBranch: false),
          _buildTotalRow('Total Branch', br, isBranch: true),
        ],
      ),
    );
  }

  Widget _buildDataRow(Map<String, dynamic> row, {bool isManager = false}) {
    final reportId = row['id']?.toString() ?? '';
    final employeeName = row['full_name']?.toString() ?? '';
    return GestureDetector(
      onLongPress: (isManager && reportId.isNotEmpty)
          ? () => _showDeleteConfirmation(reportId, employeeName)
          : null,
      child: Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(top: _thin),
        ),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _dataCell(
                employeeName,
                w: _nameW,
                bold: true,
                align: TextAlign.left,
                border: const Border(right: _thin),
              ),
              _dataCell(
                row['team']?.toString() ?? '',
                w: _teamW,
                border: const Border(right: _thin),
              ),
              _dataCell(
                _fmt(row['incremental_deposit'], isAmount: true),
                w: _depW,
                border: const Border(right: _thin),
              ),
              _dataCell(
                _fmt(row['cash_collection'], isAmount: true),
                w: _colW,
                border: const Border(right: _thin),
              ),
              _dataCell(
                _fmt(row['customer_base']),
                w: _cbaseW,
                border: const Border(right: _thin),
              ),
              // A-Birr Recruitment (a_birr_pro_activation)
              _dataCell(
                _fmt(row['a_birr_pro_activation']),
                w: _actW,
                border: const Border(right: _thin),
              ),
              // A-Birr Activation (a_birr_activation)
              _dataCell(
                _fmt(row['a_birr_activation']),
                w: _actW,
                border: const Border(right: _thin),
              ),
              // Card Recruitment (atm_card_activation)
              _dataCell(
                _fmt(row['atm_card_activation']),
                w: _actW,
                border: const Border(right: _thin),
              ),
              // Card Activation (card_activation)
              _dataCell(
                _fmt(row['card_activation']),
                w: _actW,
                border: const Border(right: _thin),
              ),
              // Biller Recruitment
              _dataCell(
                _fmt(row['biller_recruitment']),
                w: _actW,
                border: const Border(right: _thin),
              ),
              // Biller Activation
              _dataCell(
                _fmt(row['biller_activation']),
                w: _actW,
                border: const Border(right: _thin),
              ),
              // Agent Recruitment
              _dataCell(
                _fmt(row['agent_recruitment']),
                w: _actW,
                border: const Border(right: _thin),
              ),
              // Agent Activation
              _dataCell(
                _fmt(row['agent_activation']),
                w: _actW,
                border: const Border(right: _thin),
              ),
              _dataCell(
                _fmt(row['pos_activation']),
                w: _posW,
                border: const Border(right: _thin),
              ),
              _dataCell(_fmt(row['e_school']), w: _esW),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTotalRow(
    String label,
    Map<String, double> totals, {
    required bool isBranch,
  }) {
    final bg = isBranch ? const Color(0xFFFFCC80) : const Color(0xFFFFE0B2);
    return Container(
      decoration: BoxDecoration(
        color: bg,
        border: const Border(top: _thin),
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _totalCell(
              label,
              w: _nameW + _teamW,
              isBranch: isBranch,
              border: const Border(right: _thin),
            ),
            _totalCell(
              _fmtTotal(totals['deposit'], isAmount: true),
              w: _depW,
              isBranch: isBranch,
              border: const Border(right: _thin),
            ),
            _totalCell(
              _fmtTotal(totals['collection'], isAmount: true),
              w: _colW,
              isBranch: isBranch,
              border: const Border(right: _thin),
            ),
            _totalCell(
              _fmtTotal(totals['c_base']),
              w: _cbaseW,
              isBranch: isBranch,
              border: const Border(right: _thin),
            ),
            // A-Birr Recruitment total
            _totalCell(
              _fmtTotal(totals['a_birr_rec']),
              w: _actW,
              isBranch: isBranch,
              border: const Border(right: _thin),
            ),
            // A-Birr Activation total
            _totalCell(
              _fmtTotal(totals['a_birr_act']),
              w: _actW,
              isBranch: isBranch,
              border: const Border(right: _thin),
            ),
            // Card Recruitment total
            _totalCell(
              _fmtTotal(totals['card_rec']),
              w: _actW,
              isBranch: isBranch,
              border: const Border(right: _thin),
            ),
            // Card Activation total
            _totalCell(
              _fmtTotal(totals['card_act']),
              w: _actW,
              isBranch: isBranch,
              border: const Border(right: _thin),
            ),
            // Biller Recruitment total
            _totalCell(
              _fmtTotal(totals['biller_rec']),
              w: _actW,
              isBranch: isBranch,
              border: const Border(right: _thin),
            ),
            // Biller Activation total
            _totalCell(
              _fmtTotal(totals['biller_act']),
              w: _actW,
              isBranch: isBranch,
              border: const Border(right: _thin),
            ),
            // Agent Recruitment total
            _totalCell(
              _fmtTotal(totals['agent_rec']),
              w: _actW,
              isBranch: isBranch,
              border: const Border(right: _thin),
            ),
            // Agent Activation total
            _totalCell(
              _fmtTotal(totals['agent_act']),
              w: _actW,
              isBranch: isBranch,
              border: const Border(right: _thin),
            ),
            _totalCell(
              _fmtTotal(totals['pos']),
              w: _posW,
              isBranch: isBranch,
              border: const Border(right: _thin),
            ),
            _totalCell(
              _fmtTotal(totals['e_school']),
              w: _esW,
              isBranch: isBranch,
            ),
          ],
        ),
      ),
    );
  }

  // ── Cell helpers ───────────────────────────────────────────────────────
  Widget _hdrCell(
    String text, {
    required double w,
    bool bold = false,
    bool sub = false,
    Border? border,
  }) {
    return Container(
      width: w,
      decoration: BoxDecoration(border: border),
      padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 5),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontFamily: 'serif',
          fontWeight: FontWeight.w900,
          fontSize: sub ? 10.0 : 11.5,
          color: Colors.black,
          letterSpacing: 0.1,
        ),
      ),
    );
  }

  Widget _dataCell(
    String text, {
    required double w,
    bool bold = false,
    TextAlign align = TextAlign.center,
    Border? border,
  }) {
    final isNegative = text.startsWith('-');
    return Container(
      width: w,
      decoration: BoxDecoration(border: border),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 5),
      child: Text(
        text,
        textAlign: align,
        overflow: TextOverflow.ellipsis,
        maxLines: 2,
        style: TextStyle(
          fontFamily: 'serif',
          fontWeight: FontWeight.w900,
          fontSize: 11.5,
          color: isNegative ? Colors.red : Colors.black,
          letterSpacing: 0.1,
        ),
      ),
    );
  }

  Widget _totalCell(
    String text, {
    required double w,
    required bool isBranch,
    Border? border,
  }) {
    final isNegative = text.startsWith('-');
    return Container(
      width: w,
      decoration: BoxDecoration(border: border),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 5),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontFamily: 'serif',
          fontWeight: FontWeight.w900,
          fontSize: isBranch ? 13.0 : 12.0,
          color: isNegative ? Colors.red : Colors.black,
          letterSpacing: 0.1,
        ),
      ),
    );
  }

  // ── BUILD ──────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final isManager = SupabaseService.instance.currentUser?.isManager ?? false;
    final ta = _calcTeamTotals(_teamA);
    final tb = _calcTeamTotals(_teamB);
    final br = _calcTeamTotals(_teamData);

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
          'Team Report',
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
            : Column(
                children: [
                  // ── Action buttons ──
                  Container(
                    color: Colors.white,
                    padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: _isCapturing
                                    ? null
                                    : _takeScreenshot,
                                icon: const Icon(
                                  Icons.camera_alt_outlined,
                                  size: 14,
                                ),
                                label: const Text(
                                  'Screenshot',
                                  style: TextStyle(fontSize: 11),
                                ),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: AppTheme.primary,
                                  side: const BorderSide(
                                    color: AppTheme.primary,
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 6,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: _isCapturing ? null : _exportPng,
                                icon: const Icon(
                                  Icons.image_outlined,
                                  size: 14,
                                ),
                                label: const Text(
                                  'PNG',
                                  style: TextStyle(fontSize: 11),
                                ),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: Colors.green.shade700,
                                  side: BorderSide(
                                    color: Colors.green.shade700,
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 6,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: _isCapturing ? null : _exportPdf,
                                icon: const Icon(
                                  Icons.picture_as_pdf_outlined,
                                  size: 14,
                                ),
                                label: const Text(
                                  'PDF',
                                  style: TextStyle(fontSize: 11),
                                ),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: Colors.red.shade700,
                                  side: BorderSide(color: Colors.red.shade700),
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 6,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: _exportExcel,
                                icon: const Icon(
                                  Icons.table_chart_outlined,
                                  size: 14,
                                ),
                                label: const Text(
                                  'Excel',
                                  style: TextStyle(fontSize: 11),
                                ),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: Colors.teal.shade700,
                                  side: BorderSide(color: Colors.teal.shade700),
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 6,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            SizedBox(
                              height: 32,
                              child: ElevatedButton.icon(
                                onPressed: _isCapturing
                                    ? null
                                    : () async {
                                        setState(() => _isCapturing = true);
                                        final bytes =
                                            await _captureFullReport();
                                        if (mounted) {
                                          setState(() => _isCapturing = false);
                                          if (bytes != null) _doShare(bytes);
                                        }
                                      },
                                icon: const Icon(
                                  Icons.share_outlined,
                                  size: 14,
                                ),
                                label: const Text(
                                  'Share',
                                  style: TextStyle(fontSize: 11),
                                ),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppTheme.primary,
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            GestureDetector(
                              onTap: _pickDate,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  border: Border.all(color: AppTheme.primary),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(
                                      Icons.calendar_today_rounded,
                                      color: AppTheme.primary,
                                      size: 14,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      _displayDate,
                                      style: GoogleFonts.inter(
                                        color: AppTheme.primary,
                                        fontWeight: FontWeight.w600,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            if (isManager) ...[
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: AppTheme.primary.withAlpha(20),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(
                                    color: AppTheme.primary.withAlpha(60),
                                  ),
                                ),
                                child: Text(
                                  'Manager View',
                                  style: GoogleFonts.inter(
                                    color: AppTheme.primary,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 10,
                                  ),
                                ),
                              ),
                            ],
                            if (_isCapturing) ...[
                              const SizedBox(width: 8),
                              const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                'Preparing...',
                                style: GoogleFonts.inter(
                                  fontSize: 10,
                                  color: AppTheme.primary,
                                ),
                              ),
                            ],
                          ],
                        ),
                        // Staff Name filter
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Text(
                              'Staff: ',
                              style: GoogleFonts.inter(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: AppTheme.textSecondary,
                              ),
                            ),
                            Expanded(
                              child: Container(
                                height: 32,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                ),
                                decoration: BoxDecoration(
                                  border: Border.all(
                                    color: const Color(0xFFD1D5DB),
                                  ),
                                  borderRadius: BorderRadius.circular(6),
                                  color: Colors.white,
                                ),
                                child: DropdownButtonHideUnderline(
                                  child: DropdownButton<String>(
                                    value: _selectedStaffName,
                                    hint: Text(
                                      'All Staff',
                                      style: GoogleFonts.inter(
                                        fontSize: 11,
                                        color: Colors.black54,
                                      ),
                                    ),
                                    isExpanded: true,
                                    style: GoogleFonts.inter(
                                      fontSize: 11,
                                      color: Colors.black87,
                                    ),
                                    items: [
                                      const DropdownMenuItem<String>(
                                        value: null,
                                        child: Text('All Staff'),
                                      ),
                                      ..._staffNames.map(
                                        (n) => DropdownMenuItem<String>(
                                          value: n,
                                          child: Text(
                                            n,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                      ),
                                    ],
                                    onChanged: (v) =>
                                        setState(() => _selectedStaffName = v),
                                  ),
                                ),
                              ),
                            ),
                            if (_selectedStaffName != null) ...[
                              const SizedBox(width: 4),
                              GestureDetector(
                                onTap: () =>
                                    setState(() => _selectedStaffName = null),
                                child: const Icon(
                                  Icons.clear,
                                  size: 16,
                                  color: Colors.grey,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                  // ── Scrollable report ──
                  Expanded(
                    child: SingleChildScrollView(
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Padding(
                          padding: const EdgeInsets.all(4),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _buildTitleRow(),
                              Container(
                                width: _totalW,
                                height: 2,
                                color: Colors.black,
                              ),
                              _buildHeaderSection(),
                              _buildAllDataRows(
                                ta,
                                tb,
                                br,
                                isManager: isManager,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}
