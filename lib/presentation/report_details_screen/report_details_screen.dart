import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../theme/app_theme.dart';
import '../../services/supabase_service.dart';
import 'report_details_export_web.dart'
    if (dart.library.io) 'report_details_export_io.dart';

class ReportDetailsScreen extends StatefulWidget {
  const ReportDetailsScreen({super.key});

  @override
  State<ReportDetailsScreen> createState() => _ReportDetailsScreenState();
}

class _ReportDetailsScreenState extends State<ReportDetailsScreen>
    with SingleTickerProviderStateMixin {
  bool _isLoading = false;
  bool _hasSearched = false;
  List<Map<String, dynamic>> _records = [];
  List<StaffUser> _staffList = [];

  StaffUser? _selectedEmployee;
  DateTime? _fromDate;
  DateTime? _toDate;
  String? _selectedActivityType;

  late AnimationController _fadeController;
  late Animation<double> _fadeAnimation;

  static const List<String> _activityTypes = [
    'Customer Base',
    'A-Birr Recruitment',
    'A-Birr Activation',
    'Card Recruitment',
    'Card Activation',
    'Biller Recruitment',
    'Biller Activation',
    'Agent Activation',
  ];

  @override
  void initState() {
    super.initState();
    _fadeController = AnimationController(
      duration: const Duration(milliseconds: 400),
      vsync: this,
    );
    _fadeAnimation = CurvedAnimation(
      parent: _fadeController,
      curve: Curves.easeOutCubic,
    );
    _fadeController.forward();
    _loadStaff();
  }

  @override
  void dispose() {
    _fadeController.dispose();
    super.dispose();
  }

  Future<void> _loadStaff() async {
    final staff = await SupabaseService.instance.getActiveStaffList();
    if (mounted) setState(() => _staffList = staff);
  }

  Future<void> _pickDate({required bool isFrom}) async {
    final initial = isFrom
        ? (_fromDate ?? DateTime.now().subtract(const Duration(days: 30)))
        : (_toDate ?? DateTime.now());
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2024),
      lastDate: DateTime.now(),
      builder: (ctx, child) => Theme(
        data: Theme.of(
          ctx,
        ).copyWith(colorScheme: ColorScheme.light(primary: AppTheme.primary)),
        child: child!,
      ),
    );
    if (picked != null) {
      setState(() {
        if (isFrom) {
          _fromDate = picked;
        } else {
          _toDate = picked;
        }
      });
    }
  }

  String _fmtDate(DateTime? d) {
    if (d == null) return 'Select Date';
    return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }

  String _fmtDateStr(String? s) {
    if (s == null || s.isEmpty) return '';
    try {
      final d = DateTime.parse(s);
      return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
    } catch (_) {
      return s;
    }
  }

  Future<void> _search() async {
    setState(() {
      _isLoading = true;
      _hasSearched = true;
    });
    try {
      final records = await SupabaseService.instance.getReportDetailRecords(
        employeeUsername: _selectedEmployee?.username,
        fromDate: _fromDate != null ? _fmtDate(_fromDate) : null,
        toDate: _toDate != null ? _fmtDate(_toDate) : null,
        activityType: _selectedActivityType,
      );
      if (mounted) setState(() => _records = records);
    } catch (_) {}
    if (mounted) setState(() => _isLoading = false);
  }

  void _clearFilters() {
    setState(() {
      _selectedEmployee = null;
      _fromDate = null;
      _toDate = null;
      _selectedActivityType = null;
      _records = [];
      _hasSearched = false;
    });
  }

  Future<void> _exportPdf() async {
    if (_records.isEmpty) return;
    final user = SupabaseService.instance.currentUser;
    await exportReportDetailsToPdf(
      records: _records,
      employeeName: _selectedEmployee?.fullName ?? 'All Employees',
      fromDate: _fromDate != null ? _fmtDate(_fromDate) : 'All Dates',
      toDate: _toDate != null ? _fmtDate(_toDate) : 'All Dates',
      activityType: _selectedActivityType ?? 'All Activities',
      branchName: 'Arsi Negele Branch',
      generatedBy: user?.fullName ?? user?.username ?? 'Branch Manager',
    );
  }

  Future<void> _exportExcel() async {
    if (_records.isEmpty) return;
    final user = SupabaseService.instance.currentUser;
    await exportReportDetailsToExcel(
      records: _records,
      employeeName: _selectedEmployee?.fullName ?? 'All Employees',
      fromDate: _fromDate != null ? _fmtDate(_fromDate) : 'All Dates',
      toDate: _toDate != null ? _fmtDate(_toDate) : 'All Dates',
      activityType: _selectedActivityType ?? 'All Activities',
      branchName: 'Arsi Negele Branch',
      generatedBy: user?.fullName ?? user?.username ?? 'Branch Manager',
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isManager =
        (SupabaseService.instance.currentUser?.isManager ?? false) ||
        (SupabaseService.instance.currentUser?.isSuperAdmin ?? false);

    if (!isManager) {
      return Scaffold(
        backgroundColor: AppTheme.backgroundLight,
        appBar: AppBar(
          title: const Text('Report Details'),
          backgroundColor: const Color(0xFF0A1628),
          foregroundColor: Colors.white,
          iconTheme: const IconThemeData(color: Color(0xFFFF8C00)),
        ),
        body: const Center(
          child: Text(
            'Access denied. Branch Manager only.',
            style: TextStyle(color: AppTheme.error),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: AppTheme.backgroundLight,
      body: FadeTransition(
        opacity: _fadeAnimation,
        child: NestedScrollView(
          headerSliverBuilder: (context, innerBoxIsScrolled) => [
            SliverAppBar(
              backgroundColor: const Color(0xFF0A1628),
              foregroundColor: Colors.white,
              pinned: true,
              elevation: 0,
              title: Text(
                'Report Details',
                style: GoogleFonts.ibmPlexSans(
                  color: Colors.orange,
                  fontWeight: FontWeight.w700,
                  fontSize: 18,
                ),
              ),
              actions: [
                if (_records.isNotEmpty) ...[
                  IconButton(
                    onPressed: _exportPdf,
                    icon: const Icon(
                      Icons.picture_as_pdf_rounded,
                      color: Colors.orange,
                    ),
                    tooltip: 'Export PDF',
                  ),
                  IconButton(
                    onPressed: _exportExcel,
                    icon: const Icon(
                      Icons.table_chart_rounded,
                      color: Colors.orange,
                    ),
                    tooltip: 'Export Excel',
                  ),
                ],
                IconButton(
                  onPressed: _clearFilters,
                  icon: const Icon(
                    Icons.filter_alt_off_rounded,
                    color: Colors.orange,
                  ),
                  tooltip: 'Clear Filters',
                ),
              ],
            ),
          ],
          body: Column(
            children: [
              _buildFiltersCard(theme),
              Expanded(child: _buildContent(theme)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFiltersCard(ThemeData theme) {
    return Container(
      margin: const EdgeInsets.all(12),
      padding: const EdgeInsets.all(16),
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
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                Icons.filter_list_rounded,
                color: AppTheme.primary,
                size: 18,
              ),
              const SizedBox(width: 6),
              Text(
                'Filters',
                style: theme.textTheme.titleSmall?.copyWith(
                  color: AppTheme.primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // Employee dropdown
          DropdownButtonFormField<StaffUser>(
            initialValue: _selectedEmployee,
            decoration: InputDecoration(
              labelText: 'Employee',
              prefixIcon: const Icon(Icons.person_outline_rounded),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 12,
              ),
            ),
            hint: const Text('All Employees'),
            items: [
              const DropdownMenuItem<StaffUser>(
                value: null,
                child: Text('All Employees'),
              ),
              ..._staffList.map(
                (s) => DropdownMenuItem<StaffUser>(
                  value: s,
                  child: Text(
                    '${s.fullName} (${s.username})',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ],
            onChanged: (v) => setState(() => _selectedEmployee = v),
          ),
          const SizedBox(height: 10),
          // Date row
          Row(
            children: [
              Expanded(
                child: _DatePickerField(
                  label: 'From Date',
                  value: _fmtDate(_fromDate),
                  hasValue: _fromDate != null,
                  onTap: () => _pickDate(isFrom: true),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _DatePickerField(
                  label: 'To Date',
                  value: _fmtDate(_toDate),
                  hasValue: _toDate != null,
                  onTap: () => _pickDate(isFrom: false),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          // Activity Type
          DropdownButtonFormField<String>(
            initialValue: _selectedActivityType,
            decoration: InputDecoration(
              labelText: 'Activity Type (Optional)',
              prefixIcon: const Icon(Icons.category_outlined),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 12,
              ),
            ),
            hint: const Text('All Activities'),
            items: [
              const DropdownMenuItem<String>(
                value: null,
                child: Text('All Activities'),
              ),
              ..._activityTypes.map(
                (t) => DropdownMenuItem<String>(value: t, child: Text(t)),
              ),
            ],
            onChanged: (v) => setState(() => _selectedActivityType = v),
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 44,
            child: ElevatedButton.icon(
              onPressed: _isLoading ? null : _search,
              icon: _isLoading
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.search_rounded, size: 18),
              label: Text(_isLoading ? 'Searching...' : 'Search Records'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildContent(ThemeData theme) {
    if (!_hasSearched) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.manage_search_rounded,
              size: 56,
              color: AppTheme.textMuted,
            ),
            const SizedBox(height: 12),
            Text(
              'Set filters and tap Search',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: AppTheme.textSecondary,
              ),
            ),
          ],
        ),
      );
    }

    if (_isLoading) {
      return const Center(
        child: CircularProgressIndicator(color: AppTheme.primary),
      );
    }

    if (_records.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.inbox_rounded, size: 56, color: AppTheme.textMuted),
            const SizedBox(height: 12),
            Text(
              'No records found for the selected filters.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: AppTheme.textSecondary,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      );
    }

    return Column(
      children: [
        // Summary bar
        Container(
          margin: const EdgeInsets.symmetric(horizontal: 12),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: AppTheme.primary.withAlpha(15),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: AppTheme.primary.withAlpha(40)),
          ),
          child: Row(
            children: [
              Icon(Icons.table_rows_rounded, color: AppTheme.primary, size: 16),
              const SizedBox(width: 6),
              Text(
                '${_records.length} record${_records.length == 1 ? '' : 's'} found',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppTheme.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Spacer(),
              TextButton.icon(
                onPressed: _exportPdf,
                icon: const Icon(Icons.picture_as_pdf_rounded, size: 14),
                label: const Text('PDF'),
                style: TextButton.styleFrom(
                  foregroundColor: AppTheme.error,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  textStyle: const TextStyle(fontSize: 12),
                ),
              ),
              TextButton.icon(
                onPressed: _exportExcel,
                icon: const Icon(Icons.table_chart_rounded, size: 14),
                label: const Text('Excel'),
                style: TextButton.styleFrom(
                  foregroundColor: AppTheme.success,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  textStyle: const TextStyle(fontSize: 12),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        // Table
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: _buildTable(theme),
            ),
          ),
        ),
        const SizedBox(height: 12),
      ],
    );
  }

  Widget _buildTable(ThemeData theme) {
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.surfaceLight,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: AppTheme.cardShadowColor,
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Table(
          border: TableBorder(
            horizontalInside: BorderSide(
              color: AppTheme.primary.withAlpha(20),
              width: 1,
            ),
            verticalInside: BorderSide(
              color: AppTheme.primary.withAlpha(15),
              width: 1,
            ),
          ),
          columnWidths: const {
            0: FixedColumnWidth(160),
            1: FixedColumnWidth(100),
            2: FixedColumnWidth(110),
            3: FixedColumnWidth(160),
            4: FixedColumnWidth(180),
          },
          children: [
            // Header
            TableRow(
              decoration: const BoxDecoration(color: AppTheme.primary),
              children: [
                _headerCell('Employee Name'),
                _headerCell('Branch'),
                _headerCell('Report Date'),
                _headerCell('Activity Type'),
                _headerCell('Detail Value'),
              ],
            ),
            // Data rows
            ..._records.asMap().entries.map((entry) {
              final i = entry.key;
              final r = entry.value;
              final isEven = i % 2 == 0;
              return TableRow(
                decoration: BoxDecoration(
                  color: isEven
                      ? AppTheme.surfaceLight
                      : AppTheme.primary.withAlpha(8),
                ),
                children: [
                  _dataCell(r['employee_name']?.toString() ?? ''),
                  _dataCell(r['branch']?.toString() ?? 'Arsi Negele Branch'),
                  _dataCell(_fmtDateStr(r['report_date']?.toString())),
                  _dataCell(r['activity_type']?.toString() ?? ''),
                  _dataCell(r['detail_value']?.toString() ?? ''),
                ],
              );
            }),
          ],
        ),
      ),
    );
  }

  Widget _headerCell(String text) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Text(
        text,
        style: GoogleFonts.playfairDisplay(
          color: Colors.orange,
          fontWeight: FontWeight.w700,
          fontSize: 12,
        ),
      ),
    );
  }

  Widget _dataCell(String text) {
    final isNegative = text.startsWith('-');
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      child: Text(
        text,
        style: GoogleFonts.playfairDisplay(
          color: isNegative ? Colors.red : AppTheme.textPrimary,
          fontWeight: FontWeight.w700,
          fontSize: 12,
        ),
        overflow: TextOverflow.ellipsis,
        maxLines: 1,
        softWrap: false,
      ),
    );
  }
}

class _DatePickerField extends StatelessWidget {
  final String label;
  final String value;
  final bool hasValue;
  final VoidCallback onTap;

  const _DatePickerField({
    required this.label,
    required this.value,
    required this.hasValue,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        decoration: BoxDecoration(
          color: const Color(0xFFF0F4FF),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: hasValue ? AppTheme.primary : const Color(0xFFE5E7EB),
            width: hasValue ? 2 : 1,
          ),
        ),
        child: Row(
          children: [
            Icon(
              Icons.calendar_today_rounded,
              size: 16,
              color: hasValue ? AppTheme.primary : AppTheme.textMuted,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 10,
                      color: AppTheme.textSecondary,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  Text(
                    value,
                    style: TextStyle(
                      fontSize: 12,
                      color: hasValue
                          ? AppTheme.textPrimary
                          : AppTheme.textMuted,
                      fontWeight: hasValue ? FontWeight.w600 : FontWeight.w400,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
