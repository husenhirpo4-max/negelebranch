import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../services/supabase_service.dart';
import '../../theme/app_theme.dart';

import 'comparison_export_web.dart'
    if (dart.library.io) 'comparison_export_io.dart';

// ─── Date Range Enum ──────────────────────────────────────────────────────────
enum _DateRangeOption {
  today,
  yesterday,
  thisWeek,
  thisMonth,
  thisQuarter,
  thisYear,
  custom,
}

extension _DateRangeOptionLabel on _DateRangeOption {
  String get label {
    switch (this) {
      case _DateRangeOption.today:
        return 'Today';
      case _DateRangeOption.yesterday:
        return 'Yesterday';
      case _DateRangeOption.thisWeek:
        return 'This Week';
      case _DateRangeOption.thisMonth:
        return 'This Month';
      case _DateRangeOption.thisQuarter:
        return 'This Quarter';
      case _DateRangeOption.thisYear:
        return 'This Year';
      case _DateRangeOption.custom:
        return 'Custom Date Range';
    }
  }
}

// ─── Report Type Enum ─────────────────────────────────────────────────────────
enum _ReportType {
  allReports,
  planReport,
  kpiReport,
  teamReport,
  employeeReport,
  performerRanking,
  taskAssignment,
  reportDetails,
}

extension _ReportTypeLabel on _ReportType {
  String get label {
    switch (this) {
      case _ReportType.allReports:
        return 'All Reports';
      case _ReportType.planReport:
        return 'Plan';
      case _ReportType.kpiReport:
        return 'KPI Report';
      case _ReportType.teamReport:
        return 'Team Report';
      case _ReportType.employeeReport:
        return 'Employee Report';
      case _ReportType.performerRanking:
        return 'Performer Ranking Report';
      case _ReportType.taskAssignment:
        return 'Task Assignment Report';
      case _ReportType.reportDetails:
        return 'Report Details';
    }
  }
}

// ─── Comparison Entity ────────────────────────────────────────────────────────
class _ComparisonEntity {
  final String branch;
  final String? employeeName;
  final String? employeeUsername;

  const _ComparisonEntity({
    required this.branch,
    this.employeeName,
    this.employeeUsername,
  });

  bool get isBranch => employeeName == null;

  String get displayLabel => isBranch ? '$branch Branch' : (employeeName ?? '');

  String get entityType => isBranch ? 'Branch' : 'Employee';
}

// ─── Comparison Result ────────────────────────────────────────────────────────
class _ComparisonResult {
  final Map<String, dynamic> dataA;
  final Map<String, dynamic> dataB;
  final bool noDataA;
  final bool noDataB;

  const _ComparisonResult({
    required this.dataA,
    required this.dataB,
    this.noDataA = false,
    this.noDataB = false,
  });
}

// ─── Plan Indicator Row ───────────────────────────────────────────────────────
class _PlanIndicatorRow {
  final String name;
  final String category;
  final String indicatorKey;
  final bool isPercentage;
  final bool isFinancial;
  final int order;
  final Map<String, double> monthlyValues; // month → value
  final double totalPlan;
  final double agpValue;
  final double cascadePct;

  const _PlanIndicatorRow({
    required this.name,
    required this.category,
    required this.indicatorKey,
    this.isPercentage = false,
    this.isFinancial = false,
    this.order = 0,
    this.monthlyValues = const {},
    this.totalPlan = 0,
    this.agpValue = 0,
    this.cascadePct = 0,
  });
}

// ─── Plan Comparison Data ─────────────────────────────────────────────────────
class _PlanComparisonData {
  final List<_PlanIndicatorRow> indicators;
  final double totalPlan;
  final double totalAgp;
  final bool noData;
  final String planPeriod;

  const _PlanComparisonData({
    this.indicators = const [],
    this.totalPlan = 0,
    this.totalAgp = 0,
    this.noData = false,
    this.planPeriod = '2026/2027',
  });
}

class ComparisonScreen extends StatefulWidget {
  const ComparisonScreen({super.key});

  @override
  State<ComparisonScreen> createState() => _ComparisonScreenState();
}

class _ComparisonScreenState extends State<ComparisonScreen> {
  List<String> _authorizedBranches = [];
  bool _branchesLoaded = false;

  // Side A
  String? _branchA;
  String? _compareA;
  String? _compareAUsername;
  List<Map<String, dynamic>> _employeesA = [];
  bool _loadingEmployeesA = false;

  // Side B
  String? _branchB;
  String? _compareB;
  String? _compareBUsername;
  List<Map<String, dynamic>> _employeesB = [];
  bool _loadingEmployeesB = false;

  // Settings
  _ReportType _reportType = _ReportType.kpiReport;
  String _selectedActivity = 'All Activities';
  _DateRangeOption _dateRangeOption = _DateRangeOption.today;
  DateTime _customFrom = DateTime.now();
  DateTime _customTo = DateTime.now();

  // Plan Period selector (year/period — used internally for Supabase queries)
  String _selectedPlanPeriod = '2026/2027';
  List<String> _availablePlanPeriods = ['2026/2027'];
  bool _loadingPlanPeriods = false;

  // Individual Month dropdown (July–June cycle) — replaces combined period display
  static const List<String> _kSelectableMonths = [
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
  ];
  String _selectedMonth = 'July';

  // Results
  bool _isLoading = false;
  bool _hasResult = false;
  _ComparisonResult? _result;
  String? _error;

  // Plan comparison results (separate from activity/KPI results)
  _PlanComparisonData? _planDataA;
  _PlanComparisonData? _planDataB;

  // Monthly breakdown expansion state for plan
  final Set<String> _expandedPlanMonths = {};
  final Set<String> _expandedPlanIndicators = {};

  // AGP multiplier (loaded from Supabase, same as Plan Dashboard)
  double _agpMultiplier = 1.40;

  // Export
  bool _isExporting = false;
  final GlobalKey _reportKey = GlobalKey();

  static const List<String> _activities = [
    'All Activities',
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

  static const Map<String, String> _activityFieldMap = {
    'Deposit': 'incremental_deposit',
    'Cash Collection': 'cash_collection',
    'A-Birr Recruitment': 'a_birr_pro_activation',
    'A-Birr Activation': 'a_birr_activation',
    'Card Recruitment': 'atm_card_activation',
    'Card Activation': 'card_activation',
    'Biller Recruitment': 'biller_recruitment',
    'Biller Activation': 'biller_activation',
    'Customer Base': 'customer_base',
  };

  @override
  void initState() {
    super.initState();
    _loadAuthorizedBranches();
    _loadAgpMultiplier();
    _loadAvailablePlanPeriods();
  }

  Future<void> _loadAgpMultiplier() async {
    try {
      final m = await SupabaseService.instance.getAgpMultiplier().timeout(
        const Duration(seconds: 8),
        onTimeout: () => 1.40,
      );
      if (mounted) setState(() => _agpMultiplier = m);
    } catch (_) {}
  }

  Future<void> _loadAvailablePlanPeriods() async {
    setState(() => _loadingPlanPeriods = true);
    try {
      final periods = await SupabaseService.instance.getAvailablePlanPeriods();
      if (mounted) {
        setState(() {
          _availablePlanPeriods = periods.isNotEmpty ? periods : ['2026/2027'];
          // Keep current selection if still valid, else pick first
          if (!_availablePlanPeriods.contains(_selectedPlanPeriod)) {
            _selectedPlanPeriod = _availablePlanPeriods.first;
          }
          _loadingPlanPeriods = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loadingPlanPeriods = false);
    }
  }

  // ── Date helpers ──────────────────────────────────────────────────────────
  DateTime get _fromDate {
    final now = DateTime.now();
    switch (_dateRangeOption) {
      case _DateRangeOption.today:
        return DateTime(now.year, now.month, now.day);
      case _DateRangeOption.yesterday:
        final y = now.subtract(const Duration(days: 1));
        return DateTime(y.year, y.month, y.day);
      case _DateRangeOption.thisWeek:
        final weekday = now.weekday;
        return DateTime(now.year, now.month, now.day - (weekday - 1));
      case _DateRangeOption.thisMonth:
        return DateTime(now.year, now.month, 1);
      case _DateRangeOption.thisQuarter:
        final q = ((now.month - 1) ~/ 3) * 3 + 1;
        return DateTime(now.year, q, 1);
      case _DateRangeOption.thisYear:
        return DateTime(now.year, 1, 1);
      case _DateRangeOption.custom:
        return _customFrom;
    }
  }

  DateTime get _toDate {
    final now = DateTime.now();
    switch (_dateRangeOption) {
      case _DateRangeOption.yesterday:
        final y = now.subtract(const Duration(days: 1));
        return DateTime(y.year, y.month, y.day);
      case _DateRangeOption.custom:
        return _customTo;
      default:
        return DateTime(now.year, now.month, now.day);
    }
  }

  String _fmtDateKey(DateTime dt) =>
      '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';

  String _fmtDisplayDate(DateTime dt) {
    const months = [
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
    return '${dt.day.toString().padLeft(2, '0')} ${months[dt.month - 1]} ${dt.year}';
  }

  String get _periodLabel =>
      '${_fmtDisplayDate(_fromDate)} — ${_fmtDisplayDate(_toDate)}';

  // ── Load authorized branches ──────────────────────────────────────────────
  Future<void> _loadAuthorizedBranches() async {
    try {
      final svc = SupabaseService.instance;
      final user = svc.currentUser;

      // hussienh (super_admin) gets all currently Active branches from Supabase
      // so both Branch A and Branch B dropdowns show the full active branch list.
      // All other users continue to use their existing authorized-branch scope.
      final List<String> branches;
      if (user != null && user.isSuperAdmin) {
        branches = await svc.getActiveBranchNames();
      } else {
        branches = await svc.getAuthorizedBranchesForCurrentUser();
      }

      if (mounted) {
        setState(() {
          _authorizedBranches = branches;
          _branchesLoaded = true;
        });
        _setDefaults(branches);
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _authorizedBranches = [];
          _branchesLoaded = true;
        });
      }
    }
  }

  void _setDefaults(List<String> branches) {
    if (branches.isEmpty) return;
    final bA = branches.first;
    final bB = branches.length >= 2 ? branches[1] : branches.first;
    setState(() {
      _branchA = bA;
      _compareA = null;
      _compareAUsername = null;
      _branchB = bB;
      _compareB = null;
      _compareBUsername = null;
    });
    _loadEmployeesForA(bA);
    _loadEmployeesForB(bB);
  }

  Future<void> _loadEmployeesForA(String branch) async {
    setState(() => _loadingEmployeesA = true);
    try {
      final emps = await SupabaseService.instance.getEmployeesForBranchByName(
        branch,
      );
      if (mounted) {
        setState(() {
          _employeesA = emps;
          _loadingEmployeesA = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loadingEmployeesA = false);
    }
  }

  Future<void> _loadEmployeesForB(String branch) async {
    setState(() => _loadingEmployeesB = true);
    try {
      final emps = await SupabaseService.instance.getEmployeesForBranchByName(
        branch,
      );
      if (mounted) {
        setState(() {
          _employeesB = emps;
          _loadingEmployeesB = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loadingEmployeesB = false);
    }
  }

  void _onBranchAChanged(String branch) {
    setState(() {
      _branchA = branch;
      _compareA = null;
      _compareAUsername = null;
      _employeesA = [];
      _hasResult = false;
      _result = null;
    });
    _loadEmployeesForA(branch);
  }

  void _onBranchBChanged(String branch) {
    setState(() {
      _branchB = branch;
      _compareB = null;
      _compareBUsername = null;
      _employeesB = [];
      _hasResult = false;
      _result = null;
    });
    _loadEmployeesForB(branch);
  }

  String get _comparisonTypeLabel {
    final aIsBranch = _compareA == null;
    final bIsBranch = _compareB == null;
    if (aIsBranch && bIsBranch) return 'Branch vs Branch';
    if (!aIsBranch && !bIsBranch) return 'Employee vs Employee';
    if (!aIsBranch && bIsBranch) return 'Employee vs Branch';
    return 'Branch vs Employee';
  }

  _ComparisonEntity get _entityA => _ComparisonEntity(
    branch: _branchA ?? '',
    employeeName: _compareA,
    employeeUsername: _compareAUsername,
  );

  _ComparisonEntity get _entityB => _ComparisonEntity(
    branch: _branchB ?? '',
    employeeName: _compareB,
    employeeUsername: _compareBUsername,
  );

  bool get _activityApplicable =>
      _reportType == _ReportType.performerRanking ||
      _reportType == _ReportType.employeeReport ||
      _reportType == _ReportType.allReports;

  bool get _isPlanReport => _reportType == _ReportType.planReport;

  // ── Run comparison ────────────────────────────────────────────────────────
  Future<void> _runComparison() async {
    if (_branchA == null || _branchB == null) return;
    setState(() {
      _isLoading = true;
      _error = null;
      _hasResult = false;
      _planDataA = null;
      _planDataB = null;
    });
    try {
      if (_isPlanReport) {
        // Plan comparison: use existing Plan Dashboard data
        final results = await Future.wait([
          _fetchPlanComparisonData(entity: _entityA, branchName: _branchA!),
          _fetchPlanComparisonData(entity: _entityB, branchName: _branchB!),
        ]);
        if (mounted) {
          setState(() {
            _planDataA = results[0];
            _planDataB = results[1];
            _hasResult = true;
            _isLoading = false;
          });
        }
      } else {
        final fromKey = _fmtDateKey(_fromDate);
        final toKey = _fmtDateKey(_toDate);

        // For allReports: also fetch plan data in parallel
        final futures = <Future>[
          _fetchEntityData(
            entity: _entityA,
            branchName: _branchA!,
            fromKey: fromKey,
            toKey: toKey,
          ),
          _fetchEntityData(
            entity: _entityB,
            branchName: _branchB!,
            fromKey: fromKey,
            toKey: toKey,
          ),
        ];

        if (_reportType == _ReportType.allReports) {
          futures.add(
            _fetchPlanComparisonData(entity: _entityA, branchName: _branchA!),
          );
          futures.add(
            _fetchPlanComparisonData(entity: _entityB, branchName: _branchB!),
          );
        }

        final results = await Future.wait(futures);
        final dataA = results[0] as Map<String, dynamic>;
        final dataB = results[1] as Map<String, dynamic>;

        if (mounted) {
          setState(() {
            _result = _ComparisonResult(
              dataA: dataA,
              dataB: dataB,
              noDataA: dataA.isEmpty || dataA['no_data'] == true,
              noDataB: dataB.isEmpty || dataB['no_data'] == true,
            );
            if (_reportType == _ReportType.allReports && results.length >= 4) {
              _planDataA = results[2] as _PlanComparisonData;
              _planDataB = results[3] as _PlanComparisonData;
            }
            _hasResult = true;
            _isLoading = false;
          });
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = 'Failed to load comparison: $e';
          _isLoading = false;
        });
      }
    }
  }

  // ── Plan Data Fetching ────────────────────────────────────────────────────
  // _selectedPlanPeriod is the user-selected plan period (loaded from Supabase)

  static const List<String> _kPlanMonths = [
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
  ];

  static const Map<String, String> _kMonthlyCol = {
    'July': 'monthly_july',
    'August': 'monthly_august',
    'September': 'monthly_september',
    'October': 'monthly_october',
    'November': 'monthly_november',
    'December': 'monthly_december',
    'January': 'monthly_january',
    'February': 'monthly_february',
    'March': 'monthly_march',
    'April': 'monthly_april',
    'May': 'monthly_may',
    'June': 'monthly_june',
  };

  Future<_PlanComparisonData> _fetchPlanComparisonData({
    required _ComparisonEntity entity,
    required String branchName,
  }) async {
    if (branchName.isEmpty) {
      return const _PlanComparisonData(noData: true);
    }

    try {
      if (entity.isBranch) {
        // Branch comparison: use getBranchTotalPlan (same as Plan Dashboard)
        final rows = await SupabaseService.instance.getBranchTotalPlan(
          branchName: branchName,
          planPeriod: _selectedPlanPeriod,
        );
        if (rows.isEmpty) return const _PlanComparisonData(noData: true);
        return _buildPlanDataFromBranchRows(rows, branchName);
      } else {
        // Employee comparison: use getEmployeeIndividualPlan for the selected month
        // (same as Plan Dashboard Individual Plan tab — authoritative source that
        // respects branch isolation, CSO rules, and existing cascading).
        final username = entity.employeeUsername ?? '';
        if (username.isEmpty) return const _PlanComparisonData(noData: true);

        // Fetch the selected month's data — same data source as Plan Dashboard
        final monthFutures = _kPlanMonths.map(
          (month) => SupabaseService.instance
              .getEmployeeIndividualPlan(
                employeeUsername: username,
                planPeriod: _selectedPlanPeriod,
                month: month,
              )
              .then((r) => MapEntry(month, r)),
        );
        final monthResults = await Future.wait(monthFutures);

        // Use the user-selected month as the base (not always July)
        final selectedEntry = monthResults.firstWhere(
          (e) => e.key == _selectedMonth,
          orElse: () => monthResults.firstWhere(
            (e) => e.key == 'July',
            orElse: () => monthResults.first,
          ),
        );
        final baseRows = List<Map<String, dynamic>>.from(
          selectedEntry.value['rows'] as List? ?? [],
        );
        if (baseRows.isEmpty) return const _PlanComparisonData(noData: true);

        // Build a map: indicatorKey → { month → individual_target }
        final monthlyByIndicator = <String, Map<String, double>>{};
        for (final entry in monthResults) {
          final month = entry.key;
          final rows = List<Map<String, dynamic>>.from(
            entry.value['rows'] as List? ?? [],
          );
          for (final row in rows) {
            final key =
                row['indicator_key'] as String? ??
                (row['indicator_name'] as String? ?? '')
                    .toLowerCase()
                    .replaceAll(' ', '_');
            final indTarget =
                (row['individual_target'] as num?)?.toDouble() ?? 0.0;
            monthlyByIndicator.putIfAbsent(key, () => {})[month] = indTarget;
          }
        }

        return _buildPlanDataFromEmployeeRows(
          baseRows,
          username,
          monthlyByIndicator,
        );
      }
    } catch (e) {
      debugPrint('_fetchPlanComparisonData error: $e');
      return const _PlanComparisonData(noData: true);
    }
  }

  _PlanComparisonData _buildPlanDataFromBranchRows(
    List<Map<String, dynamic>> rows,
    String branchName,
  ) {
    final indicators = <_PlanIndicatorRow>[];
    double depositPlan = 0; // Track Deposit indicator plan value for Total Plan
    double depositAgp = 0;

    for (final row in rows) {
      final name = row['indicator_name'] as String? ?? '';
      final category = (row['indicator_category'] as String? ?? '')
          .toLowerCase();
      final key = row['cascade_indicator_key'] as String? ?? '';
      final isPercentage = row['is_percentage'] == true;
      final order = (row['indicator_order'] as num?)?.toInt() ?? 0;

      // For deposit category: include the main deposit indicator (Total Deposit
      // or any deposit-category row), skip sub-indicators that are NOT the
      // primary deposit total.
      if (category == 'deposit') {
        final nameLower = name.toLowerCase().trim();
        final isTotal =
            nameLower == 'total deposit' ||
            nameLower == 'total deposits' ||
            nameLower == 'total deposit amount' ||
            nameLower == 'total deposit balance' ||
            nameLower == 'total deposit target' ||
            nameLower == 'deposit';
        if (!isTotal) continue;
      }

      final isFinancial =
          !isPercentage &&
          (category == 'deposit' ||
              category == 'loan' ||
              name.toLowerCase().contains('deposit') ||
              name.toLowerCase().contains('loan'));

      // Build monthly values map
      final monthlyValues = <String, double>{};
      for (final month in _kPlanMonths) {
        final col = _kMonthlyCol[month] ?? '';
        if (col.isNotEmpty) {
          final raw = (row[col] as num?)?.toDouble() ?? 0.0;
          // Financial values stored in thousands — multiply by 1000 for display
          monthlyValues[month] = isFinancial ? raw * 1000.0 : raw;
        }
      }

      // Total plan: use selected month's value for the comparison
      final selectedMonthCol = _kMonthlyCol[_selectedMonth] ?? 'monthly_july';
      final selectedMonthRaw =
          (row[selectedMonthCol] as num?)?.toDouble() ?? 0.0;
      double planTotal = isFinancial
          ? selectedMonthRaw * 1000.0
          : selectedMonthRaw;

      // Fallback to sum of all months if selected month is zero
      if (planTotal == 0) {
        final branchTarget = (row['branch_target'] as num?)?.toDouble();
        if (branchTarget != null && branchTarget > 0) {
          planTotal = isFinancial ? branchTarget * 1000.0 : branchTarget;
        } else {
          planTotal = monthlyValues.values.fold(0.0, (a, b) => a + b);
        }
      }

      // AGP: plan × multiplier (only for financial/deposit indicators)
      final agp = isFinancial && category == 'deposit'
          ? planTotal * _agpMultiplier
          : planTotal;

      // Track Deposit indicator for Total Plan calculation
      if (category == 'deposit' || name.toLowerCase().contains('deposit')) {
        depositPlan = planTotal;
        depositAgp = agp;
      }

      if (name.isNotEmpty) {
        indicators.add(
          _PlanIndicatorRow(
            name: name,
            category: category,
            indicatorKey: key.isNotEmpty
                ? key
                : name.toLowerCase().replaceAll(' ', '_'),
            isPercentage: isPercentage,
            isFinancial: isFinancial,
            order: order,
            monthlyValues: monthlyValues,
            totalPlan: planTotal,
            agpValue: agp,
            cascadePct: 0.0,
          ),
        );
      }
    }

    indicators.sort((a, b) => a.order.compareTo(b.order));

    // Total Plan = Deposit Amount (from the existing Deposit indicator)
    // If no deposit indicator found, fall back to sum of non-percentage indicators
    final totalPlan = depositPlan > 0
        ? depositPlan
        : indicators
              .where((i) => !i.isPercentage)
              .fold(0.0, (a, b) => a + b.totalPlan);
    final totalAgp = depositAgp > 0
        ? depositAgp
        : indicators
              .where((i) => !i.isPercentage)
              .fold(0.0, (a, b) => a + b.agpValue);

    return _PlanComparisonData(
      indicators: indicators,
      totalPlan: totalPlan,
      totalAgp: totalAgp,
      noData: indicators.isEmpty,
      planPeriod: _selectedPlanPeriod,
    );
  }

  _PlanComparisonData _buildPlanDataFromEmployeeRows(
    List<Map<String, dynamic>> rows,
    String username,
    Map<String, Map<String, double>> monthlyByIndicator,
  ) {
    final indicators = <_PlanIndicatorRow>[];
    double depositPlan = 0; // Track Deposit indicator plan value for Total Plan
    double depositAgp = 0;

    for (final row in rows) {
      final name = row['indicator_name'] as String? ?? '';
      final category = (row['indicator_category'] as String? ?? '')
          .toLowerCase();
      final key =
          row['indicator_key'] as String? ??
          row['cascade_indicator_key'] as String? ??
          name.toLowerCase().replaceAll(' ', '_');
      final isPercentage = row['is_percentage'] == true;
      final order = (row['indicator_order'] as num?)?.toInt() ?? 0;

      final isFinancial =
          !isPercentage &&
          (category == 'deposit' ||
              category == 'loan' ||
              name.toLowerCase().contains('deposit') ||
              name.toLowerCase().contains('loan'));

      // Use the pre-fetched per-month individual_target values
      final rawMonthly = monthlyByIndicator[key] ?? {};
      final monthlyValues = <String, double>{};
      for (final month in _kPlanMonths) {
        final raw = rawMonthly[month] ?? 0.0;
        monthlyValues[month] = isFinancial ? raw * 1000.0 : raw;
      }

      // Total plan = selected month's individual target
      double planTotal = monthlyValues[_selectedMonth] ?? 0.0;
      if (planTotal == 0) {
        planTotal = monthlyValues.values.fold(0.0, (a, b) => a + b);
      }

      final cascadePct = (row['cascade_percentage'] as num?)?.toDouble() ?? 0.0;
      final agp = isFinancial && category == 'deposit'
          ? planTotal * _agpMultiplier
          : planTotal;

      // Track Deposit indicator for Total Plan calculation
      if (category == 'deposit' || name.toLowerCase().contains('deposit')) {
        depositPlan = planTotal;
        depositAgp = agp;
      }

      if (name.isNotEmpty) {
        indicators.add(
          _PlanIndicatorRow(
            name: name,
            category: category,
            indicatorKey: key,
            isPercentage: isPercentage,
            isFinancial: isFinancial,
            order: order,
            monthlyValues: monthlyValues,
            totalPlan: planTotal,
            agpValue: agp,
            cascadePct: cascadePct,
          ),
        );
      }
    }

    indicators.sort((a, b) => a.order.compareTo(b.order));

    // Total Plan = Deposit Amount (from the existing Deposit indicator)
    final totalPlan = depositPlan > 0
        ? depositPlan
        : indicators
              .where((i) => !i.isPercentage)
              .fold(0.0, (a, b) => a + b.totalPlan);
    final totalAgp = depositAgp > 0
        ? depositAgp
        : indicators
              .where((i) => !i.isPercentage)
              .fold(0.0, (a, b) => a + b.agpValue);

    return _PlanComparisonData(
      indicators: indicators,
      totalPlan: totalPlan,
      totalAgp: totalAgp,
      noData: indicators.isEmpty,
      planPeriod: _selectedPlanPeriod,
    );
  }

  String _fmtPlanValue(double v, {bool isPercentage = false}) {
    if (v == 0) return '0';
    if (isPercentage) return '${v.toStringAsFixed(2)}%';
    final isNeg = v < 0;
    final abs = v.abs();
    final intPart = abs.truncate();
    final intStr = intPart.toString();
    final buffer = StringBuffer();
    int count = 0;
    for (int i = intStr.length - 1; i >= 0; i--) {
      if (count > 0 && count % 3 == 0) buffer.write(',');
      buffer.write(intStr[i]);
      count++;
    }
    final formatted = buffer.toString().split('').reversed.join();
    return isNeg ? '-$formatted' : formatted;
  }

  String _fmtPlanDiff(double diff, {bool isPercentage = false}) {
    if (diff == 0) return '—';
    final sign = diff > 0 ? '+' : '';
    if (isPercentage) return '$sign${diff.toStringAsFixed(2)}%';
    return '$sign${_fmtPlanValue(diff)}';
  }

  // ── Fetch entity data (non-plan) ──────────────────────────────────────────
  /// Fetch data for one comparison entity.
  /// [branchName] is the explicitly selected branch for this side — it is
  /// passed directly to branch-scoped service methods so that no global
  /// state mutation is required and no cross-branch data leakage can occur.
  Future<Map<String, dynamic>> _fetchEntityData({
    required _ComparisonEntity entity,
    required String branchName,
    required String fromKey,
    required String toKey,
  }) async {
    if (branchName.isEmpty) return {'no_data': true};

    switch (_reportType) {
      case _ReportType.kpiReport:
      case _ReportType.teamReport:
      case _ReportType.taskAssignment:
      case _ReportType.reportDetails:
        return await _fetchKpiData(entity, branchName, fromKey, toKey);
      case _ReportType.employeeReport:
        return await _fetchEmployeeReportData(
          entity,
          branchName,
          fromKey,
          toKey,
        );
      case _ReportType.performerRanking:
        return await _fetchPerformerData(entity, branchName, fromKey, toKey);
      case _ReportType.allReports:
        return await _fetchAllReportsData(entity, branchName, fromKey, toKey);
      case _ReportType.planReport:
        return await _fetchKpiData(entity, branchName, fromKey, toKey);
    }
  }

  Future<Map<String, dynamic>> _fetchKpiData(
    _ComparisonEntity entity,
    String branchName,
    String fromKey,
    String toKey,
  ) async {
    if (entity.isBranch) {
      // Branch comparison: use branch-scoped KPI method
      return await SupabaseService.instance
          .getCumulativeKpiForBranchAndDateRange(
            branchName: branchName,
            fromDate: fromKey,
            toDate: toKey,
          );
    } else {
      final username = entity.employeeUsername ?? '';
      if (username.isEmpty) return {'no_data': true};
      // Employee comparison: employee must belong to the selected branch
      return await SupabaseService.instance.getEmployeeKpiForDateRange(
        username: username,
        fromDate: fromKey,
        toDate: toKey,
      );
    }
  }

  Future<Map<String, dynamic>> _fetchEmployeeReportData(
    _ComparisonEntity entity,
    String branchName,
    String fromKey,
    String toKey,
  ) async {
    if (entity.isBranch) {
      // Branch comparison: use branch-scoped activity report method
      final rows = await SupabaseService.instance
          .getEmployeeActivityReportForBranchScoped(
            branchName: branchName,
            fromDate: fromKey,
            toDate: toKey,
          );
      if (rows.isEmpty) return {'no_data': true};
      return _aggregateActivityRows(rows);
    } else {
      final username = entity.employeeUsername ?? '';
      if (username.isEmpty) return {'no_data': true};
      // Employee comparison: employee must belong to the selected branch
      final rows = await SupabaseService.instance.getEmployeeActivityReport(
        employeeUsername: username,
        fromDate: fromKey,
        toDate: toKey,
      );
      if (rows.isEmpty) return {'no_data': true};
      return _aggregateActivityRows(rows);
    }
  }

  Future<Map<String, dynamic>> _fetchPerformerData(
    _ComparisonEntity entity,
    String branchName,
    String fromKey,
    String toKey,
  ) async {
    final from = DateTime.parse(fromKey);
    final to = DateTime.parse(toKey);

    if (entity.isBranch) {
      // Branch comparison: use branch-scoped performer ranking methods
      List<Map<String, dynamic>> results;
      if (_selectedActivity == 'All Activities') {
        results = await SupabaseService.instance
            .getPerformerRankingAllActivitiesForBranch(
              branchName: branchName,
              dateFrom: from,
              dateTo: to,
              performanceType: 'Ranking List',
            );
      } else {
        results = await SupabaseService.instance.getPerformerRankingForBranch(
          branchName: branchName,
          activity: _selectedActivity,
          fieldKey:
              _activityFieldMap[_selectedActivity] ?? 'incremental_deposit',
          dateFrom: from,
          dateTo: to,
          performanceType: 'Ranking List',
        );
      }
      if (results.isEmpty) return {'no_data': true};
      return _aggregatePerformerRows(results);
    } else {
      final username = entity.employeeUsername ?? '';
      if (username.isEmpty) return {'no_data': true};
      // Employee comparison: fetch branch-scoped results then filter to this employee
      List<Map<String, dynamic>> results;
      if (_selectedActivity == 'All Activities') {
        results = await SupabaseService.instance
            .getPerformerRankingAllActivitiesForBranch(
              branchName: branchName,
              dateFrom: from,
              dateTo: to,
              performanceType: 'Ranking List',
            );
      } else {
        results = await SupabaseService.instance.getPerformerRankingForBranch(
          branchName: branchName,
          activity: _selectedActivity,
          fieldKey:
              _activityFieldMap[_selectedActivity] ?? 'incremental_deposit',
          dateFrom: from,
          dateTo: to,
          performanceType: 'Ranking List',
        );
      }
      // Filter to the specific employee — they must belong to this branch
      final emp = results
          .where(
            (r) =>
                (r['username']?.toString() ?? '').toUpperCase() ==
                username.toUpperCase(),
          )
          .toList();
      if (emp.isEmpty) return {'no_data': true};
      return Map<String, dynamic>.from(emp.first);
    }
  }

  Future<Map<String, dynamic>> _fetchAllReportsData(
    _ComparisonEntity entity,
    String branchName,
    String fromKey,
    String toKey,
  ) async {
    final kpi = await _fetchKpiData(entity, branchName, fromKey, toKey);
    final performer = await _fetchPerformerData(
      entity,
      branchName,
      fromKey,
      toKey,
    );
    return {
      ...kpi,
      'score': performer['score'] ?? performer['total_score'],
      'rank': performer['rank'],
      'no_data': kpi['no_data'] == true && performer['no_data'] == true,
    };
  }

  Map<String, dynamic> _aggregateActivityRows(List<Map<String, dynamic>> rows) {
    double deposit = 0, cashCollection = 0, aBirrRec = 0, aBirrAct = 0;
    double cardRec = 0, cardAct = 0, billerRec = 0, billerAct = 0;
    double customerBase = 0;
    for (final r in rows) {
      deposit += _toDouble(r['incremental_deposit']);
      cashCollection += _toDouble(r['cash_collection']);
      aBirrRec += _toDouble(r['a_birr_pro_activation']);
      aBirrAct += _toDouble(r['a_birr_activation']);
      cardRec += _toDouble(r['atm_card_activation']);
      cardAct += _toDouble(r['card_activation']);
      billerRec += _toDouble(r['biller_recruitment']);
      billerAct += _toDouble(r['biller_activation']);
      customerBase += _toDouble(r['customer_base']);
    }
    return {
      'incremental_deposit': deposit,
      'cash_collection': cashCollection,
      'a_birr_pro_activation': aBirrRec,
      'a_birr_activation': aBirrAct,
      'atm_card_activation': cardRec,
      'card_activation': cardAct,
      'biller_recruitment': billerRec,
      'biller_activation': billerAct,
      'customer_base': customerBase,
    };
  }

  Map<String, dynamic> _aggregatePerformerRows(
    List<Map<String, dynamic>> rows,
  ) {
    double totalScore = 0, totalAchievement = 0;
    int count = 0;
    for (final r in rows) {
      totalScore += _toDouble(r['score'] ?? r['total_score']);
      totalAchievement += _toDouble(r['total'] ?? r['achievement']);
      count++;
    }
    return {
      'score': count > 0 ? totalScore / count : 0,
      'total': totalAchievement,
      'employee_count': count,
    };
  }

  double _toDouble(dynamic v) {
    if (v == null) return 0;
    if (v is double) return v;
    if (v is int) return v.toDouble();
    return double.tryParse(v.toString()) ?? 0;
  }

  String _fmt(double v) {
    if (v == 0) return '0';
    final isNeg = v < 0;
    final abs = v.abs();
    final intPart = abs.truncate();
    final intStr = intPart.toString();
    final buffer = StringBuffer();
    int count = 0;
    for (int i = intStr.length - 1; i >= 0; i--) {
      if (count > 0 && count % 3 == 0) buffer.write(',');
      buffer.write(intStr[i]);
      count++;
    }
    final formatted = buffer.toString().split('').reversed.join();
    return isNeg ? '-$formatted' : formatted;
  }

  String _fmtDiff(double diff) {
    if (diff == 0) return '—';
    final sign = diff > 0 ? '+' : '';
    return '$sign${_fmt(diff)}';
  }

  // ── Export ────────────────────────────────────────────────────────────────
  Future<void> _doExport(String type) async {
    if (_isExporting) return;
    setState(() => _isExporting = true);
    try {
      if (type == 'excel') {
        await _exportToExcel();
      } else {
        final bytes = await _captureReport();
        if (bytes == null) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Failed to capture report')),
            );
          }
          return;
        }
        final branchLabel = (_branchA ?? 'A')
            .replaceAll(' ', '_')
            .replaceAll(RegExp(r'[^a-zA-Z0-9_]'), '');
        final dateLabel = _fmtDateKey(_fromDate).replaceAll('-', '');

        if (type == 'pdf') {
          await saveOrShareFile(
            bytes: bytes,
            fileName: 'Comparison_${branchLabel}_$dateLabel.pdf',
            mimeType: 'application/pdf',
            shareText: 'Comparison Report',
          );
        } else {
          await saveOrShareFile(
            bytes: bytes,
            fileName: 'Comparison_${branchLabel}_$dateLabel.png',
            mimeType: 'image/png',
            shareText: 'Comparison Report',
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Export failed: $e')));
      }
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  Future<Uint8List?> _captureReport() async {
    try {
      final boundary =
          _reportKey.currentContext?.findRenderObject()
              as RenderRepaintBoundary?;
      if (boundary == null) return null;
      final image = await boundary.toImage(pixelRatio: 3.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      return byteData?.buffer.asUint8List();
    } catch (_) {
      return null;
    }
  }

  Future<void> _exportToExcel() async {
    if (_isPlanReport) {
      // Plan Excel export
      final lines = <String>[];
      lines.add('Plan Comparison Report');
      lines.add('Report Type,Plan');
      lines.add('Month,$_selectedMonth');
      lines.add('Plan Period,$_selectedPlanPeriod');
      lines.add('Comparison Type,$_comparisonTypeLabel');
      lines.add('Comparison A,${_entityA.displayLabel}');
      lines.add('Comparison B,${_entityB.displayLabel}');
      lines.add('');
      lines.add(
        'S.N,Performance Indicator,${_entityA.displayLabel} Plan,${_entityA.displayLabel} AGP,Difference,${_entityB.displayLabel} Plan,${_entityB.displayLabel} AGP',
      );

      final allKeys = <String>{};
      final mapA = <String, _PlanIndicatorRow>{};
      final mapB = <String, _PlanIndicatorRow>{};
      if (_planDataA != null && !_planDataA!.noData) {
        for (final ind in _planDataA!.indicators) {
          allKeys.add(ind.indicatorKey);
          mapA[ind.indicatorKey] = ind;
        }
      }
      if (_planDataB != null && !_planDataB!.noData) {
        for (final ind in _planDataB!.indicators) {
          allKeys.add(ind.indicatorKey);
          mapB[ind.indicatorKey] = ind;
        }
      }
      final sortedKeys = allKeys.toList()
        ..sort((a, b) {
          final orderA = mapA[a]?.order ?? mapB[a]?.order ?? 999;
          final orderB = mapA[b]?.order ?? mapB[b]?.order ?? 999;
          return orderA.compareTo(orderB);
        });

      int sn = 1;
      for (final key in sortedKeys) {
        final indA = mapA[key];
        final indB = mapB[key];
        final name = indA?.name ?? indB?.name ?? key;
        final planA = indA?.totalPlan ?? 0;
        final agpA = indA?.agpValue ?? 0;
        final planB = indB?.totalPlan ?? 0;
        final agpB = indB?.agpValue ?? 0;
        final diff = planA - planB;
        lines.add('$sn,$name,$planA,$agpA,$diff,$planB,$agpB');
        sn++;
      }

      final csvContent = lines.join('\n');
      final bytes = Uint8List.fromList(csvContent.codeUnits);
      final branchLabel = (_branchA ?? 'A')
          .replaceAll(' ', '_')
          .replaceAll(RegExp(r'[^a-zA-Z0-9_]'), '');
      await saveOrShareFile(
        bytes: bytes,
        fileName: 'Plan_Comparison_$branchLabel.csv',
        mimeType: 'text/csv',
        shareText: 'Plan Comparison Report Excel',
      );
      return;
    }

    if (_result == null) return;
    final lines = <String>[];
    lines.add('Comparison Report');
    lines.add('Report Type,${_reportType.label}');
    lines.add('Period,$_periodLabel');
    lines.add('Comparison Type,$_comparisonTypeLabel');
    if (_activityApplicable) lines.add('Activity,$_selectedActivity');
    lines.add('Comparison A,${_entityA.displayLabel}');
    lines.add('Comparison B,${_entityB.displayLabel}');
    lines.add('');
    lines.add('Metric,Comparison A,Difference,Comparison B');

    for (final m in _getMetrics()) {
      final aVal = _toDouble(_result!.dataA[m['key']]);
      final bVal = _toDouble(_result!.dataB[m['key']]);
      final diff = aVal - bVal;
      lines.add(
        '${m['label']},'
        '${_result!.noDataA ? 'N/A' : _fmt(aVal)},'
        '${_result!.noDataA || _result!.noDataB ? '—' : _fmtDiff(diff)},'
        '${_result!.noDataB ? 'N/A' : _fmt(bVal)}',
      );
    }

    final csvContent = lines.join('\n');
    final bytes = Uint8List.fromList(csvContent.codeUnits);
    final branchLabel = (_branchA ?? 'A')
        .replaceAll(' ', '_')
        .replaceAll(RegExp(r'[^a-zA-Z0-9_]'), '');
    await saveOrShareFile(
      bytes: bytes,
      fileName: 'Comparison_${branchLabel}_${_fmtDateKey(_fromDate)}.csv',
      mimeType: 'text/csv',
      shareText: 'Comparison Report Excel',
    );
  }

  List<Map<String, String>> _getMetrics() {
    switch (_reportType) {
      case _ReportType.performerRanking:
        return [
          {'key': 'total', 'label': 'Achievement'},
          {'key': 'score', 'label': 'Score'},
          {'key': 'rank', 'label': 'Rank'},
        ];
      default:
        return [
          {'key': 'incremental_deposit', 'label': 'Deposit'},
          {'key': 'cash_collection', 'label': 'Cash Collection'},
          {'key': 'a_birr_pro_activation', 'label': 'A-Birr Recruitment'},
          {'key': 'a_birr_activation', 'label': 'A-Birr Activation'},
          {'key': 'atm_card_activation', 'label': 'Card Recruitment'},
          {'key': 'card_activation', 'label': 'Card Activation'},
          {'key': 'biller_recruitment', 'label': 'Biller Recruitment'},
          {'key': 'biller_activation', 'label': 'Biller Activation'},
          {'key': 'customer_base', 'label': 'Customer Base'},
        ];
    }
  }

  Future<void> _pickCustomDate(bool isFrom) async {
    final initial = isFrom ? _customFrom : _customTo;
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
          _customFrom = picked;
        } else {
          _customTo = picked;
        }
      });
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // BUILD
  // ─────────────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F6FB),
      appBar: AppBar(
        backgroundColor: AppTheme.primary,
        elevation: 0,
        title: Text(
          'Comparison',
          style: GoogleFonts.dmSans(
            color: Colors.white,
            fontWeight: FontWeight.w700,
            fontSize: 18,
          ),
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
          onPressed: () => Navigator.of(context).pop(),
        ),
        actions: [
          if (_hasResult && !_isLoading)
            PopupMenuButton<String>(
              icon: const Icon(Icons.download_rounded, color: Colors.white),
              tooltip: 'Export',
              color: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              onSelected: (v) => _doExport(v),
              itemBuilder: (_) => [
                _exportMenuItem(
                  Icons.screenshot_rounded,
                  '📸 Screenshot',
                  'screenshot',
                ),
                _exportMenuItem(Icons.image_rounded, '🖼 PNG', 'png'),
                _exportMenuItem(Icons.picture_as_pdf_rounded, '📄 PDF', 'pdf'),
                _exportMenuItem(Icons.table_chart_rounded, '📊 Excel', 'excel'),
              ],
            ),
        ],
      ),
      body: !_branchesLoaded
          ? const Center(
              child: CircularProgressIndicator(color: AppTheme.accent),
            )
          : _authorizedBranches.isEmpty
          ? _buildNoBranches()
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildSettingsCard(),
                  const SizedBox(height: 12),
                  _buildSidePanels(),
                  const SizedBox(height: 16),
                  _buildCompareButton(),
                  const SizedBox(height: 16),
                  if (_isLoading)
                    const Center(
                      child: Padding(
                        padding: EdgeInsets.all(32),
                        child: CircularProgressIndicator(
                          color: AppTheme.accent,
                        ),
                      ),
                    )
                  else if (_error != null)
                    _buildError()
                  else if (_hasResult && (_result != null || _isPlanReport))
                    RepaintBoundary(
                      key: _reportKey,
                      child: _buildResultSection(),
                    ),
                ],
              ),
            ),
    );
  }

  PopupMenuItem<String> _exportMenuItem(
    IconData icon,
    String label,
    String value,
  ) {
    return PopupMenuItem<String>(
      value: value,
      child: Row(
        children: [
          Icon(icon, color: AppTheme.primary, size: 18),
          const SizedBox(width: 10),
          Text(
            label,
            style: GoogleFonts.dmSans(
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNoBranches() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.account_balance_rounded,
              color: AppTheme.primary.withAlpha(120),
              size: 48,
            ),
            const SizedBox(height: 16),
            Text(
              'No authorized branches',
              style: GoogleFonts.dmSans(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: AppTheme.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Settings Card ─────────────────────────────────────────────────────────
  Widget _buildSettingsCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: AppTheme.primary.withAlpha(20),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: AppTheme.primary.withAlpha(20),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Icons.tune_rounded,
                  color: AppTheme.primary,
                  size: 18,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                'COMPARISON SETTINGS',
                style: GoogleFonts.dmSans(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.primary,
                  letterSpacing: 0.5,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          _buildDropdownRow(
            label: 'Compare By Report',
            icon: Icons.bar_chart_rounded,
            value: _reportType.label,
            onTap: _showReportTypePicker,
          ),
          const SizedBox(height: 10),
          if (_isPlanReport) ...[
            _buildDropdownRow(
              label: 'Month',
              icon: Icons.calendar_month_rounded,
              value: _selectedMonth,
              onTap: _showMonthPicker,
            ),
            const SizedBox(height: 10),
          ],
          _buildDropdownRow(
            label: 'Date Range',
            icon: Icons.calendar_today_rounded,
            value: _dateRangeOption.label,
            onTap: _showDateRangePicker,
          ),
          if (_dateRangeOption == _DateRangeOption.custom) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _buildDateButton(
                    label: 'From',
                    date: _customFrom,
                    onTap: () => _pickCustomDate(true),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _buildDateButton(
                    label: 'To',
                    date: _customTo,
                    onTap: () => _pickCustomDate(false),
                  ),
                ),
              ],
            ),
          ],
          if (_activityApplicable) ...[
            const SizedBox(height: 10),
            _buildDropdownRow(
              label: 'Activity',
              icon: Icons.category_rounded,
              value: _selectedActivity,
              onTap: _showActivityPicker,
            ),
          ],
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: AppTheme.accent.withAlpha(15),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AppTheme.accent.withAlpha(60)),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.date_range_rounded,
                  color: AppTheme.accent,
                  size: 16,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'COMPARISON PERIOD: $_periodLabel',
                    style: GoogleFonts.dmSans(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.accent,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDropdownRow({
    required String label,
    required IconData icon,
    required String value,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: const Color(0xFFF4F6FB),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: AppTheme.primary.withAlpha(40)),
        ),
        child: Row(
          children: [
            Icon(icon, color: AppTheme.primary, size: 16),
            const SizedBox(width: 8),
            Text(
              '$label: ',
              style: GoogleFonts.dmSans(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppTheme.textSecondary,
              ),
            ),
            Expanded(
              child: Text(
                value,
                style: GoogleFonts.dmSans(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.primary,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const Icon(
              Icons.keyboard_arrow_down_rounded,
              color: AppTheme.primary,
              size: 18,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDateButton({
    required String label,
    required DateTime date,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: const Color(0xFFF4F6FB),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: AppTheme.primary.withAlpha(40)),
        ),
        child: Row(
          children: [
            Text(
              '$label: ',
              style: GoogleFonts.dmSans(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: AppTheme.textSecondary,
              ),
            ),
            Expanded(
              child: Text(
                _fmtDisplayDate(date),
                style: GoogleFonts.dmSans(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.primary,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Side Panels ───────────────────────────────────────────────────────────
  Widget _buildSidePanels() {
    final isWide = MediaQuery.of(context).size.width >= 600;
    if (isWide) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: _buildSidePanel(isA: true)),
          const SizedBox(width: 12),
          Expanded(child: _buildSidePanel(isA: false)),
        ],
      );
    }
    return Column(
      children: [
        _buildSidePanel(isA: true),
        const SizedBox(height: 12),
        _buildSidePanel(isA: false),
      ],
    );
  }

  Widget _buildSidePanel({required bool isA}) {
    final label = isA ? 'COMPARISON A' : 'COMPARISON B';
    final color = isA ? AppTheme.primary : AppTheme.accent;
    final branch = isA ? _branchA : _branchB;
    final compare = isA ? _compareA : _compareB;
    final employees = isA ? _employeesA : _employeesB;
    final loading = isA ? _loadingEmployeesA : _loadingEmployeesB;

    final compareOptions = <Map<String, dynamic>>[
      {'label': '${branch ?? ''} Branch', 'value': null, 'username': null},
      ...employees.map(
        (e) => {
          'label':
              e['full_name']?.toString() ?? e['username']?.toString() ?? '',
          'value':
              e['full_name']?.toString() ?? e['username']?.toString() ?? '',
          'username': e['username']?.toString() ?? '',
        },
      ),
    ];

    final compareLabel = compare ?? '${branch ?? ''} Branch';

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withAlpha(80), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: color.withAlpha(20),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  isA ? Icons.looks_one_rounded : Icons.looks_two_rounded,
                  color: Colors.white,
                  size: 16,
                ),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: GoogleFonts.dmSans(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 12,
                    letterSpacing: 0.5,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Text(
            isA ? 'Branch A' : 'Branch B',
            style: GoogleFonts.dmSans(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: AppTheme.textSecondary,
            ),
          ),
          const SizedBox(height: 4),
          GestureDetector(
            onTap: () => _showBranchPicker(isA: isA),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
              decoration: BoxDecoration(
                color: const Color(0xFFF4F6FB),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: color.withAlpha(60)),
              ),
              child: Row(
                children: [
                  Icon(Icons.account_balance_rounded, color: color, size: 15),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      branch ?? 'Select Branch',
                      style: GoogleFonts.dmSans(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: branch != null
                            ? AppTheme.textPrimary
                            : Colors.grey,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Icon(
                    Icons.keyboard_arrow_down_rounded,
                    color: color,
                    size: 16,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            isA ? 'Compare A' : 'Compare B',
            style: GoogleFonts.dmSans(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: AppTheme.textSecondary,
            ),
          ),
          const SizedBox(height: 4),
          GestureDetector(
            onTap: branch == null
                ? null
                : () => _showComparePicker(isA: isA, options: compareOptions),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
              decoration: BoxDecoration(
                color: const Color(0xFFF4F6FB),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: color.withAlpha(60)),
              ),
              child: Row(
                children: [
                  if (loading)
                    SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: color,
                      ),
                    )
                  else
                    Icon(
                      compare == null
                          ? Icons.account_balance_rounded
                          : Icons.person_rounded,
                      color: color,
                      size: 15,
                    ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      loading ? 'Loading...' : compareLabel,
                      style: GoogleFonts.dmSans(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textPrimary,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Icon(
                    Icons.keyboard_arrow_down_rounded,
                    color: color,
                    size: 16,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCompareButton() {
    final canCompare = _branchA != null && _branchB != null;
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton.icon(
        onPressed: canCompare && !_isLoading ? _runComparison : null,
        style: ElevatedButton.styleFrom(
          backgroundColor: AppTheme.accent,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          elevation: 2,
        ),
        icon: _isLoading
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
            : const Icon(Icons.compare_arrows_rounded, size: 20),
        label: Text(
          _isLoading ? 'Comparing...' : 'Compare',
          style: GoogleFonts.dmSans(fontWeight: FontWeight.w800, fontSize: 15),
        ),
      ),
    );
  }

  Widget _buildError() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.red.withAlpha(15),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.red.withAlpha(60)),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline_rounded, color: Colors.red, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              _error ?? 'An error occurred',
              style: GoogleFonts.dmSans(
                fontSize: 13,
                color: Colors.red.shade700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Result Section ────────────────────────────────────────────────────────
  Widget _buildResultSection() {
    if (_isPlanReport) {
      return Container(
        color: const Color(0xFFF4F6FB),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildResultHeader(),
            const SizedBox(height: 12),
            _buildPlanSummaryCards(),
            const SizedBox(height: 12),
            _buildPlanIndicatorTable(),
            const SizedBox(height: 12),
            _buildPlanMonthlyBreakdown(),
            const SizedBox(height: 12),
            _buildExportBar(),
          ],
        ),
      );
    }
    return Container(
      color: const Color(0xFFF4F6FB),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildResultHeader(),
          const SizedBox(height: 12),
          _buildSummaryCards(),
          const SizedBox(height: 12),
          _buildComparisonTable(),
          const SizedBox(height: 12),
          if (_reportType == _ReportType.allReports &&
              (_planDataA != null || _planDataB != null)) ...[
            _buildAllReportsPlanSection(),
            const SizedBox(height: 12),
          ],
          _buildExportBar(),
        ],
      ),
    );
  }

  Widget _buildResultHeader() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppTheme.primaryDark, AppTheme.primary],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'COMPARISON',
            style: GoogleFonts.dmSans(
              color: Colors.white.withAlpha(180),
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.0,
            ),
          ),
          const SizedBox(height: 4),
          _headerRow(Icons.bar_chart_rounded, 'Report: ${_reportType.label}'),
          const SizedBox(height: 3),
          if (_isPlanReport) ...[
            _headerRow(
              Icons.calendar_month_rounded,
              'Month: $_selectedMonth  ·  Period: $_selectedPlanPeriod',
            ),
            const SizedBox(height: 3),
          ],
          _headerRow(Icons.date_range_rounded, 'Period: $_periodLabel'),
          const SizedBox(height: 3),
          _headerRow(
            Icons.compare_arrows_rounded,
            'Type: $_comparisonTypeLabel',
          ),
          const SizedBox(height: 3),
          _headerRow(Icons.looks_one_rounded, 'A: ${_entityA.displayLabel}'),
          const SizedBox(height: 3),
          _headerRow(Icons.looks_two_rounded, 'B: ${_entityB.displayLabel}'),
          if (_activityApplicable) ...[
            const SizedBox(height: 3),
            _headerRow(Icons.category_rounded, 'Activity: $_selectedActivity'),
          ],
        ],
      ),
    );
  }

  Widget _headerRow(IconData icon, String text) {
    return Row(
      children: [
        Icon(icon, color: AppTheme.accent, size: 14),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            text,
            style: GoogleFonts.dmSans(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }

  Widget _buildSummaryCards() {
    final result = _result!;
    final metrics = _getMetrics();
    final firstKey = metrics.isNotEmpty
        ? metrics.first['key']!
        : 'incremental_deposit';

    final aVal = result.noDataA ? null : _toDouble(result.dataA[firstKey]);
    final bVal = result.noDataB ? null : _toDouble(result.dataB[firstKey]);
    final diff = (aVal != null && bVal != null) ? aVal - bVal : null;

    final isWide = MediaQuery.of(context).size.width >= 600;

    return isWide
        ? Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: _buildSummaryCard(isA: true, val: aVal)),
              const SizedBox(width: 8),
              Expanded(child: _buildSummaryCard(isA: false, val: bVal)),
              const SizedBox(width: 8),
              Expanded(child: _buildDiffCard(diff: diff)),
            ],
          )
        : Column(
            children: [
              Row(
                children: [
                  Expanded(child: _buildSummaryCard(isA: true, val: aVal)),
                  const SizedBox(width: 8),
                  Expanded(child: _buildSummaryCard(isA: false, val: bVal)),
                ],
              ),
              const SizedBox(height: 8),
              _buildDiffCard(diff: diff),
            ],
          );
  }

  Widget _buildSummaryCard({required bool isA, required double? val}) {
    final color = isA ? AppTheme.primary : AppTheme.accent;
    final entity = isA ? _entityA : _entityB;
    final noData = isA ? _result!.noDataA : _result!.noDataB;
    final label = isA ? 'A' : 'B';

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withAlpha(15),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withAlpha(60)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  label,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  entity.displayLabel,
                  style: GoogleFonts.dmSans(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                  overflow: TextOverflow.ellipsis,
                  maxLines: 2,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            noData ? 'No data' : (val != null ? _fmt(val) : 'N/A'),
            style: GoogleFonts.dmSans(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: noData ? Colors.grey : color,
            ),
          ),
          Text(
            entity.entityType,
            style: GoogleFonts.dmSans(
              fontSize: 10,
              color: AppTheme.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDiffCard({required double? diff}) {
    final isPositive = diff != null && diff > 0;
    final isNegative = diff != null && diff < 0;
    final color = isPositive
        ? Colors.green
        : isNegative
        ? Colors.red
        : Colors.grey;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withAlpha(15),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withAlpha(60)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.compare_arrows_rounded, color: color, size: 16),
              const SizedBox(width: 6),
              Text(
                'Difference',
                style: GoogleFonts.dmSans(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: color,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            diff == null ? 'N/A' : _fmtDiff(diff),
            style: GoogleFonts.dmSans(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
          Text(
            _comparisonTypeLabel,
            style: GoogleFonts.dmSans(
              fontSize: 10,
              color: AppTheme.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildComparisonTable() {
    final result = _result!;
    final metrics = _getMetrics();

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: AppTheme.primary.withAlpha(15),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: const BoxDecoration(
              color: AppTheme.primary,
              borderRadius: BorderRadius.vertical(top: Radius.circular(14)),
            ),
            child: Row(
              children: [
                Expanded(
                  flex: 3,
                  child: Text(
                    'Metric',
                    style: GoogleFonts.dmSans(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                  ),
                ),
                Expanded(
                  flex: 2,
                  child: Text(
                    'A',
                    style: GoogleFonts.dmSans(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
                Expanded(
                  flex: 2,
                  child: Text(
                    'Diff',
                    style: GoogleFonts.dmSans(
                      color: AppTheme.accent,
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
                Expanded(
                  flex: 2,
                  child: Text(
                    'B',
                    style: GoogleFonts.dmSans(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            color: AppTheme.primary.withAlpha(15),
            child: Row(
              children: [
                const Expanded(flex: 3, child: SizedBox()),
                Expanded(
                  flex: 2,
                  child: Text(
                    _entityA.displayLabel,
                    style: GoogleFonts.dmSans(
                      fontSize: 9,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.primary,
                    ),
                    textAlign: TextAlign.center,
                    overflow: TextOverflow.ellipsis,
                    maxLines: 2,
                  ),
                ),
                const Expanded(flex: 2, child: SizedBox()),
                Expanded(
                  flex: 2,
                  child: Text(
                    _entityB.displayLabel,
                    style: GoogleFonts.dmSans(
                      fontSize: 9,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.accent,
                    ),
                    textAlign: TextAlign.center,
                    overflow: TextOverflow.ellipsis,
                    maxLines: 2,
                  ),
                ),
              ],
            ),
          ),
          ...metrics.asMap().entries.map((entry) {
            final i = entry.key;
            final m = entry.value;
            final isEven = i % 2 == 0;
            final aVal = result.noDataA
                ? null
                : _toDouble(result.dataA[m['key']]);
            final bVal = result.noDataB
                ? null
                : _toDouble(result.dataB[m['key']]);
            final diff = (aVal != null && bVal != null) ? aVal - bVal : null;
            final diffColor = diff == null
                ? Colors.grey
                : diff > 0
                ? Colors.green
                : diff < 0
                ? Colors.red
                : Colors.grey;

            return Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              color: isEven ? Colors.white : const Color(0xFFF8F9FF),
              child: Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: Text(
                      m['label'] ?? '',
                      style: GoogleFonts.dmSans(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                  ),
                  Expanded(
                    flex: 2,
                    child: Text(
                      result.noDataA ? 'N/A' : _fmt(aVal ?? 0),
                      style: GoogleFonts.dmSans(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.primary,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                  Expanded(
                    flex: 2,
                    child: Text(
                      diff == null ? '—' : _fmtDiff(diff),
                      style: GoogleFonts.dmSans(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: diffColor,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                  Expanded(
                    flex: 2,
                    child: Text(
                      result.noDataB ? 'N/A' : _fmt(bVal ?? 0),
                      style: GoogleFonts.dmSans(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.accent,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ],
              ),
            );
          }),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: AppTheme.primary.withAlpha(10),
              borderRadius: const BorderRadius.vertical(
                bottom: Radius.circular(14),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.info_outline_rounded,
                  color: AppTheme.textSecondary,
                  size: 12,
                ),
                const SizedBox(width: 4),
                Text(
                  'Diff = A − B  ·  Period: $_periodLabel',
                  style: GoogleFonts.dmSans(
                    fontSize: 10,
                    color: AppTheme.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildExportBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.primary.withAlpha(30)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          _exportBarBtn(Icons.screenshot_rounded, 'Screenshot', 'screenshot'),
          _vDivider(),
          _exportBarBtn(Icons.image_rounded, 'PNG', 'png'),
          _vDivider(),
          _exportBarBtn(Icons.picture_as_pdf_rounded, 'PDF', 'pdf'),
          _vDivider(),
          _exportBarBtn(Icons.table_chart_rounded, 'Excel', 'excel'),
        ],
      ),
    );
  }

  // ── Plan Summary Cards ────────────────────────────────────────────────────
  Widget _buildPlanSummaryCards() {
    final planA = _planDataA;
    final planB = _planDataB;
    final isWide = MediaQuery.of(context).size.width >= 600;

    Widget cardA = _buildPlanSummaryCard(
      isA: true,
      planData: planA,
      entity: _entityA,
    );
    Widget cardB = _buildPlanSummaryCard(
      isA: false,
      planData: planB,
      entity: _entityB,
    );

    double? diffPlan;
    double? diffAgp;
    String? higherPlan;
    if (planA != null && planB != null && !planA.noData && !planB.noData) {
      diffPlan = planA.totalPlan - planB.totalPlan;
      diffAgp = planA.totalAgp - planB.totalAgp;
      if (diffPlan > 0) higherPlan = _entityA.displayLabel;
      if (diffPlan < 0) higherPlan = _entityB.displayLabel;
      if (diffPlan == 0) higherPlan = 'Equal';
    }

    Widget diffCard = _buildPlanDiffCard(
      diffPlan: diffPlan,
      diffAgp: diffAgp,
      higherPlan: higherPlan,
      indicatorsA: planA?.indicators.length ?? 0,
      indicatorsB: planB?.indicators.length ?? 0,
    );

    if (isWide) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: cardA),
          const SizedBox(width: 8),
          Expanded(child: cardB),
          const SizedBox(width: 8),
          Expanded(child: diffCard),
        ],
      );
    }
    return Column(
      children: [
        Row(
          children: [
            Expanded(child: cardA),
            const SizedBox(width: 8),
            Expanded(child: cardB),
          ],
        ),
        const SizedBox(height: 8),
        diffCard,
      ],
    );
  }

  Widget _buildPlanSummaryCard({
    required bool isA,
    required _PlanComparisonData? planData,
    required _ComparisonEntity entity,
  }) {
    final color = isA ? AppTheme.primary : AppTheme.accent;
    final label = isA ? 'A' : 'B';
    final noData = planData == null || planData.noData;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withAlpha(15),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withAlpha(60)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  label,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  entity.displayLabel,
                  style: GoogleFonts.dmSans(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                  overflow: TextOverflow.ellipsis,
                  maxLines: 2,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (noData) ...[
            Text(
              'No Plan data found for the selected branch/employee for the selected Plan period.',
              style: GoogleFonts.dmSans(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: Colors.grey.shade600,
              ),
            ),
          ] else ...[
            _planSummaryRow(
              'Total Plan (Deposit)',
              _fmtPlanValue(planData.totalPlan),
              color,
            ),
            const SizedBox(height: 3),
            _planSummaryRow(
              'Total AGP',
              _fmtPlanValue(planData.totalAgp),
              color,
            ),
            const SizedBox(height: 3),
            _planSummaryRow(
              'Indicators',
              '${planData.indicators.length}',
              color,
            ),
            const SizedBox(height: 3),
            _planSummaryRow('Month', _selectedMonth, color),
            const SizedBox(height: 3),
            _planSummaryRow('Period', planData.planPeriod, color),
          ],
          const SizedBox(height: 4),
          Text(
            entity.entityType,
            style: GoogleFonts.dmSans(
              fontSize: 10,
              color: AppTheme.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _planSummaryRow(String label, String value, Color color) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: GoogleFonts.dmSans(
            fontSize: 10,
            color: AppTheme.textSecondary,
          ),
        ),
        Flexible(
          child: Text(
            value,
            style: GoogleFonts.dmSans(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: color,
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }

  Widget _buildPlanDiffCard({
    required double? diffPlan,
    required double? diffAgp,
    required String? higherPlan,
    required int indicatorsA,
    required int indicatorsB,
  }) {
    final isPositive = diffPlan != null && diffPlan > 0;
    final isNegative = diffPlan != null && diffPlan < 0;
    final color = isPositive
        ? Colors.green
        : isNegative
        ? Colors.red
        : Colors.grey;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withAlpha(15),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withAlpha(60)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.compare_arrows_rounded, color: color, size: 16),
              const SizedBox(width: 6),
              Text(
                'Plan Difference',
                style: GoogleFonts.dmSans(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: color,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            diffPlan == null ? 'N/A' : _fmtPlanDiff(diffPlan),
            style: GoogleFonts.dmSans(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
          if (diffAgp != null) ...[
            const SizedBox(height: 3),
            Text(
              'AGP Diff: ${_fmtPlanDiff(diffAgp)}',
              style: GoogleFonts.dmSans(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ],
          if (higherPlan != null) ...[
            const SizedBox(height: 3),
            Text(
              'Higher: $higherPlan',
              style: GoogleFonts.dmSans(
                fontSize: 10,
                color: AppTheme.textSecondary,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ],
          const SizedBox(height: 3),
          Text(
            'Indicators: $indicatorsA vs $indicatorsB',
            style: GoogleFonts.dmSans(
              fontSize: 10,
              color: AppTheme.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  // ── Plan Indicator Table ──────────────────────────────────────────────────
  Widget _buildPlanIndicatorTable() {
    final planA = _planDataA;
    final planB = _planDataB;

    // Build unified indicator list from both sides
    final allKeys = <String>{};
    final mapA = <String, _PlanIndicatorRow>{};
    final mapB = <String, _PlanIndicatorRow>{};

    if (planA != null && !planA.noData) {
      for (final ind in planA.indicators) {
        allKeys.add(ind.indicatorKey);
        mapA[ind.indicatorKey] = ind;
      }
    }
    if (planB != null && !planB.noData) {
      for (final ind in planB.indicators) {
        allKeys.add(ind.indicatorKey);
        mapB[ind.indicatorKey] = ind;
      }
    }

    // Sort by order from A, then B
    final sortedKeys = allKeys.toList()
      ..sort((a, b) {
        final orderA = mapA[a]?.order ?? mapB[a]?.order ?? 999;
        final orderB = mapA[b]?.order ?? mapB[b]?.order ?? 999;
        return orderA.compareTo(orderB);
      });

    if (sortedKeys.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Center(
          child: Text(
            'No plan indicators available for the selected branches.',
            style: GoogleFonts.dmSans(
              fontSize: 13,
              color: AppTheme.textSecondary,
            ),
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: AppTheme.primary.withAlpha(15),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        children: [
          // Header
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: const BoxDecoration(
              color: AppTheme.primary,
              borderRadius: BorderRadius.vertical(top: Radius.circular(14)),
            ),
            child: Row(
              children: [
                Expanded(
                  flex: 1,
                  child: Text(
                    'S.N',
                    style: GoogleFonts.dmSans(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: 11,
                    ),
                  ),
                ),
                Expanded(
                  flex: 4,
                  child: Text(
                    'Performance Indicator',
                    style: GoogleFonts.dmSans(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: 11,
                    ),
                  ),
                ),
                Expanded(
                  flex: 3,
                  child: Text(
                    _entityA.displayLabel,
                    style: GoogleFonts.dmSans(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: 10,
                    ),
                    textAlign: TextAlign.center,
                    overflow: TextOverflow.ellipsis,
                    maxLines: 2,
                  ),
                ),
                Expanded(
                  flex: 2,
                  child: Text(
                    'Diff',
                    style: GoogleFonts.dmSans(
                      color: AppTheme.accent,
                      fontWeight: FontWeight.w700,
                      fontSize: 11,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
                Expanded(
                  flex: 3,
                  child: Text(
                    _entityB.displayLabel,
                    style: GoogleFonts.dmSans(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: 10,
                    ),
                    textAlign: TextAlign.center,
                    overflow: TextOverflow.ellipsis,
                    maxLines: 2,
                  ),
                ),
              ],
            ),
          ),
          // Sub-header: Plan / AGP labels
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            color: AppTheme.primary.withAlpha(15),
            child: Row(
              children: [
                const Expanded(flex: 1, child: SizedBox()),
                const Expanded(flex: 4, child: SizedBox()),
                Expanded(
                  flex: 3,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      Text(
                        'Plan',
                        style: GoogleFonts.dmSans(
                          fontSize: 9,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.primary,
                        ),
                      ),
                      Text(
                        'AGP',
                        style: GoogleFonts.dmSans(
                          fontSize: 9,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.primary,
                        ),
                      ),
                    ],
                  ),
                ),
                const Expanded(flex: 2, child: SizedBox()),
                Expanded(
                  flex: 3,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      Text(
                        'Plan',
                        style: GoogleFonts.dmSans(
                          fontSize: 9,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.accent,
                        ),
                      ),
                      Text(
                        'AGP',
                        style: GoogleFonts.dmSans(
                          fontSize: 9,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.accent,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          // Rows
          ...sortedKeys.asMap().entries.map((entry) {
            final i = entry.key;
            final key = entry.value;
            final indA = mapA[key];
            final indB = mapB[key];
            final isEven = i % 2 == 0;

            final planAVal = indA?.totalPlan;
            final agpAVal = indA?.agpValue;
            final planBVal = indB?.totalPlan;
            final agpBVal = indB?.agpValue;

            final planDiff = (planAVal != null && planBVal != null)
                ? planAVal - planBVal
                : null;
            final diffColor = planDiff == null
                ? Colors.grey
                : planDiff > 0
                ? Colors.green
                : planDiff < 0
                ? Colors.red
                : Colors.grey;

            final isPercentage =
                indA?.isPercentage ?? indB?.isPercentage ?? false;
            final isFinancial = indA?.isFinancial ?? indB?.isFinancial ?? false;
            final displayName = indA?.name ?? indB?.name ?? key;

            return Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              color: isEven ? Colors.white : const Color(0xFFF8F9FF),
              child: Row(
                children: [
                  Expanded(
                    flex: 1,
                    child: Text(
                      '${i + 1}',
                      style: GoogleFonts.dmSans(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ),
                  Expanded(
                    flex: 4,
                    child: Text(
                      displayName,
                      style: GoogleFonts.dmSans(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.textPrimary,
                      ),
                      overflow: TextOverflow.ellipsis,
                      maxLines: 2,
                    ),
                  ),
                  Expanded(
                    flex: 3,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        Flexible(
                          child: Text(
                            planAVal != null
                                ? _fmtPlanValue(
                                    planAVal,
                                    isPercentage: isPercentage,
                                  )
                                : 'N/A',
                            style: GoogleFonts.dmSans(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.primary,
                            ),
                            textAlign: TextAlign.center,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        Flexible(
                          child: Text(
                            agpAVal != null
                                ? _fmtPlanValue(
                                    agpAVal,
                                    isPercentage: isPercentage,
                                  )
                                : 'N/A',
                            style: GoogleFonts.dmSans(
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.primary.withAlpha(180),
                            ),
                            textAlign: TextAlign.center,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    flex: 2,
                    child: Text(
                      planDiff == null
                          ? '—'
                          : _fmtPlanDiff(planDiff, isPercentage: isPercentage),
                      style: GoogleFonts.dmSans(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: diffColor,
                      ),
                      textAlign: TextAlign.center,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Expanded(
                    flex: 3,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        Flexible(
                          child: Text(
                            planBVal != null
                                ? _fmtPlanValue(
                                    planBVal,
                                    isPercentage: isPercentage,
                                  )
                                : 'N/A',
                            style: GoogleFonts.dmSans(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.accent,
                            ),
                            textAlign: TextAlign.center,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        Flexible(
                          child: Text(
                            agpBVal != null
                                ? _fmtPlanValue(
                                    agpBVal,
                                    isPercentage: isPercentage,
                                  )
                                : 'N/A',
                            style: GoogleFonts.dmSans(
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.accent.withAlpha(180),
                            ),
                            textAlign: TextAlign.center,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          }),
          // Footer
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: AppTheme.primary.withAlpha(10),
              borderRadius: const BorderRadius.vertical(
                bottom: Radius.circular(14),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.info_outline_rounded,
                  color: AppTheme.textSecondary,
                  size: 12,
                ),
                const SizedBox(width: 4),
                Text(
                  'Plan Diff = A − B  ·  Month: $_selectedMonth  ·  Period: $_selectedPlanPeriod  ·  AGP = Plan × ${_agpMultiplier.toStringAsFixed(2)}×',
                  style: GoogleFonts.dmSans(
                    fontSize: 10,
                    color: AppTheme.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Plan Monthly Breakdown ────────────────────────────────────────────────
  Widget _buildPlanMonthlyBreakdown() {
    final planA = _planDataA;
    final planB = _planDataB;

    if ((planA == null || planA.noData) && (planB == null || planB.noData)) {
      return const SizedBox.shrink();
    }

    // Build unified indicator list
    final allKeys = <String>{};
    final mapA = <String, _PlanIndicatorRow>{};
    final mapB = <String, _PlanIndicatorRow>{};

    if (planA != null && !planA.noData) {
      for (final ind in planA.indicators) {
        allKeys.add(ind.indicatorKey);
        mapA[ind.indicatorKey] = ind;
      }
    }
    if (planB != null && !planB.noData) {
      for (final ind in planB.indicators) {
        allKeys.add(ind.indicatorKey);
        mapB[ind.indicatorKey] = ind;
      }
    }

    final sortedKeys = allKeys.toList()
      ..sort((a, b) {
        final orderA = mapA[a]?.order ?? mapB[a]?.order ?? 999;
        final orderB = mapA[b]?.order ?? mapB[b]?.order ?? 999;
        return orderA.compareTo(orderB);
      });

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: AppTheme.primary.withAlpha(15),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        children: [
          // Section header
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: AppTheme.primary.withAlpha(20),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(14),
              ),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.calendar_month_rounded,
                  color: AppTheme.primary,
                  size: 16,
                ),
                const SizedBox(width: 8),
                Text(
                  'MONTHLY PLAN BREAKDOWN',
                  style: GoogleFonts.dmSans(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.primary,
                    letterSpacing: 0.5,
                  ),
                ),
                const Spacer(),
                Text(
                  'Tap indicator to expand',
                  style: GoogleFonts.dmSans(
                    fontSize: 10,
                    color: AppTheme.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          // Indicator rows with expandable monthly breakdown
          ...sortedKeys.asMap().entries.map((entry) {
            final i = entry.key;
            final key = entry.value;
            final indA = mapA[key];
            final indB = mapB[key];
            final displayName = indA?.name ?? indB?.name ?? key;
            final isExpanded = _expandedPlanIndicators.contains(key);
            final isPercentage =
                indA?.isPercentage ?? indB?.isPercentage ?? false;
            final isEven = i % 2 == 0;

            return Column(
              children: [
                // Indicator header row (tappable)
                GestureDetector(
                  onTap: () {
                    setState(() {
                      if (isExpanded) {
                        _expandedPlanIndicators.remove(key);
                      } else {
                        _expandedPlanIndicators.add(key);
                      }
                    });
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    color: isEven ? Colors.white : const Color(0xFFF8F9FF),
                    child: Row(
                      children: [
                        Icon(
                          isExpanded
                              ? Icons.keyboard_arrow_up_rounded
                              : Icons.keyboard_arrow_down_rounded,
                          color: AppTheme.primary,
                          size: 18,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            displayName,
                            style: GoogleFonts.dmSans(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.textPrimary,
                            ),
                          ),
                        ),
                        Text(
                          '${_kPlanMonths.length} months',
                          style: GoogleFonts.dmSans(
                            fontSize: 10,
                            color: AppTheme.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                // Monthly breakdown (expanded)
                if (isExpanded) ...[
                  Container(
                    color: AppTheme.primary.withAlpha(8),
                    child: Column(
                      children: [
                        // Monthly header
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 6,
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                flex: 3,
                                child: Text(
                                  'Month',
                                  style: GoogleFonts.dmSans(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: AppTheme.textSecondary,
                                  ),
                                ),
                              ),
                              Expanded(
                                flex: 3,
                                child: Text(
                                  _entityA.displayLabel,
                                  style: GoogleFonts.dmSans(
                                    fontSize: 9,
                                    fontWeight: FontWeight.w700,
                                    color: AppTheme.primary,
                                  ),
                                  textAlign: TextAlign.center,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              Expanded(
                                flex: 2,
                                child: Text(
                                  'Diff',
                                  style: GoogleFonts.dmSans(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: AppTheme.textSecondary,
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                              ),
                              Expanded(
                                flex: 3,
                                child: Text(
                                  _entityB.displayLabel,
                                  style: GoogleFonts.dmSans(
                                    fontSize: 9,
                                    fontWeight: FontWeight.w700,
                                    color: AppTheme.accent,
                                  ),
                                  textAlign: TextAlign.center,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                        // Month rows
                        ..._kPlanMonths.asMap().entries.map((mEntry) {
                          final mi = mEntry.key;
                          final month = mEntry.value;
                          final aVal = indA?.monthlyValues[month];
                          final bVal = indB?.monthlyValues[month];
                          final diff = (aVal != null && bVal != null)
                              ? aVal - bVal
                              : null;
                          final diffColor = diff == null
                              ? Colors.grey
                              : diff > 0
                              ? Colors.green
                              : diff < 0
                              ? Colors.red
                              : Colors.grey;
                          final isMonthEven = mi % 2 == 0;

                          return Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 7,
                            ),
                            color: isMonthEven
                                ? Colors.white.withAlpha(200)
                                : Colors.transparent,
                            child: Row(
                              children: [
                                Expanded(
                                  flex: 3,
                                  child: Text(
                                    month,
                                    style: GoogleFonts.dmSans(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: AppTheme.textPrimary,
                                    ),
                                  ),
                                ),
                                Expanded(
                                  flex: 3,
                                  child: Text(
                                    aVal != null
                                        ? _fmtPlanValue(
                                            aVal,
                                            isPercentage: isPercentage,
                                          )
                                        : 'N/A',
                                    style: GoogleFonts.dmSans(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: AppTheme.primary,
                                    ),
                                    textAlign: TextAlign.center,
                                  ),
                                ),
                                Expanded(
                                  flex: 2,
                                  child: Text(
                                    diff == null
                                        ? '—'
                                        : _fmtPlanDiff(
                                            diff,
                                            isPercentage: isPercentage,
                                          ),
                                    style: GoogleFonts.dmSans(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                      color: diffColor,
                                    ),
                                    textAlign: TextAlign.center,
                                  ),
                                ),
                                Expanded(
                                  flex: 3,
                                  child: Text(
                                    bVal != null
                                        ? _fmtPlanValue(
                                            bVal,
                                            isPercentage: isPercentage,
                                          )
                                        : 'N/A',
                                    style: GoogleFonts.dmSans(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: AppTheme.accent,
                                    ),
                                    textAlign: TextAlign.center,
                                  ),
                                ),
                              ],
                            ),
                          );
                        }),
                      ],
                    ),
                  ),
                ],
              ],
            );
          }),
          // Footer
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: AppTheme.primary.withAlpha(10),
              borderRadius: const BorderRadius.vertical(
                bottom: Radius.circular(14),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.info_outline_rounded,
                  color: AppTheme.textSecondary,
                  size: 12,
                ),
                const SizedBox(width: 4),
                Text(
                  'Monthly values from existing Plan records  ·  Month: $_selectedMonth  ·  Plan Period: $_selectedPlanPeriod',
                  style: GoogleFonts.dmSans(
                    fontSize: 10,
                    color: AppTheme.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── All Reports Plan Section ──────────────────────────────────────────────
  Widget _buildAllReportsPlanSection() {
    final planA = _planDataA;
    final planB = _planDataB;
    if ((planA == null || planA.noData) && (planB == null || planB.noData)) {
      return const SizedBox.shrink();
    }

    final totalPlanA = planA?.noData == false ? planA!.totalPlan : null;
    final totalPlanB = planB?.noData == false ? planB!.totalPlan : null;
    final diff = (totalPlanA != null && totalPlanB != null)
        ? totalPlanA - totalPlanB
        : null;
    final diffColor = diff == null
        ? Colors.grey
        : diff > 0
        ? Colors.green
        : diff < 0
        ? Colors.red
        : Colors.grey;

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFF26399A).withAlpha(40)),
        boxShadow: [
          BoxShadow(
            color: AppTheme.primary.withAlpha(10),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xFF26399A).withAlpha(20),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(14),
              ),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.assignment_rounded,
                  color: Color(0xFF26399A),
                  size: 16,
                ),
                const SizedBox(width: 8),
                Text(
                  'PLAN',
                  style: GoogleFonts.dmSans(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: const Color(0xFF26399A),
                    letterSpacing: 0.5,
                  ),
                ),
                const Spacer(),
                Text(
                  '$_selectedMonth · $_selectedPlanPeriod',
                  style: GoogleFonts.dmSans(
                    fontSize: 10,
                    color: AppTheme.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              children: [
                Expanded(
                  flex: 3,
                  child: Text(
                    'Total Plan',
                    style: GoogleFonts.dmSans(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                ),
                Expanded(
                  flex: 2,
                  child: Text(
                    totalPlanA != null ? _fmtPlanValue(totalPlanA) : 'N/A',
                    style: GoogleFonts.dmSans(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.primary,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
                Expanded(
                  flex: 2,
                  child: Text(
                    diff == null ? '—' : _fmtPlanDiff(diff),
                    style: GoogleFonts.dmSans(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: diffColor,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
                Expanded(
                  flex: 2,
                  child: Text(
                    totalPlanB != null ? _fmtPlanValue(totalPlanB) : 'N/A',
                    style: GoogleFonts.dmSans(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.accent,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _vDivider() =>
      Container(width: 1, height: 28, color: AppTheme.primary.withAlpha(30));

  Widget _exportBarBtn(IconData icon, String label, String type) {
    return GestureDetector(
      onTap: _isExporting ? null : () => _doExport(type),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            color: _isExporting ? Colors.grey : AppTheme.primary,
            size: 20,
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: GoogleFonts.dmSans(
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: _isExporting ? Colors.grey : AppTheme.primary,
            ),
          ),
        ],
      ),
    );
  }

  // ── Pickers ───────────────────────────────────────────────────────────────
  Future<void> _showReportTypePicker() async {
    final selected = await showDialog<_ReportType>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          'Compare By Report',
          style: GoogleFonts.dmSans(fontWeight: FontWeight.w700, fontSize: 16),
        ),
        contentPadding: const EdgeInsets.symmetric(vertical: 8),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView(
            shrinkWrap: true,
            children: _ReportType.values.map((opt) {
              final isSelected = opt == _reportType;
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
                  opt.label,
                  style: GoogleFonts.dmSans(
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                    fontSize: 13,
                  ),
                ),
                onTap: () => Navigator.pop(ctx, opt),
              );
            }).toList(),
          ),
        ),
      ),
    );
    if (selected != null && mounted) {
      setState(() {
        _reportType = selected;
        _hasResult = false;
        _result = null;
      });
    }
  }

  Future<void> _showDateRangePicker() async {
    final selected = await showDialog<_DateRangeOption>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          'Date Range',
          style: GoogleFonts.dmSans(fontWeight: FontWeight.w700, fontSize: 16),
        ),
        contentPadding: const EdgeInsets.symmetric(vertical: 8),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView(
            shrinkWrap: true,
            children: _DateRangeOption.values.map((opt) {
              final isSelected = opt == _dateRangeOption;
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
                  opt.label,
                  style: GoogleFonts.dmSans(
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                    fontSize: 13,
                  ),
                ),
                onTap: () => Navigator.pop(ctx, opt),
              );
            }).toList(),
          ),
        ),
      ),
    );
    if (selected != null && mounted) {
      setState(() {
        _dateRangeOption = selected;
        _hasResult = false;
        _result = null;
      });
    }
  }

  Future<void> _showPlanPeriodPicker() async {
    final selected = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          'Plan Period',
          style: GoogleFonts.dmSans(fontWeight: FontWeight.w700, fontSize: 16),
        ),
        contentPadding: const EdgeInsets.symmetric(vertical: 8),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView(
            shrinkWrap: true,
            children: _availablePlanPeriods.map((period) {
              final isSelected = period == _selectedPlanPeriod;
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
                  period,
                  style: GoogleFonts.dmSans(
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                    fontSize: 13,
                  ),
                ),
                onTap: () => Navigator.pop(ctx, period),
              );
            }).toList(),
          ),
        ),
      ),
    );
    if (selected != null && mounted) {
      setState(() {
        _selectedPlanPeriod = selected;
        _hasResult = false;
        _planDataA = null;
        _planDataB = null;
        _result = null;
      });
    }
  }

  /// Month picker — individual month dropdown (July–June cycle).
  /// Replaces the combined 2026/27-style Plan Period selector in the UI.
  Future<void> _showMonthPicker() async {
    final selected = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          'Select Month',
          style: GoogleFonts.dmSans(fontWeight: FontWeight.w700, fontSize: 16),
        ),
        contentPadding: const EdgeInsets.symmetric(vertical: 8),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView(
            shrinkWrap: true,
            children: _kSelectableMonths.map((month) {
              final isSelected = month == _selectedMonth;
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
                  month,
                  style: GoogleFonts.dmSans(
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                    fontSize: 13,
                  ),
                ),
                onTap: () => Navigator.pop(ctx, month),
              );
            }).toList(),
          ),
        ),
      ),
    );
    if (selected != null && mounted) {
      setState(() {
        _selectedMonth = selected;
        _hasResult = false;
        _planDataA = null;
        _planDataB = null;
        _result = null;
      });
    }
  }

  Future<void> _showActivityPicker() async {
    final selected = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          'Activity',
          style: GoogleFonts.dmSans(fontWeight: FontWeight.w700, fontSize: 16),
        ),
        contentPadding: const EdgeInsets.symmetric(vertical: 8),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView(
            shrinkWrap: true,
            children: _activities.map((act) {
              final isSelected = act == _selectedActivity;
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
                  act,
                  style: GoogleFonts.dmSans(
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                    fontSize: 13,
                  ),
                ),
                onTap: () => Navigator.pop(ctx, act),
              );
            }).toList(),
          ),
        ),
      ),
    );
    if (selected != null && mounted) {
      setState(() {
        _selectedActivity = selected;
        _hasResult = false;
        _result = null;
      });
    }
  }

  Future<void> _showBranchPicker({required bool isA}) async {
    final current = isA ? _branchA : _branchB;
    final selected = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          isA ? 'Branch A' : 'Branch B',
          style: GoogleFonts.dmSans(fontWeight: FontWeight.w700, fontSize: 16),
        ),
        contentPadding: const EdgeInsets.symmetric(vertical: 8),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView(
            shrinkWrap: true,
            children: _authorizedBranches.map((b) {
              final isSelected = b == current;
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
                  style: GoogleFonts.dmSans(
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                    fontSize: 13,
                  ),
                ),
                onTap: () => Navigator.pop(ctx, b),
              );
            }).toList(),
          ),
        ),
      ),
    );
    if (selected != null && mounted) {
      if (isA) {
        _onBranchAChanged(selected);
      } else {
        _onBranchBChanged(selected);
      }
    }
  }

  Future<void> _showComparePicker({
    required bool isA,
    required List<Map<String, dynamic>> options,
  }) async {
    final current = isA ? _compareA : _compareB;
    final selected = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          isA ? 'Compare A' : 'Compare B',
          style: GoogleFonts.dmSans(fontWeight: FontWeight.w700, fontSize: 16),
        ),
        contentPadding: const EdgeInsets.symmetric(vertical: 8),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView(
            shrinkWrap: true,
            children: options.map((opt) {
              final label = opt['label'] as String;
              final value = opt['value'] as String?;
              final isSelected = value == current;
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
                  label,
                  style: GoogleFonts.dmSans(
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                    fontSize: 13,
                  ),
                ),
                subtitle: value == null
                    ? Text(
                        'Entire branch',
                        style: GoogleFonts.dmSans(
                          fontSize: 11,
                          color: Colors.grey.shade600,
                        ),
                      )
                    : null,
                onTap: () => Navigator.pop(ctx, opt),
              );
            }).toList(),
          ),
        ),
      ),
    );
    if (selected != null && mounted) {
      final value = selected['value'] as String?;
      final username = selected['username'] as String?;
      setState(() {
        if (isA) {
          _compareA = value;
          _compareAUsername = username;
        } else {
          _compareB = value;
          _compareBUsername = username;
        }
        _hasResult = false;
        _result = null;
      });
    }
  }
}
