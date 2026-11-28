import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/foundation.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:share_plus/share_plus.dart';

import '../../services/supabase_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/empty_state_widget.dart';
import './widgets/ekub_summary_card_widget.dart';

class EkubScreen extends StatefulWidget {
  const EkubScreen({super.key});

  @override
  State<EkubScreen> createState() => _EkubScreenState();
}

class _EkubScreenState extends State<EkubScreen>
    with SingleTickerProviderStateMixin {
  bool _isLoading = false;
  List<Map<String, dynamic>> _ekubEntries = [];
  String? _filterEkubName;
  String? _filterDate;
  dynamic _realtimeChannel;

  // Report tab state
  late TabController _tabController;
  String? _reportDate;
  String? _reportStaffFilter;
  List<Map<String, dynamic>> _reportEntries = [];
  bool _reportLoading = false;
  bool _reportGenerated = false;
  bool _isSharing = false;
  final GlobalKey _reportKey = GlobalKey();

  bool get _isManager =>
      SupabaseService.instance.currentUser?.isManager ?? false;
  String? get _myUsername => SupabaseService.instance.currentUser?.username;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: _isManager ? 2 : 1, vsync: this);
    // Default report date to today
    final now = DateTime.now();
    _reportDate =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    _loadData();
    _subscribeRealtime();
    // Auto-load today's report for managers
    if (_isManager) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _generateReport();
      });
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    _realtimeChannel?.unsubscribe();
    super.dispose();
  }

  void _subscribeRealtime() {
    _realtimeChannel = SupabaseService.instance.subscribeToAllChanges(() {
      _loadData();
      // Auto-refresh report if it was already generated
      if (_reportGenerated && _reportDate != null) {
        _generateReport();
      }
    });
  }

  Future<void> _loadData() async {
    if (!mounted) return;
    setState(() => _isLoading = true);
    try {
      final entries = await SupabaseService.instance.getEkubCollections(
        username: _isManager ? null : _myUsername,
        ekubName: _filterEkubName,
        date: _filterDate,
      );
      if (mounted) setState(() => _ekubEntries = entries);
    } catch (_) {}
    if (mounted) setState(() => _isLoading = false);
  }

  Future<void> _generateReport() async {
    if (_reportDate == null || _reportDate!.isEmpty) return;
    setState(() {
      _reportLoading = true;
      _reportGenerated = true;
    });
    try {
      final entries = await SupabaseService.instance.getEkubCollections(
        date: _reportDate,
      );
      if (mounted) setState(() => _reportEntries = entries);
    } catch (_) {
      if (mounted) setState(() => _reportEntries = []);
    }
    if (mounted) setState(() => _reportLoading = false);
  }

  void _goToPreviousDay() {
    if (_reportDate == null) return;
    try {
      final current = DateTime.parse(_reportDate!);
      final prev = current.subtract(const Duration(days: 1));
      setState(() {
        _reportDate =
            '${prev.year}-${prev.month.toString().padLeft(2, '0')}-${prev.day.toString().padLeft(2, '0')}';
        _reportGenerated = false;
        _reportEntries = [];
      });
      _generateReport();
    } catch (_) {}
  }

  void _goToNextDay() {
    if (_reportDate == null) return;
    try {
      final current = DateTime.parse(_reportDate!);
      final next = current.add(const Duration(days: 1));
      final tomorrow = DateTime.now().add(const Duration(days: 1));
      if (next.isBefore(tomorrow)) {
        setState(() {
          _reportDate =
              '${next.year}-${next.month.toString().padLeft(2, '0')}-${next.day.toString().padLeft(2, '0')}';
          _reportGenerated = false;
          _reportEntries = [];
        });
        _generateReport();
      }
    } catch (_) {}
  }

  void _goToToday() {
    final now = DateTime.now();
    final todayStr =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    if (_reportDate != todayStr) {
      setState(() {
        _reportDate = todayStr;
        _reportGenerated = false;
        _reportEntries = [];
      });
      _generateReport();
    }
  }

  Future<void> _takeScreenshot() async {
    if (!_reportGenerated) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please generate a report first')),
      );
      return;
    }
    setState(() => _isSharing = true);
    try {
      // Render the full report content off-screen at full size for complete capture
      final screenWidth = MediaQuery.of(context).size.width;
      final captureWidth = screenWidth > 600 ? screenWidth : 600.0;

      final repaintKey = GlobalKey();
      final fullWidget = RepaintBoundary(
        key: repaintKey,
        child: Material(
          color: Colors.white,
          child: SizedBox(
            width: captureWidth,
            child: _buildEkubReportContent(Theme.of(context)),
          ),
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
        name: 'Ekub_Report_${_reportDate ?? 'report'}.png',
      );
      await SharePlus.instance.share(
        ShareParams(
          files: [xFile],
          text: 'Ekub Collection Report - ${_reportDate ?? ''}',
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

  double get _totalAmount => _ekubEntries.fold(
    0.0,
    (sum, m) => sum + ((m['ekub_amount'] ?? 0) as num).toDouble(),
  );

  double get _reportTotalAmount => _filteredReportEntries.fold(
    0.0,
    (sum, m) => sum + ((m['ekub_amount'] ?? 0) as num).toDouble(),
  );

  String _fmtAmount(dynamic value) {
    if (value == null) return '0.00';
    final v = (value is num)
        ? value.toDouble()
        : double.tryParse(value.toString()) ?? 0.0;
    final parts = v.toStringAsFixed(2).split('.');
    final intPart = parts[0].replaceAllMapped(
      RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
      (m) => '${m[1]},',
    );
    return '$intPart.${parts[1]}';
  }

  Map<String, List<Map<String, dynamic>>> get _groupedByEkub {
    final grouped = <String, List<Map<String, dynamic>>>{};
    for (final entry in _ekubEntries) {
      final name = (entry['ekub_name'] ?? 'Unknown') as String;
      grouped.putIfAbsent(name, () => []).add(entry);
    }
    return grouped;
  }

  Map<String, List<Map<String, dynamic>>> get _reportGroupedByEkub {
    final grouped = <String, List<Map<String, dynamic>>>{};
    final entries = _filteredReportEntries;
    for (final entry in entries) {
      final name = (entry['ekub_name'] ?? 'Unknown') as String;
      grouped.putIfAbsent(name, () => []).add(entry);
    }
    return grouped;
  }

  List<Map<String, dynamic>> get _filteredReportEntries {
    if (_reportStaffFilter == null || _reportStaffFilter!.isEmpty) {
      return _reportEntries;
    }
    return _reportEntries.where((entry) {
      final name = (entry['full_name'] ?? entry['username'] ?? '')
          .toString()
          .toLowerCase();
      return name.contains(_reportStaffFilter!.toLowerCase());
    }).toList();
  }

  List<String> get _reportStaffNames {
    return _reportEntries
        .map((e) => (e['full_name'] ?? e['username'] ?? '').toString())
        .where((n) => n.isNotEmpty)
        .toSet()
        .toList()
      ..sort();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (!_isManager) {
      return _buildStaffScaffold(theme);
    }
    return _buildManagerScaffold(theme);
  }

  Widget _buildStaffScaffold(ThemeData theme) {
    return Scaffold(
      backgroundColor: AppTheme.backgroundLight,
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _loadData,
          color: AppTheme.primary,
          child: CustomScrollView(
            slivers: [
              SliverAppBar(
                backgroundColor: const Color(0xFF0A1628),
                elevation: 0,
                pinned: true,
                leading: Padding(
                  padding: const EdgeInsets.all(8.0),
                  child: Image.asset(
                    'assets/images/awash_logo-1784852610292.png',
                    fit: BoxFit.contain,
                    semanticLabel: 'Awash Bank official logo',
                  ),
                ),
                title: Text(
                  'Ekub Collection',
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
                actions: [
                  IconButton(
                    onPressed: _loadData,
                    icon: const Icon(
                      Icons.refresh_rounded,
                      color: Colors.white,
                    ),
                    tooltip: 'Refresh',
                  ),
                ],
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: _buildStaffInfoView(theme),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildManagerScaffold(ThemeData theme) {
    return Scaffold(
      backgroundColor: AppTheme.backgroundLight,
      body: SafeArea(
        child: NestedScrollView(
          headerSliverBuilder: (context, innerBoxIsScrolled) => [
            SliverAppBar(
              backgroundColor: const Color(0xFF0A1628),
              elevation: 0,
              pinned: true,
              forceElevated: innerBoxIsScrolled,
              leading: Padding(
                padding: const EdgeInsets.all(8.0),
                child: Image.asset(
                  'assets/images/awash_logo-1784852610292.png',
                  fit: BoxFit.contain,
                  semanticLabel: 'Awash Bank official logo',
                ),
              ),
              title: Text(
                'Ekub Collection',
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: AppTheme.textPrimary,
                ),
              ),
              actions: [
                IconButton(
                  onPressed: _loadData,
                  icon: const Icon(
                    Icons.refresh_rounded,
                    color: AppTheme.textPrimary,
                  ),
                  tooltip: 'Refresh',
                ),
              ],
              bottom: TabBar(
                controller: _tabController,
                indicatorColor: const Color(0xFFFF8C00),
                labelColor: const Color(0xFFFF8C00),
                unselectedLabelColor: Colors.white70,
                tabs: const [
                  Tab(text: 'Collections'),
                  Tab(text: 'Ekub Report'),
                ],
              ),
            ),
          ],
          body: TabBarView(
            controller: _tabController,
            children: [_buildCollectionsTab(theme), _buildReportTab(theme)],
          ),
        ),
      ),
    );
  }

  Widget _buildCollectionsTab(ThemeData theme) {
    return RefreshIndicator(
      onRefresh: _loadData,
      color: AppTheme.primary,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: EkubSummaryCardWidget(
                    totalAmount: _totalAmount,
                    contributionCount: _ekubEntries.length,
                    isManager: _isManager,
                    branch:
                        SupabaseService.instance.currentUser?.branch ??
                        'Branch',
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  onPressed: () => _showFilterDialog(theme),
                  icon: Icon(
                    Icons.filter_list_rounded,
                    color: (_filterEkubName != null || _filterDate != null)
                        ? AppTheme.primary
                        : AppTheme.textSecondary,
                  ),
                  tooltip: 'Filter',
                ),
              ],
            ),
            const SizedBox(height: 20),
            _isLoading
                ? const Center(
                    child: Padding(
                      padding: EdgeInsets.all(40),
                      child: CircularProgressIndicator(color: AppTheme.primary),
                    ),
                  )
                : _buildManagerGroupedView(theme),
          ],
        ),
      ),
    );
  }

  Widget _buildReportTab(ThemeData theme) {
    final now = DateTime.now();
    final todayStr =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    final isToday = _reportDate == todayStr;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Date navigation bar
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            decoration: BoxDecoration(
              color: const Color(0xFF0A1628),
              borderRadius: BorderRadius.circular(10),
            ),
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
                  constraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                ),
                Expanded(
                  child: GestureDetector(
                    onTap: _pickReportDate,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        vertical: 8,
                        horizontal: 10,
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
                            _reportDate ?? 'Select Date',
                            style: GoogleFonts.ibmPlexSans(
                              color: Colors.white,
                              fontWeight: FontWeight.w600,
                              fontSize: 13,
                            ),
                          ),
                          if (isToday) ...[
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
                                style: GoogleFonts.ibmPlexSans(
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
                  constraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                ),
                if (!isToday)
                  TextButton(
                    onPressed: _goToToday,
                    child: Text(
                      'Today',
                      style: GoogleFonts.ibmPlexSans(
                        color: const Color(0xFFFF8C00),
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          // Filters card
          Container(
            padding: const EdgeInsets.all(14),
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
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Ekub Report Filters',
                  style: GoogleFonts.ibmPlexSans(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                    color: AppTheme.textPrimary,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Showing report for: ${_reportDate ?? 'No date selected'}',
                  style: GoogleFonts.ibmPlexSans(
                    fontSize: 12,
                    color: AppTheme.textSecondary,
                  ),
                ),
                // Staff Name filter (shown after report is generated)
                if (_reportGenerated && _reportStaffNames.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(
                    'Staff Name',
                    style: GoogleFonts.ibmPlexSans(
                      fontWeight: FontWeight.w600,
                      fontSize: 12,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  DropdownButtonFormField<String>(
                    initialValue: _reportStaffFilter,
                    decoration: InputDecoration(
                      hintText: 'All Staff',
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: const BorderSide(color: Color(0xFFD1D5DB)),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: const BorderSide(color: Color(0xFFD1D5DB)),
                      ),
                    ),
                    isExpanded: true,
                    items: [
                      const DropdownMenuItem<String>(
                        value: null,
                        child: Text('All Staff'),
                      ),
                      ..._reportStaffNames.map(
                        (n) => DropdownMenuItem<String>(
                          value: n,
                          child: Text(n, overflow: TextOverflow.ellipsis),
                        ),
                      ),
                    ],
                    onChanged: (v) => setState(() => _reportStaffFilter = v),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          // Generate button
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: _reportLoading ? null : _generateReport,
              icon: _reportLoading
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2,
                      ),
                    )
                  : const Icon(Icons.savings_rounded, size: 20),
              label: Text(
                _reportLoading ? 'Generating...' : 'Generate Ekub Report',
                style: GoogleFonts.ibmPlexSans(
                  fontWeight: FontWeight.w700,
                  fontSize: 15,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0A1628),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
          ),
          // Screenshot/Share buttons
          if (_reportGenerated && !_reportLoading) ...[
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
                      foregroundColor: const Color(0xFF0A1628),
                      side: const BorderSide(color: Color(0xFF0A1628)),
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
          // Report content
          if (_reportGenerated)
            RepaintBoundary(
              key: _reportKey,
              child: _buildEkubReportContent(theme),
            ),
        ],
      ),
    );
  }

  Widget _buildEkubReportContent(ThemeData theme) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF0A1628), width: 2),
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
          // Header
          Container(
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
                        border: Border(
                          right: BorderSide(color: Color(0xFF0A1628)),
                        ),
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
                          color: const Color(0xFF0A1628),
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
                            SupabaseService.instance.currentUser?.branch ??
                                'Branch',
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
                          color: const Color(0xFF0A1628),
                          child: Text(
                            'Ekub Collection Report',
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
                        border: Border(
                          left: BorderSide(color: Color(0xFF0A1628)),
                        ),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            'Collection Date',
                            textAlign: TextAlign.center,
                            style: GoogleFonts.ibmPlexSans(
                              color: AppTheme.textSecondary,
                              fontSize: 9,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _reportDate ?? '',
                            textAlign: TextAlign.center,
                            style: GoogleFonts.ibmPlexSans(
                              color: const Color(0xFFFF8C00),
                              fontWeight: FontWeight.w700,
                              fontSize: 10,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          // Content
          _reportLoading
              ? const Padding(
                  padding: EdgeInsets.all(32),
                  child: Center(
                    child: CircularProgressIndicator(color: AppTheme.primary),
                  ),
                )
              : _reportEntries.isEmpty
              ? Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    children: [
                      const Icon(
                        Icons.savings_outlined,
                        size: 48,
                        color: Color(0xFFBDBDBD),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'No Ekub records found for the selected date.',
                        textAlign: TextAlign.center,
                        style: GoogleFonts.ibmPlexSans(
                          color: AppTheme.textSecondary,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                )
              : _buildReportTable(theme),
          // Footer
          if (_reportEntries.isNotEmpty)
            Container(
              width: double.infinity,
              color: const Color(0xFF0A1628),
              padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 12),
              child: Text(
                'Total: ${_fmtAmount(_reportTotalAmount)} ETB  |  ${_filteredReportEntries.length} Entries  |  Date: ${_reportDate ?? ''}',
                textAlign: TextAlign.center,
                style: GoogleFonts.ibmPlexSans(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                  fontSize: 11,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildReportTable(ThemeData theme) {
    final grouped = _reportGroupedByEkub;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 500),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Table header
            Container(
              color: Colors.black,
              child: Row(
                children: [
                  _rHeaderCell('#', width: 36),
                  _rHeaderCell('Employee Name', width: 130),
                  _rHeaderCell('Ekub Name', width: 130),
                  _rHeaderCell('Date', width: 90),
                  _rHeaderCell('Amount (ETB)', width: 110),
                ],
              ),
            ),
            // Data rows
            ...() {
              final rows = <Widget>[];
              int idx = 0;
              for (final group in grouped.entries) {
                for (final entry in group.value) {
                  final isEven = idx % 2 == 0;
                  rows.add(
                    Container(
                      color: isEven ? Colors.white : const Color(0xFFF0F4FF),
                      child: Row(
                        children: [
                          _rDataCell('${idx + 1}', width: 36, center: true),
                          _rDataCell(
                            (entry['employee_name'] ?? entry['username'] ?? '')
                                as String,
                            width: 130,
                            color: const Color(0xFF0A1628),
                            bold: true,
                          ),
                          _rDataCell(
                            (entry['ekub_name'] ?? '') as String,
                            width: 130,
                          ),
                          _rDataCell(
                            (entry['date'] ?? '') as String,
                            width: 90,
                          ),
                          _rDataCell(
                            _fmtAmount(entry['ekub_amount']),
                            width: 110,
                            color: const Color(0xFFFF8C00),
                            bold: true,
                          ),
                        ],
                      ),
                    ),
                  );
                  idx++;
                }
              }
              return rows;
            }(),
          ],
        ),
      ),
    );
  }

  Widget _rHeaderCell(String text, {required double width}) {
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

  Widget _rDataCell(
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
          maxLines: 2,
          style: GoogleFonts.ibmPlexSans(
            color: color ?? AppTheme.textPrimary,
            fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
            fontSize: 10,
          ),
        ),
      ),
    );
  }

  Future<void> _pickReportDate() async {
    final initial = _reportDate != null
        ? DateTime.tryParse(_reportDate!) ?? DateTime.now()
        : DateTime.now();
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
        _reportDate =
            '${picked.year}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}';
        _reportGenerated = false;
        _reportEntries = [];
      });
      _generateReport();
    }
  }

  /// Staff view: shows employee's own Ekub submissions with amounts
  Widget _buildStaffInfoView(ThemeData theme) {
    final myEntries = _ekubEntries;
    final myTotal = myEntries.fold<double>(
      0.0,
      (sum, m) => sum + ((m['ekub_amount'] ?? 0) as num).toDouble(),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Summary card
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [AppTheme.primary, AppTheme.secondary],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: Colors.white.withAlpha(40),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.savings_rounded,
                  color: Colors.white,
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'My Ekub Submissions',
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      'Total: ETB ${_fmtAmount(myTotal)} · ${myEntries.length} submission${myEntries.length == 1 ? '' : 's'}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: Colors.white.withAlpha(204),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        // Weekend notice
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.amber.shade50,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: Colors.amber.shade300),
          ),
          child: Row(
            children: [
              Icon(
                Icons.info_outline_rounded,
                color: Colors.amber.shade700,
                size: 16,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Ekub submission is available on Saturday and Sunday only. Submit via Daily Report.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: Colors.amber.shade800,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        // Submissions list
        if (_isLoading)
          const Center(
            child: Padding(
              padding: EdgeInsets.all(32),
              child: CircularProgressIndicator(color: AppTheme.primary),
            ),
          )
        else if (myEntries.isEmpty)
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: AppTheme.surfaceLight,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Center(
              child: Column(
                children: [
                  Icon(
                    Icons.savings_outlined,
                    size: 40,
                    color: Colors.grey.shade400,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'No Ekub submissions yet',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: AppTheme.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          )
        else
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'My Submissions',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: AppTheme.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              ...myEntries.map((entry) {
                final ekubName = entry['ekub_name']?.toString() ?? 'Unknown';
                final amount = (entry['ekub_amount'] ?? 0) as num;
                final date = entry['date']?.toString() ?? '';
                return Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFE5E7EB)),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withAlpha(8),
                        blurRadius: 4,
                        offset: const Offset(0, 1),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: Colors.amber.shade100,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Icon(
                          Icons.savings_rounded,
                          color: Colors.amber.shade700,
                          size: 18,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              ekubName,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                                color: AppTheme.textPrimary,
                              ),
                            ),
                            Text(
                              date,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: AppTheme.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        'ETB ${_fmtAmount(amount)}',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: AppTheme.primary,
                        ),
                      ),
                    ],
                  ),
                );
              }),
            ],
          ),
      ],
    );
  }

  Widget _buildManagerGroupedView(ThemeData theme) {
    final grouped = _groupedByEkub;
    if (grouped.isEmpty) {
      return const EmptyStateWidget(
        icon: Icons.savings_rounded,
        title: 'No Ekub Contributions',
        description:
            'No Ekub collection records found for the selected filters.',
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'All Contributions',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: AppTheme.textPrimary,
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: AppTheme.primaryContainer,
                borderRadius: BorderRadius.circular(100),
              ),
              child: Text(
                '${_ekubEntries.length} entries',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: AppTheme.primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        ...grouped.entries.map((group) {
          final groupTotal = group.value.fold(
            0.0,
            (sum, m) => sum + ((m['ekub_amount'] ?? 0) as num).toDouble(),
          );
          return _buildEkubGroup(theme, group.key, group.value, groupTotal);
        }),
      ],
    );
  }

  Widget _buildEkubGroup(
    ThemeData theme,
    String ekubName,
    List<Map<String, dynamic>> entries,
    double total,
  ) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: AppTheme.surfaceLight,
        borderRadius: BorderRadius.circular(14),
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
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: AppTheme.primaryContainer.withAlpha(102),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(14),
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: AppTheme.primary,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(
                    Icons.groups_rounded,
                    color: Colors.white,
                    size: 16,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    ekubName,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '${_fmtAmount(total)} ETB',
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: AppTheme.primary,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      '${entries.length} member${entries.length > 1 ? 's' : ''}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          ...entries.map(
            (entry) => Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 14,
                    backgroundColor: AppTheme.backgroundLight,
                    child: Text(
                      ((entry['employee_name'] ?? entry['username'] ?? 'U')
                                  as String)
                              .isNotEmpty
                          ? ((entry['employee_name'] ??
                                        entry['username'] ??
                                        'U')
                                    as String)[0]
                                .toUpperCase()
                          : 'U',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: AppTheme.primary,
                        fontWeight: FontWeight.w700,
                        fontSize: 11,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          (entry['employee_name'] ?? entry['username'] ?? '')
                              as String,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                        Text(
                          '${entry['date'] ?? ''}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: AppTheme.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    '${_fmtAmount(entry['ekub_amount'])} ETB',
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: AppTheme.textPrimary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (_isManager) ...[
                    const SizedBox(width: 4),
                    PopupMenuButton<String>(
                      icon: const Icon(
                        Icons.more_vert_rounded,
                        size: 18,
                        color: AppTheme.textSecondary,
                      ),
                      onSelected: (action) =>
                          _handleManagerAction(action, entry),
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: 'edit', child: Text('Edit')),
                        PopupMenuItem(
                          value: 'delete',
                          child: Text(
                            'Delete',
                            style: TextStyle(color: Colors.red),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 4),
        ],
      ),
    );
  }

  Future<void> _handleManagerAction(
    String action,
    Map<String, dynamic> entry,
  ) async {
    if (action == 'delete') {
      final logId = entry['id']?.toString() ?? '';
      if (logId.isEmpty) return;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Delete Ekub Record'),
          content: Text(
            'Delete Ekub record for ${entry['employee_name'] ?? entry['username']}?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
              child: const Text(
                'Delete',
                style: TextStyle(color: Colors.white),
              ),
            ),
          ],
        ),
      );
      if (confirmed == true) {
        await SupabaseService.instance.managerDeleteReport(
          logId: logId,
          reason: 'Ekub record deleted',
        );
        _loadData();
      }
    } else if (action == 'edit') {
      _showEditDialog(entry);
    }
  }

  void _showEditDialog(Map<String, dynamic> entry) {
    final amountCtrl = TextEditingController(
      text: entry['ekub_amount']?.toString() ?? '',
    );
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Edit Ekub Amount'),
        content: TextField(
          controller: amountCtrl,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(
            labelText: 'Amount (ETB)',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              final newAmount = double.tryParse(amountCtrl.text);
              if (newAmount != null && newAmount > 0) {
                final logId = entry['id']?.toString() ?? '';
                if (logId.isNotEmpty) {
                  await SupabaseService.instance.managerEditReport(
                    logId: logId,
                    updates: {'ekub_amount': newAmount},
                    reason: 'Ekub amount updated',
                  );
                  if (mounted) {
                    Navigator.pop(ctx);
                    _loadData();
                  }
                }
              }
            },
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primary),
            child: const Text('Save', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  void _showFilterDialog(ThemeData theme) {
    final dateCtrl = TextEditingController(text: _filterDate ?? '');
    String? tempEkub = _filterEkubName;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Filter Ekub Records'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: tempEkub,
                decoration: const InputDecoration(
                  labelText: 'Ekub Name',
                  border: OutlineInputBorder(),
                ),
                items: [
                  const DropdownMenuItem(value: null, child: Text('All Ekubs')),
                  ...[
                    'Aschenaki Ekub',
                    'Birtukan Worja/Tekalign',
                    'Dereje Duguma',
                    'Dirib/Fikir Hotel',
                    'Fikade Grocer',
                    'Fikir Neway',
                    'Kebede Adugna',
                    'Millineum Ekub',
                    'Shalla Haik Ekub',
                    'Teshome Bulbula',
                    'Kemal Dibo',
                  ].map((n) => DropdownMenuItem(value: n, child: Text(n))),
                ],
                onChanged: (v) => setDialogState(() => tempEkub = v),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: dateCtrl,
                decoration: const InputDecoration(
                  labelText: 'Date (YYYY-MM-DD)',
                  border: OutlineInputBorder(),
                  hintText: '2026-07-23',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () {
                setState(() {
                  _filterEkubName = null;
                  _filterDate = null;
                });
                Navigator.pop(ctx);
                _loadData();
              },
              child: const Text('Clear'),
            ),
            ElevatedButton(
              onPressed: () {
                setState(() {
                  _filterEkubName = tempEkub;
                  _filterDate = dateCtrl.text.trim().isEmpty
                      ? null
                      : dateCtrl.text.trim();
                });
                Navigator.pop(ctx);
                _loadData();
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primary,
              ),
              child: const Text('Apply', style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      ),
    );
  }
}
