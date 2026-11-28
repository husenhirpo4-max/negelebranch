import 'dart:async';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:share_plus/share_plus.dart';

import '../../services/supabase_service.dart';
import '../../theme/app_theme.dart';

class PerformerRankingReportScreen extends StatefulWidget {
  const PerformerRankingReportScreen({super.key});

  @override
  State<PerformerRankingReportScreen> createState() =>
      _PerformerRankingReportScreenState();
}

class _PerformerRankingReportScreenState
    extends State<PerformerRankingReportScreen> {
  // ── Filters ──────────────────────────────────────────────────────────────
  String _selectedActivity = 'Deposit';
  String _performanceType = 'Top Performers';
  DateTime _dateFrom = DateTime(DateTime.now().year, 1, 1);
  DateTime _dateTo = DateTime.now();
  String? _selectedStaffName;

  bool _isLoading = false;
  bool _hasGenerated = false;
  List<Map<String, dynamic>> _ranking = [];
  List<String> _staffNames = [];

  final GlobalKey _reportKey = GlobalKey();
  final ScrollController _scrollController = ScrollController();

  static const List<String> _activities = [
    'All',
    'Deposit',
    'Cash Collection',
    'A-Birr Recruitment',
    'A-Birr Activation',
    'Card Recruitment',
    'Card Activation',
    'Biller Recruitment',
    'Biller Activation',
    'Customer Base',
  ];

  static const List<String> _performanceTypes = [
    'Top Performers',
    'Poor Performers',
    'Ranking List',
    'Top 3 Performers',
  ];

  // Map activity label → DB field key
  static const Map<String, String> _activityFieldMap = {
    'Deposit': 'incremental_deposit',
    'Cash Collection': 'cash_collection',
    // A-Birr Recruitment is stored in a_birr_pro_activation column
    'A-Birr Recruitment': 'a_birr_pro_activation',
    'A-Birr Activation': 'a_birr_activation',
    // Card Recruitment is stored in atm_card_activation column
    'Card Recruitment': 'atm_card_activation',
    'Card Activation': 'card_activation',
    'Biller Recruitment': 'biller_recruitment',
    'Biller Activation': 'biller_activation',
    'Customer Base': 'customer_base',
  };

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> get _filteredRanking {
    if (_selectedStaffName == null || _selectedStaffName!.isEmpty) {
      return _ranking;
    }
    return _ranking.where((row) {
      final name = (row['full_name'] ?? row['username'] ?? '')
          .toString()
          .toLowerCase();
      return name.contains(_selectedStaffName!.toLowerCase());
    }).toList();
  }

  Future<void> _generateReport() async {
    setState(() {
      _isLoading = true;
      _hasGenerated = true;
    });
    try {
      List<Map<String, dynamic>> results;
      if (_selectedActivity == 'All') {
        results = await SupabaseService.instance
            .getPerformerRankingAllActivities(
              dateFrom: _dateFrom,
              dateTo: _dateTo,
              performanceType: _performanceType,
            );
      } else {
        results = await SupabaseService.instance.getPerformerRankingFull(
          activity: _selectedActivity,
          fieldKey:
              _activityFieldMap[_selectedActivity] ?? 'incremental_deposit',
          dateFrom: _dateFrom,
          dateTo: _dateTo,
          performanceType: _performanceType,
        );
      }
      if (mounted) {
        final names =
            results
                .map((r) => (r['full_name'] ?? r['username'] ?? '').toString())
                .where((n) => n.isNotEmpty)
                .toSet()
                .toList()
              ..sort();
        setState(() {
          _ranking = results;
          _staffNames = names;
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

  String _fmtDate(DateTime dt) =>
      '${dt.month.toString().padLeft(2, '0')}/${dt.day.toString().padLeft(2, '0')}/${dt.year}';

  String _fmtAmount(double v) {
    if (v == 0) return '0';
    final isNeg = v < 0;
    final abs = v.abs();
    final intPart = abs.truncate();
    final decPart = abs - intPart;
    final intStr = intPart.toString();
    final buffer = StringBuffer();
    int count = 0;
    for (int i = intStr.length - 1; i >= 0; i--) {
      if (count > 0 && count % 3 == 0) buffer.write(',');
      buffer.write(intStr[i]);
      count++;
    }
    final formatted = buffer.toString().split('').reversed.join();
    String result = formatted;
    if (decPart > 0.001) {
      final dec = decPart
          .toStringAsFixed(2)
          .substring(1)
          .replaceAll(RegExp(r'0+$'), '');
      if (dec.length > 1) result += dec;
    }
    return isNeg ? '-$result' : result;
  }

  int _daysBetween() => _dateTo.difference(_dateFrom).inDays + 1;

  Future<void> _pickDate(bool isFrom) async {
    final initial = isFrom ? _dateFrom : _dateTo;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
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
        if (isFrom) {
          _dateFrom = picked;
        } else {
          _dateTo = picked;
        }
      });
    }
  }

  // ── Award helpers ─────────────────────────────────────────────────────────
  String _awardLabel(int rank) {
    switch (rank) {
      case 1:
        return 'Gold 🥇';
      case 2:
        return 'Silver 🥈';
      case 3:
        return 'Bronze 🥉';
      default:
        return '';
    }
  }

  Color _awardColor(int rank) {
    switch (rank) {
      case 1:
        return const Color(0xFFB8860B);
      case 2:
        return const Color(0xFF708090);
      case 3:
        return const Color(0xFFCD7F32);
      default:
        return AppTheme.textPrimary;
    }
  }

  String _statusLabel(double perfPct) {
    if (perfPct >= 120) return 'Outstanding';
    if (perfPct >= 100) return 'Excellent';
    if (perfPct >= 80) return 'Very Good';
    if (perfPct >= 60) return 'Good';
    if (perfPct >= 40) return 'Average';
    return 'Below Average';
  }

  Color _statusColor(double perfPct) {
    if (perfPct >= 100) return const Color(0xFF1B5E20);
    if (perfPct >= 80) return const Color(0xFF2E7D32);
    if (perfPct >= 60) return const Color(0xFF388E3C);
    if (perfPct >= 40) return const Color(0xFFF57F17);
    return const Color(0xFFC62828);
  }

  Color _performanceStatusColor(String status) {
    if (status == 'Top Performer') return const Color(0xFF1B5E20);
    if (status == 'Good Performer') return const Color(0xFF2E7D32);
    if (status == 'Average Performer') return const Color(0xFFF57F17);
    if (status.startsWith('Poor Performer')) return const Color(0xFFC62828);
    return const Color(0xFF9E9E9E);
  }

  // ── Export ────────────────────────────────────────────────────────────────
  Future<void> _exportCsv() async {
    final branch = SupabaseService.instance.currentUser?.branch ?? 'Branch';
    final sb = StringBuffer();
    sb.writeln('Awash Bank S.C - Performer Ranking Report');
    sb.writeln('Branch: $branch');
    sb.writeln(
      'Activity: ${_selectedActivity == 'All' ? 'All Activities' : _selectedActivity}',
    );
    sb.writeln('Performance: $_performanceType');
    sb.writeln('Date Range: ${_fmtDate(_dateFrom)} - ${_fmtDate(_dateTo)}');
    sb.writeln('');
    sb.writeln(
      'Rank,Employee Name,Staff ID,Branch,Activity Type,Total Achievement,Performance Status',
    );
    for (int i = 0; i < _ranking.length; i++) {
      final row = _ranking[i];
      final rank = i + 1;
      final total = (row['total'] as num?)?.toDouble() ?? 0.0;
      final status = row['performance_status']?.toString() ?? '';
      sb.writeln(
        '$rank,'
        '"${row['full_name'] ?? row['username'] ?? ''}",'
        '"${row['staff_id'] ?? ''}",'
        '"${row['branch'] ?? branch}",'
        '${_selectedActivity == 'All' ? 'All Activities' : _selectedActivity},'
        '${_fmtAmount(total)},'
        '"$status"',
      );
    }
    final csv = sb.toString();
    final bytes = Uint8List.fromList(csv.codeUnits);
    final xFile = XFile.fromData(
      bytes,
      mimeType: 'text/csv',
      name: '$branch Performer Ranking Report.csv',
    );
    await SharePlus.instance.share(
      ShareParams(files: [xFile], text: 'Performer Ranking Report'),
    );
  }

  Future<void> _shareScreenshot() async {
    if (!_hasGenerated) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Please generate a report first')),
        );
      }
      return;
    }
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
              child: SizedBox(width: captureWidth, child: _buildReportCard()),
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

      if (bytes == null || bytes.isEmpty) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Screenshot failed. Please try again.'),
            ),
          );
        }
        return;
      }

      final branch = SupabaseService.instance.currentUser?.branch ?? 'Branch';
      final xFile = XFile.fromData(
        bytes,
        mimeType: 'image/png',
        name: '$branch Performer Ranking Report.png',
      );
      await SharePlus.instance.share(
        ShareParams(files: [xFile], text: 'Performer Ranking Report'),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Export failed: ${e.toString().replaceAll('Exception: ', '')}',
            ),
          ),
        );
      }
    }
  }

  // ── Build ─────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.backgroundLight,
      appBar: AppBar(
        backgroundColor: AppTheme.primary,
        foregroundColor: Colors.white,
        iconTheme: const IconThemeData(color: Colors.white),
        title: Text(
          'Performer Ranking Report',
          style: GoogleFonts.ibmPlexSans(
            color: Colors.white,
            fontWeight: FontWeight.w700,
            fontSize: 16,
          ),
        ),
        actions: [
          if (_hasGenerated && _ranking.isNotEmpty)
            PopupMenuButton<String>(
              icon: const Icon(Icons.download_rounded, color: Colors.white),
              tooltip: 'Export',
              onSelected: (v) {
                if (v == 'csv') _exportCsv();
                if (v == 'screenshot') _shareScreenshot();
              },
              itemBuilder: (_) => [
                const PopupMenuItem(
                  value: 'csv',
                  child: Row(
                    children: [
                      Icon(Icons.table_chart_outlined, size: 18),
                      SizedBox(width: 8),
                      Text('Export to Excel/CSV'),
                    ],
                  ),
                ),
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
            // Generate Result Button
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
                    : const Icon(Icons.bar_chart_rounded, size: 20),
                label: Text(
                  _isLoading ? 'Generating...' : 'Generate Result',
                  style: GoogleFonts.ibmPlexSans(
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF1565C0),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  elevation: 2,
                ),
              ),
            ),
            const SizedBox(height: 12),
            // Report Preview — only shown after generation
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
          _filterLabel('Activity'),
          const SizedBox(height: 4),
          DropdownButtonFormField<String>(
            initialValue: _selectedActivity,
            decoration: _inputDec('Select Activity'),
            isExpanded: true,
            items: _activities
                .map(
                  (a) => DropdownMenuItem(
                    value: a,
                    child: Text(a, overflow: TextOverflow.ellipsis),
                  ),
                )
                .toList(),
            onChanged: (v) {
              if (v != null) setState(() => _selectedActivity = v);
            },
          ),
          const SizedBox(height: 10),
          _filterLabel('Performance Type'),
          const SizedBox(height: 4),
          DropdownButtonFormField<String>(
            initialValue: _performanceType,
            decoration: _inputDec('Select Performance Type'),
            isExpanded: true,
            items: _performanceTypes
                .map(
                  (p) => DropdownMenuItem(
                    value: p,
                    child: Text(p, overflow: TextOverflow.ellipsis),
                  ),
                )
                .toList(),
            onChanged: (v) {
              if (v != null) setState(() => _performanceType = v);
            },
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _filterLabel('Date From'),
                    const SizedBox(height: 4),
                    _dateButton(_fmtDate(_dateFrom), () => _pickDate(true)),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _filterLabel('Date To'),
                    const SizedBox(height: 4),
                    _dateButton(_fmtDate(_dateTo), () => _pickDate(false)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _filterLabel('Staff Name'),
          const SizedBox(height: 4),
          DropdownButtonFormField<String>(
            initialValue: _selectedStaffName,
            decoration: _inputDec('All Staff'),
            isExpanded: true,
            items: [
              const DropdownMenuItem(value: null, child: Text('All Staff')),
              ..._staffNames.map(
                (n) => DropdownMenuItem(
                  value: n,
                  child: Text(n, overflow: TextOverflow.ellipsis),
                ),
              ),
            ],
            onChanged: (v) => setState(() => _selectedStaffName = v),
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
        border: Border.all(color: const Color(0xFF1565C0), width: 2),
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
          _buildHeaderRow(),
          _buildActivityRow(),
          _isLoading
              ? const Padding(
                  padding: EdgeInsets.all(32),
                  child: Center(
                    child: CircularProgressIndicator(color: AppTheme.primary),
                  ),
                )
              : _buildRankingTable(),
        ],
      ),
    );
  }

  Widget _buildHeaderRow() {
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
                  border: Border(right: BorderSide(color: Color(0xFF1565C0))),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Image.asset(
                      'assets/images/awash_logo-1784852610292.png',
                      height: 48,
                      fit: BoxFit.contain,
                      errorBuilder: (_, __, ___) => SvgPicture.asset(
                        'assets/images/img_app_logo.svg',
                        height: 48,
                      ),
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
                    color: const Color(0xFF1565C0),
                    child: Text(
                      'Awash Bank S.c',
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
                    color: const Color(0xFFFF6B00),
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
                    color: const Color(0xFF1565C0),
                    child: Text(
                      'Activity Performers',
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
                  border: Border(left: BorderSide(color: Color(0xFF1565C0))),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Image.asset(
                      'assets/images/awash_logo-1784852610292.png',
                      height: 36,
                      fit: BoxFit.contain,
                      errorBuilder: (_, __, ___) => SvgPicture.asset(
                        'assets/images/img_app_logo.svg',
                        height: 36,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      SupabaseService.instance.currentUser?.branch ?? 'Branch',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.ibmPlexSans(
                        color: const Color(0xFFFF6B00),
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

  Widget _buildActivityRow() {
    return Column(
      children: [
        Container(
          width: double.infinity,
          color: Colors.black,
          padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 12),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  _selectedActivity == 'All'
                      ? 'All Activities'
                      : _selectedActivity,
                  style: GoogleFonts.ibmPlexSans(
                    color: const Color(0xFFFF6B00),
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFF2E7D32),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  _performanceType,
                  style: GoogleFonts.ibmPlexSans(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 11,
                  ),
                ),
              ),
            ],
          ),
        ),
        Container(
          width: double.infinity,
          color: Colors.black,
          padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 12),
          child: Row(
            children: [
              Text(
                'Date From',
                style: GoogleFonts.ibmPlexSans(
                  color: const Color(0xFFFF6B00),
                  fontWeight: FontWeight.w700,
                  fontSize: 11,
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                color: const Color(0xFF1565C0),
                child: Text(
                  _fmtDate(_dateFrom),
                  style: GoogleFonts.ibmPlexSans(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                    fontSize: 11,
                  ),
                ),
              ),
              const Spacer(),
              Text(
                'Eval: ${_daysBetween()} Days',
                style: GoogleFonts.ibmPlexSans(
                  color: const Color(0xFFFF6B00),
                  fontWeight: FontWeight.w600,
                  fontSize: 10,
                ),
              ),
            ],
          ),
        ),
        Container(
          width: double.infinity,
          color: Colors.black,
          padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 12),
          child: Row(
            children: [
              Text(
                'To',
                style: GoogleFonts.ibmPlexSans(
                  color: const Color(0xFFFF6B00),
                  fontWeight: FontWeight.w700,
                  fontSize: 11,
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                color: const Color(0xFF1565C0),
                child: Text(
                  _fmtDate(_dateTo),
                  style: GoogleFonts.ibmPlexSans(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                    fontSize: 11,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildRankingTable() {
    final displayRanking = _filteredRanking;
    if (_ranking.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            const Icon(
              Icons.bar_chart_outlined,
              size: 48,
              color: Color(0xFFBDBDBD),
            ),
            const SizedBox(height: 8),
            Text(
              'No performance data found for the selected date range.',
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
    if (displayRanking.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Text(
          'No results match the selected staff name.',
          textAlign: TextAlign.center,
          style: GoogleFonts.ibmPlexSans(
            color: AppTheme.textSecondary,
            fontSize: 13,
          ),
        ),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 600),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  color: Colors.black,
                  child: Row(
                    children: [
                      _headerCell('Rank', width: 44),
                      _headerCell('Employee Name', width: 120),
                      _headerCell('Staff ID', width: 70),
                      _headerCell('Branch', width: 90),
                      _headerCell('Activity', width: 80),
                      _headerCell('Achievement', width: 90),
                      _headerCell('Performance Status', width: 140),
                    ],
                  ),
                ),
                ...List.generate(displayRanking.length, (i) {
                  final row = displayRanking[i];
                  final rank = i + 1;
                  final name = (row['full_name'] ?? row['username'] ?? '')
                      .toString();
                  final staffId = (row['staff_id'] ?? '').toString();
                  final branch = (row['branch'] ?? 'Arsi Negele Branch')
                      .toString();
                  final total = (row['total'] as num?)?.toDouble() ?? 0.0;
                  final status = row['performance_status']?.toString() ?? '';
                  final isEven = i % 2 == 0;

                  return Container(
                    color: isEven ? Colors.white : const Color(0xFFF0F4FF),
                    child: Row(
                      children: [
                        _dataCell(
                          rank <= 3 ? _awardLabel(rank) : '$rank',
                          width: 44,
                          color: _awardColor(rank),
                          bold: true,
                          center: true,
                        ),
                        _dataCell(
                          name,
                          width: 120,
                          color: const Color(0xFF1565C0),
                          bold: true,
                        ),
                        _dataCell(staffId, width: 70),
                        _dataCell(branch, width: 90),
                        _dataCell(
                          _selectedActivity == 'All'
                              ? 'All Activities'
                              : _selectedActivity,
                          width: 80,
                        ),
                        _dataCell(
                          _fmtAmount(total),
                          width: 90,
                          color: total < 0
                              ? Colors.red
                              : const Color(0xFFFF6B00),
                          bold: true,
                        ),
                        _statusCell(
                          status,
                          _performanceStatusColor(status),
                          140,
                        ),
                      ],
                    ),
                  );
                }),
              ],
            ),
          ),
        ),
        Container(
          width: double.infinity,
          color: const Color(0xFF1565C0),
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 12),
          child: Text(
            'Total Employees Ranked: ${displayRanking.length}  |  $_performanceType  |  ${_selectedActivity == 'All' ? 'All Activities' : _selectedActivity}',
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

  Widget _headerCell(String text, {required double width}) {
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
          style: GoogleFonts.playfairDisplay(
            color: Colors.white,
            fontWeight: FontWeight.w700,
            fontSize: 12,
          ),
        ),
      ),
    );
  }

  Widget _dataCell(
    String text, {
    required double width,
    Color? color,
    bool bold = false,
    bool center = false,
  }) {
    final isNegative = text.startsWith('-');
    final effectiveColor = isNegative
        ? Colors.red
        : (color ?? AppTheme.textPrimary);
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
          style: GoogleFonts.playfairDisplay(
            color: effectiveColor,
            fontWeight: FontWeight.w700,
            fontSize: 12,
          ),
        ),
      ),
    );
  }

  Widget _statusCell(String label, Color color, double width) {
    return SizedBox(
      width: width,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        decoration: const BoxDecoration(
          border: Border(
            bottom: BorderSide(color: Color(0xFFE5E7EB), width: 0.5),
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
            label,
            textAlign: TextAlign.center,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.playfairDisplay(
              color: color,
              fontWeight: FontWeight.w700,
              fontSize: 11,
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
