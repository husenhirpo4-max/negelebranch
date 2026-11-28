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

class EkubReportScreen extends StatefulWidget {
  const EkubReportScreen({super.key});

  @override
  State<EkubReportScreen> createState() => _EkubReportScreenState();
}

class _EkubReportScreenState extends State<EkubReportScreen> {
  bool _isLoading = false;
  bool _isSharing = false;
  List<Map<String, dynamic>> _allEntries = [];
  List<Map<String, dynamic>> _filteredEntries = [];

  // Filters
  String? _filterDate;
  String? _filterEkubName;
  String? _filterStaff;

  // Available filter options (populated from data)
  List<String> _availableEkubNames = [];
  List<String> _availableStaffNames = [];

  final GlobalKey _reportKey = GlobalKey();

  StaffUser? get _user => SupabaseService.instance.currentUser;
  bool get _isHussienh => (_user?.username ?? '').toUpperCase() == 'HUSSIENH';
  bool get _isArsiNegele =>
      (_user?.branch ?? '').toLowerCase().contains('arsi negele');
  bool get _hasAccess => _isHussienh && _isArsiNegele;

  @override
  void initState() {
    super.initState();
    // Default date to today
    final now = DateTime.now();
    _filterDate =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    if (_hasAccess) {
      _loadData();
    }
  }

  Future<void> _loadData() async {
    if (!mounted) return;
    setState(() => _isLoading = true);
    try {
      final entries = await SupabaseService.instance.getEkubReport(
        date: _filterDate,
        ekubName: _filterEkubName,
        staffName: _filterStaff,
      );
      if (mounted) {
        setState(() {
          _allEntries = entries;
          _filteredEntries = entries;
          // Build filter option lists from all data (without filters)
          _availableEkubNames =
              entries
                  .map((e) => (e['ekub_name'] ?? '').toString())
                  .where((n) => n.isNotEmpty)
                  .toSet()
                  .toList()
                ..sort();
          _availableStaffNames =
              entries
                  .map(
                    (e) => (e['full_name'] ?? e['username'] ?? '').toString(),
                  )
                  .where((n) => n.isNotEmpty)
                  .toSet()
                  .toList()
                ..sort();
        });
      }
    } catch (_) {}
    if (mounted) setState(() => _isLoading = false);
  }

  /// Format amount as whole number with comma separators, no decimals
  String _fmtAmount(dynamic value) {
    if (value == null) return '0';
    final v = (value is num)
        ? value.toDouble()
        : double.tryParse(value.toString()) ?? 0.0;
    final intVal = v.round();
    return intVal.toString().replaceAllMapped(
      RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
      (m) => '${m[1]},',
    );
  }

  int get _totalAmount => _filteredEntries.fold(
    0,
    (sum, m) => sum + ((m['ekub_amount'] ?? 0) as num).round(),
  );

  Future<void> _pickDate() async {
    final initial = _filterDate != null
        ? DateTime.tryParse(_filterDate!) ?? DateTime.now()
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
        _filterDate =
            '${picked.year}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}';
      });
      _loadData();
    }
  }

  void _clearDate() {
    setState(() => _filterDate = null);
    _loadData();
  }

  Future<void> _takeScreenshot() async {
    if (_filteredEntries.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('No data to capture')));
      return;
    }
    setState(() => _isSharing = true);
    try {
      final screenWidth = MediaQuery.of(context).size.width;
      final captureWidth = screenWidth > 600 ? screenWidth : 600.0;

      final repaintKey = GlobalKey();
      final fullWidget = RepaintBoundary(
        key: repaintKey,
        child: Material(
          color: Colors.white,
          child: SizedBox(
            width: captureWidth,
            child: _buildReportContent(Theme.of(context), forCapture: true),
          ),
        ),
      );

      final overlayEntry = OverlayEntry(
        builder: (_) =>
            Positioned(left: -10000, top: -10000, child: fullWidget),
      );
      Overlay.of(context).insert(overlayEntry);
      await Future.delayed(const Duration(milliseconds: 350));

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

      final dateLabel = _filterDate ?? 'report';
      final xFile = XFile.fromData(
        bytes,
        mimeType: 'image/png',
        name: 'Ekub_Report_$dateLabel.png',
      );
      await SharePlus.instance.share(
        ShareParams(
          files: [xFile],
          text: 'Ekub Report${_filterDate != null ? ' – $_filterDate' : ''}',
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

  Future<void> _exportPdf() async {
    if (_filteredEntries.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('No data to export')));
      return;
    }
    setState(() => _isSharing = true);
    try {
      // Build a high-res PNG at A4 aspect ratio (595×842 pt → 1785×2526 px at 3×)
      const a4Width = 595.0;
      const a4Height = 842.0;

      final repaintKey = GlobalKey();
      final fullWidget = RepaintBoundary(
        key: repaintKey,
        child: Material(
          color: Colors.white,
          child: SizedBox(
            width: a4Width,
            child: _buildReportContent(
              Theme.of(context),
              forCapture: true,
              a4: true,
            ),
          ),
        ),
      );

      final overlayEntry = OverlayEntry(
        builder: (_) =>
            Positioned(left: -10000, top: -10000, child: fullWidget),
      );
      Overlay.of(context).insert(overlayEntry);
      await Future.delayed(const Duration(milliseconds: 400));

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
              content: Text('PDF export failed. Please try again.'),
            ),
          );
        }
        setState(() => _isSharing = false);
        return;
      }

      final dateLabel = _filterDate ?? 'report';
      final xFile = XFile.fromData(
        bytes,
        mimeType: 'image/png',
        name: 'Ekub_Report_$dateLabel.pdf.png',
      );
      await SharePlus.instance.share(
        ShareParams(
          files: [xFile],
          text:
              'Ekub Report PDF${_filterDate != null ? ' – $_filterDate' : ''}',
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('PDF export failed: $e')));
      }
    }
    if (mounted) setState(() => _isSharing = false);
  }

  Future<void> _handleEdit(Map<String, dynamic> entry) async {
    final amountCtrl = TextEditingController(
      text: ((entry['ekub_amount'] ?? 0) as num).round().toString(),
    );
    final ekubNameCtrl = TextEditingController(
      text: (entry['ekub_name'] ?? '').toString(),
    );
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: Row(
          children: [
            const Icon(Icons.edit_rounded, color: AppTheme.primary, size: 20),
            const SizedBox(width: 8),
            const Text(
              'Edit Ekub Record',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: ekubNameCtrl,
              decoration: const InputDecoration(
                labelText: 'Ekub Name',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: amountCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Amount (ETB)',
                border: OutlineInputBorder(),
                isDense: true,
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
            onPressed: () async {
              final newAmount = int.tryParse(amountCtrl.text.trim());
              final newEkubName = ekubNameCtrl.text.trim();
              if (newAmount != null &&
                  newAmount > 0 &&
                  newEkubName.isNotEmpty) {
                final logId = entry['id']?.toString() ?? '';
                if (logId.isNotEmpty) {
                  await SupabaseService.instance.managerEditReport(
                    logId: logId,
                    updates: {
                      'ekub_amount': newAmount.toDouble(),
                      'ekub_name': newEkubName,
                    },
                    reason: 'Ekub record amended by hussienh',
                  );
                  if (ctx.mounted) Navigator.pop(ctx, true);
                }
              }
            },
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primary),
            child: const Text('Save', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
    if (result == true) _loadData();
  }

  Future<void> _handleDelete(Map<String, dynamic> entry) async {
    final staffName = (entry['full_name'] ?? entry['username'] ?? 'this record')
        .toString();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: const Row(
          children: [
            Icon(Icons.delete_rounded, color: Colors.red, size: 20),
            SizedBox(width: 8),
            Text(
              'Delete Ekub Record',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
            ),
          ],
        ),
        content: Text(
          'Delete Ekub record for $staffName?\nThis action cannot be undone.',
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
    if (confirmed == true) {
      final logId = entry['id']?.toString() ?? '';
      if (logId.isNotEmpty) {
        await SupabaseService.instance.managerDeleteReport(
          logId: logId,
          reason: 'Ekub record deleted by hussienh',
        );
        _loadData();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (!_hasAccess) {
      return Scaffold(
        backgroundColor: AppTheme.backgroundLight,
        appBar: AppBar(
          backgroundColor: const Color(0xFF0A1628),
          title: const Text(
            'Ekub Report',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
          ),
          iconTheme: const IconThemeData(color: Colors.white),
        ),
        body: const Center(
          child: Padding(
            padding: EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.lock_rounded, size: 56, color: Colors.red),
                SizedBox(height: 16),
                Text(
                  'Access Denied',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF111827),
                  ),
                ),
                SizedBox(height: 8),
                Text(
                  'Ekub Report is only available for Arsi Negele Branch (hussienh).',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Color(0xFF6B7280), fontSize: 14),
                ),
              ],
            ),
          ),
        ),
      );
    }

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
                leading: IconButton(
                  icon: const Icon(
                    Icons.arrow_back_rounded,
                    color: Colors.white,
                  ),
                  onPressed: () => Navigator.of(context).pop(),
                ),
                title: Text(
                  'Ekub Report',
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
                actions: [
                  IconButton(
                    onPressed: _isLoading ? null : _loadData,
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
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildFiltersCard(theme),
                      const SizedBox(height: 12),
                      if (_isLoading)
                        const Center(
                          child: Padding(
                            padding: EdgeInsets.all(40),
                            child: CircularProgressIndicator(
                              color: AppTheme.primary,
                            ),
                          ),
                        )
                      else if (_filteredEntries.isEmpty)
                        const EmptyStateWidget(
                          icon: Icons.savings_rounded,
                          title: 'No Ekub Records',
                          description:
                              'No Ekub records found for the selected filters.',
                        )
                      else ...[
                        _buildExportButtons(theme),
                        const SizedBox(height: 12),
                        RepaintBoundary(
                          key: _reportKey,
                          child: _buildReportContent(theme),
                        ),
                      ],
                      const SizedBox(height: 24),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFiltersCard(ThemeData theme) {
    return Container(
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
          Row(
            children: [
              const Icon(
                Icons.filter_list_rounded,
                color: AppTheme.primary,
                size: 18,
              ),
              const SizedBox(width: 6),
              Text(
                'Filters',
                style: GoogleFonts.ibmPlexSans(
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                  color: AppTheme.textPrimary,
                ),
              ),
              const Spacer(),
              if (_filterDate != null ||
                  _filterEkubName != null ||
                  _filterStaff != null)
                TextButton(
                  onPressed: () {
                    setState(() {
                      _filterDate = null;
                      _filterEkubName = null;
                      _filterStaff = null;
                    });
                    _loadData();
                  },
                  child: Text(
                    'Clear All',
                    style: GoogleFonts.ibmPlexSans(
                      color: Colors.red,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          // Date filter
          GestureDetector(
            onTap: _pickDate,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                border: Border.all(color: const Color(0xFFD1D5DB)),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.calendar_today_outlined,
                    color: AppTheme.primary,
                    size: 16,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _filterDate ?? 'All Dates',
                      style: GoogleFonts.ibmPlexSans(
                        fontSize: 13,
                        color: _filterDate != null
                            ? AppTheme.textPrimary
                            : AppTheme.textSecondary,
                        fontWeight: _filterDate != null
                            ? FontWeight.w600
                            : FontWeight.w400,
                      ),
                    ),
                  ),
                  if (_filterDate != null)
                    GestureDetector(
                      onTap: _clearDate,
                      child: const Icon(
                        Icons.close_rounded,
                        size: 16,
                        color: Colors.grey,
                      ),
                    )
                  else
                    const Icon(
                      Icons.arrow_drop_down_rounded,
                      color: Colors.grey,
                      size: 20,
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          // Ekub Name filter
          DropdownButtonFormField<String>(
            initialValue: _filterEkubName,
            decoration: InputDecoration(
              hintText: 'All Ekub Names',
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
              prefixIcon: const Icon(
                Icons.savings_rounded,
                color: AppTheme.primary,
                size: 16,
              ),
            ),
            isExpanded: true,
            items: [
              DropdownMenuItem<String>(
                value: null,
                child: Text(
                  'All Ekub Names',
                  style: GoogleFonts.ibmPlexSans(fontSize: 13),
                ),
              ),
              ..._availableEkubNames.map(
                (n) => DropdownMenuItem<String>(
                  value: n,
                  child: Text(
                    n,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.ibmPlexSans(fontSize: 13),
                  ),
                ),
              ),
            ],
            onChanged: (v) {
              setState(() => _filterEkubName = v);
              _loadData();
            },
          ),
          const SizedBox(height: 8),
          // Staff filter
          DropdownButtonFormField<String>(
            initialValue: _filterStaff,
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
              prefixIcon: const Icon(
                Icons.person_outline_rounded,
                color: AppTheme.primary,
                size: 16,
              ),
            ),
            isExpanded: true,
            items: [
              DropdownMenuItem<String>(
                value: null,
                child: Text(
                  'All Staff',
                  style: GoogleFonts.ibmPlexSans(fontSize: 13),
                ),
              ),
              ..._availableStaffNames.map(
                (n) => DropdownMenuItem<String>(
                  value: n,
                  child: Text(
                    n,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.ibmPlexSans(fontSize: 13),
                  ),
                ),
              ),
            ],
            onChanged: (v) {
              setState(() => _filterStaff = v);
              _loadData();
            },
          ),
        ],
      ),
    );
  }

  Widget _buildExportButtons(ThemeData theme) {
    return Row(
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
              'Screenshot / PNG',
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
            onPressed: _isSharing ? null : _exportPdf,
            icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
            label: Text(
              'Export / PDF',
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
    );
  }

  Widget _buildReportContent(
    ThemeData theme, {
    bool forCapture = false,
    bool a4 = false,
  }) {
    final branch = _user?.branch ?? 'Arsi Negele Branch';
    final dateLabel = _filterDate ?? 'All Dates';
    final ekubLabel = _filterEkubName ?? 'All Ekubs';
    final staffLabel = _filterStaff ?? 'All Staff';

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF0A1628), width: 2),
        boxShadow: forCapture
            ? null
            : [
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
          // ── Header ──────────────────────────────────────────────────────
          Container(
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(10)),
            ),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Logo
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
                  // Title block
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
                            branch,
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
                  // Date / filter info
                  Expanded(
                    flex: 3,
                    child: Container(
                      padding: const EdgeInsets.all(8),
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
                            'Date',
                            textAlign: TextAlign.center,
                            style: GoogleFonts.ibmPlexSans(
                              color: AppTheme.textSecondary,
                              fontSize: 8,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            dateLabel,
                            textAlign: TextAlign.center,
                            style: GoogleFonts.ibmPlexSans(
                              color: const Color(0xFFFF8C00),
                              fontWeight: FontWeight.w700,
                              fontSize: 9,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            ekubLabel,
                            textAlign: TextAlign.center,
                            style: GoogleFonts.ibmPlexSans(
                              color: AppTheme.textSecondary,
                              fontSize: 8,
                            ),
                            overflow: TextOverflow.ellipsis,
                            maxLines: 1,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          // ── Table Header ─────────────────────────────────────────────────
          Container(
            color: Colors.black,
            child: Row(
              children: [
                _headerCell('S.No', flex: 1),
                _headerCell('Staff', flex: 4),
                _headerCell('Ekub Name', flex: 4),
                _headerCell('Amount (ETB)', flex: 3),
                if (!forCapture) _headerCell('', flex: 1),
              ],
            ),
          ),
          // ── Data Rows ────────────────────────────────────────────────────
          ..._filteredEntries.asMap().entries.map((entry) {
            final idx = entry.key;
            final row = entry.value;
            final isEven = idx % 2 == 0;
            final staffName = (row['full_name'] ?? row['username'] ?? '')
                .toString();
            final ekubName = (row['ekub_name'] ?? '').toString();
            final amount = _fmtAmount(row['ekub_amount']);

            return Container(
              color: isEven ? Colors.white : const Color(0xFFF0F4FF),
              child: Row(
                children: [
                  _dataCell('${idx + 1}', flex: 1, center: true),
                  _dataCell(
                    staffName,
                    flex: 4,
                    color: const Color(0xFF0A1628),
                    bold: true,
                  ),
                  _dataCell(ekubName, flex: 4),
                  _dataCell(
                    amount,
                    flex: 3,
                    color: const Color(0xFFFF8C00),
                    bold: true,
                    center: true,
                  ),
                  if (!forCapture)
                    Expanded(
                      flex: 1,
                      child: PopupMenuButton<String>(
                        icon: const Icon(
                          Icons.more_vert_rounded,
                          size: 16,
                          color: AppTheme.textSecondary,
                        ),
                        onSelected: (action) {
                          if (action == 'edit') _handleEdit(row);
                          if (action == 'delete') _handleDelete(row);
                        },
                        itemBuilder: (_) => const [
                          PopupMenuItem(
                            value: 'edit',
                            child: Row(
                              children: [
                                Icon(
                                  Icons.edit_rounded,
                                  size: 16,
                                  color: AppTheme.primary,
                                ),
                                SizedBox(width: 8),
                                Text('Edit / Amend'),
                              ],
                            ),
                          ),
                          PopupMenuItem(
                            value: 'delete',
                            child: Row(
                              children: [
                                Icon(
                                  Icons.delete_rounded,
                                  size: 16,
                                  color: Colors.red,
                                ),
                                SizedBox(width: 8),
                                Text(
                                  'Delete',
                                  style: TextStyle(color: Colors.red),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            );
          }),
          // ── Footer ───────────────────────────────────────────────────────
          Container(
            width: double.infinity,
            color: const Color(0xFF0A1628),
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
            child: Text(
              'Total: ${_fmtAmount(_totalAmount)} ETB  |  ${_filteredEntries.length} Entries'
              '${_filterDate != null ? '  |  Date: $_filterDate' : ''}',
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

  Widget _headerCell(String text, {required int flex}) {
    return Expanded(
      flex: flex,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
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

  Widget _dataCell(
    String text, {
    required int flex,
    Color? color,
    bool bold = false,
    bool center = false,
  }) {
    return Expanded(
      flex: flex,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 4),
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
}
