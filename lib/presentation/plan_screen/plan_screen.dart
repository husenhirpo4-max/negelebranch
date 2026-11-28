import 'dart:async';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'dart:ui' as ui;
import 'package:google_fonts/google_fonts.dart';
import 'package:sizer/sizer.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as sfpdf;
import 'package:syncfusion_flutter_xlsio/xlsio.dart' as xlsio;

import '../../services/supabase_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_bar_widget.dart';

import 'plan_export_web.dart' if (dart.library.io) 'plan_export_io.dart';

String _normalizePosition(String? raw) {
  if (raw == null || raw.trim().isEmpty) return '';
  final p = raw.toLowerCase().trim();
  if (p == 'bm' || p.contains('branch manager')) return 'Branch Manager';
  if (p == 'bcsm' ||
      (p.contains('business') && p.contains('customer')) ||
      p.contains('customer service manager')) {
    return 'Business & Customer Service Manager';
  }
  if (p == 'om' || p.contains('operations manager')) {
    return 'Operations Manager';
  }
  if (p == 'ro' || p.contains('relationship officer')) {
    return 'Relationship Officer';
  }
  if (p == 'cso' || p.contains('customer service officer')) {
    return 'Customer Service Officer';
  }
  return raw;
}

const List<String> _kMonths = [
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

const List<String> _kMonthsWithFullYear = [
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
  'Full Year (July–June)',
];

const Map<String, String> _kMonthAbbr = {
  'July': 'JUL',
  'August': 'AUG',
  'September': 'SEP',
  'October': 'OCT',
  'November': 'NOV',
  'December': 'DEC',
  'January': 'JAN',
  'February': 'FEB',
  'March': 'MAR',
  'April': 'APR',
  'May': 'MAY',
  'June': 'JUN',
};

const Map<String, String> _kMonthMonthlyCol = {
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

const Map<String, String> _kMonthTotalCol = {
  'July': 'total_july',
  'August': 'total_august',
  'September': 'total_september',
  'October': 'total_october',
  'November': 'total_november',
  'December': 'total_december',
  'January': 'total_january',
  'February': 'total_february',
  'March': 'total_march',
  'April': 'total_april',
  'May': 'total_may',
  'June': 'total_june',
};

// Fix the month column mapping for branch plan rows — use monthly_* columns from v_branch_total_plan
const Map<String, String> _kMonthBranchCol = {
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

const Color _kNavy = Color(0xFF0F1B29);
const Color _kOrange = Color(0xFFE58A1F);
const Color _kRowWhite = Colors.white;
// Pure white for all data rows — reference image shows all-white rows
const Color _kRowBlue = Colors.white;

bool _isHiddenDepositSubIndicator(Map<String, dynamic> row) {
  final cat = (row['indicator_category'] as String? ?? '').toLowerCase();
  if (cat != 'deposit') return false;
  final name = (row['indicator_name'] as String? ?? '').toLowerCase().trim();
  // Show Total Deposit and all its recognized variants
  if (name == 'total deposit' ||
      name == 'total deposits' ||
      name == 'total deposit amount' ||
      name == 'total deposit balance' ||
      name == 'total deposit target') {
    return false;
  }
  return true;
}

bool _isFinancialIndicator(Map<String, dynamic> row) {
  if (row['is_percentage'] == true) return false;
  final cat = (row['indicator_category'] as String? ?? '').toLowerCase();
  if (cat == 'deposit' || cat == 'loan') return true;
  final name = (row['indicator_name'] as String? ?? '').toLowerCase();
  const kw = [
    'deposit',
    'loan',
    'financing',
    'advance',
    'wadiah',
    'amana',
    'saving',
    'total deposit',
  ];
  for (final k in kw) {
    if (name.contains(k)) return true;
  }
  return false;
}

bool _isAccountIndicator(String indicatorName) {
  return indicatorName.toLowerCase().contains('account');
}

// RULE: Account indicators must display the original Supabase value with NO scaling.
// The ÷100 rule is removed. This function is now a no-op for accounts.
double _applyAccountDiv(double value, String indicatorName) {
  return value;
}

String _fmt(
  dynamic value, {
  bool isPercentage = false,
  bool isFinancial = false,
  String indicatorName = '',
  bool accountDivApplied = false,
}) {
  if (value == null) return '—';
  num v = value is num ? value : num.tryParse(value.toString()) ?? 0;
  if (v == 0) return '0';
  if (isPercentage) return '${v.toDouble().toStringAsFixed(2)}%';
  double d = v.toDouble();
  // No ÷100 for account indicators — show original Supabase value
  if (isFinancial) d = d * 1000.0;
  final bool hasDec = (d - d.truncateToDouble()).abs() >= 0.005;
  final String formatted = hasDec
      ? d.toStringAsFixed(2)
      : d.truncate().toString();
  final parts = formatted.split('.');
  final intPart = parts[0];
  final decPart = parts.length > 1 ? '.${parts[1]}' : '';
  final buffer = StringBuffer();
  final absInt = intPart.startsWith('-') ? intPart.substring(1) : intPart;
  final prefix = intPart.startsWith('-') ? '-' : '';
  for (int i = 0; i < absInt.length; i++) {
    if (i > 0 && (absInt.length - i) % 3 == 0) buffer.write(',');
    buffer.write(absInt[i]);
  }
  return '$prefix${buffer.toString()}$decPart';
}

String _fmtCascade(dynamic value) {
  if (value == null) return '0.00%';
  final double v = value is num
      ? value.toDouble()
      : double.tryParse(value.toString()) ?? 0.0;
  return '${v.toStringAsFixed(2)}%';
}

String _achievementStatus(double pct) {
  if (pct >= 100) return 'Excellent';
  if (pct >= 90) return 'Very Good';
  if (pct >= 75) return 'Good';
  if (pct >= 60) return 'Fair';
  return 'Poor';
}

Color _statusColor(String status) {
  switch (status) {
    case 'Excellent':
      return const Color(0xFF1B5E20);
    case 'Very Good':
      return const Color(0xFF2E7D32);
    case 'Good':
      return const Color(0xFF1565C0);
    case 'Fair':
      return const Color(0xFFE65100);
    default:
      return const Color(0xFFC62828);
  }
}

ui.Paragraph _buildParagraph(
  String text,
  ui.TextStyle style,
  double maxWidth, {
  ui.TextAlign align = ui.TextAlign.left,
}) {
  final pb =
      ui.ParagraphBuilder(
          ui.ParagraphStyle(textAlign: align, maxLines: 1, ellipsis: '…'),
        )
        ..pushStyle(style)
        ..addText(text);
  final p = pb.build();
  p.layout(ui.ParagraphConstraints(width: maxWidth));
  return p;
}

// ─── MAIN SCREEN ─────────────────────────────────────────────────────────────

class PlanScreen extends StatefulWidget {
  const PlanScreen({super.key});
  @override
  State<PlanScreen> createState() => _PlanScreenState();
}

class _PlanScreenState extends State<PlanScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  StaffUser? get _user => SupabaseService.instance.currentUser;
  bool get _isHussienh => (_user?.username ?? '').toLowerCase() == 'hussienh';

  /// Branch managers (excluding hussienh) can upload/review documents for their branch.
  bool get _canUpload => (_user?.isManager == true) && !_isHussienh;

  /// hussienh sees all employees; branch managers see their own plan only.
  bool get _isManagerView =>
      _isHussienh ||
      (_user?.isDirector == true) ||
      (_user?.isAreaManager == true);

  /// General employees (non-manager, non-hussienh) only see My Plan tab.
  bool get _isGeneralEmployee =>
      !_isHussienh &&
      !(_user?.isManager == true) &&
      !(_user?.isDirector == true) &&
      !(_user?.isAreaManager == true) &&
      !(_user?.isSuperAdmin == true);

  // ── Granted menu permissions for general employees ────────────────────────
  List<Map<String, dynamic>> _grantedMenuPerms = [];
  bool _permsLoaded = false;

  bool _hasMenuPerm(String key) => _grantedMenuPerms.any(
    (p) => p['menu_key'] == key && p['is_active'] == true,
  );

  @override
  void initState() {
    super.initState();
    // Initialize with default tab count; will be updated after permissions load
    final initialTabCount = _isGeneralEmployee
        ? 1
        : _isHussienh
        ? 2
        : _canUpload
        ? 5
        : 3;
    _tabController = TabController(length: initialTabCount, vsync: this);
    if (_isGeneralEmployee) {
      // Load permissions and rebuild tabs if additional menus are granted
      _loadPermsAndInit();
    }
  }

  Future<void> _loadPermsAndInit() async {
    final username = _user?.username ?? '';
    if (username.isNotEmpty) {
      try {
        final perms = await SupabaseService.instance
            .getEmployeeMenuPermissions(username)
            .timeout(const Duration(seconds: 8), onTimeout: () => []);
        if (mounted) {
          setState(() {
            _grantedMenuPerms = perms
                .where((p) => p['is_active'] == true)
                .toList();
            _permsLoaded = true;
          });
          _initTabs();
        }
      } catch (_) {
        if (mounted) {
          setState(() => _permsLoaded = true);
          _initTabs();
        }
      }
    } else {
      setState(() => _permsLoaded = true);
      _initTabs();
    }
  }

  void _initTabs() {
    final tabCount = _calcTabCount();
    if (_tabController.length != tabCount) {
      _tabController.dispose();
      _tabController = TabController(length: tabCount, vsync: this);
    }
    if (mounted) setState(() {});
  }

  int _calcTabCount() {
    if (_isGeneralEmployee) {
      int count = 1; // My Plan always
      if (_hasMenuPerm('plan_dashboard')) count++;
      if (_hasMenuPerm('branch_plan')) count++;
      if (_hasMenuPerm('individual_plan')) count++;
      return count;
    }
    if (_isHussienh) return 2;
    if (_canUpload) return 5;
    return 3;
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    List<Tab> tabs;
    List<Widget> tabViews;

    if (_isGeneralEmployee) {
      // General employees: My Plan always; additional tabs based on granted permissions
      tabs = [
        Tab(
          icon: const Icon(Icons.person_pin_rounded, size: 16),
          text: 'My Plan',
        ),
      ];
      tabViews = [_IndividualPlanTab(isHussienh: false)];

      if (_hasMenuPerm('plan_dashboard')) {
        tabs.add(
          Tab(
            icon: const Icon(Icons.dashboard_rounded, size: 16),
            text: 'Plan Dashboard',
          ),
        );
        tabViews.add(_UnifiedPlanDashboardTab(isManagerView: false));
      }
      if (_hasMenuPerm('branch_plan')) {
        tabs.add(
          Tab(
            icon: const Icon(Icons.bar_chart_rounded, size: 16),
            text: 'Branch Plan',
          ),
        );
        tabViews.add(_IndividualPlanTab(isHussienh: true));
      }
      if (_hasMenuPerm('individual_plan')) {
        tabs.add(
          Tab(
            icon: const Icon(Icons.person_pin_rounded, size: 16),
            text: 'Individual Plan',
          ),
        );
        tabViews.add(_IndividualPlanTab(isHussienh: false));
      }
    } else if (_isHussienh) {
      // hussienh: Plan Dashboard + Branch Plan only (hide Review, Individual Plan, Upload)
      tabs = [
        Tab(
          icon: const Icon(Icons.dashboard_rounded, size: 16),
          text: 'Plan Dashboard',
        ),
        Tab(
          icon: const Icon(Icons.bar_chart_rounded, size: 16),
          text: 'Branch Plan',
        ),
      ];
      tabViews = [
        _UnifiedPlanDashboardTab(isManagerView: _isManagerView),
        _IndividualPlanTab(isHussienh: true),
      ];
    } else if (_canUpload) {
      // Branch managers with upload capability
      tabs = [
        Tab(
          icon: const Icon(Icons.dashboard_rounded, size: 16),
          text: 'Plan Dashboard',
        ),
        Tab(
          icon: const Icon(Icons.bar_chart_rounded, size: 16),
          text: 'Branch Plan',
        ),
        Tab(
          icon: const Icon(Icons.person_pin_rounded, size: 16),
          text: _isManagerView ? 'Individual Plan' : 'My Plan',
        ),
        Tab(
          icon: const Icon(Icons.upload_file_rounded, size: 16),
          text: 'Upload',
        ),
        Tab(
          icon: const Icon(Icons.rate_review_rounded, size: 16),
          text: 'Review',
        ),
      ];
      tabViews = [
        _UnifiedPlanDashboardTab(isManagerView: _isManagerView),
        _IndividualPlanTab(isHussienh: _isManagerView),
        _UploadPlansTab(
          onSaved: () {
            _tabController.animateTo(4);
          },
        ),
        _ReviewTab(isHussienh: _isHussienh),
      ];
    } else {
      // Other managers/directors/area managers
      tabs = [
        Tab(
          icon: const Icon(Icons.dashboard_rounded, size: 16),
          text: 'Plan Dashboard',
        ),
        Tab(
          icon: const Icon(Icons.bar_chart_rounded, size: 16),
          text: 'Branch Plan',
        ),
        Tab(
          icon: const Icon(Icons.person_pin_rounded, size: 16),
          text: _isManagerView ? 'Individual Plan' : 'My Plan',
        ),
      ];
      tabViews = [
        _UnifiedPlanDashboardTab(isManagerView: _isManagerView),
        _IndividualPlanTab(isHussienh: false),
      ];
    }

    return Scaffold(
      backgroundColor: const Color(0xFFF0F4FF),
      appBar: AppBarWidget(
        title: 'Plan',
        showBackButton: true,
        actions: const [],
      ),
      body: Column(
        children: [
          Container(
            color: AppTheme.primaryDark,
            child: TabBar(
              controller: _tabController,
              indicatorColor: AppTheme.accent,
              indicatorWeight: 3,
              labelColor: Colors.white,
              unselectedLabelColor: Colors.white60,
              isScrollable: true,
              labelStyle: GoogleFonts.inter(
                fontSize: 10.sp,
                fontWeight: FontWeight.w600,
              ),
              unselectedLabelStyle: GoogleFonts.inter(
                fontSize: 10.sp,
                fontWeight: FontWeight.w400,
              ),
              tabs: tabs,
            ),
          ),
          Expanded(
            child: TabBarView(controller: _tabController, children: tabViews),
          ),
        ],
      ),
    );
  }
}

// ─── UNIFIED PLAN DASHBOARD TAB ───────────────────────────────────────────────
// Supports both Branch Plan mode and Individual Plan mode via a single selector.
// Branch mode: Position = "Branch", Plan = existing Branch Plan
// Employee mode: Position = employee's actual position, Plan = Individual Plan

enum _PlanDashboardMode { branch, employee }

// ─── STATIC 10-KPI TEMPLATE ──────────────────────────────────────────────────
// These 10 KPIs ALWAYS render regardless of whether data exists.
// Missing data shows fallback values — never hides the row.
class _KpiTemplate {
  final int order;
  final String name;
  final String indicatorKey;
  final bool isPercentage;
  final bool isFinancial;
  final List<String>
  subIndicatorKeys; // cascade_indicator_key values for sub-rows

  const _KpiTemplate({
    required this.order,
    required this.name,
    required this.indicatorKey,
    this.isPercentage = false,
    this.isFinancial = false,
    this.subIndicatorKeys = const [],
  });
}

const List<_KpiTemplate> _kKpiTemplates = [
  _KpiTemplate(
    order: 1,
    name: 'Deposit',
    indicatorKey: 'deposit',
    isFinancial: true,
    subIndicatorKeys: ['deposit'],
  ),
  _KpiTemplate(
    order: 2,
    name: 'Customer Base',
    indicatorKey: 'customer_base',
    subIndicatorKeys: ['customer_base'],
  ),
  _KpiTemplate(
    order: 3,
    name: 'FCY Generated',
    indicatorKey: 'fcy_generated',
    isFinancial: true,
    subIndicatorKeys: ['fcy_generated'],
  ),
  _KpiTemplate(
    order: 4,
    name: 'NPL Ratio (%)',
    indicatorKey: 'npl_ratio',
    isPercentage: true,
  ),
  _KpiTemplate(
    order: 5,
    name: 'SPM Ratio (%)',
    indicatorKey: 'spm_ratio',
    isPercentage: true,
  ),
  _KpiTemplate(
    order: 6,
    name: 'Minimum of Birr 1000',
    indicatorKey: 'accounts_birr_1000',
    subIndicatorKeys: ['accounts_birr_1000'],
  ),
  _KpiTemplate(
    order: 7,
    name: 'Minimum of Birr 50',
    indicatorKey: 'new_accounts_birr_50',
    subIndicatorKeys: ['new_accounts_birr_50'],
  ),
  _KpiTemplate(
    order: 8,
    name: 'Digital Recruitment',
    indicatorKey: 'digital_recruitment',
    subIndicatorKeys: ['digital_recruitment', 'card_requirement'],
  ),
  _KpiTemplate(
    order: 9,
    name: 'Digital Activations',
    indicatorKey: 'digital_activation',
    subIndicatorKeys: ['digital_activation', 'card_activation'],
  ),
  _KpiTemplate(
    order: 10,
    name: 'Digital Channel Trxn (%)',
    indicatorKey: 'digital_txn_value',
    subIndicatorKeys: ['digital_txn_value'],
  ),
  _KpiTemplate(
    order: 11,
    name: 'Digital Channel Trxn Value Growth (%)',
    indicatorKey: 'digital_txn_volume',
    subIndicatorKeys: ['digital_txn_volume'],
  ),
];

// ─── KPI VIEW MODEL ───────────────────────────────────────────────────────────
// Represents one main KPI row with all resolved values.
// planValue/cascadeValue/agpValue may be null = not available (shows '—').
class _KpiViewModel {
  final _KpiTemplate template;
  final double? planValue;
  final double? cascadeValue; // null = not applicable / not configured
  final double? agpValue;
  final List<Map<String, dynamic>> subRows; // raw DB rows for sub-indicators
  final bool isApplicable; // false = N/A for this position

  const _KpiViewModel({
    required this.template,
    this.planValue,
    this.cascadeValue,
    this.agpValue,
    this.subRows = const [],
    this.isApplicable = true,
  });

  bool get hasChildren => subRows.isNotEmpty;
  bool get hasPlan => planValue != null && planValue! > 0;
  bool get hasCascade => cascadeValue != null && cascadeValue! > 0;
}

// ─── ALL STAFF ROW DATA MODEL ─────────────────────────────────────────────────
// Represents one row in the All Staff Full Year table.
class _AllStaffRow {
  final int sn;
  final String employeeName;
  final _KpiTemplate template;
  final double? cascadeValue;
  // month → List<_KpiViewModel>
  final Map<String, List<_KpiViewModel>> empMonthData;

  const _AllStaffRow({
    required this.sn,
    required this.employeeName,
    required this.template,
    required this.cascadeValue,
    required this.empMonthData,
  });
}

class _UnifiedPlanDashboardTab extends StatefulWidget {
  final bool isManagerView;
  const _UnifiedPlanDashboardTab({required this.isManagerView});
  @override
  State<_UnifiedPlanDashboardTab> createState() =>
      _UnifiedPlanDashboardTabState();
}

class _UnifiedPlanDashboardTabState extends State<_UnifiedPlanDashboardTab> {
  // ── Mode & Selection ──────────────────────────────────────────────────────
  _PlanDashboardMode _mode = _PlanDashboardMode.branch;
  String? _selectedMonth; // null = no default selection (user must choose)
  static const String _selectedPeriod = '2026/2027';

  // ── Branch data ───────────────────────────────────────────────────────────
  List<String> _availableBranches = [];
  String? _selectedBranch;

  // ── Employee data ─────────────────────────────────────────────────────────
  List<Map<String, dynamic>> _allEmployees = [];
  String? _selectedEmployeeUsername;
  Map<String, dynamic>? _selectedEmployeeData;

  // ── All Staff mode ────────────────────────────────────────────────────────
  bool _allStaffMode = false;
  // employeeUsername → month → List<_KpiViewModel>
  Map<String, Map<String, List<_KpiViewModel>>> _allStaffFullYearData = {};
  // Ordered list of employees for All Staff display (deduplicated)
  List<Map<String, dynamic>> _allStaffEmployees = [];

  // ── Performance Indicator filter ──────────────────────────────────────────
  String? _selectedIndicatorFilter; // null = no default (user must choose)

  // ── Plan data ─────────────────────────────────────────────────────────────
  bool _isLoading = false;
  // Raw branch plan rows from Supabase
  List<Map<String, dynamic>> _branchRows = [];
  // Employee plan result from Supabase
  Map<String, dynamic> _employeePlanResult = {};

  // ── Full Year data (month → KPI view models) ──────────────────────────────
  // Populated when _selectedMonth == 'Full Year (July–June)'
  Map<String, List<_KpiViewModel>> _fullYearData = {};

  // ── Resolved 10-KPI view models ───────────────────────────────────────────
  List<_KpiViewModel> _kpiViewModels = [];

  // ── Mapped Amounts (indicatorKey → amount) ────────────────────────────────
  Map<String, double> _mappedAmounts = {};
  // Tracks which cells are currently being saved
  final Set<String> _savingKeys = {};
  // TextEditingControllers for mapped amount cells (indicatorKey → controller)
  final Map<String, TextEditingController> _mappedControllers = {};

  // ── AGP ───────────────────────────────────────────────────────────────────
  double _agpMultiplier = 1.40;

  // ── UI state ──────────────────────────────────────────────────────────────
  final Set<String> _expandedIndicators = {};
  bool _isCapturing = false;
  // Export state
  String? _exportingFormat; // 'screenshot' | 'png' | 'pdf' | 'excel' | null

  // ── Selector dropdown ─────────────────────────────────────────────────────
  bool _showSelector = false;
  String _selectorSearch = '';
  final TextEditingController _searchController = TextEditingController();

  // ── Banking Quotes (15 predefined) ───────────────────────────────────────
  static const List<String> _quotes = [
    'Trust is the currency of banking; every interaction either deposits into it or withdraws from it.',
    'Banking is not merely about managing wealth—it is about empowering the dreams and securing the futures of the people we serve.',
    'Accuracy builds confidence, consistency builds trust, and exceptional service builds loyalty.',
    'Behind every transaction is a human story—a dream home, a growing business, or a child\'s education.',
    'Integrity is doing the right thing, especially when no one is watching, because our reputation is our greatest asset.',
    'Financial strength attracts clients, but unwavering dedication keeps them.',
    'Excellence is not an act, but a habit; in banking, precision and care must be our daily standard.',
    'Small daily improvements in service create massive long-term value for our institution and community.',
    'A bank\'s true value is measured not by the balance sheet, but by the strength of the relationships it forms.',
    'Efficiency gets the job done; empathy makes the customer feel valued.',
    'Success in banking belongs to those who adapt to change while holding firm to timeless principles of service.',
    'Every challenge a customer brings to us is an opportunity to prove why they chose us.',
    'Compliance and ethics are not constraints; they are the foundation that makes sustainable growth possible.',
    'Teamwork turns individual performance into collective milestone achievements.',
    'When we focus on adding genuine value to our clients, success naturally follows.',
  ];

  // ── Selected quote index (loaded from Supabase) ───────────────────────────
  int _selectedQuoteIndex = 0;
  bool _quoteLoaded = false;
  bool _isSavingQuote = false;
  // Quote selector removed — no longer shown in UI
  bool _showQuoteSelector = false;

  String get _currentQuote =>
      _quotes[_selectedQuoteIndex.clamp(0, _quotes.length - 1)];

  StaffUser? get _user => SupabaseService.instance.currentUser;

  String get _currentBranch =>
      _selectedBranch ?? _user?.branch ?? 'Arsi Negele Branch';

  String get _displayName {
    if (_allStaffMode) return 'All Staff';
    if (_mode == _PlanDashboardMode.branch) return _currentBranch;
    return _selectedEmployeeData?['full_name'] as String? ?? '—';
  }

  String get _displayPosition {
    if (_mode == _PlanDashboardMode.branch) return 'Branch';
    final pos = _employeePlanResult['position'] as String? ?? '';
    return pos.isNotEmpty
        ? pos
        : (_selectedEmployeeData?['position'] as String? ?? '—');
  }

  String get _displayBranch {
    if (_mode == _PlanDashboardMode.branch) return _currentBranch;
    return _selectedEmployeeData?['branch'] as String? ?? _currentBranch;
  }

  double _calcAgp(double planValue) => planValue * _agpMultiplier;

  @override
  void initState() {
    super.initState();
    // Run AGP multiplier, selector data, and quote in parallel
    _loadAgpMultiplier();
    _loadSelectorDataFast();
    _loadSelectedQuote();
  }

  Future<void> _loadSelectedQuote() async {
    try {
      final idx = await SupabaseService.instance
          .getSelectedQuoteIndex()
          .timeout(const Duration(seconds: 8), onTimeout: () => 0);
      if (mounted) {
        setState(() {
          _selectedQuoteIndex = idx.clamp(0, _quotes.length - 1);
          _quoteLoaded = true;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _quoteLoaded = true);
    }
  }

  Future<void> _saveSelectedQuote(int index) async {
    setState(() => _isSavingQuote = true);
    try {
      final ok = await SupabaseService.instance
          .saveSelectedQuoteIndex(index)
          .timeout(const Duration(seconds: 10), onTimeout: () => false);
      if (mounted) {
        setState(() {
          if (ok) _selectedQuoteIndex = index;
          _isSavingQuote = false;
          _showQuoteSelector = false;
        });
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                ok ? 'Quote updated successfully' : 'Failed to save quote',
              ),
              backgroundColor: ok ? const Color(0xFF1A3A6B) : Colors.red,
              duration: const Duration(seconds: 2),
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSavingQuote = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error saving quote: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    for (final c in _mappedControllers.values) {
      c.dispose();
    }
    _mappedControllers.clear();
    super.dispose();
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

  /// Fast two-phase loader:
  /// Phase 1 — fetch branches only (fast), set default branch, start plan load immediately.
  /// Phase 2 — fetch employees in parallel (background), update selector when ready.
  /// This ensures the dashboard renders with plan data without waiting for all employees.
  Future<void> _loadSelectorDataFast() async {
    // Phase 1: branches only — fast, unblocks plan data load
    List<String> branches = [];
    try {
      branches = await SupabaseService.instance
          .getBranchSelectorOptions()
          .timeout(const Duration(seconds: 10), onTimeout: () => []);
    } catch (_) {
      branches = [];
    }

    if (mounted) {
      final userBranch = _user?.branch ?? 'Arsi Negele Branch';
      setState(() {
        _availableBranches = branches.isNotEmpty ? branches : [userBranch];
        // Do NOT auto-select a branch — user must choose
        _selectedBranch = null;
        _mode = _PlanDashboardMode.branch;
      });
      // Do NOT auto-load plan data — wait for user selection
    }

    // Phase 2: fetch employees in parallel (background) — does NOT block plan display
    if (branches.isNotEmpty) {
      _loadEmployeesInBackground(branches);
    }
  }

  /// Fetch employees for all branches in parallel (not sequential).
  /// Updates the selector in the background without blocking the dashboard.
  Future<void> _loadEmployeesInBackground(List<String> branches) async {
    try {
      // Parallel fetch — all branches at once instead of sequential loop
      final futures = branches.map(
        (branch) => SupabaseService.instance
            .getEmployeesForBranchByName(branch)
            .timeout(const Duration(seconds: 12), onTimeout: () => []),
      );
      final results = await Future.wait(futures, eagerError: false);
      final allEmps = <Map<String, dynamic>>[];
      for (final list in results) {
        allEmps.addAll(list);
      }
      if (mounted) {
        setState(() => _allEmployees = allEmps);
      }
    } catch (_) {
      // Non-fatal — selector just won't show employees yet
    }
  }

  Future<void> _loadPlanData() async {
    if (!mounted) return;
    // If no month selected and not in All Staff mode, don't load
    if (_selectedMonth == null && !_allStaffMode) {
      setState(() => _isLoading = false);
      return;
    }
    setState(() {
      _isLoading = true;
      // Clear stale data immediately to prevent old values showing
      _branchRows = [];
      _employeePlanResult = {};
      _kpiViewModels = [];
      _fullYearData = {};
      _allStaffFullYearData = {};
      _allStaffEmployees = [];
    });
    // Load mapped amounts in parallel with plan data
    _loadMappedAmounts();

    // ── FULL YEAR MODE ────────────────────────────────────────────────────
    if (_selectedMonth == 'Full Year (July–June)') {
      if (_allStaffMode) {
        await _loadAllStaffFullYearData();
      } else {
        await _loadFullYearData();
      }
      return;
    }

    // ── ALL STAFF + SINGLE MONTH MODE ─────────────────────────────────────
    if (_allStaffMode && _selectedMonth != null) {
      await _loadAllStaffMonthData(_selectedMonth!);
      return;
    }

    try {
      if (_mode == _PlanDashboardMode.branch) {
        final rows = await SupabaseService.instance
            .getBranchTotalPlan(
              branchName: _currentBranch,
              planPeriod: _selectedPeriod,
            )
            .timeout(const Duration(seconds: 15), onTimeout: () => []);
        if (mounted) {
          setState(() {
            _branchRows = rows;
            _kpiViewModels = _buildKpiViewModels(rows, null);
            _isLoading = false;
          });
        }
      } else {
        final username = _selectedEmployeeUsername ?? '';
        if (username.isEmpty) {
          if (mounted) setState(() => _isLoading = false);
          return;
        }
        final result = await SupabaseService.instance
            .getEmployeeIndividualPlan(
              employeeUsername: username,
              planPeriod: _selectedPeriod,
              month: _selectedMonth ?? 'July',
            )
            .timeout(
              const Duration(seconds: 15),
              onTimeout: () => {'error': 'timeout', 'rows': []},
            );
        if (mounted) {
          setState(() {
            _employeePlanResult = result;
            final empRows = List<Map<String, dynamic>>.from(
              result['rows'] as List? ?? [],
            );
            _kpiViewModels = _buildKpiViewModels(null, empRows);
            _isLoading = false;
          });
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _kpiViewModels = _buildKpiViewModels(null, null);
          _isLoading = false;
        });
      }
    }
  }

  /// Load All Staff Full Year data: for each authorized employee, load all 12 months.
  /// Respects existing branch/role permissions and Supabase RLS.
  /// DEDUPLICATION: employees are deduplicated by username to prevent duplicate rows.
  Future<void> _loadAllStaffFullYearData() async {
    try {
      // Get all authorized employees across all authorized branches
      final branches = _availableBranches.isNotEmpty
          ? _availableBranches
          : [_user?.branch ?? 'Arsi Negele Branch'];

      // Fetch employees for all authorized branches in parallel
      final branchEmpFutures = branches.map(
        (branch) => SupabaseService.instance
            .getEmployeesForBranchByName(branch)
            .timeout(const Duration(seconds: 15), onTimeout: () => []),
      );
      final branchEmpResults = await Future.wait(
        branchEmpFutures,
        eagerError: false,
      );

      // DEDUPLICATION: use a map keyed by username to prevent duplicate employees
      final Map<String, Map<String, dynamic>> empByUsername = {};
      for (final list in branchEmpResults) {
        for (final emp in list) {
          final username = emp['username'] as String? ?? '';
          if (username.isNotEmpty && !empByUsername.containsKey(username)) {
            empByUsername[username] = emp;
          }
        }
      }
      final allEmps = empByUsername.values.toList();

      if (!mounted) return;
      if (allEmps.isEmpty) {
        setState(() => _isLoading = false);
        return;
      }

      // For each employee, load all 12 months in parallel
      final Map<String, Map<String, List<_KpiViewModel>>> staffData = {};

      // Process employees in batches to avoid overwhelming the server
      const batchSize = 5;
      for (int i = 0; i < allEmps.length; i += batchSize) {
        final batch = allEmps.sublist(
          i,
          (i + batchSize).clamp(0, allEmps.length),
        );
        final batchFutures = batch.map((emp) async {
          final username = emp['username'] as String? ?? '';
          if (username.isEmpty) return;
          final monthFutures = _kMonths.map(
            (month) => SupabaseService.instance
                .getEmployeeIndividualPlan(
                  employeeUsername: username,
                  planPeriod: _selectedPeriod,
                  month: month,
                )
                .timeout(
                  const Duration(seconds: 20),
                  onTimeout: () => {'error': 'timeout', 'rows': []},
                ),
          );
          final monthResults = await Future.wait(
            monthFutures,
            eagerError: false,
          );
          final Map<String, List<_KpiViewModel>> empMonthData = {};
          for (int j = 0; j < _kMonths.length; j++) {
            final month = _kMonths[j];
            final result = monthResults[j];
            final empRows = List<Map<String, dynamic>>.from(
              result['rows'] as List? ?? [],
            );
            empMonthData[month] = _buildKpiViewModelsForMonth(
              null,
              empRows,
              month,
            );
          }
          staffData[username] = empMonthData;
        });
        await Future.wait(batchFutures, eagerError: false);
        if (!mounted) return;
      }

      if (mounted) {
        setState(() {
          _allStaffEmployees = allEmps;
          _allStaffFullYearData = staffData;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  /// Load All Staff data for a single month.
  /// Respects existing branch/role permissions and Supabase RLS.
  Future<void> _loadAllStaffMonthData(String month) async {
    try {
      final branches = _availableBranches.isNotEmpty
          ? _availableBranches
          : [_user?.branch ?? 'Arsi Negele Branch'];

      final branchEmpFutures = branches.map(
        (branch) => SupabaseService.instance
            .getEmployeesForBranchByName(branch)
            .timeout(const Duration(seconds: 15), onTimeout: () => []),
      );
      final branchEmpResults = await Future.wait(
        branchEmpFutures,
        eagerError: false,
      );

      // Deduplicate employees by username
      final Map<String, Map<String, dynamic>> empByUsername = {};
      for (final list in branchEmpResults) {
        for (final emp in list) {
          final username = emp['username'] as String? ?? '';
          if (username.isNotEmpty && !empByUsername.containsKey(username)) {
            empByUsername[username] = emp;
          }
        }
      }
      final allEmps = empByUsername.values.toList();

      if (!mounted) return;
      if (allEmps.isEmpty) {
        setState(() => _isLoading = false);
        return;
      }

      // For each employee, load the selected month
      const batchSize = 5;
      // Store month data as a single-month "full year" map for reuse
      final Map<String, Map<String, List<_KpiViewModel>>> staffData = {};

      for (int i = 0; i < allEmps.length; i += batchSize) {
        final batch = allEmps.sublist(
          i,
          (i + batchSize).clamp(0, allEmps.length),
        );
        final batchFutures = batch.map((emp) async {
          final username = emp['username'] as String? ?? '';
          if (username.isEmpty) return;
          final result = await SupabaseService.instance
              .getEmployeeIndividualPlan(
                employeeUsername: username,
                planPeriod: _selectedPeriod,
                month: month,
              )
              .timeout(
                const Duration(seconds: 20),
                onTimeout: () => {'error': 'timeout', 'rows': []},
              );
          final empRows = List<Map<String, dynamic>>.from(
            result['rows'] as List? ?? [],
          );
          staffData[username] = {
            month: _buildKpiViewModelsForMonth(null, empRows, month),
          };
        });
        await Future.wait(batchFutures, eagerError: false);
        if (!mounted) return;
      }

      if (mounted) {
        setState(() {
          _allStaffEmployees = allEmps;
          _allStaffFullYearData = staffData;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  /// Each month is loaded independently using the existing plan logic.
  Future<void> _loadFullYearData() async {
    try {
      if (_mode == _PlanDashboardMode.branch) {
        // Branch mode: one Supabase call returns all monthly columns
        final rows = await SupabaseService.instance
            .getBranchTotalPlan(
              branchName: _currentBranch,
              planPeriod: _selectedPeriod,
            )
            .timeout(const Duration(seconds: 20), onTimeout: () => []);
        if (!mounted) return;
        // Build KPI view models for each month independently
        final Map<String, List<_KpiViewModel>> fyData = {};
        for (final month in _kMonths) {
          // Temporarily set _selectedMonth so _buildKpiViewModels uses correct columns
          final savedMonth = _selectedMonth;
          // We need to build with the correct month column — use a helper
          fyData[month] = _buildKpiViewModelsForMonth(rows, null, month);
        }
        setState(() {
          _branchRows = rows;
          _fullYearData = fyData;
          _isLoading = false;
        });
      } else {
        // Employee mode: fetch all 12 months in parallel
        final username = _selectedEmployeeUsername ?? '';
        if (username.isEmpty) {
          if (mounted) setState(() => _isLoading = false);
          return;
        }
        final futures = _kMonths.map(
          (month) => SupabaseService.instance
              .getEmployeeIndividualPlan(
                employeeUsername: username,
                planPeriod: _selectedPeriod,
                month: month,
              )
              .timeout(
                const Duration(seconds: 20),
                onTimeout: () => {'error': 'timeout', 'rows': []},
              ),
        );
        final results = await Future.wait(futures, eagerError: false);
        if (!mounted) return;
        final Map<String, List<_KpiViewModel>> fyData = {};
        for (int i = 0; i < _kMonths.length; i++) {
          final month = _kMonths[i];
          final result = results[i];
          final empRows = List<Map<String, dynamic>>.from(
            result['rows'] as List? ?? [],
          );
          fyData[month] = _buildKpiViewModelsForMonth(null, empRows, month);
        }
        setState(() {
          _fullYearData = fyData;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  /// Build KPI view models for a specific month (used in Full Year mode).
  /// Identical logic to _buildKpiViewModels but uses the given month's columns.
  List<_KpiViewModel> _buildKpiViewModelsForMonth(
    List<Map<String, dynamic>>? branchRows,
    List<Map<String, dynamic>>? empRows,
    String month,
  ) {
    final List<_KpiViewModel> result = [];
    final monthlyCol = _kMonthBranchCol[month] ?? 'monthly_july';
    final totalCol = _kMonthTotalCol[month] ?? 'total_july';

    for (final template in _kKpiTemplates) {
      if (_mode == _PlanDashboardMode.branch) {
        final matchingRows = (branchRows ?? [])
            .where(
              (r) =>
                  r['cascade_indicator_key'] == template.indicatorKey ||
                  _branchRowMatchesTemplate(r, template),
            )
            .toList();

        Map<String, dynamic>? mainRow;
        if (matchingRows.isNotEmpty) {
          mainRow = matchingRows.firstWhere(
            (r) =>
                (r['indicator_name'] as String? ?? '').toLowerCase() ==
                template.name.toLowerCase(),
            orElse: () => matchingRows.reduce((a, b) {
              final av =
                  (a[totalCol] as num?)?.toDouble() ??
                  (a[monthlyCol] as num?)?.toDouble() ??
                  0.0;
              final bv =
                  (b[totalCol] as num?)?.toDouble() ??
                  (b[monthlyCol] as num?)?.toDouble() ??
                  0.0;
              return av >= bv ? a : b;
            }),
          );
        }

        double? planValue;
        if (mainRow != null) {
          final totalV = (mainRow[totalCol] as num?)?.toDouble();
          final monthlyV = (mainRow[monthlyCol] as num?)?.toDouble();
          if (totalV != null && totalV > 0) {
            planValue = totalV;
          } else if (monthlyV != null && monthlyV > 0) {
            planValue = monthlyV;
          } else if (totalV != null) {
            planValue = totalV;
          } else if (monthlyV != null) {
            planValue = monthlyV;
          }
        }

        // AGP: ONLY for Deposit and Customer Base (never for other indicators)
        double? agpValue;
        if (planValue != null &&
            !template.isPercentage &&
            _isAgpIndicator(template.indicatorKey)) {
          agpValue = _calcAgp(planValue);
        }

        result.add(
          _KpiViewModel(
            template: template,
            planValue: planValue,
            cascadeValue: 100.0,
            agpValue: agpValue,
            isApplicable: true,
          ),
        );
      } else {
        final matchingRows = (empRows ?? [])
            .where(
              (r) =>
                  r['indicator_key'] == template.indicatorKey ||
                  _empRowMatchesTemplate(r, template),
            )
            .toList();

        Map<String, dynamic>? mainRow;
        if (matchingRows.isNotEmpty) {
          mainRow = matchingRows.first;
        }

        double? planValue;
        double? cascadeValue;
        if (mainRow != null) {
          final v = (mainRow['individual_target'] as num?)?.toDouble();
          if (v != null) planValue = v;
          final c = (mainRow['cascade_percentage'] as num?)?.toDouble();
          if (c != null) cascadeValue = c;
        }

        // AGP: ONLY for Deposit and Customer Base (never for other indicators)
        double? agpValue;
        if (planValue != null &&
            !template.isPercentage &&
            _isAgpIndicator(template.indicatorKey)) {
          agpValue = _calcAgp(planValue);
        }

        result.add(
          _KpiViewModel(
            template: template,
            planValue: planValue,
            cascadeValue: cascadeValue,
            agpValue: agpValue,
            isApplicable: true,
          ),
        );
      }
    }
    return result;
  }

  /// Load mapped amounts from Supabase and sync controllers.
  /// Scoped to current user_id + employee_id + branch_id.
  Future<void> _loadMappedAmounts() async {
    try {
      final amounts = await SupabaseService.instance.getMappedAmounts(
        branchName: _currentBranch,
        planPeriod: _selectedPeriod,
        monthName: _selectedMonth ?? '',
        userId: _user?.id,
        employeeId: _selectedEmployeeUsername ?? _user?.username,
        branchId: _currentBranch,
      );
      if (mounted) {
        setState(() {
          _mappedAmounts = amounts;
        });
      }
    } catch (_) {}
  }

  /// Get or create a TextEditingController for a mapped amount cell.
  TextEditingController _getMappedController(String indicatorKey) {
    if (!_mappedControllers.containsKey(indicatorKey)) {
      final amount = _mappedAmounts[indicatorKey] ?? 0.0;
      final text = amount == 0
          ? ''
          : amount.toStringAsFixed(2).replaceAll(RegExp(r'\.?0+$'), '');
      _mappedControllers[indicatorKey] = TextEditingController(text: text);
    }
    return _mappedControllers[indicatorKey]!;
  }

  /// Save a mapped amount to Supabase — kept for backward compatibility.
  Future<void> _saveMappedAmount(String indicatorKey, String rawText) async {
    final amount = double.tryParse(rawText.replaceAll(',', '')) ?? 0.0;
    if (mounted) {
      setState(() {
        _mappedAmounts[indicatorKey] = amount;
        _savingKeys.add(indicatorKey);
      });
    }
    try {
      await SupabaseService.instance.saveMappedAmount(
        branchName: _currentBranch,
        planPeriod: _selectedPeriod,
        monthName: _selectedMonth ?? '',
        indicatorKey: indicatorKey,
        mappedAmount: amount,
        updatedBy: _user?.username,
        userId: _user?.id,
        employeeId: _selectedEmployeeUsername ?? _user?.username,
        branchId: _currentBranch,
      );
    } catch (_) {}
    if (mounted) {
      setState(() => _savingKeys.remove(indicatorKey));
    }
  }

  /// Helper widget for save confirmation info rows.
  Widget _saveInfoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Text(
            '$label: ',
            style: GoogleFonts.inter(
              fontSize: 8.sp,
              fontWeight: FontWeight.bold,
              color: const Color(0xFF1A3A6B),
            ),
          ),
          Expanded(
            child: Text(
              value,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.inter(fontSize: 8.sp, color: Colors.black87),
            ),
          ),
        ],
      ),
    );
  }

  /// Get mapped amount for an indicator key (0.0 if not set).
  double _getMappedAmount(String indicatorKey) =>
      _mappedAmounts[indicatorKey] ?? 0.0;

  /// Compute Total = Mapped Amount + Plan (kept for backward compatibility but not displayed).
  String _formatTotalValue(_KpiViewModel vm) {
    final planRaw = vm.planValue ?? 0.0;
    final mapped = _getMappedAmount(vm.template.indicatorKey);
    if (planRaw == 0 && mapped == 0) return '—';
    double planDisplay = planRaw;
    if (vm.template.isFinancial) planDisplay = planRaw * 1000.0;
    final total = mapped + planDisplay;
    if (vm.template.isPercentage) return '${total.toStringAsFixed(2)}%';
    return _fmtNumber(total);
  }

  // ── Build 10-KPI View Models ──────────────────────────────────────────────
  // CRITICAL: Always returns all 10 KPIs. Missing data = fallback state.
  // Never filters out a KPI because AGP/cascading/plan is null or zero.
  List<_KpiViewModel> _buildKpiViewModels(
    List<Map<String, dynamic>>? branchRows,
    List<Map<String, dynamic>>? empRows,
  ) {
    final List<_KpiViewModel> result = [];
    // For branch mode: use total_* columns (BBF + monthly incremental) as the
    // authoritative branch-level target. This ensures Arsi Negele Branch Plan
    // is never zero because of missing employee-level aggregation.
    final monthlyCol = _kMonthBranchCol[_selectedMonth] ?? 'monthly_july';
    final totalCol = _kMonthTotalCol[_selectedMonth] ?? 'total_july';

    for (final template in _kKpiTemplates) {
      if (_mode == _PlanDashboardMode.branch) {
        // BRANCH MODE: find matching rows by cascade_indicator_key
        final matchingRows = (branchRows ?? [])
            .where(
              (r) =>
                  r['cascade_indicator_key'] == template.indicatorKey ||
                  _branchRowMatchesTemplate(r, template),
            )
            .toList();

        // Find the "main" row — prefer the one with the highest plan value
        // or the canonical name match
        Map<String, dynamic>? mainRow;
        if (matchingRows.isNotEmpty) {
          // For deposit: prefer row named exactly 'Deposit'
          mainRow = matchingRows.firstWhere(
            (r) =>
                (r['indicator_name'] as String? ?? '').toLowerCase() ==
                template.name.toLowerCase(),
            orElse: () => matchingRows.reduce((a, b) {
              // Use total column (BBF + monthly) for comparison
              final av =
                  (a[totalCol] as num?)?.toDouble() ??
                  (a[monthlyCol] as num?)?.toDouble() ??
                  0.0;
              final bv =
                  (b[totalCol] as num?)?.toDouble() ??
                  (b[monthlyCol] as num?)?.toDouble() ??
                  0.0;
              return av >= bv ? a : b;
            }),
          );
        }

        // Sub-rows: all matching rows except the main row
        final subRows = matchingRows.where((r) => r != mainRow).toList();

        // Plan value: use total_* (BBF + monthly) as authoritative branch target.
        // Fall back to monthly_* if total_* is null or zero.
        double? planValue;
        if (mainRow != null) {
          // Try total column first (BBF + monthly incremental)
          final totalV = (mainRow[totalCol] as num?)?.toDouble();
          final monthlyV = (mainRow[monthlyCol] as num?)?.toDouble();
          // Use total if it has a meaningful value, otherwise fall back to monthly
          if (totalV != null && totalV > 0) {
            planValue = totalV;
          } else if (monthlyV != null && monthlyV > 0) {
            planValue = monthlyV;
          } else if (totalV != null) {
            planValue = totalV;
          } else if (monthlyV != null) {
            planValue = monthlyV;
          }
        }

        // AGP: ONLY for Deposit and Customer Base indicators (never for others)
        double? agpValue;
        if (planValue != null &&
            !template.isPercentage &&
            _isAgpIndicator(template.indicatorKey)) {
          agpValue = _calcAgp(planValue);
        }

        // Branch mode: Cascading % = 100% (set as 100.0 to indicate branch level)
        result.add(
          _KpiViewModel(
            template: template,
            planValue: planValue,
            cascadeValue: 100.0, // Branch level: always 100%
            agpValue: agpValue,
            subRows: subRows,
            isApplicable: true,
          ),
        );
      } else {
        // EMPLOYEE MODE: find matching rows by indicator_key
        final matchingRows = (empRows ?? [])
            .where(
              (r) =>
                  r['indicator_key'] == template.indicatorKey ||
                  _empRowMatchesTemplate(r, template),
            )
            .toList();

        Map<String, dynamic>? mainRow;
        if (matchingRows.isNotEmpty) {
          mainRow = matchingRows.first;
        }

        final subRows = matchingRows.length > 1
            ? matchingRows.sublist(1)
            : <Map<String, dynamic>>[];

        double? planValue;
        double? cascadeValue;
        if (mainRow != null) {
          final v = (mainRow['individual_target'] as num?)?.toDouble();
          if (v != null) planValue = v;
          final c = (mainRow['cascade_percentage'] as num?)?.toDouble();
          if (c != null) cascadeValue = c;
        }

        // AGP: ONLY for Deposit and Customer Base indicators (never for others)
        double? agpValue;
        if (planValue != null &&
            !template.isPercentage &&
            _isAgpIndicator(template.indicatorKey)) {
          agpValue = _calcAgp(planValue);
        }

        result.add(
          _KpiViewModel(
            template: template,
            planValue: planValue,
            cascadeValue: cascadeValue,
            agpValue: agpValue,
            subRows: subRows,
            isApplicable: true, // Always true — never hide a KPI
          ),
        );
      }
    }

    return result;
  }

  /// Check if a branch plan row matches a KPI template
  bool _branchRowMatchesTemplate(
    Map<String, dynamic> row,
    _KpiTemplate template,
  ) {
    final key = (row['cascade_indicator_key'] as String? ?? '').toLowerCase();
    final name = (row['indicator_name'] as String? ?? '').toLowerCase();
    final tKey = template.indicatorKey.toLowerCase();
    final tName = template.name.toLowerCase();

    if (key == tKey) return true;
    if (name == tName) return true;

    // Special mappings
    switch (template.indicatorKey) {
      case 'deposit':
        return name.contains('deposit') &&
            !name.contains('incremental') &&
            !name.contains('ifb') &&
            !name.contains('growth');
      case 'customer_base':
        return key == 'customer_base' || name.contains('customer base');
      case 'fcy_generated':
        return key == 'fcy_generated' ||
            name.contains('foreign currency') ||
            name.contains('fcy');
      case 'npl_ratio':
        return name.contains('npl');
      case 'spm_ratio':
        return name.contains('spm') || name.contains('special mention');
      case 'accounts_birr_1000':
        return name.contains('birr 1000') || name.contains('1000');
      case 'new_accounts_birr_50':
        return name.contains('birr 50') || name.contains('50');
      case 'digital_recruitment':
        // Includes both the main digital recruitment row AND the Card Recruitment (ATM Card Issuance) sub-row
        return key == 'digital_recruitment' ||
            key == 'card_requirement' ||
            name.contains('atm card issuance') ||
            name == 'card requirement' ||
            name == 'card issuance';
      case 'digital_activation':
        // Includes both the main digital activation row AND the Card Activation (Active ATM Card) sub-row
        return key == 'digital_activation' ||
            key == 'card_activation' ||
            name.contains('active atm card') ||
            name == 'card activation' ||
            name == 'atm card activation';
      case 'digital_txn_value':
        return key == 'digital_txn_value' ||
            name.contains('dc % value') ||
            name.contains('digital channel trxn (%)');
      case 'digital_txn_volume':
        return key == 'digital_txn_volume' ||
            name.contains('dc % volume') ||
            name.contains('digital channel trxn value growth');
    }
    return false;
  }

  /// Check if an employee plan row matches a KPI template
  bool _empRowMatchesTemplate(Map<String, dynamic> row, _KpiTemplate template) {
    final key = (row['indicator_key'] as String? ?? '').toLowerCase();
    final name = (row['indicator_name'] as String? ?? '').toLowerCase();
    final tKey = template.indicatorKey.toLowerCase();
    final tName = template.name.toLowerCase();

    if (key == tKey) return true;
    if (name == tName) return true;

    switch (template.indicatorKey) {
      case 'deposit':
        return key == 'deposit' || name.contains('deposit');
      case 'customer_base':
        return key == 'customer_base' || name.contains('customer base');
      case 'fcy_generated':
        return key == 'fcy_generated' || name.contains('foreign currency');
      case 'npl_ratio':
        return key == 'npl_ratio' || name.contains('npl');
      case 'spm_ratio':
        return key == 'spm_ratio' || name.contains('spm');
      case 'accounts_birr_1000':
        return key == 'accounts_birr_1000' || name.contains('birr 1000');
      case 'new_accounts_birr_50':
        return key == 'new_accounts_birr_50' || name.contains('birr 50');
      case 'digital_recruitment':
        // Includes both the main digital recruitment row AND the Card Recruitment (ATM Card Issuance) sub-row
        return key == 'digital_recruitment' ||
            key == 'card_requirement' ||
            name.contains('atm card issuance') ||
            name == 'card requirement' ||
            name == 'card issuance';
      case 'digital_activation':
        // Includes both the main digital activation row AND the Card Activation (Active ATM Card) sub-row
        return key == 'digital_activation' ||
            key == 'card_activation' ||
            name.contains('active atm card') ||
            name == 'card activation' ||
            name == 'atm card activation';
      case 'digital_txn_value':
        return key == 'digital_txn_value';
      case 'digital_txn_volume':
        return key == 'digital_txn_volume';
    }
    return false;
  }

  /// Returns a user-friendly display name for a sub-row indicator.
  /// Renames ATM Card Issuance → Card Recruitment, Active ATM Card → Card Activation.
  String _subRowDisplayName(Map<String, dynamic> sub) {
    final rawName = (sub['indicator_name'] as String? ?? '')
        .toLowerCase()
        .trim();
    final rawKey =
        (sub['cascade_indicator_key'] as String? ??
                (sub['indicator_key'] as String? ?? ''))
            .toLowerCase()
            .trim();
    if (rawKey == 'card_requirement' ||
        rawName.contains('atm card issuance') ||
        rawName == 'card requirement' ||
        rawName == 'card issuance') {
      return 'Card Recruitment';
    }
    if (rawKey == 'card_activation' ||
        rawName.contains('active atm card') ||
        rawName == 'card activation' ||
        rawName == 'atm card activation') {
      return 'Card Activation';
    }
    return sub['indicator_name'] as String? ?? '';
  }

  // ── Selector helpers ──────────────────────────────────────────────────────

  void _selectAllStaff() {
    for (final c in _mappedControllers.values) {
      c.dispose();
    }
    setState(() {
      _allStaffMode = true;
      _mode = _PlanDashboardMode.employee;
      _selectedEmployeeUsername = null;
      _selectedEmployeeData = null;
      _showSelector = false;
      _selectorSearch = '';
      _searchController.clear();
      _expandedIndicators.clear();
      _branchRows = [];
      _employeePlanResult = {};
      _kpiViewModels = [];
      _fullYearData = {};
      _allStaffFullYearData = {};
      _allStaffEmployees = [];
      _mappedAmounts = {};
      _mappedControllers.clear();
      // DO NOT force Full Year — preserve user's current month selection
    });
    _loadPlanData();
  }

  void _selectBranch(String branch) {
    // Dispose old controllers before clearing
    for (final c in _mappedControllers.values) {
      c.dispose();
    }
    setState(() {
      _allStaffMode = false;
      _mode = _PlanDashboardMode.branch;
      _selectedBranch = branch;
      _selectedEmployeeUsername = null;
      _selectedEmployeeData = null;
      _showSelector = false;
      _selectorSearch = '';
      _searchController.clear();
      _expandedIndicators.clear();
      // Clear stale data immediately
      _branchRows = [];
      _employeePlanResult = {};
      _kpiViewModels = [];
      _fullYearData = {};
      _allStaffFullYearData = {};
      _allStaffEmployees = [];
      _mappedAmounts = {};
      _mappedControllers.clear();
    });
    _loadPlanData();
  }

  void _selectEmployee(Map<String, dynamic> emp) {
    // Dispose old controllers before clearing
    for (final c in _mappedControllers.values) {
      c.dispose();
    }
    setState(() {
      _allStaffMode = false;
      _mode = _PlanDashboardMode.employee;
      _selectedEmployeeUsername = emp['username'] as String?;
      _selectedEmployeeData = emp;
      _showSelector = false;
      _selectorSearch = '';
      _searchController.clear();
      _expandedIndicators.clear();
      // Clear stale data immediately
      _branchRows = [];
      _employeePlanResult = {};
      _kpiViewModels = [];
      _fullYearData = {};
      _allStaffFullYearData = {};
      _allStaffEmployees = [];
      _mappedAmounts = {};
      _mappedControllers.clear();
    });
    _loadPlanData();
  }

  // ── Total AGP ─────────────────────────────────────────────────────────────
  Map<String, double> _calcTotalAgp() {
    double totalPlan = 0.0;
    double totalAgp = 0.0;
    for (final vm in _kpiViewModels) {
      if (vm.template.isPercentage) continue;
      if (!vm.template.isFinancial) continue;
      final plan = vm.planValue ?? 0.0;
      if (plan > 0) {
        // For financial indicators, apply ×1000 scaling for display
        final displayPlan = plan * 1000.0;
        totalPlan += displayPlan;
        totalAgp += displayPlan * _agpMultiplier;
      }
    }
    return {'totalPlan': totalPlan, 'totalAgp': totalAgp};
  }

  // ── Date formatting ───────────────────────────────────────────────────────
  String _monthAbbr(int month) {
    const abbrs = [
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
    return abbrs[(month - 1).clamp(0, 11)];
  }

  String get _dateStr {
    final now = DateTime.now();
    return '${now.day}-${_monthAbbr(now.month)}-${now.year}';
  }

  // ── Format plan value for display ────────────────────────────────────────
  String _formatPlanValue(_KpiViewModel vm) {
    final v = vm.planValue;
    if (v == null) return '—';
    if (v == 0) return '0';
    if (vm.template.isPercentage) {
      return '${v.toStringAsFixed(2)}%';
    }
    if (vm.template.isFinancial) {
      // Financial values stored in thousands — multiply by 1000 for display
      return _fmtNumber(v * 1000.0);
    }
    return _fmtNumber(v);
  }

  String _formatAgpValue(_KpiViewModel vm) {
    if (vm.template.isPercentage) return '—';
    final v = vm.agpValue;
    if (v == null) return '—';
    if (v == 0) return '0';
    if (vm.template.isFinancial) {
      return _fmtNumber(v * 1000.0);
    }
    return _fmtNumber(v);
  }

  String _formatCascadeValue(_KpiViewModel vm) {
    // BRANCH MODE: Cascading % is always 100% at branch level (per spec)
    if (_mode == _PlanDashboardMode.branch) return '100.00%';
    final c = vm.cascadeValue;
    if (c == null) return '—';
    return '${c.toStringAsFixed(2)}%';
  }

  String _fmtNumber(double v) {
    final bool hasDec = (v - v.truncateToDouble()).abs() >= 0.005;
    final String formatted = hasDec
        ? v.toStringAsFixed(2)
        : v.truncate().toString();
    final parts = formatted.split('.');
    final intPart = parts[0];
    final decPart = parts.length > 1 ? '.${parts[1]}' : '';
    final buffer = StringBuffer();
    final absInt = intPart.startsWith('-') ? intPart.substring(1) : intPart;
    final prefix = intPart.startsWith('-') ? '-' : '';
    for (int i = 0; i < absInt.length; i++) {
      if (i > 0 && (absInt.length - i) % 3 == 0) buffer.write(',');
      buffer.write(absInt[i]);
    }
    return '$prefix${buffer.toString()}$decPart';
  }

  String _formatSubPlan(Map<String, dynamic> sub, _KpiTemplate template) {
    double v;
    if (_mode == _PlanDashboardMode.branch) {
      final col = _kMonthBranchCol[_selectedMonth] ?? 'monthly_july';
      v = (sub[col] as num?)?.toDouble() ?? 0.0;
      if (template.isFinancial) v = v * 1000.0;
    } else {
      v = (sub['individual_target'] as num?)?.toDouble() ?? 0.0;
      if (template.isFinancial) v = v * 1000.0;
    }
    if (v == 0) return '0';
    if (template.isPercentage) return '${v.toStringAsFixed(2)}%';
    return _fmtNumber(v);
  }

  String _formatSubAgp(Map<String, dynamic> sub, _KpiTemplate template) {
    if (template.isPercentage) return '—';
    double v;
    if (_mode == _PlanDashboardMode.branch) {
      final col = _kMonthBranchCol[_selectedMonth] ?? 'monthly_july';
      v = (sub[col] as num?)?.toDouble() ?? 0.0;
      if (template.isFinancial) v = v * 1000.0;
    } else {
      v = (sub['individual_target'] as num?)?.toDouble() ?? 0.0;
      if (template.isFinancial) v = v * 1000.0;
    }
    if (v == 0) return '0';
    return _fmtNumber(v * _agpMultiplier);
  }

  // ── Export ────────────────────────────────────────────────────────────────
  Future<void> _exportDashboard(String format) async {
    setState(() {
      _isCapturing = true;
      _exportingFormat = format;
    });
    final bool isFullYear = _selectedMonth == 'Full Year (July–June)';
    final bool isAllStaffSingleMonth =
        _allStaffMode && !isFullYear && _selectedMonth != null;
    try {
      if (format == 'pdf') {
        Uint8List? bytes;
        if (isFullYear && _allStaffMode) {
          bytes = await _buildAllStaffFullYearPdf();
        } else if (isAllStaffSingleMonth) {
          bytes = await _buildAllStaffSingleMonthPdf();
        } else if (isFullYear) {
          bytes = await _buildFullYearPdf();
        } else {
          bytes = await _buildDashboardPdf();
        }
        if (bytes == null) throw Exception('Failed to generate PDF');
        await saveOrShareFile(
          bytes: bytes,
          fileName: isFullYear
              ? 'plan_dashboard_${_displayName.replaceAll(' ', '_')}_FullYear.pdf'
              : 'plan_dashboard_${_displayName.replaceAll(' ', '_')}_${_selectedMonth ?? ''}.pdf',
          mimeType: 'application/pdf',
          shareText: isFullYear
              ? 'Full Year Plan Dashboard — $_displayName | $_selectedPeriod'
              : 'Plan Dashboard PDF — $_displayName | $_selectedPeriod | ${_selectedMonth ?? ''}',
        );
      } else if (format == 'excel') {
        Uint8List? bytes;
        if (isFullYear && _allStaffMode) {
          bytes = await _buildAllStaffFullYearExcel();
        } else if (isAllStaffSingleMonth) {
          bytes = await _buildAllStaffSingleMonthExcel();
        } else if (isFullYear) {
          bytes = await _buildDashboardExcel();
        } else {
          bytes = await _buildDashboardExcel();
        }
        if (bytes == null) throw Exception('Failed to generate Excel');
        await saveOrShareFile(
          bytes: bytes,
          fileName: isFullYear
              ? 'plan_dashboard_${_displayName.replaceAll(' ', '_')}_FullYear.xlsx'
              : 'plan_dashboard_${_displayName.replaceAll(' ', '_')}_${_selectedMonth ?? ''}.xlsx',
          mimeType:
              'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
          shareText: isFullYear
              ? 'Full Year Plan Dashboard Excel — $_displayName | $_selectedPeriod'
              : 'Plan Dashboard Excel — $_displayName | $_selectedPeriod | ${_selectedMonth ?? ''}',
        );
      } else {
        // screenshot or png — both use the same high-res canvas
        Uint8List? pngBytes;
        if (isFullYear && _allStaffMode) {
          pngBytes = await _buildAllStaffFullYearPng();
        } else if (isAllStaffSingleMonth) {
          pngBytes = await _buildAllStaffSingleMonthPng();
        } else if (isFullYear) {
          pngBytes = await _buildFullYearPng();
        } else {
          pngBytes = await _buildDashboardPng();
        }
        if (pngBytes == null) throw Exception('Failed to generate image');
        final String label = format == 'screenshot' ? 'Screenshot' : 'PNG';
        final String cleanBranch = _displayName
            .replaceAll(RegExp(r'[^\w\s]'), '')
            .trim()
            .replaceAll(RegExp(r'\s+'), '_');
        final String pngFileName = isFullYear
            ? 'Plan_Dashboard_FullYear_$cleanBranch.png'
            : (format == 'screenshot'
                  ? 'Plan_Dashboard_Screenshot_$cleanBranch.png'
                  : 'Plan_Dashboard_$cleanBranch.png');
        await saveOrShareFile(
          bytes: pngBytes,
          fileName: pngFileName,
          mimeType: 'image/png',
          shareText: isFullYear
              ? 'Full Year Plan Dashboard $label — $_displayName | $_selectedPeriod'
              : 'Plan Dashboard $label — $_displayName | $_selectedPeriod | ${_selectedMonth ?? ''}',
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Export failed: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isCapturing = false;
          _exportingFormat = null;
        });
      }
    }
  }

  // Legacy wrapper kept for backward compatibility
  Future<void> _captureAndShare() => _exportDashboard('png');

  Future<Uint8List?> _buildDashboardPng() async {
    // High-resolution export: scale=4 for crisp output (~216 DPI equivalent)
    const double scale = 4.0;
    const double canvasW = 1124.0; // wider to accommodate Signature column
    const double rowH = 38.0;
    const double titleBarH = 52.0;
    const double metaRowH = 44.0;
    const double colHeaderH = 40.0;

    // Column widths: SN=83, Indicator=280, Cascading=180, Plan=180, AGP=180, Signature=200
    const double outerPad = 3.0;
    const double tableW = canvasW - outerPad * 2;
    const double snW = 83.0;
    const double indW = 280.0;
    const double casW = 180.0;
    const double planW = 180.0;
    const double agpW = 180.0;
    const double sigW = tableW - snW - indW - casW - planW - agpW;

    // Column X positions
    const double snX = outerPad;
    const double indX = snX + snW;
    const double casX = indX + indW;
    const double planX = casX + casW;
    const double agpX = planX + planW;
    const double sigX = agpX + agpW;

    // Count ALL rows including expanded sub-rows
    int totalRows = _kpiViewModels.length;
    for (final vm in _kpiViewModels) {
      if (_expandedIndicators.contains(vm.template.indicatorKey)) {
        totalRows += vm.subRows.length;
      }
    }
    final agpTotals = _calcTotalAgp();
    final bool hasTotalRow = agpTotals['totalPlan']! > 0;

    const double footerH = 32.0;
    final double totalHeight =
        titleBarH +
        metaRowH +
        colHeaderH +
        (totalRows * rowH) +
        (hasTotalRow ? rowH : 0) +
        footerH +
        outerPad * 2;

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(
      recorder,
      Rect.fromLTWH(0, 0, canvasW * scale, totalHeight * scale),
    );

    canvas.scale(scale, scale);

    // White background
    canvas.drawRect(
      Rect.fromLTWH(0, 0, canvasW, totalHeight),
      Paint()..color = const Color(0xFFFFFFFF),
    );

    // Outer black border
    canvas.drawRect(
      Rect.fromLTWH(0, 0, canvasW, totalHeight),
      Paint()
        ..color = Colors.black
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.0,
    );

    double y = outerPad;

    // ── 1. ORANGE TITLE BAR ────────────────────────────────────────────────
    canvas.drawRect(
      Rect.fromLTWH(outerPad, y, tableW, titleBarH),
      Paint()..color = const Color(0xFFE58A1F),
    );
    final titleStyle = ui.TextStyle(
      color: Colors.white,
      fontSize: 20,
      fontWeight: FontWeight.w700,
      fontFamily: 'sans-serif',
    );
    canvas.drawParagraph(
      _buildParagraph(
        'Plan Display Dashboard',
        titleStyle,
        tableW - 16,
        align: ui.TextAlign.center,
      ),
      Offset(outerPad + 8, y + (titleBarH - 22) / 2),
    );
    y += titleBarH;

    // ── 2. BLUE METADATA ROW ───────────────────────────────────────────────
    canvas.drawRect(
      Rect.fromLTWH(outerPad, y, tableW, metaRowH),
      Paint()..color = const Color(0xFF4472C4),
    );
    final metaStyle = ui.TextStyle(
      color: Colors.white,
      fontSize: 15,
      fontWeight: FontWeight.w700,
      fontFamily: 'sans-serif',
    );
    final metaColW = tableW / 3;
    canvas.drawLine(
      Offset(outerPad + metaColW, y),
      Offset(outerPad + metaColW, y + metaRowH),
      Paint()
        ..color = Colors.white.withAlpha(80)
        ..strokeWidth = 1.0,
    );
    canvas.drawLine(
      Offset(outerPad + metaColW * 2, y),
      Offset(outerPad + metaColW * 2, y + metaRowH),
      Paint()
        ..color = Colors.white.withAlpha(80)
        ..strokeWidth = 1.0,
    );
    canvas.drawParagraph(
      _buildParagraph(
        _displayName,
        metaStyle,
        metaColW - 8,
        align: ui.TextAlign.center,
      ),
      Offset(outerPad + 4, y + (metaRowH - 18) / 2),
    );
    canvas.drawParagraph(
      _buildParagraph(
        _displayBranch,
        metaStyle,
        metaColW - 8,
        align: ui.TextAlign.center,
      ),
      Offset(outerPad + metaColW + 4, y + (metaRowH - 18) / 2),
    );
    canvas.drawParagraph(
      _buildParagraph(
        _dateStr,
        metaStyle,
        metaColW - 8,
        align: ui.TextAlign.center,
      ),
      Offset(outerPad + metaColW * 2 + 4, y + (metaRowH - 18) / 2),
    );
    y += metaRowH;

    // ── 3. COLUMN HEADER ──────────────────────────────────────────────────
    canvas.drawRect(
      Rect.fromLTWH(outerPad, y, tableW, colHeaderH),
      Paint()..color = Colors.white,
    );
    canvas.drawLine(
      Offset(outerPad, y),
      Offset(outerPad + tableW, y),
      Paint()
        ..color = Colors.black
        ..strokeWidth = 1.5,
    );
    canvas.drawLine(
      Offset(outerPad, y + colHeaderH),
      Offset(outerPad + tableW, y + colHeaderH),
      Paint()
        ..color = Colors.black
        ..strokeWidth = 2.0,
    );

    final hStyle = ui.TextStyle(
      color: Colors.black,
      fontSize: 14,
      fontWeight: FontWeight.w900,
      fontFamily: 'sans-serif',
    );
    final blackDivider = Paint()
      ..color = Colors.black
      ..strokeWidth = 1.0;

    canvas.drawLine(
      Offset(indX, y),
      Offset(indX, y + colHeaderH),
      blackDivider,
    );
    canvas.drawLine(
      Offset(casX, y),
      Offset(casX, y + colHeaderH),
      blackDivider,
    );
    canvas.drawLine(
      Offset(planX, y),
      Offset(planX, y + colHeaderH),
      blackDivider,
    );
    canvas.drawLine(
      Offset(agpX, y),
      Offset(agpX, y + colHeaderH),
      blackDivider,
    );
    canvas.drawLine(
      Offset(sigX, y),
      Offset(sigX, y + colHeaderH),
      blackDivider,
    );

    canvas.drawParagraph(
      _buildParagraph('S.N.', hStyle, snW - 4, align: ui.TextAlign.center),
      Offset(snX + 2, y + (colHeaderH - 16) / 2),
    );
    canvas.drawParagraph(
      _buildParagraph('Performance Indicator', hStyle, indW - 8),
      Offset(indX + 4, y + (colHeaderH - 16) / 2),
    );
    canvas.drawParagraph(
      _buildParagraph(
        'Cascading %age',
        hStyle,
        casW - 6,
        align: ui.TextAlign.center,
      ),
      Offset(casX + 3, y + (colHeaderH - 16) / 2),
    );
    canvas.drawParagraph(
      _buildParagraph(
        '${_selectedMonth ?? ''} Plan',
        hStyle,
        planW - 6,
        align: ui.TextAlign.center,
      ),
      Offset(planX + 3, y + (colHeaderH - 16) / 2),
    );
    canvas.drawParagraph(
      _buildParagraph('AGP', hStyle, agpW - 6, align: ui.TextAlign.center),
      Offset(agpX + 3, y + (colHeaderH - 16) / 2),
    );
    canvas.drawParagraph(
      _buildParagraph(
        'Signature',
        hStyle,
        sigW - 6,
        align: ui.TextAlign.center,
      ),
      Offset(sigX + 3, y + (colHeaderH - 16) / 2),
    );
    y += colHeaderH;

    // ── 4. TABLE ROWS ──────────────────────────────────────────────────────
    final cellStyle = ui.TextStyle(
      color: Colors.black,
      fontSize: 13,
      fontWeight: FontWeight.w800,
      fontFamily: 'sans-serif',
    );
    final snStyle = ui.TextStyle(
      color: Colors.black,
      fontSize: 13,
      fontWeight: FontWeight.w900,
      fontFamily: 'sans-serif',
    );
    final rowBorderPaint = Paint()
      ..color = Colors.black
      ..strokeWidth = 0.8;

    int sn = 1;
    for (final vm in _kpiViewModels) {
      final isExpanded = _expandedIndicators.contains(vm.template.indicatorKey);
      canvas.drawRect(
        Rect.fromLTWH(outerPad, y, tableW, rowH),
        Paint()..color = Colors.white,
      );
      canvas.drawRect(
        Rect.fromLTWH(snX, y, snW, rowH),
        Paint()..color = const Color(0xFFE58A1F),
      );
      canvas.drawLine(Offset(indX, y), Offset(indX, y + rowH), blackDivider);
      canvas.drawLine(Offset(casX, y), Offset(casX, y + rowH), blackDivider);
      canvas.drawLine(Offset(planX, y), Offset(planX, y + rowH), blackDivider);
      canvas.drawLine(Offset(agpX, y), Offset(agpX, y + rowH), blackDivider);
      canvas.drawLine(Offset(sigX, y), Offset(sigX, y + rowH), blackDivider);
      canvas.drawParagraph(
        _buildParagraph('$sn', snStyle, snW - 4, align: ui.TextAlign.center),
        Offset(snX + 2, y + (rowH - 15) / 2),
      );
      canvas.drawParagraph(
        _buildParagraph(vm.template.name, cellStyle, indW - 8),
        Offset(indX + 4, y + (rowH - 15) / 2),
      );
      canvas.drawParagraph(
        _buildParagraph(
          _formatCascadeValue(vm),
          cellStyle,
          casW - 6,
          align: ui.TextAlign.center,
        ),
        Offset(casX + 3, y + (rowH - 15) / 2),
      );
      canvas.drawParagraph(
        _buildParagraph(
          _formatPlanValue(vm),
          cellStyle,
          planW - 6,
          align: ui.TextAlign.center,
        ),
        Offset(planX + 3, y + (rowH - 15) / 2),
      );
      canvas.drawParagraph(
        _buildParagraph(
          _formatAgpValue(vm),
          cellStyle,
          agpW - 6,
          align: ui.TextAlign.center,
        ),
        Offset(agpX + 3, y + (rowH - 15) / 2),
      );
      // Signature cell — blank
      canvas.drawLine(
        Offset(outerPad, y + rowH),
        Offset(outerPad + tableW, y + rowH),
        rowBorderPaint,
      );
      y += rowH;

      if (isExpanded) {
        for (final sub in vm.subRows) {
          canvas.drawRect(
            Rect.fromLTWH(outerPad, y, tableW, rowH),
            Paint()..color = Colors.white,
          );
          canvas.drawRect(
            Rect.fromLTWH(snX, y, snW, rowH),
            Paint()..color = const Color(0xFFE58A1F),
          );
          canvas.drawLine(
            Offset(indX, y),
            Offset(indX, y + rowH),
            blackDivider,
          );
          canvas.drawLine(
            Offset(casX, y),
            Offset(casX, y + rowH),
            blackDivider,
          );
          canvas.drawLine(
            Offset(planX, y),
            Offset(planX, y + rowH),
            blackDivider,
          );
          canvas.drawLine(
            Offset(agpX, y),
            Offset(agpX, y + rowH),
            blackDivider,
          );
          canvas.drawLine(
            Offset(sigX, y),
            Offset(sigX, y + rowH),
            blackDivider,
          );
          final subStyle = ui.TextStyle(
            color: Colors.black,
            fontSize: 12,
            fontWeight: FontWeight.w700,
            fontFamily: 'sans-serif',
          );
          canvas.drawParagraph(
            _buildParagraph(
              '  • ${_subRowDisplayName(sub)}',
              subStyle,
              indW - 8,
            ),
            Offset(indX + 4, y + (rowH - 14) / 2),
          );
          canvas.drawParagraph(
            _buildParagraph(
              _formatSubPlan(sub, vm.template),
              subStyle,
              planW - 6,
              align: ui.TextAlign.center,
            ),
            Offset(planX + 3, y + (rowH - 14) / 2),
          );
          canvas.drawParagraph(
            _buildParagraph(
              _formatSubAgp(sub, vm.template),
              subStyle,
              agpW - 6,
              align: ui.TextAlign.center,
            ),
            Offset(agpX + 3, y + (rowH - 14) / 2),
          );
          canvas.drawLine(
            Offset(outerPad, y + rowH),
            Offset(outerPad + tableW, y + rowH),
            rowBorderPaint,
          );
          y += rowH;
        }
      }
      sn++;
    }

    // ── 5. TOTAL AGP ROW ───────────────────────────────────────────────────
    if (hasTotalRow) {
      canvas.drawRect(
        Rect.fromLTWH(outerPad, y, tableW, rowH),
        Paint()..color = Colors.white,
      );
      canvas.drawLine(
        Offset(outerPad, y),
        Offset(outerPad + tableW, y),
        Paint()
          ..color = Colors.black
          ..strokeWidth = 2.0,
      );
      canvas.drawLine(Offset(planX, y), Offset(planX, y + rowH), blackDivider);
      canvas.drawLine(Offset(agpX, y), Offset(agpX, y + rowH), blackDivider);
      canvas.drawLine(Offset(sigX, y), Offset(sigX, y + rowH), blackDivider);
      final totalLabelStyle = ui.TextStyle(
        color: Colors.black,
        fontSize: 16,
        fontWeight: FontWeight.w900,
        fontFamily: 'sans-serif',
      );
      final totalValueStyle = ui.TextStyle(
        color: Colors.black,
        fontSize: 14,
        fontWeight: FontWeight.w800,
        fontFamily: 'sans-serif',
      );
      canvas.drawParagraph(
        _buildParagraph(
          'Total AGP',
          totalLabelStyle,
          snW + indW + casW - 8,
          align: ui.TextAlign.center,
        ),
        Offset(snX + 4, y + (rowH - 18) / 2),
      );
      canvas.drawParagraph(
        _buildParagraph(
          _fmtNumber(agpTotals['totalPlan']!),
          totalValueStyle,
          planW - 6,
          align: ui.TextAlign.center,
        ),
        Offset(planX + 3, y + (rowH - 16) / 2),
      );
      canvas.drawParagraph(
        _buildParagraph(
          _fmtNumber(agpTotals['totalAgp']!),
          totalValueStyle,
          agpW - 6,
          align: ui.TextAlign.center,
        ),
        Offset(agpX + 3, y + (rowH - 16) / 2),
      );
      canvas.drawLine(
        Offset(outerPad, y + rowH),
        Offset(outerPad + tableW, y + rowH),
        Paint()
          ..color = Colors.black
          ..strokeWidth = 1.0,
      );
      y += rowH;
    }

    // ── 6. FOOTER ──────────────────────────────────────────────────────────
    canvas.drawRect(
      Rect.fromLTWH(outerPad, y, tableW, footerH),
      Paint()..color = Colors.white,
    );
    canvas.drawLine(
      Offset(outerPad, y),
      Offset(outerPad + tableW, y),
      Paint()
        ..color = const Color(0xFFD9E8F5)
        ..strokeWidth = 1.0,
    );
    canvas.drawParagraph(
      _buildParagraph(
        'CONFIDENTIAL INTERNAL DOCUMENT  |  $_selectedPeriod  |  ${_selectedMonth ?? ''}',
        ui.TextStyle(
          color: const Color(0xFF0F1B29),
          fontSize: 10,
          fontWeight: FontWeight.w600,
          fontFamily: 'sans-serif',
        ),
        tableW - 16,
        align: ui.TextAlign.center,
      ),
      Offset(outerPad + 8, y + (footerH - 12) / 2),
    );

    final picture = recorder.endRecording();
    final img = await picture.toImage(
      (canvasW * scale).toInt(),
      (totalHeight * scale).toInt(),
    );
    final byteData = await img.toByteData(format: ui.ImageByteFormat.png);
    return byteData?.buffer.asUint8List();
  }

  // ── Build Dashboard PDF ───────────────────────────────────────────────────
  Future<Uint8List?> _buildDashboardPdf() async {
    try {
      final agpTotals = _calcTotalAgp();
      final document = sfpdf.PdfDocument();
      document.pageSettings.orientation = sfpdf.PdfPageOrientation.landscape;
      document.pageSettings.margins.all = 18;

      final navyBrush = sfpdf.PdfSolidBrush(sfpdf.PdfColor(15, 27, 41));
      final orangeBrush = sfpdf.PdfSolidBrush(sfpdf.PdfColor(232, 119, 34));
      final snOrangeBrush = sfpdf.PdfSolidBrush(sfpdf.PdfColor(243, 156, 18));
      final iceBlue = sfpdf.PdfSolidBrush(sfpdf.PdfColor(217, 232, 245));
      final whiteBrush = sfpdf.PdfSolidBrush(sfpdf.PdfColor(255, 255, 255));
      final blackBrush = sfpdf.PdfSolidBrush(sfpdf.PdfColor(0, 0, 0));
      final navyTextBrush = sfpdf.PdfSolidBrush(sfpdf.PdfColor(15, 27, 41));
      final goldBrush = sfpdf.PdfSolidBrush(sfpdf.PdfColor(255, 215, 0));
      final rowOdd = sfpdf.PdfSolidBrush(sfpdf.PdfColor(245, 248, 251));
      final rowEven = sfpdf.PdfSolidBrush(sfpdf.PdfColor(255, 255, 255));

      final metaBoldFont = sfpdf.PdfStandardFont(
        sfpdf.PdfFontFamily.helvetica,
        10,
        style: sfpdf.PdfFontStyle.bold,
      );
      final headerFont = sfpdf.PdfStandardFont(
        sfpdf.PdfFontFamily.helvetica,
        10,
        style: sfpdf.PdfFontStyle.bold,
      );
      final cellBoldFont = sfpdf.PdfStandardFont(
        sfpdf.PdfFontFamily.helvetica,
        10,
        style: sfpdf.PdfFontStyle.bold,
      );
      final footerFont = sfpdf.PdfStandardFont(
        sfpdf.PdfFontFamily.helvetica,
        9,
        style: sfpdf.PdfFontStyle.bold,
      );

      const double rowH = 26.0;
      const double colHeaderH = 30.0;
      const double topHeaderH = 50.0;
      const double subHeaderH = 30.0;

      void drawPageContent(
        sfpdf.PdfPage page,
        List<_KpiViewModel> pageVms,
        bool isFirst,
        bool isLast,
      ) {
        final g = page.graphics;
        final pageWidth = page.getClientSize().width;
        final pageHeight = page.getClientSize().height;
        final tableW = pageWidth;

        final snW = tableW * 0.05;
        final indW = tableW * 0.30;
        final casW = tableW * 0.15;
        final planW = tableW * 0.17;
        final agpW = tableW * 0.17;
        final sigW = tableW * 0.16; // Signature column

        double y = 0;

        if (isFirst) {
          g.drawRectangle(
            brush: navyBrush,
            bounds: Rect.fromLTWH(0, y, tableW, topHeaderH),
          );
          final colSec = tableW / 3;
          g.drawString(
            _displayName,
            metaBoldFont,
            brush: whiteBrush,
            bounds: Rect.fromLTWH(4, y + 4, colSec - 8, topHeaderH - 8),
            format: sfpdf.PdfStringFormat(
              alignment: sfpdf.PdfTextAlignment.center,
              lineAlignment: sfpdf.PdfVerticalAlignment.middle,
            ),
          );
          g.drawString(
            _displayBranch,
            metaBoldFont,
            brush: whiteBrush,
            bounds: Rect.fromLTWH(
              colSec + 4,
              y + 4,
              colSec - 8,
              topHeaderH - 8,
            ),
            format: sfpdf.PdfStringFormat(
              alignment: sfpdf.PdfTextAlignment.center,
              lineAlignment: sfpdf.PdfVerticalAlignment.middle,
            ),
          );
          g.drawString(
            _dateStr,
            metaBoldFont,
            brush: whiteBrush,
            bounds: Rect.fromLTWH(
              colSec * 2 + 4,
              y + 4,
              colSec - 8,
              topHeaderH - 8,
            ),
            format: sfpdf.PdfStringFormat(
              alignment: sfpdf.PdfTextAlignment.center,
              lineAlignment: sfpdf.PdfVerticalAlignment.middle,
            ),
          );
          y += topHeaderH;

          g.drawRectangle(
            brush: orangeBrush,
            bounds: Rect.fromLTWH(0, y, tableW, subHeaderH),
          );
          g.drawString(
            'Plan Display Dashboard',
            metaBoldFont,
            brush: whiteBrush,
            bounds: Rect.fromLTWH(4, y + 4, colSec - 8, subHeaderH - 8),
            format: sfpdf.PdfStringFormat(
              alignment: sfpdf.PdfTextAlignment.center,
              lineAlignment: sfpdf.PdfVerticalAlignment.middle,
            ),
          );
          g.drawString(
            _displayPosition,
            metaBoldFont,
            brush: whiteBrush,
            bounds: Rect.fromLTWH(
              colSec + 4,
              y + 4,
              colSec - 8,
              subHeaderH - 8,
            ),
            format: sfpdf.PdfStringFormat(
              alignment: sfpdf.PdfTextAlignment.center,
              lineAlignment: sfpdf.PdfVerticalAlignment.middle,
            ),
          );
          g.drawString(
            _selectedMonth ?? '',
            metaBoldFont,
            brush: whiteBrush,
            bounds: Rect.fromLTWH(
              colSec * 2 + 4,
              y + 4,
              colSec - 8,
              subHeaderH - 8,
            ),
            format: sfpdf.PdfStringFormat(
              alignment: sfpdf.PdfTextAlignment.center,
              lineAlignment: sfpdf.PdfVerticalAlignment.middle,
            ),
          );
          y += subHeaderH;
        }

        g.drawRectangle(
          brush: iceBlue,
          bounds: Rect.fromLTWH(0, y, tableW, colHeaderH),
        );
        double cx = 0;
        g.drawString(
          'S.N.',
          headerFont,
          brush: navyTextBrush,
          bounds: Rect.fromLTWH(cx + 2, y + 4, snW - 4, colHeaderH - 8),
          format: sfpdf.PdfStringFormat(
            alignment: sfpdf.PdfTextAlignment.center,
          ),
        );
        cx += snW;
        g.drawString(
          'Performance Indicator',
          headerFont,
          brush: navyTextBrush,
          bounds: Rect.fromLTWH(cx + 2, y + 4, indW - 4, colHeaderH - 8),
        );
        cx += indW;
        g.drawString(
          'Cascading %age',
          headerFont,
          brush: navyTextBrush,
          bounds: Rect.fromLTWH(cx + 2, y + 4, casW - 4, colHeaderH - 8),
          format: sfpdf.PdfStringFormat(
            alignment: sfpdf.PdfTextAlignment.center,
          ),
        );
        cx += casW;
        g.drawString(
          '${_selectedMonth ?? ''} Plan',
          headerFont,
          brush: navyTextBrush,
          bounds: Rect.fromLTWH(cx + 2, y + 4, planW - 4, colHeaderH - 8),
          format: sfpdf.PdfStringFormat(
            alignment: sfpdf.PdfTextAlignment.center,
          ),
        );
        cx += planW;
        g.drawString(
          'AGP',
          headerFont,
          brush: navyTextBrush,
          bounds: Rect.fromLTWH(cx + 2, y + 4, agpW - 4, colHeaderH - 8),
          format: sfpdf.PdfStringFormat(
            alignment: sfpdf.PdfTextAlignment.center,
          ),
        );
        cx += agpW;
        g.drawString(
          'Signature',
          headerFont,
          brush: navyTextBrush,
          bounds: Rect.fromLTWH(cx + 2, y + 4, sigW - 4, colHeaderH - 8),
          format: sfpdf.PdfStringFormat(
            alignment: sfpdf.PdfTextAlignment.center,
          ),
        );
        y += colHeaderH;

        int sn = isFirst ? 1 : 1;
        if (!isFirst) {
          final allVms = _kpiViewModels;
          final startIdx = allVms.length - pageVms.length;
          sn = startIdx + 1;
        }

        for (final vm in pageVms) {
          if (y + rowH > pageHeight - 20) break;
          final rowBrush = sn % 2 == 1 ? rowOdd : rowEven;
          g.drawRectangle(
            brush: rowBrush,
            bounds: Rect.fromLTWH(0, y, tableW, rowH),
          );
          g.drawRectangle(
            brush: snOrangeBrush,
            bounds: Rect.fromLTWH(0, y, snW, rowH),
          );

          cx = 0;
          g.drawString(
            '$sn',
            cellBoldFont,
            brush: blackBrush,
            bounds: Rect.fromLTWH(cx + 2, y + 4, snW - 4, rowH - 8),
            format: sfpdf.PdfStringFormat(
              alignment: sfpdf.PdfTextAlignment.center,
            ),
          );
          cx += snW;
          g.drawString(
            vm.template.name,
            cellBoldFont,
            brush: blackBrush,
            bounds: Rect.fromLTWH(cx + 2, y + 4, indW - 4, rowH - 8),
          );
          cx += indW;
          g.drawString(
            _formatCascadeValue(vm),
            cellBoldFont,
            brush: blackBrush,
            bounds: Rect.fromLTWH(cx + 2, y + 4, casW - 4, rowH - 8),
            format: sfpdf.PdfStringFormat(
              alignment: sfpdf.PdfTextAlignment.center,
            ),
          );
          cx += casW;
          g.drawString(
            _formatPlanValue(vm),
            cellBoldFont,
            brush: blackBrush,
            bounds: Rect.fromLTWH(cx + 2, y + 4, planW - 4, rowH - 8),
            format: sfpdf.PdfStringFormat(
              alignment: sfpdf.PdfTextAlignment.center,
            ),
          );
          cx += planW;
          g.drawString(
            _formatAgpValue(vm),
            cellBoldFont,
            brush: blackBrush,
            bounds: Rect.fromLTWH(cx + 2, y + 4, agpW - 4, rowH - 8),
            format: sfpdf.PdfStringFormat(
              alignment: sfpdf.PdfTextAlignment.center,
            ),
          );
          // Signature cell — blank (leave empty for handwritten signature)

          g.drawLine(
            sfpdf.PdfPen(sfpdf.PdfColor(176, 196, 216), width: 0.8),
            Offset(0, y + rowH),
            Offset(tableW, y + rowH),
          );
          g.drawLine(
            sfpdf.PdfPen(sfpdf.PdfColor(176, 196, 216), width: 0.8),
            Offset(snW, y),
            Offset(snW, y + rowH),
          );
          g.drawLine(
            sfpdf.PdfPen(sfpdf.PdfColor(176, 196, 216), width: 0.8),
            Offset(snW + indW, y),
            Offset(snW + indW, y + rowH),
          );
          g.drawLine(
            sfpdf.PdfPen(sfpdf.PdfColor(176, 196, 216), width: 0.8),
            Offset(snW + indW + casW, y),
            Offset(snW + indW + casW, y + rowH),
          );
          g.drawLine(
            sfpdf.PdfPen(sfpdf.PdfColor(176, 196, 216), width: 0.8),
            Offset(snW + indW + casW + planW, y),
            Offset(snW + indW + casW + planW, y + rowH),
          );
          g.drawLine(
            sfpdf.PdfPen(sfpdf.PdfColor(176, 196, 216), width: 0.8),
            Offset(snW + indW + casW + planW + agpW, y),
            Offset(snW + indW + casW + planW + agpW, y + rowH),
          );
          y += rowH;
          sn++;
        }

        if (isLast &&
            agpTotals['totalPlan']! > 0 &&
            y + rowH <= pageHeight - 20) {
          g.drawRectangle(
            brush: navyBrush,
            bounds: Rect.fromLTWH(0, y, tableW, rowH),
          );
          cx = snW;
          g.drawString(
            'Total AGP (Financial)',
            cellBoldFont,
            brush: whiteBrush,
            bounds: Rect.fromLTWH(cx + 2, y + 4, indW + casW - 4, rowH - 8),
          );
          cx += indW + casW;
          g.drawString(
            _fmtNumber(agpTotals['totalPlan']!),
            cellBoldFont,
            brush: whiteBrush,
            bounds: Rect.fromLTWH(cx + 2, y + 4, planW - 4, rowH - 8),
            format: sfpdf.PdfStringFormat(
              alignment: sfpdf.PdfTextAlignment.center,
            ),
          );
          cx += planW;
          g.drawString(
            _fmtNumber(agpTotals['totalAgp']!),
            cellBoldFont,
            brush: goldBrush,
            bounds: Rect.fromLTWH(cx + 2, y + 4, agpW - 4, rowH - 8),
            format: sfpdf.PdfStringFormat(
              alignment: sfpdf.PdfTextAlignment.center,
            ),
          );
          y += rowH;
        }

        g.drawString(
          'CONFIDENTIAL INTERNAL DOCUMENT  |  $_selectedPeriod  |  ${_selectedMonth ?? ''}',
          footerFont,
          brush: navyTextBrush,
          bounds: Rect.fromLTWH(0, pageHeight - 18, tableW, 16),
          format: sfpdf.PdfStringFormat(
            alignment: sfpdf.PdfTextAlignment.center,
          ),
        );
      }

      const double firstPageAvailH =
          841.89 * 0.7 - topHeaderH - subHeaderH - colHeaderH - 20 - 20;
      const double otherPageAvailH = 841.89 * 0.7 - colHeaderH - 20 - 20;
      final int rowsPerFirst = (firstPageAvailH / rowH).floor().clamp(1, 999);
      final int rowsPerOther = (otherPageAvailH / rowH).floor().clamp(1, 999);

      final allVms = _kpiViewModels;
      if (allVms.isEmpty) {
        document.pages.add();
      } else if (allVms.length <= rowsPerFirst) {
        final page = document.pages.add();
        drawPageContent(page, allVms, true, true);
      } else {
        final firstPage = document.pages.add();
        drawPageContent(
          firstPage,
          allVms.sublist(0, rowsPerFirst),
          true,
          false,
        );
        int offset = rowsPerFirst;
        while (offset < allVms.length) {
          final end = (offset + rowsPerOther).clamp(0, allVms.length);
          final isLast = end >= allVms.length;
          final page = document.pages.add();
          drawPageContent(page, allVms.sublist(offset, end), false, isLast);
          offset = end;
        }
      }

      final bytes = Uint8List.fromList(await document.save());
      document.dispose();
      return bytes;
    } catch (e) {
      return null;
    }
  }

  // ── Build Dashboard Excel ─────────────────────────────────────────────────
  Future<Uint8List?> _buildDashboardExcel() async {
    try {
      final workbook = xlsio.Workbook();
      final sheet = workbook.worksheets[0];
      sheet.name = 'Plan Dashboard';

      sheet.getRangeByIndex(1, 1).setText('Plan Display Dashboard');
      sheet.getRangeByIndex(1, 1).cellStyle.bold = true;
      sheet.getRangeByIndex(1, 1).cellStyle.fontSize = 14;
      sheet.getRangeByIndex(1, 1).cellStyle.backColor = '#E58A1F';
      sheet.getRangeByIndex(1, 1).cellStyle.fontColor = '#FFFFFF';
      sheet.getRangeByIndex(1, 1, 1, 6).merge();

      sheet.getRangeByIndex(2, 1).setText(_displayName);
      sheet.getRangeByIndex(2, 2).setText(_displayBranch);
      sheet.getRangeByIndex(2, 3).setText(_displayPosition);
      sheet.getRangeByIndex(2, 4).setText(_selectedMonth ?? '');
      sheet.getRangeByIndex(2, 5).setText(_dateStr);
      for (int c = 1; c <= 5; c++) {
        sheet.getRangeByIndex(2, c).cellStyle.bold = true;
        sheet.getRangeByIndex(2, c).cellStyle.backColor = '#4472C4';
        sheet.getRangeByIndex(2, c).cellStyle.fontColor = '#FFFFFF';
      }

      sheet.getRangeByIndex(3, 1).setText('Period: $_selectedPeriod');
      sheet.getRangeByIndex(3, 1, 3, 6).merge();
      sheet.getRangeByIndex(3, 1).cellStyle.bold = true;

      const int headerRow = 5;
      sheet.getRangeByIndex(headerRow, 1).setText('S.N.');
      sheet.getRangeByIndex(headerRow, 2).setText('Performance Indicator');
      sheet.getRangeByIndex(headerRow, 3).setText('Cascading %age');
      sheet
          .getRangeByIndex(headerRow, 4)
          .setText('${_selectedMonth ?? ''} Plan');
      sheet.getRangeByIndex(headerRow, 5).setText('AGP');
      sheet.getRangeByIndex(headerRow, 6).setText('Signature');
      for (int c = 1; c <= 6; c++) {
        sheet.getRangeByIndex(headerRow, c).cellStyle.bold = true;
        sheet.getRangeByIndex(headerRow, c).cellStyle.backColor = '#D9E8F5';
        sheet.getRangeByIndex(headerRow, c).cellStyle.fontColor = '#0F1B29';
        sheet.getRangeByIndex(headerRow, c).cellStyle.borders.all.lineStyle =
            xlsio.LineStyle.thin;
      }

      sheet.getRangeByIndex(1, 1).columnWidth = 8;
      sheet.getRangeByIndex(1, 2).columnWidth = 40;
      sheet.getRangeByIndex(1, 3).columnWidth = 18;
      sheet.getRangeByIndex(1, 4).columnWidth = 20;
      sheet.getRangeByIndex(1, 5).columnWidth = 20;
      sheet.getRangeByIndex(1, 6).columnWidth = 30; // Signature column

      int sn = 1;
      int dataRow = headerRow + 1;
      for (final vm in _kpiViewModels) {
        final rowBg = sn % 2 == 0 ? '#F5F8FB' : '#FFFFFF';

        sheet.getRangeByIndex(dataRow, 1).setNumber(sn.toDouble());
        sheet.getRangeByIndex(dataRow, 2).setText(vm.template.name);

        if (_mode == _PlanDashboardMode.branch) {
          sheet.getRangeByIndex(dataRow, 3).setText('100.00%');
        } else {
          final c = vm.cascadeValue;
          sheet
              .getRangeByIndex(dataRow, 3)
              .setText(c != null ? '${c.toStringAsFixed(2)}%' : '—');
        }

        final planRaw = vm.planValue;
        if (planRaw != null && planRaw != 0) {
          if (vm.template.isPercentage) {
            sheet
                .getRangeByIndex(dataRow, 4)
                .setText('${planRaw.toStringAsFixed(2)}%');
          } else if (vm.template.isFinancial) {
            sheet.getRangeByIndex(dataRow, 4).setNumber(planRaw * 1000.0);
          } else {
            sheet.getRangeByIndex(dataRow, 4).setNumber(planRaw);
          }
        } else {
          sheet.getRangeByIndex(dataRow, 4).setText('—');
        }

        final agpRaw = vm.agpValue;
        if (!vm.template.isPercentage && agpRaw != null && agpRaw != 0) {
          if (vm.template.isFinancial) {
            sheet.getRangeByIndex(dataRow, 5).setNumber(agpRaw * 1000.0);
          } else {
            sheet.getRangeByIndex(dataRow, 5).setNumber(agpRaw);
          }
        } else {
          sheet.getRangeByIndex(dataRow, 5).setText('—');
        }

        // Signature column — blank and editable
        sheet.getRangeByIndex(dataRow, 6).setText('');

        for (int c = 1; c <= 6; c++) {
          sheet.getRangeByIndex(dataRow, c).cellStyle.backColor = rowBg;
          sheet.getRangeByIndex(dataRow, c).cellStyle.borders.all.lineStyle =
              xlsio.LineStyle.thin;
        }
        sheet.getRangeByIndex(dataRow, 1).cellStyle.backColor = '#E58A1F';
        sheet.getRangeByIndex(dataRow, 1).cellStyle.bold = true;

        dataRow++;
        sn++;

        if (_expandedIndicators.contains(vm.template.indicatorKey)) {
          for (final sub in vm.subRows) {
            final subName = _subRowDisplayName(sub);
            sheet.getRangeByIndex(dataRow, 2).setText('  • $subName');
            double subPlan;
            if (_mode == _PlanDashboardMode.branch) {
              final col = _kMonthBranchCol[_selectedMonth] ?? 'monthly_july';
              subPlan = (sub[col] as num?)?.toDouble() ?? 0.0;
              if (vm.template.isFinancial) subPlan *= 1000.0;
            } else {
              subPlan = (sub['individual_target'] as num?)?.toDouble() ?? 0.0;
              if (vm.template.isFinancial) subPlan *= 1000.0;
            }
            if (subPlan != 0) {
              sheet.getRangeByIndex(dataRow, 4).setNumber(subPlan);
              sheet
                  .getRangeByIndex(dataRow, 5)
                  .setNumber(subPlan * _agpMultiplier);
            }
            for (int c = 1; c <= 6; c++) {
              sheet.getRangeByIndex(dataRow, c).cellStyle.backColor = '#FFF8EE';
              sheet
                      .getRangeByIndex(dataRow, c)
                      .cellStyle
                      .borders
                      .all
                      .lineStyle =
                  xlsio.LineStyle.thin;
            }
            dataRow++;
          }
        }
      }

      final agpTotals = _calcTotalAgp();
      if (agpTotals['totalPlan']! > 0) {
        sheet.getRangeByIndex(dataRow, 1, dataRow, 3).merge();
        sheet.getRangeByIndex(dataRow, 1).setText('Total AGP (Financial)');
        sheet.getRangeByIndex(dataRow, 1).cellStyle.bold = true;
        sheet.getRangeByIndex(dataRow, 4).setNumber(agpTotals['totalPlan']!);
        sheet.getRangeByIndex(dataRow, 5).setNumber(agpTotals['totalAgp']!);
        for (int c = 1; c <= 6; c++) {
          sheet.getRangeByIndex(dataRow, c).cellStyle.bold = true;
          sheet.getRangeByIndex(dataRow, c).cellStyle.backColor = '#0F1B29';
          sheet.getRangeByIndex(dataRow, c).cellStyle.fontColor = '#FFFFFF';
          sheet.getRangeByIndex(dataRow, c).cellStyle.borders.all.lineStyle =
              xlsio.LineStyle.thin;
        }
      }

      final bytes = Uint8List.fromList(workbook.saveAsStream());
      workbook.dispose();
      return bytes;
    } catch (e) {
      return null;
    }
  }

  // ── FULL YEAR PNG ─────────────────────────────────────────────────────────
  Future<Uint8List?> _buildFullYearPng() async {
    if (_fullYearData.isEmpty) return null;
    const double scale = 3.0;
    const double snW = 60.0;
    const double indW = 200.0;
    const double casW = 90.0;
    const double monthColW = 90.0;
    const double sigW = 120.0; // Signature column
    const double outerPad = 3.0;
    final double tableW = snW + indW + casW + 12 * 2 * monthColW + sigW;
    final double canvasW = tableW + outerPad * 2;

    const double titleBarH = 52.0;
    const double metaRowH = 44.0;
    const double monthGroupH = 28.0; // Month name header row
    const double colHeaderH = 32.0; // Plan/AGP sub-header row
    const double rowH = 36.0;
    const double footerH = 32.0;

    final int numRows = _kKpiTemplates.length;
    final double totalHeight =
        titleBarH +
        metaRowH +
        monthGroupH +
        colHeaderH +
        numRows * rowH +
        footerH +
        outerPad * 2;

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(
      recorder,
      Rect.fromLTWH(0, 0, canvasW * scale, totalHeight * scale),
    );
    canvas.scale(scale, scale);

    // White background
    canvas.drawRect(
      Rect.fromLTWH(0, 0, canvasW, totalHeight),
      Paint()..color = Colors.white,
    );
    // Outer border
    canvas.drawRect(
      Rect.fromLTWH(0, 0, canvasW, totalHeight),
      Paint()
        ..color = Colors.black
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5,
    );

    double y = outerPad;

    // ── 1. ORANGE TITLE BAR ──────────────────────────────────────────────
    canvas.drawRect(
      Rect.fromLTWH(outerPad, y, tableW, titleBarH),
      Paint()..color = const Color(0xFFE58A1F),
    );
    canvas.drawParagraph(
      _buildParagraph(
        'Plan Display Dashboard — Full Year (July–June)',
        ui.TextStyle(
          color: Colors.white,
          fontSize: 18,
          fontWeight: FontWeight.w700,
          fontFamily: 'sans-serif',
        ),
        tableW - 16,
        align: ui.TextAlign.center,
      ),
      Offset(outerPad + 8, y + (titleBarH - 20) / 2),
    );
    y += titleBarH;

    // ── 2. BLUE METADATA ROW ─────────────────────────────────────────────
    canvas.drawRect(
      Rect.fromLTWH(outerPad, y, tableW, metaRowH),
      Paint()..color = const Color(0xFF4472C4),
    );
    final metaStyle = ui.TextStyle(
      color: Colors.white,
      fontSize: 13,
      fontWeight: FontWeight.w700,
      fontFamily: 'sans-serif',
    );
    final metaColW = tableW / 3;
    canvas.drawLine(
      Offset(outerPad + metaColW, y),
      Offset(outerPad + metaColW, y + metaRowH),
      Paint()
        ..color = Colors.white.withAlpha(80)
        ..strokeWidth = 1.0,
    );
    canvas.drawLine(
      Offset(outerPad + metaColW * 2, y),
      Offset(outerPad + metaColW * 2, y + metaRowH),
      Paint()
        ..color = Colors.white.withAlpha(80)
        ..strokeWidth = 1.0,
    );
    canvas.drawParagraph(
      _buildParagraph(
        _displayName,
        metaStyle,
        metaColW - 8,
        align: ui.TextAlign.center,
      ),
      Offset(outerPad + 4, y + (metaRowH - 15) / 2),
    );
    canvas.drawParagraph(
      _buildParagraph(
        _displayBranch,
        metaStyle,
        metaColW - 8,
        align: ui.TextAlign.center,
      ),
      Offset(outerPad + metaColW + 4, y + (metaRowH - 15) / 2),
    );
    canvas.drawParagraph(
      _buildParagraph(
        _dateStr,
        metaStyle,
        metaColW - 8,
        align: ui.TextAlign.center,
      ),
      Offset(outerPad + metaColW * 2 + 4, y + (metaRowH - 15) / 2),
    );
    y += metaRowH;

    final blackDivider = Paint()
      ..color = Colors.black
      ..strokeWidth = 0.8;
    final hStyle = ui.TextStyle(
      color: Colors.black,
      fontSize: 11,
      fontWeight: FontWeight.w900,
      fontFamily: 'sans-serif',
    );
    final cellStyle = ui.TextStyle(
      color: Colors.black,
      fontSize: 11,
      fontWeight: FontWeight.w700,
      fontFamily: 'sans-serif',
    );
    final snStyle = ui.TextStyle(
      color: Colors.black,
      fontSize: 11,
      fontWeight: FontWeight.w900,
      fontFamily: 'sans-serif',
    );

    // ── 3. MONTH GROUP HEADER ROW ────────────────────────────────────────
    // Fixed columns header (SN + Indicator + Cascade)
    canvas.drawRect(
      Rect.fromLTWH(outerPad, y, snW + indW + casW, monthGroupH),
      Paint()..color = Colors.white,
    );
    canvas.drawLine(
      Offset(outerPad + snW, y),
      Offset(outerPad + snW, y + monthGroupH),
      blackDivider,
    );
    canvas.drawLine(
      Offset(outerPad + snW + indW, y),
      Offset(outerPad + snW + indW, y + monthGroupH),
      blackDivider,
    );
    canvas.drawLine(
      Offset(outerPad + snW + indW + casW, y),
      Offset(outerPad + snW + indW + casW, y + monthGroupH),
      blackDivider,
    );

    // Month group headers
    double mx = outerPad + snW + indW + casW;
    for (final month in _kMonths) {
      final abbr = _kMonthAbbr[month] ?? month.substring(0, 3).toUpperCase();
      canvas.drawRect(
        Rect.fromLTWH(mx, y, monthColW * 2, monthGroupH),
        Paint()..color = const Color(0xFF1A3A6B),
      );
      canvas.drawParagraph(
        _buildParagraph(
          abbr,
          ui.TextStyle(
            color: Colors.white,
            fontSize: 11,
            fontWeight: FontWeight.w900,
            fontFamily: 'sans-serif',
          ),
          monthColW * 2 - 4,
          align: ui.TextAlign.center,
        ),
        Offset(mx + 2, y + (monthGroupH - 13) / 2),
      );
      canvas.drawLine(
        Offset(mx + monthColW * 2, y),
        Offset(mx + monthColW * 2, y + monthGroupH),
        Paint()
          ..color = Colors.white
          ..strokeWidth = 1.0,
      );
      mx += monthColW * 2;
    }
    // Signature group header
    canvas.drawRect(
      Rect.fromLTWH(mx, y, sigW, monthGroupH),
      Paint()..color = const Color(0xFF1A3A6B),
    );
    canvas.drawParagraph(
      _buildParagraph(
        'Signature',
        ui.TextStyle(
          color: Colors.white,
          fontSize: 11,
          fontWeight: FontWeight.w900,
          fontFamily: 'sans-serif',
        ),
        sigW - 4,
        align: ui.TextAlign.center,
      ),
      Offset(mx + 2, y + (monthGroupH - 13) / 2),
    );
    // Bottom border of month group row
    canvas.drawLine(
      Offset(outerPad, y + monthGroupH),
      Offset(outerPad + tableW, y + monthGroupH),
      Paint()
        ..color = Colors.black
        ..strokeWidth = 1.2,
    );
    y += monthGroupH;

    // ── 4. PLAN/AGP SUB-HEADER ROW ───────────────────────────────────────
    canvas.drawRect(
      Rect.fromLTWH(outerPad, y, tableW, colHeaderH),
      Paint()..color = Colors.white,
    );
    // Fixed column headers
    canvas.drawParagraph(
      _buildParagraph('S.N.', hStyle, snW - 4, align: ui.TextAlign.center),
      Offset(outerPad + 2, y + (colHeaderH - 13) / 2),
    );
    canvas.drawLine(
      Offset(outerPad + snW, y),
      Offset(outerPad + snW, y + colHeaderH),
      blackDivider,
    );
    canvas.drawParagraph(
      _buildParagraph('Performance Indicator', hStyle, indW - 8),
      Offset(outerPad + snW + 4, y + (colHeaderH - 13) / 2),
    );
    canvas.drawLine(
      Offset(outerPad + snW + indW, y),
      Offset(outerPad + snW + indW, y + colHeaderH),
      blackDivider,
    );
    canvas.drawParagraph(
      _buildParagraph(
        'Cascading %',
        hStyle,
        casW - 4,
        align: ui.TextAlign.center,
      ),
      Offset(outerPad + snW + indW + 2, y + (colHeaderH - 13) / 2),
    );
    canvas.drawLine(
      Offset(outerPad + snW + indW + casW, y),
      Offset(outerPad + snW + indW + casW, y + colHeaderH),
      blackDivider,
    );
    // Plan/AGP sub-headers for each month
    mx = outerPad + snW + indW + casW;
    for (int i = 0; i < 12; i++) {
      canvas.drawParagraph(
        _buildParagraph(
          'Plan',
          hStyle,
          monthColW - 4,
          align: ui.TextAlign.center,
        ),
        Offset(mx + 2, y + (colHeaderH - 13) / 2),
      );
      canvas.drawLine(
        Offset(mx + monthColW, y),
        Offset(mx + monthColW, y + colHeaderH),
        blackDivider,
      );
      canvas.drawParagraph(
        _buildParagraph(
          'AGP',
          hStyle,
          monthColW - 4,
          align: ui.TextAlign.center,
        ),
        Offset(mx + monthColW + 2, y + (colHeaderH - 13) / 2),
      );
      canvas.drawLine(
        Offset(mx + monthColW * 2, y),
        Offset(mx + monthColW * 2, y + colHeaderH),
        blackDivider,
      );
      mx += monthColW * 2;
    }
    // Signature sub-header
    canvas.drawParagraph(
      _buildParagraph(
        'Signature',
        hStyle,
        sigW - 4,
        align: ui.TextAlign.center,
      ),
      Offset(mx + 2, y + (colHeaderH - 13) / 2),
    );
    canvas.drawLine(
      Offset(outerPad, y),
      Offset(outerPad + tableW, y),
      Paint()
        ..color = Colors.black
        ..strokeWidth = 1.0,
    );
    canvas.drawLine(
      Offset(outerPad, y + colHeaderH),
      Offset(outerPad + tableW, y + colHeaderH),
      Paint()
        ..color = Colors.black
        ..strokeWidth = 1.5,
    );
    y += colHeaderH;

    // ── 5. DATA ROWS ─────────────────────────────────────────────────────
    final rowBorderPaint = Paint()
      ..color = Colors.black
      ..strokeWidth = 0.7;
    int sn = 1;
    for (final template in _kKpiTemplates) {
      canvas.drawRect(
        Rect.fromLTWH(outerPad, y, tableW, rowH),
        Paint()..color = Colors.white,
      );
      // Orange SN cell
      canvas.drawRect(
        Rect.fromLTWH(outerPad, y, snW, rowH),
        Paint()..color = const Color(0xFFE58A1F),
      );
      canvas.drawParagraph(
        _buildParagraph('$sn', snStyle, snW - 4, align: ui.TextAlign.center),
        Offset(outerPad + 2, y + (rowH - 13) / 2),
      );
      canvas.drawLine(
        Offset(outerPad + snW, y),
        Offset(outerPad + snW, y + rowH),
        blackDivider,
      );
      canvas.drawParagraph(
        _buildParagraph(template.name, cellStyle, indW - 8),
        Offset(outerPad + snW + 4, y + (rowH - 13) / 2),
      );
      canvas.drawLine(
        Offset(outerPad + snW + indW, y),
        Offset(outerPad + snW + indW, y + rowH),
        blackDivider,
      );
      // Cascading %
      final cascadeStr = _mode == _PlanDashboardMode.branch ? '100.00%' : '—';
      canvas.drawParagraph(
        _buildParagraph(
          cascadeStr,
          cellStyle,
          casW - 4,
          align: ui.TextAlign.center,
        ),
        Offset(outerPad + snW + indW + 2, y + (rowH - 13) / 2),
      );
      canvas.drawLine(
        Offset(outerPad + snW + indW + casW, y),
        Offset(outerPad + snW + indW + casW, y + rowH),
        blackDivider,
      );
      // Month data
      mx = outerPad + snW + indW + casW;
      for (final month in _kMonths) {
        final monthVms = _fullYearData[month] ?? [];
        final vm = monthVms.firstWhere(
          (v) => v.template.indicatorKey == template.indicatorKey,
          orElse: () => _KpiViewModel(template: template),
        );
        final planStr = _formatPlanValueForVm(vm);
        final agpStr = _formatAgpValueForVm(vm);
        canvas.drawParagraph(
          _buildParagraph(
            planStr,
            cellStyle,
            monthColW - 4,
            align: ui.TextAlign.center,
          ),
          Offset(mx + 2, y + (rowH - 13) / 2),
        );
        canvas.drawLine(
          Offset(mx + monthColW, y),
          Offset(mx + monthColW, y + rowH),
          blackDivider,
        );
        canvas.drawParagraph(
          _buildParagraph(
            agpStr,
            cellStyle,
            monthColW - 4,
            align: ui.TextAlign.center,
          ),
          Offset(mx + monthColW + 2, y + (rowH - 13) / 2),
        );
        canvas.drawLine(
          Offset(mx + monthColW * 2, y),
          Offset(mx + monthColW * 2, y + rowH),
          blackDivider,
        );
        mx += monthColW * 2;
      }
      // Signature cell — blank
      canvas.drawLine(Offset(mx, y), Offset(mx, y + rowH), blackDivider);
      canvas.drawLine(
        Offset(outerPad, y + rowH),
        Offset(outerPad + tableW, y + rowH),
        rowBorderPaint,
      );
      y += rowH;
      sn++;
    }

    // ── 6. FOOTER ─────────────────────────────────────────────────────────
    canvas.drawRect(
      Rect.fromLTWH(outerPad, y, tableW, footerH),
      Paint()..color = Colors.white,
    );
    canvas.drawLine(
      Offset(outerPad, y),
      Offset(outerPad + tableW, y),
      Paint()
        ..color = const Color(0xFFD9E8F5)
        ..strokeWidth = 1.0,
    );
    canvas.drawParagraph(
      _buildParagraph(
        'CONFIDENTIAL INTERNAL DOCUMENT  |  $_selectedPeriod  |  Full Year (July–June)',
        ui.TextStyle(
          color: const Color(0xFF0F1B29),
          fontSize: 9,
          fontWeight: FontWeight.w600,
          fontFamily: 'sans-serif',
        ),
        tableW - 16,
        align: ui.TextAlign.center,
      ),
      Offset(outerPad + 8, y + (footerH - 11) / 2),
    );

    final picture = recorder.endRecording();
    final img = await picture.toImage(
      (canvasW * scale).toInt(),
      (totalHeight * scale).toInt(),
    );
    final byteData = await img.toByteData(format: ui.ImageByteFormat.png);
    return byteData?.buffer.asUint8List();
  }

  // ── FULL YEAR PDF ─────────────────────────────────────────────────────────
  Future<Uint8List?> _buildFullYearPdf() async {
    if (_fullYearData.isEmpty) return null;
    try {
      final document = sfpdf.PdfDocument();
      // Wide landscape for 12 months
      document.pageSettings.orientation = sfpdf.PdfPageOrientation.landscape;
      document.pageSettings.size = const Size(1587, 1122); // A2 landscape
      document.pageSettings.margins.all = 14;

      final navyBrush = sfpdf.PdfSolidBrush(sfpdf.PdfColor(15, 27, 41));
      final orangeBrush = sfpdf.PdfSolidBrush(sfpdf.PdfColor(229, 138, 31));
      final snOrangeBrush = sfpdf.PdfSolidBrush(sfpdf.PdfColor(229, 138, 31));
      final whiteBrush = sfpdf.PdfSolidBrush(sfpdf.PdfColor(255, 255, 255));
      final blackBrush = sfpdf.PdfSolidBrush(sfpdf.PdfColor(0, 0, 0));
      final iceBlue = sfpdf.PdfSolidBrush(sfpdf.PdfColor(217, 232, 245));
      final navyTextBrush = sfpdf.PdfSolidBrush(sfpdf.PdfColor(15, 27, 41));
      final rowOdd = sfpdf.PdfSolidBrush(sfpdf.PdfColor(248, 250, 252));
      final rowEven = sfpdf.PdfSolidBrush(sfpdf.PdfColor(255, 255, 255));

      final titleFont = sfpdf.PdfStandardFont(
        sfpdf.PdfFontFamily.helvetica,
        13,
        style: sfpdf.PdfFontStyle.bold,
      );
      final metaFont = sfpdf.PdfStandardFont(
        sfpdf.PdfFontFamily.helvetica,
        9,
        style: sfpdf.PdfFontStyle.bold,
      );
      final headerFont = sfpdf.PdfStandardFont(
        sfpdf.PdfFontFamily.helvetica,
        7,
        style: sfpdf.PdfFontStyle.bold,
      );
      final cellFont = sfpdf.PdfStandardFont(
        sfpdf.PdfFontFamily.helvetica,
        7,
        style: sfpdf.PdfFontStyle.bold,
      );
      final footerFont = sfpdf.PdfStandardFont(
        sfpdf.PdfFontFamily.helvetica,
        7,
        style: sfpdf.PdfFontStyle.bold,
      );

      final page = document.pages.add();
      final g = page.graphics;
      final pageWidth = page.getClientSize().width;
      final pageHeight = page.getClientSize().height;

      // Column widths
      final snW = pageWidth * 0.03;
      final indW = pageWidth * 0.13;
      final casW = pageWidth * 0.05;
      final sigW = pageWidth * 0.06; // Signature column
      final fixedW = snW + indW + casW;
      final monthPairW = (pageWidth - fixedW - sigW) / 12;
      final subColW = monthPairW / 2;

      double y = 0;

      // Title bar
      g.drawRectangle(
        brush: orangeBrush,
        bounds: Rect.fromLTWH(0, y, pageWidth, 28),
      );
      g.drawString(
        'Plan Display Dashboard — Full Year (July–June)',
        titleFont,
        brush: whiteBrush,
        bounds: Rect.fromLTWH(4, y + 4, pageWidth - 8, 20),
        format: sfpdf.PdfStringFormat(
          alignment: sfpdf.PdfTextAlignment.center,
          lineAlignment: sfpdf.PdfVerticalAlignment.middle,
        ),
      );
      y += 28;

      // Metadata row
      g.drawRectangle(
        brush: navyBrush,
        bounds: Rect.fromLTWH(0, y, pageWidth, 22),
      );
      final colSec = pageWidth / 3;
      g.drawString(
        _displayName,
        metaFont,
        brush: whiteBrush,
        bounds: Rect.fromLTWH(4, y + 3, colSec - 8, 16),
        format: sfpdf.PdfStringFormat(
          alignment: sfpdf.PdfTextAlignment.center,
          lineAlignment: sfpdf.PdfVerticalAlignment.middle,
        ),
      );
      g.drawString(
        _displayBranch,
        metaFont,
        brush: whiteBrush,
        bounds: Rect.fromLTWH(colSec + 4, y + 3, colSec - 8, 16),
        format: sfpdf.PdfStringFormat(
          alignment: sfpdf.PdfTextAlignment.center,
          lineAlignment: sfpdf.PdfVerticalAlignment.middle,
        ),
      );
      g.drawString(
        _dateStr,
        metaFont,
        brush: whiteBrush,
        bounds: Rect.fromLTWH(colSec * 2 + 4, y + 3, colSec - 8, 16),
        format: sfpdf.PdfStringFormat(
          alignment: sfpdf.PdfTextAlignment.center,
          lineAlignment: sfpdf.PdfVerticalAlignment.middle,
        ),
      );
      y += 22;

      // Month group header row
      g.drawRectangle(brush: iceBlue, bounds: Rect.fromLTWH(0, y, fixedW, 18));
      double mx = fixedW;
      for (final month in _kMonths) {
        final abbr = _kMonthAbbr[month] ?? month.substring(0, 3).toUpperCase();
        g.drawRectangle(
          brush: navyBrush,
          bounds: Rect.fromLTWH(mx, y, monthPairW, 18),
        );
        g.drawString(
          abbr,
          headerFont,
          brush: whiteBrush,
          bounds: Rect.fromLTWH(mx + 1, y + 2, monthPairW - 2, 14),
          format: sfpdf.PdfStringFormat(
            alignment: sfpdf.PdfTextAlignment.center,
            lineAlignment: sfpdf.PdfVerticalAlignment.middle,
          ),
        );
        g.drawLine(
          sfpdf.PdfPen(sfpdf.PdfColor(255, 255, 255), width: 0.5),
          Offset(mx + monthPairW, y),
          Offset(mx + monthPairW, y + 18),
        );
        mx += monthPairW;
      }
      // Signature group header
      g.drawRectangle(brush: navyBrush, bounds: Rect.fromLTWH(mx, y, sigW, 18));
      g.drawString(
        'Signature',
        headerFont,
        brush: whiteBrush,
        bounds: Rect.fromLTWH(mx + 1, y + 2, sigW - 2, 14),
        format: sfpdf.PdfStringFormat(
          alignment: sfpdf.PdfTextAlignment.center,
          lineAlignment: sfpdf.PdfVerticalAlignment.middle,
        ),
      );
      y += 18;

      // Plan/AGP sub-header row
      g.drawRectangle(
        brush: iceBlue,
        bounds: Rect.fromLTWH(0, y, pageWidth, 16),
      );
      double cx = 0;
      g.drawString(
        'S.N.',
        headerFont,
        brush: navyTextBrush,
        bounds: Rect.fromLTWH(cx + 1, y + 2, snW - 2, 12),
        format: sfpdf.PdfStringFormat(alignment: sfpdf.PdfTextAlignment.center),
      );
      cx += snW;
      g.drawString(
        'Performance Indicator',
        headerFont,
        brush: navyTextBrush,
        bounds: Rect.fromLTWH(cx + 1, y + 2, indW - 2, 12),
      );
      cx += indW;
      g.drawString(
        'Cascade%',
        headerFont,
        brush: navyTextBrush,
        bounds: Rect.fromLTWH(cx + 1, y + 2, casW - 2, 12),
        format: sfpdf.PdfStringFormat(alignment: sfpdf.PdfTextAlignment.center),
      );
      cx += casW;
      for (int i = 0; i < 12; i++) {
        g.drawString(
          'Plan',
          headerFont,
          brush: navyTextBrush,
          bounds: Rect.fromLTWH(cx + 1, y + 2, subColW - 2, 12),
          format: sfpdf.PdfStringFormat(
            alignment: sfpdf.PdfTextAlignment.center,
          ),
        );
        cx += subColW;
        g.drawString(
          'AGP',
          headerFont,
          brush: navyTextBrush,
          bounds: Rect.fromLTWH(cx + 1, y + 2, subColW - 2, 12),
          format: sfpdf.PdfStringFormat(
            alignment: sfpdf.PdfTextAlignment.center,
          ),
        );
        cx += subColW;
      }
      // Signature sub-header
      g.drawString(
        'Signature',
        headerFont,
        brush: navyTextBrush,
        bounds: Rect.fromLTWH(cx + 1, y + 2, sigW - 2, 12),
        format: sfpdf.PdfStringFormat(alignment: sfpdf.PdfTextAlignment.center),
      );
      y += 16;

      // Data rows
      const double rowH = 18.0;
      int sn = 1;
      for (final template in _kKpiTemplates) {
        final rowBrush = sn % 2 == 1 ? rowOdd : rowEven;
        g.drawRectangle(
          brush: rowBrush,
          bounds: Rect.fromLTWH(0, y, pageWidth, rowH),
        );
        g.drawRectangle(
          brush: snOrangeBrush,
          bounds: Rect.fromLTWH(0, y, snW, rowH),
        );

        cx = 0;
        g.drawString(
          '$sn',
          cellFont,
          brush: blackBrush,
          bounds: Rect.fromLTWH(cx + 1, y + 2, snW - 2, rowH - 4),
          format: sfpdf.PdfStringFormat(
            alignment: sfpdf.PdfTextAlignment.center,
            lineAlignment: sfpdf.PdfVerticalAlignment.middle,
          ),
        );
        cx += snW;
        g.drawString(
          template.name,
          cellFont,
          brush: blackBrush,
          bounds: Rect.fromLTWH(cx + 1, y + 2, indW - 2, rowH - 4),
          format: sfpdf.PdfStringFormat(
            lineAlignment: sfpdf.PdfVerticalAlignment.middle,
          ),
        );
        cx += indW;
        final cascadeStr = _mode == _PlanDashboardMode.branch ? '100%' : '—';
        g.drawString(
          cascadeStr,
          cellFont,
          brush: blackBrush,
          bounds: Rect.fromLTWH(cx + 1, y + 2, casW - 2, rowH - 4),
          format: sfpdf.PdfStringFormat(
            alignment: sfpdf.PdfTextAlignment.center,
            lineAlignment: sfpdf.PdfVerticalAlignment.middle,
          ),
        );
        cx += casW;

        for (final month in _kMonths) {
          final monthVms = _fullYearData[month] ?? [];
          final vm = monthVms.firstWhere(
            (v) => v.template.indicatorKey == template.indicatorKey,
            orElse: () => _KpiViewModel(template: template),
          );
          final planStr = _formatPlanValueForVm(vm);
          final agpStr = _formatAgpValueForVm(vm);
          g.drawString(
            planStr,
            cellFont,
            brush: blackBrush,
            bounds: Rect.fromLTWH(cx + 1, y + 2, subColW - 2, rowH - 4),
            format: sfpdf.PdfStringFormat(
              alignment: sfpdf.PdfTextAlignment.right,
              lineAlignment: sfpdf.PdfVerticalAlignment.middle,
            ),
          );
          cx += subColW;
          g.drawString(
            agpStr,
            cellFont,
            brush: blackBrush,
            bounds: Rect.fromLTWH(cx + 1, y + 2, subColW - 2, rowH - 4),
            format: sfpdf.PdfStringFormat(
              alignment: sfpdf.PdfTextAlignment.right,
              lineAlignment: sfpdf.PdfVerticalAlignment.middle,
            ),
          );
          cx += subColW;
        }

        // Row border
        g.drawLine(
          sfpdf.PdfPen(sfpdf.PdfColor(176, 196, 216), width: 0.5),
          Offset(0, y + rowH),
          Offset(pageWidth, y + rowH),
        );
        y += rowH;
        sn++;
      }

      // Footer
      g.drawString(
        'CONFIDENTIAL INTERNAL DOCUMENT  |  $_selectedPeriod  |  Full Year (July–June)',
        footerFont,
        brush: navyTextBrush,
        bounds: Rect.fromLTWH(0, pageHeight - 16, pageWidth, 14),
        format: sfpdf.PdfStringFormat(alignment: sfpdf.PdfTextAlignment.center),
      );

      final bytes = Uint8List.fromList(await document.save());
      document.dispose();
      return bytes;
    } catch (e) {
      return null;
    }
  }

  // ── ALL STAFF FULL YEAR PNG ───────────────────────────────────────────────
  Future<Uint8List?> _buildAllStaffFullYearPng() async {
    if (_allStaffEmployees.isEmpty) return null;
    try {
      const double scale = 3.5; // High quality raster output
      const double snW = 55.0;
      const double empNameW = 175.0; // Wider to show full employee names
      const double indW = 175.0;
      const double casW = 88.0;
      const double monthColW = 80.0;
      const double sigW = 110.0; // Signature column
      const double outerPad = 3.0;

      final double tableW =
          snW + empNameW + indW + casW + 12 * 2 * monthColW + sigW;
      final double canvasW = tableW + outerPad * 2;

      const double titleBarH = 44.0;
      const double metaRowH = 36.0;
      const double monthGroupH = 24.0;
      const double colHeaderH = 28.0;
      const double rowH = 30.0;
      const double footerH = 28.0;

      final filteredTemplates =
          (_selectedIndicatorFilter == null ||
              _selectedIndicatorFilter == 'All Indicators')
          ? _kKpiTemplates
          : _kKpiTemplates
                .where((t) => t.name == _selectedIndicatorFilter)
                .toList();

      // Build groups — S.N. counts employees (one S.N. per employee group)
      final List<_EmployeeGroup> groups = [];
      int empSn = 1; // S.N. increments per employee, not per indicator row
      for (final emp in _allStaffEmployees) {
        final username = emp['username'] as String? ?? '';
        final fullName = emp['full_name'] as String? ?? username;
        final empMonthData = _allStaffFullYearData[username] ?? {};
        final List<_IndicatorRowData> indicatorRows = [];
        for (final template in filteredTemplates) {
          double? cascadeValue;
          for (final month in _kMonths) {
            final monthVms = empMonthData[month] ?? [];
            final vm = monthVms.firstWhere(
              (v) => v.template.indicatorKey == template.indicatorKey,
              orElse: () => _KpiViewModel(template: template),
            );
            if (vm.cascadeValue != null) {
              cascadeValue = vm.cascadeValue;
              break;
            }
          }
          indicatorRows.add(
            _IndicatorRowData(
              sn: empSn,
              template: template,
              cascadeValue: cascadeValue,
              empMonthData: empMonthData,
            ),
          );
        }
        if (indicatorRows.isNotEmpty) {
          groups.add(
            _EmployeeGroup(
              employeeName: fullName,
              username: username,
              indicatorRows: indicatorRows,
            ),
          );
          empSn++; // Increment S.N. per employee, not per indicator
        }
      }

      if (groups.isEmpty) return null;

      final int totalRows = groups.fold(
        0,
        (sum, g) => sum + g.indicatorRows.length,
      );
      final double totalHeight =
          titleBarH +
          metaRowH +
          monthGroupH +
          colHeaderH +
          totalRows * rowH +
          footerH +
          outerPad * 2;

      final recorder = ui.PictureRecorder();
      final canvas = Canvas(
        recorder,
        Rect.fromLTWH(0, 0, canvasW * scale, totalHeight * scale),
      );
      canvas.scale(scale, scale);
      canvas.drawRect(
        Rect.fromLTWH(0, 0, canvasW, totalHeight),
        Paint()..color = Colors.white,
      );

      double y = outerPad;

      // Title bar
      canvas.drawRect(
        Rect.fromLTWH(outerPad, y, tableW, titleBarH),
        Paint()..color = const Color(0xFFE58A1F),
      );
      canvas.drawParagraph(
        _buildParagraph(
          'Plan Display Dashboard — All Staff Full Year (July–June)',
          ui.TextStyle(
            color: Colors.white,
            fontSize: 15,
            fontWeight: FontWeight.w700,
            fontFamily: 'sans-serif',
          ),
          tableW - 16,
          align: ui.TextAlign.center,
        ),
        Offset(outerPad + 8, y + (titleBarH - 18) / 2),
      );
      y += titleBarH;

      // Metadata row
      canvas.drawRect(
        Rect.fromLTWH(outerPad, y, tableW, metaRowH),
        Paint()..color = const Color(0xFF4472C4),
      );
      final metaStyle = ui.TextStyle(
        color: Colors.white,
        fontSize: 11,
        fontWeight: FontWeight.w700,
        fontFamily: 'sans-serif',
      );
      final metaColW = tableW / 3;
      canvas.drawParagraph(
        _buildParagraph(
          'All Staff',
          metaStyle,
          metaColW - 8,
          align: ui.TextAlign.center,
        ),
        Offset(outerPad + 4, y + (metaRowH - 13) / 2),
      );
      canvas.drawParagraph(
        _buildParagraph(
          _displayBranch,
          metaStyle,
          metaColW - 8,
          align: ui.TextAlign.center,
        ),
        Offset(outerPad + metaColW + 4, y + (metaRowH - 13) / 2),
      );
      canvas.drawParagraph(
        _buildParagraph(
          _dateStr,
          metaStyle,
          metaColW - 8,
          align: ui.TextAlign.center,
        ),
        Offset(outerPad + metaColW * 2 + 4, y + (metaRowH - 13) / 2),
      );
      y += metaRowH;

      final blackDivider = Paint()
        ..color = Colors.black
        ..strokeWidth = 0.7;
      final hStyle = ui.TextStyle(
        color: Colors.black,
        fontSize: 9,
        fontWeight: FontWeight.w900,
        fontFamily: 'sans-serif',
      );
      final cellStyle = ui.TextStyle(
        color: Colors.black,
        fontSize: 9,
        fontWeight: FontWeight.w600,
        fontFamily: 'sans-serif',
      );

      // Month group header
      canvas.drawRect(
        Rect.fromLTWH(outerPad, y, snW + empNameW + indW + casW, monthGroupH),
        Paint()..color = Colors.white,
      );
      double mx = outerPad + snW + empNameW + indW + casW;
      for (final month in _kMonths) {
        final abbr = _kMonthAbbr[month] ?? month.substring(0, 3).toUpperCase();
        canvas.drawRect(
          Rect.fromLTWH(mx, y, monthColW * 2, monthGroupH),
          Paint()..color = const Color(0xFF1A3A6B),
        );
        canvas.drawParagraph(
          _buildParagraph(
            abbr,
            ui.TextStyle(
              color: Colors.white,
              fontSize: 9,
              fontWeight: FontWeight.w900,
              fontFamily: 'sans-serif',
            ),
            monthColW * 2 - 4,
            align: ui.TextAlign.center,
          ),
          Offset(mx + 2, y + (monthGroupH - 11) / 2),
        );
        mx += monthColW * 2;
      }
      // Signature header in month group row
      canvas.drawRect(
        Rect.fromLTWH(mx, y, sigW, monthGroupH),
        Paint()..color = const Color(0xFF1A3A6B),
      );
      canvas.drawParagraph(
        _buildParagraph(
          'Signature',
          ui.TextStyle(
            color: Colors.white,
            fontSize: 9,
            fontWeight: FontWeight.w900,
            fontFamily: 'sans-serif',
          ),
          sigW - 4,
          align: ui.TextAlign.center,
        ),
        Offset(mx + 2, y + (monthGroupH - 11) / 2),
      );
      canvas.drawLine(
        Offset(outerPad, y + monthGroupH),
        Offset(outerPad + tableW, y + monthGroupH),
        Paint()
          ..color = Colors.black
          ..strokeWidth = 1.0,
      );
      y += monthGroupH;

      // Column sub-header
      canvas.drawRect(
        Rect.fromLTWH(outerPad, y, tableW, colHeaderH),
        Paint()..color = Colors.white,
      );
      canvas.drawParagraph(
        _buildParagraph('S.N.', hStyle, snW - 4, align: ui.TextAlign.center),
        Offset(outerPad + 2, y + (colHeaderH - 11) / 2),
      );
      canvas.drawLine(
        Offset(outerPad + snW, y),
        Offset(outerPad + snW, y + colHeaderH),
        blackDivider,
      );
      canvas.drawParagraph(
        _buildParagraph('Employee Name', hStyle, empNameW - 8),
        Offset(outerPad + snW + 4, y + (colHeaderH - 11) / 2),
      );
      canvas.drawLine(
        Offset(outerPad + snW + empNameW, y),
        Offset(outerPad + snW + empNameW, y + colHeaderH),
        blackDivider,
      );
      canvas.drawParagraph(
        _buildParagraph('Performance Indicator', hStyle, indW - 8),
        Offset(outerPad + snW + empNameW + 4, y + (colHeaderH - 11) / 2),
      );
      canvas.drawLine(
        Offset(outerPad + snW + empNameW + indW, y),
        Offset(outerPad + snW + empNameW + indW, y + colHeaderH),
        blackDivider,
      );
      canvas.drawParagraph(
        _buildParagraph(
          'Cascading %',
          hStyle,
          casW - 4,
          align: ui.TextAlign.center,
        ),
        Offset(outerPad + snW + empNameW + indW + 2, y + (colHeaderH - 11) / 2),
      );
      canvas.drawLine(
        Offset(outerPad + snW + empNameW + indW + casW, y),
        Offset(outerPad + snW + empNameW + indW + casW, y + colHeaderH),
        blackDivider,
      );
      mx = outerPad + snW + empNameW + indW + casW;
      for (int i = 0; i < 12; i++) {
        canvas.drawParagraph(
          _buildParagraph(
            'Plan',
            hStyle,
            monthColW - 4,
            align: ui.TextAlign.center,
          ),
          Offset(mx + 2, y + (colHeaderH - 11) / 2),
        );
        canvas.drawLine(
          Offset(mx + monthColW, y),
          Offset(mx + monthColW, y + colHeaderH),
          blackDivider,
        );
        canvas.drawParagraph(
          _buildParagraph(
            'AGP',
            hStyle,
            monthColW - 4,
            align: ui.TextAlign.center,
          ),
          Offset(mx + monthColW + 2, y + (colHeaderH - 11) / 2),
        );
        canvas.drawLine(
          Offset(mx + monthColW * 2, y),
          Offset(mx + monthColW * 2, y + colHeaderH),
          blackDivider,
        );
        mx += monthColW * 2;
      }
      // Signature sub-header
      canvas.drawParagraph(
        _buildParagraph(
          'Signature',
          hStyle,
          sigW - 4,
          align: ui.TextAlign.center,
        ),
        Offset(mx + 2, y + (colHeaderH - 11) / 2),
      );
      canvas.drawLine(
        Offset(outerPad, y + colHeaderH),
        Offset(outerPad + tableW, y + colHeaderH),
        Paint()
          ..color = Colors.black
          ..strokeWidth = 1.2,
      );
      y += colHeaderH;

      // Data rows
      final rowBorderPaint = Paint()
        ..color = Colors.black
        ..strokeWidth = 0.5;

      for (final group in groups) {
        final groupRowCount = group.indicatorRows.length;
        final groupH = groupRowCount * rowH;

        // Employee name cell spanning all indicator rows — left-aligned, vertically centered
        canvas.drawRect(
          Rect.fromLTWH(outerPad + snW, y, empNameW, groupH),
          Paint()..color = const Color(0xFFEEF4FF),
        );
        // Draw employee name with multi-line support and left alignment
        {
          final empNameStyle = ui.TextStyle(
            color: const Color(0xFF1A3A6B),
            fontSize: 10,
            fontWeight: FontWeight.w800,
            fontFamily: 'sans-serif',
          );
          final pb =
              ui.ParagraphBuilder(
                  ui.ParagraphStyle(
                    textAlign: ui.TextAlign.left,
                    maxLines: 3,
                    ellipsis: '…',
                  ),
                )
                ..pushStyle(empNameStyle)
                ..addText(group.employeeName);
          final para = pb.build();
          para.layout(ui.ParagraphConstraints(width: empNameW - 10));
          final textH = para.height;
          final textY = y + (groupH - textH) / 2;
          canvas.drawParagraph(para, Offset(outerPad + snW + 5, textY));
        }
        canvas.drawLine(
          Offset(outerPad + snW + empNameW, y),
          Offset(outerPad + snW + empNameW, y + groupH),
          blackDivider,
        );
        canvas.drawLine(
          Offset(outerPad, y + groupH),
          Offset(outerPad + tableW, y + groupH),
          Paint()
            ..color = Colors.black
            ..strokeWidth = 1.2,
        );

        double rowY = y;
        bool firstRowInGroup = true;
        for (final row in group.indicatorRows) {
          // Draw white background only for columns AFTER the Employee Name column
          // (snW + empNameW onward) to avoid overwriting the already-drawn employee name
          canvas.drawRect(
            Rect.fromLTWH(
              outerPad + snW + empNameW,
              rowY,
              tableW - snW - empNameW,
              rowH,
            ),
            Paint()..color = Colors.white,
          );
          // S.N. cell (orange) — only on first row of employee group
          canvas.drawRect(
            Rect.fromLTWH(outerPad, rowY, snW, rowH),
            Paint()..color = const Color(0xFFE58A1F),
          );
          if (firstRowInGroup) {
            canvas.drawParagraph(
              _buildParagraph(
                '${row.sn}',
                hStyle,
                snW - 4,
                align: ui.TextAlign.center,
              ),
              Offset(outerPad + 2, rowY + (rowH - 11) / 2),
            );
          }
          canvas.drawLine(
            Offset(outerPad + snW, rowY),
            Offset(outerPad + snW, rowY + rowH),
            blackDivider,
          );
          // Indicator name
          canvas.drawParagraph(
            _buildParagraph(row.template.name, cellStyle, indW - 8),
            Offset(outerPad + snW + empNameW + 4, rowY + (rowH - 11) / 2),
          );
          canvas.drawLine(
            Offset(outerPad + snW + empNameW + indW, rowY),
            Offset(outerPad + snW + empNameW + indW, rowY + rowH),
            blackDivider,
          );
          // Cascade value
          final casStr = row.cascadeValue != null
              ? '${row.cascadeValue!.toStringAsFixed(2)}%'
              : '—';
          canvas.drawParagraph(
            _buildParagraph(
              casStr,
              cellStyle,
              casW - 4,
              align: ui.TextAlign.center,
            ),
            Offset(
              outerPad + snW + empNameW + indW + 2,
              rowY + (rowH - 11) / 2,
            ),
          );
          canvas.drawLine(
            Offset(outerPad + snW + empNameW + indW + casW, rowY),
            Offset(outerPad + snW + empNameW + indW + casW, rowY + rowH),
            blackDivider,
          );
          // Monthly data
          mx = outerPad + snW + empNameW + indW + casW;
          for (final month in _kMonths) {
            final monthVms = row.empMonthData[month] ?? [];
            final vm = monthVms.firstWhere(
              (v) => v.template.indicatorKey == row.template.indicatorKey,
              orElse: () => _KpiViewModel(template: row.template),
            );
            canvas.drawParagraph(
              _buildParagraph(
                _formatPlanValueForVm(vm),
                cellStyle,
                monthColW - 4,
                align: ui.TextAlign.center,
              ),
              Offset(mx + 2, rowY + (rowH - 11) / 2),
            );
            canvas.drawLine(
              Offset(mx + monthColW, rowY),
              Offset(mx + monthColW, rowY + rowH),
              blackDivider,
            );
            canvas.drawParagraph(
              _buildParagraph(
                _formatAgpValueForVm(vm),
                cellStyle,
                monthColW - 4,
                align: ui.TextAlign.center,
              ),
              Offset(mx + monthColW + 2, rowY + (rowH - 11) / 2),
            );
            canvas.drawLine(
              Offset(mx + monthColW * 2, rowY),
              Offset(mx + monthColW * 2, rowY + rowH),
              blackDivider,
            );
            mx += monthColW * 2;
          }
          // Signature cell — blank
          canvas.drawLine(
            Offset(mx, rowY),
            Offset(mx, rowY + rowH),
            blackDivider,
          );
          canvas.drawLine(
            Offset(outerPad, rowY + rowH),
            Offset(outerPad + tableW, rowY + rowH),
            rowBorderPaint,
          );
          rowY += rowH;
          firstRowInGroup = false;
        }
        y += groupH;
      }

      // Footer
      canvas.drawRect(
        Rect.fromLTWH(outerPad, y, tableW, footerH),
        Paint()..color = Colors.white,
      );
      canvas.drawParagraph(
        _buildParagraph(
          'CONFIDENTIAL INTERNAL DOCUMENT  |  $_selectedPeriod  |  All Staff Full Year (July–June)',
          ui.TextStyle(
            color: const Color(0xFF0F1B29),
            fontSize: 8,
            fontWeight: FontWeight.w600,
            fontFamily: 'sans-serif',
          ),
          tableW - 16,
          align: ui.TextAlign.center,
        ),
        Offset(outerPad + 8, y + (footerH - 10) / 2),
      );

      final picture = recorder.endRecording();
      final img = await picture.toImage(
        (canvasW * scale).toInt(),
        (totalHeight * scale).toInt(),
      );
      final byteData = await img.toByteData(format: ui.ImageByteFormat.png);
      return byteData?.buffer.asUint8List();
    } catch (e) {
      return null;
    }
  }

  // ── ALL STAFF FULL YEAR PDF ───────────────────────────────────────────────
  Future<Uint8List?> _buildAllStaffFullYearPdf() async {
    if (_allStaffEmployees.isEmpty) return null;
    try {
      final filteredTemplates =
          (_selectedIndicatorFilter == null ||
              _selectedIndicatorFilter == 'All Indicators')
          ? _kKpiTemplates
          : _kKpiTemplates
                .where((t) => t.name == _selectedIndicatorFilter)
                .toList();

      // Build groups — S.N. counts employees
      final List<_EmployeeGroup> groups = [];
      int empSn = 1;
      for (final emp in _allStaffEmployees) {
        final username = emp['username'] as String? ?? '';
        final fullName = emp['full_name'] as String? ?? username;
        final empMonthData = _allStaffFullYearData[username] ?? {};
        final List<_IndicatorRowData> indicatorRows = [];
        for (final template in filteredTemplates) {
          double? cascadeValue;
          for (final month in _kMonths) {
            final monthVms = empMonthData[month] ?? [];
            final vm = monthVms.firstWhere(
              (v) => v.template.indicatorKey == template.indicatorKey,
              orElse: () => _KpiViewModel(template: template),
            );
            if (vm.cascadeValue != null) {
              cascadeValue = vm.cascadeValue;
              break;
            }
          }
          indicatorRows.add(
            _IndicatorRowData(
              sn: empSn,
              template: template,
              cascadeValue: cascadeValue,
              empMonthData: empMonthData,
            ),
          );
        }
        if (indicatorRows.isNotEmpty) {
          groups.add(
            _EmployeeGroup(
              employeeName: fullName,
              username: username,
              indicatorRows: indicatorRows,
            ),
          );
          empSn++;
        }
      }

      if (groups.isEmpty) return null;

      final document = sfpdf.PdfDocument();
      document.pageSettings.orientation = sfpdf.PdfPageOrientation.landscape;
      document.pageSettings.size = const Size(1587, 1122);
      document.pageSettings.margins.all = 10;

      final orangeBrush = sfpdf.PdfSolidBrush(sfpdf.PdfColor(229, 138, 31));
      final navyBrush = sfpdf.PdfSolidBrush(sfpdf.PdfColor(15, 27, 41));
      final whiteBrush = sfpdf.PdfSolidBrush(sfpdf.PdfColor(255, 255, 255));
      final blackBrush = sfpdf.PdfSolidBrush(sfpdf.PdfColor(0, 0, 0));
      final iceBlue = sfpdf.PdfSolidBrush(sfpdf.PdfColor(217, 232, 245));
      final navyTextBrush = sfpdf.PdfSolidBrush(sfpdf.PdfColor(15, 27, 41));
      final empNameBrush = sfpdf.PdfSolidBrush(sfpdf.PdfColor(238, 244, 255));
      final rowOdd = sfpdf.PdfSolidBrush(sfpdf.PdfColor(248, 250, 252));
      final rowEven = sfpdf.PdfSolidBrush(sfpdf.PdfColor(255, 255, 255));

      final titleFont = sfpdf.PdfStandardFont(
        sfpdf.PdfFontFamily.helvetica,
        11,
        style: sfpdf.PdfFontStyle.bold,
      );
      final metaFont = sfpdf.PdfStandardFont(
        sfpdf.PdfFontFamily.helvetica,
        8,
        style: sfpdf.PdfFontStyle.bold,
      );
      final headerFont = sfpdf.PdfStandardFont(
        sfpdf.PdfFontFamily.helvetica,
        6,
        style: sfpdf.PdfFontStyle.bold,
      );
      final cellFont = sfpdf.PdfStandardFont(
        sfpdf.PdfFontFamily.helvetica,
        6,
        style: sfpdf.PdfFontStyle.bold,
      );
      final footerFont = sfpdf.PdfStandardFont(
        sfpdf.PdfFontFamily.helvetica,
        6,
        style: sfpdf.PdfFontStyle.bold,
      );

      sfpdf.PdfPage? page;
      sfpdf.PdfGraphics? g;
      double pageWidth = 0;
      double pageHeight = 0;
      double y = 0;
      const double rowH = 16.0;
      const double pageBottomMargin = 20.0;

      void addPage() {
        page = document.pages.add();
        g = page!.graphics;
        pageWidth = page!.getClientSize().width;
        pageHeight = page!.getClientSize().height;
        y = 0;
      }

      addPage();

      final double snW = pageWidth * 0.025;
      final double empNameW = pageWidth * 0.10;
      final double indW = pageWidth * 0.10;
      final double casW = pageWidth * 0.04;
      final double sigW = pageWidth * 0.06; // Signature column
      final double fixedW = snW + empNameW + indW + casW;
      final double monthPairW = (pageWidth - fixedW - sigW) / 12;
      final double subColW = monthPairW / 2;

      void drawPageHeader() {
        g!.drawRectangle(
          brush: orangeBrush,
          bounds: Rect.fromLTWH(0, y, pageWidth, 24),
        );
        g!.drawString(
          'Plan Display Dashboard — All Staff Full Year (July–June)',
          titleFont,
          brush: whiteBrush,
          bounds: Rect.fromLTWH(4, y + 3, pageWidth - 8, 18),
          format: sfpdf.PdfStringFormat(
            alignment: sfpdf.PdfTextAlignment.center,
            lineAlignment: sfpdf.PdfVerticalAlignment.middle,
          ),
        );
        y += 24;

        g!.drawRectangle(
          brush: navyBrush,
          bounds: Rect.fromLTWH(0, y, pageWidth, 18),
        );
        final colSec = pageWidth / 3;
        g!.drawString(
          'All Staff',
          metaFont,
          brush: whiteBrush,
          bounds: Rect.fromLTWH(4, y + 2, colSec - 8, 14),
          format: sfpdf.PdfStringFormat(
            alignment: sfpdf.PdfTextAlignment.center,
            lineAlignment: sfpdf.PdfVerticalAlignment.middle,
          ),
        );
        g!.drawString(
          _displayBranch,
          metaFont,
          brush: whiteBrush,
          bounds: Rect.fromLTWH(colSec + 4, y + 2, colSec - 8, 14),
          format: sfpdf.PdfStringFormat(
            alignment: sfpdf.PdfTextAlignment.center,
            lineAlignment: sfpdf.PdfVerticalAlignment.middle,
          ),
        );
        g!.drawString(
          _dateStr,
          metaFont,
          brush: whiteBrush,
          bounds: Rect.fromLTWH(colSec * 2 + 4, y + 2, colSec - 8, 14),
          format: sfpdf.PdfStringFormat(
            alignment: sfpdf.PdfTextAlignment.center,
            lineAlignment: sfpdf.PdfVerticalAlignment.middle,
          ),
        );
        y += 18;

        // Month group header
        g!.drawRectangle(
          brush: iceBlue,
          bounds: Rect.fromLTWH(0, y, fixedW, 16),
        );
        double mx = fixedW;
        for (final month in _kMonths) {
          final abbr =
              _kMonthAbbr[month] ?? month.substring(0, 3).toUpperCase();
          g!.drawRectangle(
            brush: navyBrush,
            bounds: Rect.fromLTWH(mx, y, monthPairW, 16),
          );
          g!.drawString(
            abbr,
            headerFont,
            brush: whiteBrush,
            bounds: Rect.fromLTWH(mx + 1, y + 2, monthPairW - 2, 12),
            format: sfpdf.PdfStringFormat(
              alignment: sfpdf.PdfTextAlignment.center,
              lineAlignment: sfpdf.PdfVerticalAlignment.middle,
            ),
          );
          mx += monthPairW;
        }
        // Signature header
        g!.drawRectangle(
          brush: navyBrush,
          bounds: Rect.fromLTWH(mx, y, sigW, 16),
        );
        g!.drawString(
          'Signature',
          headerFont,
          brush: whiteBrush,
          bounds: Rect.fromLTWH(mx + 1, y + 2, sigW - 2, 12),
          format: sfpdf.PdfStringFormat(
            alignment: sfpdf.PdfTextAlignment.center,
            lineAlignment: sfpdf.PdfVerticalAlignment.middle,
          ),
        );
        y += 16;

        // Sub-header row
        g!.drawRectangle(
          brush: iceBlue,
          bounds: Rect.fromLTWH(0, y, pageWidth, 14),
        );
        double cx = 0;
        g!.drawString(
          'S.N.',
          headerFont,
          brush: navyTextBrush,
          bounds: Rect.fromLTWH(cx + 1, y + 1, snW - 2, 12),
          format: sfpdf.PdfStringFormat(
            alignment: sfpdf.PdfTextAlignment.center,
          ),
        );
        cx += snW;
        g!.drawString(
          'Employee Name',
          headerFont,
          brush: navyTextBrush,
          bounds: Rect.fromLTWH(cx + 1, y + 1, empNameW - 2, 12),
        );
        cx += empNameW;
        g!.drawString(
          'Performance Indicator',
          headerFont,
          brush: navyTextBrush,
          bounds: Rect.fromLTWH(cx + 1, y + 1, indW - 2, 12),
        );
        cx += indW;
        g!.drawString(
          'Cascade%',
          headerFont,
          brush: navyTextBrush,
          bounds: Rect.fromLTWH(cx + 1, y + 1, casW - 2, 12),
          format: sfpdf.PdfStringFormat(
            alignment: sfpdf.PdfTextAlignment.center,
          ),
        );
        cx += casW;
        for (int i = 0; i < 12; i++) {
          g!.drawString(
            'Plan',
            headerFont,
            brush: navyTextBrush,
            bounds: Rect.fromLTWH(cx + 1, y + 1, subColW - 2, 12),
            format: sfpdf.PdfStringFormat(
              alignment: sfpdf.PdfTextAlignment.center,
            ),
          );
          cx += subColW;
          g!.drawString(
            'AGP',
            headerFont,
            brush: navyTextBrush,
            bounds: Rect.fromLTWH(cx + 1, y + 1, subColW - 2, 12),
            format: sfpdf.PdfStringFormat(
              alignment: sfpdf.PdfTextAlignment.center,
            ),
          );
          cx += subColW;
        }
        g!.drawString(
          'Signature',
          headerFont,
          brush: navyTextBrush,
          bounds: Rect.fromLTWH(cx + 1, y + 1, sigW - 2, 12),
          format: sfpdf.PdfStringFormat(
            alignment: sfpdf.PdfTextAlignment.center,
          ),
        );
        y += 14;
      }

      drawPageHeader();

      final rowBorderPen = sfpdf.PdfPen(
        sfpdf.PdfColor(176, 196, 216),
        width: 0.4,
      );
      final groupBorderPen = sfpdf.PdfPen(sfpdf.PdfColor(0, 0, 0), width: 0.8);

      for (final group in groups) {
        final groupRowCount = group.indicatorRows.length;
        final groupH = groupRowCount * rowH;

        if (y + groupH > pageHeight - pageBottomMargin) {
          g!.drawString(
            'CONFIDENTIAL INTERNAL DOCUMENT  |  $_selectedPeriod  |  Continued...',
            footerFont,
            brush: navyTextBrush,
            bounds: Rect.fromLTWH(0, pageHeight - 14, pageWidth, 12),
            format: sfpdf.PdfStringFormat(
              alignment: sfpdf.PdfTextAlignment.center,
            ),
          );
          addPage();
          drawPageHeader();
        }

        double rowY = y;
        for (int ri = 0; ri < group.indicatorRows.length; ri++) {
          final row = group.indicatorRows[ri];
          final rowBrush = ri % 2 == 0 ? rowOdd : rowEven;

          g!.drawRectangle(
            brush: rowBrush,
            bounds: Rect.fromLTWH(0, rowY, pageWidth, rowH),
          );

          // S.N. (orange) — only on first row of group
          g!.drawRectangle(
            brush: orangeBrush,
            bounds: Rect.fromLTWH(0, rowY, snW, rowH),
          );
          if (ri == 0) {
            g!.drawString(
              '${row.sn}',
              cellFont,
              brush: blackBrush,
              bounds: Rect.fromLTWH(1, rowY + 2, snW - 2, rowH - 4),
              format: sfpdf.PdfStringFormat(
                alignment: sfpdf.PdfTextAlignment.center,
                lineAlignment: sfpdf.PdfVerticalAlignment.middle,
              ),
            );
          }

          // Employee name (only on first row of group, spanning all rows)
          if (ri == 0) {
            g!.drawRectangle(
              brush: empNameBrush,
              bounds: Rect.fromLTWH(snW, rowY, empNameW, groupH),
            );
            g!.drawString(
              group.employeeName,
              cellFont,
              brush: sfpdf.PdfSolidBrush(sfpdf.PdfColor(26, 58, 107)),
              bounds: Rect.fromLTWH(snW + 2, rowY, empNameW - 4, groupH),
              format: sfpdf.PdfStringFormat(
                alignment: sfpdf.PdfTextAlignment.left,
                lineAlignment: sfpdf.PdfVerticalAlignment.middle,
              ),
            );
          }

          double cx = snW + empNameW;
          g!.drawString(
            row.template.name,
            cellFont,
            brush: blackBrush,
            bounds: Rect.fromLTWH(cx + 1, rowY + 2, indW - 2, rowH - 4),
            format: sfpdf.PdfStringFormat(
              lineAlignment: sfpdf.PdfVerticalAlignment.middle,
            ),
          );
          cx += indW;

          final casStr = row.cascadeValue != null
              ? '${row.cascadeValue!.toStringAsFixed(1)}%'
              : '—';
          g!.drawString(
            casStr,
            cellFont,
            brush: blackBrush,
            bounds: Rect.fromLTWH(cx + 1, rowY + 2, casW - 2, rowH - 4),
            format: sfpdf.PdfStringFormat(
              alignment: sfpdf.PdfTextAlignment.center,
              lineAlignment: sfpdf.PdfVerticalAlignment.middle,
            ),
          );
          cx += casW;

          for (final month in _kMonths) {
            final monthVms = row.empMonthData[month] ?? [];
            final vm = monthVms.firstWhere(
              (v) => v.template.indicatorKey == row.template.indicatorKey,
              orElse: () => _KpiViewModel(template: row.template),
            );
            g!.drawString(
              _formatPlanValueForVm(vm),
              cellFont,
              brush: blackBrush,
              bounds: Rect.fromLTWH(cx + 1, rowY + 2, subColW - 2, rowH - 4),
              format: sfpdf.PdfStringFormat(
                alignment: sfpdf.PdfTextAlignment.right,
                lineAlignment: sfpdf.PdfVerticalAlignment.middle,
              ),
            );
            cx += subColW;
            g!.drawString(
              _formatAgpValueForVm(vm),
              cellFont,
              brush: blackBrush,
              bounds: Rect.fromLTWH(cx + 1, rowY + 2, subColW - 2, rowH - 4),
              format: sfpdf.PdfStringFormat(
                alignment: sfpdf.PdfTextAlignment.right,
                lineAlignment: sfpdf.PdfVerticalAlignment.middle,
              ),
            );
            cx += subColW;
          }
          // Signature cell — blank

          g!.drawLine(
            rowBorderPen,
            Offset(0, rowY + rowH),
            Offset(pageWidth, rowY + rowH),
          );
          rowY += rowH;
        }
        g!.drawLine(
          groupBorderPen,
          Offset(0, y + groupH),
          Offset(pageWidth, y + groupH),
        );
        y += groupH;
      }

      g!.drawString(
        'CONFIDENTIAL INTERNAL DOCUMENT  |  $_selectedPeriod  |  All Staff Full Year (July–June)',
        footerFont,
        brush: navyTextBrush,
        bounds: Rect.fromLTWH(0, pageHeight - 14, pageWidth, 12),
        format: sfpdf.PdfStringFormat(alignment: sfpdf.PdfTextAlignment.center),
      );

      final bytes = Uint8List.fromList(await document.save());
      document.dispose();
      return bytes;
    } catch (e) {
      return null;
    }
  }

  // ── ALL STAFF FULL YEAR EXCEL ─────────────────────────────────────────────
  Future<Uint8List?> _buildAllStaffFullYearExcel() async {
    if (_allStaffEmployees.isEmpty) return null;
    try {
      final filteredTemplates =
          (_selectedIndicatorFilter == null ||
              _selectedIndicatorFilter == 'All Indicators')
          ? _kKpiTemplates
          : _kKpiTemplates
                .where((t) => t.name == _selectedIndicatorFilter)
                .toList();

      // Build groups — S.N. counts employees
      final List<_EmployeeGroup> groups = [];
      int empSn = 1;
      for (final emp in _allStaffEmployees) {
        final username = emp['username'] as String? ?? '';
        final fullName = emp['full_name'] as String? ?? username;
        final empMonthData = _allStaffFullYearData[username] ?? {};
        final List<_IndicatorRowData> indicatorRows = [];
        for (final template in filteredTemplates) {
          double? cascadeValue;
          for (final month in _kMonths) {
            final monthVms = empMonthData[month] ?? [];
            final vm = monthVms.firstWhere(
              (v) => v.template.indicatorKey == template.indicatorKey,
              orElse: () => _KpiViewModel(template: template),
            );
            if (vm.cascadeValue != null) {
              cascadeValue = vm.cascadeValue;
              break;
            }
          }
          indicatorRows.add(
            _IndicatorRowData(
              sn: empSn,
              template: template,
              cascadeValue: cascadeValue,
              empMonthData: empMonthData,
            ),
          );
        }
        if (indicatorRows.isNotEmpty) {
          groups.add(
            _EmployeeGroup(
              employeeName: fullName,
              username: username,
              indicatorRows: indicatorRows,
            ),
          );
          empSn++;
        }
      }

      if (groups.isEmpty) return null;

      final workbook = xlsio.Workbook();
      final sheet = workbook.worksheets[0];
      sheet.name = 'All Staff Full Year';

      // Total columns: S.N(1) + EmpName(2) + Indicator(3) + Cascade(4) + 12×2 months(5..28) + Signature(29)
      sheet
          .getRangeByIndex(1, 1)
          .setText('Plan Display Dashboard — All Staff Full Year (July–June)');
      sheet.getRangeByIndex(1, 1).cellStyle.bold = true;
      sheet.getRangeByIndex(1, 1).cellStyle.fontSize = 13;
      sheet.getRangeByIndex(1, 1).cellStyle.backColor = '#E58A1F';
      sheet.getRangeByIndex(1, 1).cellStyle.fontColor = '#FFFFFF';
      sheet.getRangeByIndex(1, 1, 1, 29).merge();

      sheet.getRangeByIndex(2, 1).setText('All Staff');
      sheet.getRangeByIndex(2, 2).setText(_displayBranch);
      sheet.getRangeByIndex(2, 3).setText(_dateStr);
      sheet.getRangeByIndex(2, 4).setText('Period: $_selectedPeriod');
      for (int c = 1; c <= 4; c++) {
        sheet.getRangeByIndex(2, c).cellStyle.bold = true;
        sheet.getRangeByIndex(2, c).cellStyle.backColor = '#4472C4';
        sheet.getRangeByIndex(2, c).cellStyle.fontColor = '#FFFFFF';
      }

      const int monthGroupRow = 4;
      sheet.getRangeByIndex(monthGroupRow, 1).setText('S.N.');
      sheet.getRangeByIndex(monthGroupRow, 2).setText('Employee Name');
      sheet.getRangeByIndex(monthGroupRow, 3).setText('Performance Indicator');
      sheet.getRangeByIndex(monthGroupRow, 4).setText('Cascading %');
      for (int c = 1; c <= 4; c++) {
        sheet.getRangeByIndex(monthGroupRow, c).cellStyle.bold = true;
        sheet.getRangeByIndex(monthGroupRow, c).cellStyle.backColor = '#D9E8F5';
        sheet.getRangeByIndex(monthGroupRow, c).cellStyle.fontColor = '#0F1B29';
        sheet
                .getRangeByIndex(monthGroupRow, c)
                .cellStyle
                .borders
                .all
                .lineStyle =
            xlsio.LineStyle.thin;
      }
      int col = 5;
      for (final month in _kMonths) {
        final abbr = _kMonthAbbr[month] ?? month.substring(0, 3).toUpperCase();
        sheet.getRangeByIndex(monthGroupRow, col).setText(abbr);
        sheet
            .getRangeByIndex(monthGroupRow, col, monthGroupRow, col + 1)
            .merge();
        sheet.getRangeByIndex(monthGroupRow, col).cellStyle.bold = true;
        sheet.getRangeByIndex(monthGroupRow, col).cellStyle.backColor =
            '#1A3A6B';
        sheet.getRangeByIndex(monthGroupRow, col).cellStyle.fontColor =
            '#FFFFFF';
        sheet.getRangeByIndex(monthGroupRow, col).cellStyle.hAlign =
            xlsio.HAlignType.center;
        sheet
                .getRangeByIndex(monthGroupRow, col)
                .cellStyle
                .borders
                .all
                .lineStyle =
            xlsio.LineStyle.thin;
        col += 2;
      }
      // Signature header in month group row
      sheet.getRangeByIndex(monthGroupRow, 29).setText('Signature');
      sheet.getRangeByIndex(monthGroupRow, 29).cellStyle.bold = true;
      sheet.getRangeByIndex(monthGroupRow, 29).cellStyle.backColor = '#1A3A6B';
      sheet.getRangeByIndex(monthGroupRow, 29).cellStyle.fontColor = '#FFFFFF';
      sheet.getRangeByIndex(monthGroupRow, 29).cellStyle.hAlign =
          xlsio.HAlignType.center;
      sheet.getRangeByIndex(monthGroupRow, 29).cellStyle.borders.all.lineStyle =
          xlsio.LineStyle.thin;

      const int subHeaderRow = 5;
      sheet.getRangeByIndex(subHeaderRow, 1).setText('S.N.');
      sheet.getRangeByIndex(subHeaderRow, 2).setText('Employee Name');
      sheet.getRangeByIndex(subHeaderRow, 3).setText('Performance Indicator');
      sheet.getRangeByIndex(subHeaderRow, 4).setText('Cascading %');
      for (int c = 1; c <= 4; c++) {
        sheet.getRangeByIndex(subHeaderRow, c).cellStyle.bold = true;
        sheet.getRangeByIndex(subHeaderRow, c).cellStyle.backColor = '#D9E8F5';
        sheet.getRangeByIndex(subHeaderRow, c).cellStyle.fontColor = '#0F1B29';
        sheet.getRangeByIndex(subHeaderRow, c).cellStyle.borders.all.lineStyle =
            xlsio.LineStyle.thin;
      }
      col = 5;
      for (int i = 0; i < 12; i++) {
        sheet.getRangeByIndex(subHeaderRow, col).setText('Plan');
        sheet.getRangeByIndex(subHeaderRow, col).cellStyle.bold = true;
        sheet.getRangeByIndex(subHeaderRow, col).cellStyle.backColor =
            '#D9E8F5';
        sheet.getRangeByIndex(subHeaderRow, col).cellStyle.fontColor =
            '#0F1B29';
        sheet.getRangeByIndex(subHeaderRow, col).cellStyle.hAlign =
            xlsio.HAlignType.center;
        sheet
                .getRangeByIndex(subHeaderRow, col)
                .cellStyle
                .borders
                .all
                .lineStyle =
            xlsio.LineStyle.thin;
        col++;
        sheet.getRangeByIndex(subHeaderRow, col).setText('AGP');
        sheet.getRangeByIndex(subHeaderRow, col).cellStyle.bold = true;
        sheet.getRangeByIndex(subHeaderRow, col).cellStyle.backColor =
            '#D9E8F5';
        sheet.getRangeByIndex(subHeaderRow, col).cellStyle.fontColor =
            '#0F1B29';
        sheet.getRangeByIndex(subHeaderRow, col).cellStyle.hAlign =
            xlsio.HAlignType.center;
        sheet
                .getRangeByIndex(subHeaderRow, col)
                .cellStyle
                .borders
                .all
                .lineStyle =
            xlsio.LineStyle.thin;
        col++;
      }
      // Signature sub-header
      sheet.getRangeByIndex(subHeaderRow, 29).setText('Signature');
      sheet.getRangeByIndex(subHeaderRow, 29).cellStyle.bold = true;
      sheet.getRangeByIndex(subHeaderRow, 29).cellStyle.backColor = '#D9E8F5';
      sheet.getRangeByIndex(subHeaderRow, 29).cellStyle.fontColor = '#0F1B29';
      sheet.getRangeByIndex(subHeaderRow, 29).cellStyle.hAlign =
          xlsio.HAlignType.center;
      sheet.getRangeByIndex(subHeaderRow, 29).cellStyle.borders.all.lineStyle =
          xlsio.LineStyle.thin;

      // Column widths
      sheet.getRangeByIndex(1, 1).columnWidth = 5;
      sheet.getRangeByIndex(1, 2).columnWidth = 22;
      sheet.getRangeByIndex(1, 3).columnWidth = 28;
      sheet.getRangeByIndex(1, 4).columnWidth = 12;
      for (int c = 5; c <= 28; c++) {
        sheet.getRangeByIndex(1, c).columnWidth = 14;
      }
      sheet.getRangeByIndex(1, 29).columnWidth = 30; // Signature column

      int dataRow = subHeaderRow + 1;
      for (final group in groups) {
        final groupStartRow = dataRow;
        final groupEndRow = dataRow + group.indicatorRows.length - 1;

        for (int ri = 0; ri < group.indicatorRows.length; ri++) {
          final row = group.indicatorRows[ri];
          final rowBg = ri % 2 == 0 ? '#FFFFFF' : '#F5F8FB';

          // S.N. — only on first row of group
          if (ri == 0) {
            sheet.getRangeByIndex(dataRow, 1).setNumber(row.sn.toDouble());
          }
          sheet.getRangeByIndex(dataRow, 1).cellStyle.backColor = '#E58A1F';
          sheet.getRangeByIndex(dataRow, 1).cellStyle.bold = true;
          sheet.getRangeByIndex(dataRow, 1).cellStyle.hAlign =
              xlsio.HAlignType.center;
          sheet.getRangeByIndex(dataRow, 1).cellStyle.borders.all.lineStyle =
              xlsio.LineStyle.thin;

          // Employee name (only on first row of group, merged)
          if (ri == 0) {
            sheet.getRangeByIndex(dataRow, 2).setText(group.employeeName);
            if (group.indicatorRows.length > 1) {
              sheet.getRangeByIndex(groupStartRow, 2, groupEndRow, 2).merge();
            }
            sheet.getRangeByIndex(dataRow, 2).cellStyle.bold = true;
            sheet.getRangeByIndex(dataRow, 2).cellStyle.backColor = '#EEF4FF';
            sheet.getRangeByIndex(dataRow, 2).cellStyle.fontColor = '#1A3A6B';
            sheet.getRangeByIndex(dataRow, 2).cellStyle.vAlign =
                xlsio.VAlignType.center;
            sheet.getRangeByIndex(dataRow, 2).cellStyle.borders.all.lineStyle =
                xlsio.LineStyle.thin;
          }

          sheet.getRangeByIndex(dataRow, 3).setText(row.template.name);
          sheet.getRangeByIndex(dataRow, 3).cellStyle.backColor = rowBg;
          sheet.getRangeByIndex(dataRow, 3).cellStyle.borders.all.lineStyle =
              xlsio.LineStyle.thin;

          final casStr = row.cascadeValue != null
              ? '${row.cascadeValue!.toStringAsFixed(2)}%'
              : '—';
          sheet.getRangeByIndex(dataRow, 4).setText(casStr);
          sheet.getRangeByIndex(dataRow, 4).cellStyle.backColor = rowBg;
          sheet.getRangeByIndex(dataRow, 4).cellStyle.hAlign =
              xlsio.HAlignType.center;
          sheet.getRangeByIndex(dataRow, 4).cellStyle.borders.all.lineStyle =
              xlsio.LineStyle.thin;

          col = 5;
          for (final month in _kMonths) {
            final monthVms = row.empMonthData[month] ?? [];
            final vm = monthVms.firstWhere(
              (v) => v.template.indicatorKey == row.template.indicatorKey,
              orElse: () => _KpiViewModel(template: row.template),
            );
            final planRaw = vm.planValue;
            if (planRaw != null && planRaw != 0) {
              if (row.template.isPercentage) {
                sheet
                    .getRangeByIndex(dataRow, col)
                    .setText('${planRaw.toStringAsFixed(2)}%');
              } else if (row.template.isFinancial) {
                sheet.getRangeByIndex(dataRow, col).setNumber(planRaw * 1000.0);
              } else {
                sheet.getRangeByIndex(dataRow, col).setNumber(planRaw);
              }
            } else {
              sheet.getRangeByIndex(dataRow, col).setText('—');
            }
            sheet.getRangeByIndex(dataRow, col).cellStyle.backColor = rowBg;
            sheet.getRangeByIndex(dataRow, col).cellStyle.hAlign =
                xlsio.HAlignType.right;
            sheet
                    .getRangeByIndex(dataRow, col)
                    .cellStyle
                    .borders
                    .all
                    .lineStyle =
                xlsio.LineStyle.thin;
            col++;

            final agpRaw = vm.agpValue;
            if (!row.template.isPercentage && agpRaw != null && agpRaw != 0) {
              if (row.template.isFinancial) {
                sheet.getRangeByIndex(dataRow, col).setNumber(agpRaw * 1000.0);
              } else {
                sheet.getRangeByIndex(dataRow, col).setNumber(agpRaw);
              }
            } else {
              sheet.getRangeByIndex(dataRow, col).setText('—');
            }
            sheet.getRangeByIndex(dataRow, col).cellStyle.backColor = rowBg;
            sheet.getRangeByIndex(dataRow, col).cellStyle.hAlign =
                xlsio.HAlignType.right;
            sheet
                    .getRangeByIndex(dataRow, col)
                    .cellStyle
                    .borders
                    .all
                    .lineStyle =
                xlsio.LineStyle.thin;
            col++;
          }

          // Signature column — blank and editable
          sheet.getRangeByIndex(dataRow, 29).setText('');
          sheet.getRangeByIndex(dataRow, 29).cellStyle.backColor = rowBg;
          sheet.getRangeByIndex(dataRow, 29).cellStyle.borders.all.lineStyle =
              xlsio.LineStyle.thin;

          dataRow++;
        }
      }

      final bytes = Uint8List.fromList(workbook.saveAsStream());
      workbook.dispose();
      return bytes;
    } catch (e) {
      return null;
    }
  }

  // ── ALL STAFF SINGLE MONTH PNG ────────────────────────────────────────────
  Future<Uint8List?> _buildAllStaffSingleMonthPng() async {
    if (_allStaffEmployees.isEmpty || _selectedMonth == null) return null;
    try {
      final month = _selectedMonth!;
      const double scale = 3.0;
      const double snW = 60.0;
      const double empNameW = 180.0;
      const double indW = 200.0;
      const double casW = 110.0;
      const double planW = 140.0;
      const double agpW = 140.0;
      const double sigW = 160.0;
      const double outerPad = 3.0;
      const double tableW = snW + empNameW + indW + casW + planW + agpW + sigW;
      const double canvasW = tableW + outerPad * 2;
      const double titleBarH = 44.0;
      const double metaRowH = 36.0;
      const double colHeaderH = 28.0;
      const double rowH = 30.0;
      const double footerH = 28.0;

      final filteredTemplates =
          (_selectedIndicatorFilter == null ||
              _selectedIndicatorFilter == 'All Indicators')
          ? _kKpiTemplates
          : _kKpiTemplates
                .where((t) => t.name == _selectedIndicatorFilter)
                .toList();

      // Build groups — S.N. per employee
      final List<_EmployeeGroup> groups = [];
      int empSn = 1;
      for (final emp in _allStaffEmployees) {
        final username = emp['username'] as String? ?? '';
        final fullName = emp['full_name'] as String? ?? username;
        final empMonthData = _allStaffFullYearData[username] ?? {};
        final List<_IndicatorRowData> indicatorRows = [];
        for (final template in filteredTemplates) {
          double? cascadeValue;
          final monthVms = empMonthData[month] ?? [];
          final vm = monthVms.firstWhere(
            (v) => v.template.indicatorKey == template.indicatorKey,
            orElse: () => _KpiViewModel(template: template),
          );
          if (vm.cascadeValue != null) cascadeValue = vm.cascadeValue;
          indicatorRows.add(
            _IndicatorRowData(
              sn: empSn,
              template: template,
              cascadeValue: cascadeValue,
              empMonthData: empMonthData,
            ),
          );
        }
        if (indicatorRows.isNotEmpty) {
          groups.add(
            _EmployeeGroup(
              employeeName: fullName,
              username: username,
              indicatorRows: indicatorRows,
            ),
          );
          empSn++;
        }
      }

      if (groups.isEmpty) return null;

      final int totalRows = groups.fold(
        0,
        (sum, g) => sum + g.indicatorRows.length,
      );
      final double totalHeight =
          titleBarH +
          metaRowH +
          colHeaderH +
          totalRows * rowH +
          footerH +
          outerPad * 2;

      final recorder = ui.PictureRecorder();
      final canvas = Canvas(
        recorder,
        Rect.fromLTWH(0, 0, canvasW * scale, totalHeight * scale),
      );
      canvas.scale(scale, scale);
      canvas.drawRect(
        Rect.fromLTWH(0, 0, canvasW, totalHeight),
        Paint()..color = Colors.white,
      );

      double y = outerPad;

      // Title bar
      canvas.drawRect(
        Rect.fromLTWH(outerPad, y, tableW, titleBarH),
        Paint()..color = const Color(0xFFE58A1F),
      );
      canvas.drawParagraph(
        _buildParagraph(
          'Plan Display Dashboard — All Staff | $month',
          ui.TextStyle(
            color: Colors.white,
            fontSize: 15,
            fontWeight: FontWeight.w700,
            fontFamily: 'sans-serif',
          ),
          tableW - 16,
          align: ui.TextAlign.center,
        ),
        Offset(outerPad + 8, y + (titleBarH - 18) / 2),
      );
      y += titleBarH;

      // Metadata row
      canvas.drawRect(
        Rect.fromLTWH(outerPad, y, tableW, metaRowH),
        Paint()..color = const Color(0xFF4472C4),
      );
      final metaStyle = ui.TextStyle(
        color: Colors.white,
        fontSize: 11,
        fontWeight: FontWeight.w700,
        fontFamily: 'sans-serif',
      );
      final metaColW = tableW / 3;
      canvas.drawParagraph(
        _buildParagraph(
          'All Staff',
          metaStyle,
          metaColW - 8,
          align: ui.TextAlign.center,
        ),
        Offset(outerPad + 4, y + (metaRowH - 13) / 2),
      );
      canvas.drawParagraph(
        _buildParagraph(
          _displayBranch,
          metaStyle,
          metaColW - 8,
          align: ui.TextAlign.center,
        ),
        Offset(outerPad + metaColW + 4, y + (metaRowH - 13) / 2),
      );
      canvas.drawParagraph(
        _buildParagraph(
          _dateStr,
          metaStyle,
          metaColW - 8,
          align: ui.TextAlign.center,
        ),
        Offset(outerPad + metaColW * 2 + 4, y + (metaRowH - 13) / 2),
      );
      y += metaRowH;

      final blackDivider = Paint()
        ..color = Colors.black
        ..strokeWidth = 0.7;
      final hStyle = ui.TextStyle(
        color: Colors.black,
        fontSize: 10,
        fontWeight: FontWeight.w900,
        fontFamily: 'sans-serif',
      );
      final cellStyle = ui.TextStyle(
        color: Colors.black,
        fontSize: 10,
        fontWeight: FontWeight.w600,
        fontFamily: 'sans-serif',
      );

      // Column header
      canvas.drawRect(
        Rect.fromLTWH(outerPad, y, tableW, colHeaderH),
        Paint()..color = Colors.white,
      );
      double cx = outerPad;
      canvas.drawParagraph(
        _buildParagraph('S.N.', hStyle, snW - 4, align: ui.TextAlign.center),
        Offset(cx + 2, y + (colHeaderH - 12) / 2),
      );
      cx += snW;
      canvas.drawLine(Offset(cx, y), Offset(cx, y + colHeaderH), blackDivider);
      canvas.drawParagraph(
        _buildParagraph('Employee Name', hStyle, empNameW - 8),
        Offset(cx + 4, y + (colHeaderH - 12) / 2),
      );
      cx += empNameW;
      canvas.drawLine(Offset(cx, y), Offset(cx, y + colHeaderH), blackDivider);
      canvas.drawParagraph(
        _buildParagraph('Performance Indicator', hStyle, indW - 8),
        Offset(cx + 4, y + (colHeaderH - 12) / 2),
      );
      cx += indW;
      canvas.drawLine(Offset(cx, y), Offset(cx, y + colHeaderH), blackDivider);
      canvas.drawParagraph(
        _buildParagraph(
          'Cascading %',
          hStyle,
          casW - 4,
          align: ui.TextAlign.center,
        ),
        Offset(cx + 2, y + (colHeaderH - 12) / 2),
      );
      cx += casW;
      canvas.drawLine(Offset(cx, y), Offset(cx, y + colHeaderH), blackDivider);
      canvas.drawParagraph(
        _buildParagraph(
          '$month Plan',
          hStyle,
          planW - 4,
          align: ui.TextAlign.center,
        ),
        Offset(cx + 2, y + (colHeaderH - 12) / 2),
      );
      cx += planW;
      canvas.drawLine(Offset(cx, y), Offset(cx, y + colHeaderH), blackDivider);
      canvas.drawParagraph(
        _buildParagraph('AGP', hStyle, agpW - 4, align: ui.TextAlign.center),
        Offset(cx + 2, y + (colHeaderH - 12) / 2),
      );
      cx += agpW;
      canvas.drawLine(Offset(cx, y), Offset(cx, y + colHeaderH), blackDivider);
      canvas.drawParagraph(
        _buildParagraph(
          'Signature',
          hStyle,
          sigW - 4,
          align: ui.TextAlign.center,
        ),
        Offset(cx + 2, y + (colHeaderH - 12) / 2),
      );
      canvas.drawLine(
        Offset(outerPad, y + colHeaderH),
        Offset(outerPad + tableW, y + colHeaderH),
        Paint()
          ..color = Colors.black
          ..strokeWidth = 1.5,
      );
      y += colHeaderH;

      final rowBorderPaint = Paint()
        ..color = Colors.black
        ..strokeWidth = 0.5;

      for (final group in groups) {
        final groupRowCount = group.indicatorRows.length;
        final groupH = groupRowCount * rowH;

        // Employee name spanning all rows — left-aligned, vertically centered
        canvas.drawRect(
          Rect.fromLTWH(outerPad + snW, y, empNameW, groupH),
          Paint()..color = const Color(0xFFEEF4FF),
        );
        {
          final empNameStyle = ui.TextStyle(
            color: const Color(0xFF1A3A6B),
            fontSize: 11,
            fontWeight: FontWeight.w800,
            fontFamily: 'sans-serif',
          );
          final pb =
              ui.ParagraphBuilder(
                  ui.ParagraphStyle(
                    textAlign: ui.TextAlign.left,
                    maxLines: 3,
                    ellipsis: '…',
                  ),
                )
                ..pushStyle(empNameStyle)
                ..addText(group.employeeName);
          final para = pb.build();
          para.layout(ui.ParagraphConstraints(width: empNameW - 10));
          final textH = para.height;
          final textY = y + (groupH - textH) / 2;
          canvas.drawParagraph(para, Offset(outerPad + snW + 5, textY));
        }
        canvas.drawLine(
          Offset(outerPad + snW + empNameW, y),
          Offset(outerPad + snW + empNameW, y + groupH),
          blackDivider,
        );
        canvas.drawLine(
          Offset(outerPad, y + groupH),
          Offset(outerPad + tableW, y + groupH),
          Paint()
            ..color = Colors.black
            ..strokeWidth = 1.2,
        );

        double rowY = y;
        bool firstRow = true;
        for (final row in group.indicatorRows) {
          // Draw white background only for columns AFTER the Employee Name column
          // to avoid overwriting the already-drawn employee name cell
          canvas.drawRect(
            Rect.fromLTWH(
              outerPad + snW + empNameW,
              rowY,
              tableW - snW - empNameW,
              rowH,
            ),
            Paint()..color = Colors.white,
          );
          canvas.drawRect(
            Rect.fromLTWH(outerPad, rowY, snW, rowH),
            Paint()..color = const Color(0xFFE58A1F),
          );
          if (firstRow) {
            canvas.drawParagraph(
              _buildParagraph(
                '${row.sn}',
                hStyle,
                snW - 4,
                align: ui.TextAlign.center,
              ),
              Offset(outerPad + 2, rowY + (rowH - 12) / 2),
            );
          }
          canvas.drawLine(
            Offset(outerPad + snW, rowY),
            Offset(outerPad + snW, rowY + rowH),
            blackDivider,
          );

          cx = outerPad + snW + empNameW;
          canvas.drawParagraph(
            _buildParagraph(row.template.name, cellStyle, indW - 8),
            Offset(cx + 4, rowY + (rowH - 12) / 2),
          );
          cx += indW;
          canvas.drawLine(
            Offset(cx, rowY),
            Offset(cx, rowY + rowH),
            blackDivider,
          );

          final casStr = row.cascadeValue != null
              ? '${row.cascadeValue!.toStringAsFixed(2)}%'
              : '—';
          canvas.drawParagraph(
            _buildParagraph(
              casStr,
              cellStyle,
              casW - 4,
              align: ui.TextAlign.center,
            ),
            Offset(cx + 2, rowY + (rowH - 12) / 2),
          );
          cx += casW;
          canvas.drawLine(
            Offset(cx, rowY),
            Offset(cx, rowY + rowH),
            blackDivider,
          );

          final monthVms = row.empMonthData[month] ?? [];
          final vm = monthVms.firstWhere(
            (v) => v.template.indicatorKey == row.template.indicatorKey,
            orElse: () => _KpiViewModel(template: row.template),
          );
          canvas.drawParagraph(
            _buildParagraph(
              _formatPlanValueForVm(vm),
              cellStyle,
              planW - 4,
              align: ui.TextAlign.center,
            ),
            Offset(cx + 2, rowY + (rowH - 12) / 2),
          );
          cx += planW;
          canvas.drawLine(
            Offset(cx, rowY),
            Offset(cx, rowY + rowH),
            blackDivider,
          );
          canvas.drawParagraph(
            _buildParagraph(
              _formatAgpValueForVm(vm),
              cellStyle,
              agpW - 4,
              align: ui.TextAlign.center,
            ),
            Offset(cx + 2, rowY + (rowH - 12) / 2),
          );
          cx += agpW;
          canvas.drawLine(
            Offset(cx, rowY),
            Offset(cx, rowY + rowH),
            blackDivider,
          );
          // Signature cell — blank

          canvas.drawLine(
            Offset(outerPad, rowY + rowH),
            Offset(outerPad + tableW, rowY + rowH),
            rowBorderPaint,
          );
          rowY += rowH;
          firstRow = false;
        }
        y += groupH;
      }

      // Footer
      canvas.drawRect(
        Rect.fromLTWH(outerPad, y, tableW, footerH),
        Paint()..color = Colors.white,
      );
      canvas.drawParagraph(
        _buildParagraph(
          'CONFIDENTIAL INTERNAL DOCUMENT  |  $_selectedPeriod  |  All Staff | $month',
          ui.TextStyle(
            color: const Color(0xFF0F1B29),
            fontSize: 8,
            fontWeight: FontWeight.w600,
            fontFamily: 'sans-serif',
          ),
          tableW - 16,
          align: ui.TextAlign.center,
        ),
        Offset(outerPad + 8, y + (footerH - 10) / 2),
      );

      final picture = recorder.endRecording();
      final img = await picture.toImage(
        (canvasW * scale).toInt(),
        (totalHeight * scale).toInt(),
      );
      final byteData = await img.toByteData(format: ui.ImageByteFormat.png);
      return byteData?.buffer.asUint8List();
    } catch (e) {
      return null;
    }
  }

  // ── ALL STAFF SINGLE MONTH PDF ────────────────────────────────────────────
  Future<Uint8List?> _buildAllStaffSingleMonthPdf() async {
    if (_allStaffEmployees.isEmpty || _selectedMonth == null) return null;
    try {
      final month = _selectedMonth!;
      final filteredTemplates =
          (_selectedIndicatorFilter == null ||
              _selectedIndicatorFilter == 'All Indicators')
          ? _kKpiTemplates
          : _kKpiTemplates
                .where((t) => t.name == _selectedIndicatorFilter)
                .toList();

      final List<_EmployeeGroup> groups = [];
      int empSn = 1;
      for (final emp in _allStaffEmployees) {
        final username = emp['username'] as String? ?? '';
        final fullName = emp['full_name'] as String? ?? username;
        final empMonthData = _allStaffFullYearData[username] ?? {};
        final List<_IndicatorRowData> indicatorRows = [];
        for (final template in filteredTemplates) {
          double? cascadeValue;
          final monthVms = empMonthData[month] ?? [];
          final vm = monthVms.firstWhere(
            (v) => v.template.indicatorKey == template.indicatorKey,
            orElse: () => _KpiViewModel(template: template),
          );
          if (vm.cascadeValue != null) cascadeValue = vm.cascadeValue;
          indicatorRows.add(
            _IndicatorRowData(
              sn: empSn,
              template: template,
              cascadeValue: cascadeValue,
              empMonthData: empMonthData,
            ),
          );
        }
        if (indicatorRows.isNotEmpty) {
          groups.add(
            _EmployeeGroup(
              employeeName: fullName,
              username: username,
              indicatorRows: indicatorRows,
            ),
          );
          empSn++;
        }
      }

      if (groups.isEmpty) return null;

      final document = sfpdf.PdfDocument();
      document.pageSettings.orientation = sfpdf.PdfPageOrientation.landscape;
      document.pageSettings.margins.all = 18;

      final orangeBrush = sfpdf.PdfSolidBrush(sfpdf.PdfColor(229, 138, 31));
      final navyBrush = sfpdf.PdfSolidBrush(sfpdf.PdfColor(15, 27, 41));
      final whiteBrush = sfpdf.PdfSolidBrush(sfpdf.PdfColor(255, 255, 255));
      final blackBrush = sfpdf.PdfSolidBrush(sfpdf.PdfColor(0, 0, 0));
      final iceBlue = sfpdf.PdfSolidBrush(sfpdf.PdfColor(217, 232, 245));
      final navyTextBrush = sfpdf.PdfSolidBrush(sfpdf.PdfColor(15, 27, 41));
      final empNameBrush = sfpdf.PdfSolidBrush(sfpdf.PdfColor(238, 244, 255));
      final rowOdd = sfpdf.PdfSolidBrush(sfpdf.PdfColor(248, 250, 252));
      final rowEven = sfpdf.PdfSolidBrush(sfpdf.PdfColor(255, 255, 255));

      final titleFont = sfpdf.PdfStandardFont(
        sfpdf.PdfFontFamily.helvetica,
        11,
        style: sfpdf.PdfFontStyle.bold,
      );
      final metaFont = sfpdf.PdfStandardFont(
        sfpdf.PdfFontFamily.helvetica,
        9,
        style: sfpdf.PdfFontStyle.bold,
      );
      final headerFont = sfpdf.PdfStandardFont(
        sfpdf.PdfFontFamily.helvetica,
        8,
        style: sfpdf.PdfFontStyle.bold,
      );
      final cellFont = sfpdf.PdfStandardFont(
        sfpdf.PdfFontFamily.helvetica,
        8,
        style: sfpdf.PdfFontStyle.bold,
      );
      final footerFont = sfpdf.PdfStandardFont(
        sfpdf.PdfFontFamily.helvetica,
        7,
        style: sfpdf.PdfFontStyle.bold,
      );

      sfpdf.PdfPage? page;
      sfpdf.PdfGraphics? g;
      double pageWidth = 0;
      double pageHeight = 0;
      double y = 0;
      const double rowH = 20.0;
      const double pageBottomMargin = 20.0;

      void addPage() {
        page = document.pages.add();
        g = page!.graphics;
        pageWidth = page!.getClientSize().width;
        pageHeight = page!.getClientSize().height;
        y = 0;
      }

      addPage();

      final double snW = pageWidth * 0.04;
      final double empNameW = pageWidth * 0.15;
      final double indW = pageWidth * 0.20;
      final double casW = pageWidth * 0.10;
      final double planW = pageWidth * 0.14;
      final double agpW = pageWidth * 0.14;
      final double sigW = pageWidth * 0.13;

      void drawPageHeader() {
        g!.drawRectangle(
          brush: orangeBrush,
          bounds: Rect.fromLTWH(0, y, pageWidth, 26),
        );
        g!.drawString(
          'Plan Display Dashboard — All Staff | $month',
          titleFont,
          brush: whiteBrush,
          bounds: Rect.fromLTWH(4, y + 3, pageWidth - 8, 20),
          format: sfpdf.PdfStringFormat(
            alignment: sfpdf.PdfTextAlignment.center,
            lineAlignment: sfpdf.PdfVerticalAlignment.middle,
          ),
        );
        y += 26;

        g!.drawRectangle(
          brush: navyBrush,
          bounds: Rect.fromLTWH(0, y, pageWidth, 20),
        );
        final colSec = pageWidth / 3;
        g!.drawString(
          'All Staff',
          metaFont,
          brush: whiteBrush,
          bounds: Rect.fromLTWH(4, y + 2, colSec - 8, 16),
          format: sfpdf.PdfStringFormat(
            alignment: sfpdf.PdfTextAlignment.center,
            lineAlignment: sfpdf.PdfVerticalAlignment.middle,
          ),
        );
        g!.drawString(
          _displayBranch,
          metaFont,
          brush: whiteBrush,
          bounds: Rect.fromLTWH(colSec + 4, y + 2, colSec - 8, 16),
          format: sfpdf.PdfStringFormat(
            alignment: sfpdf.PdfTextAlignment.center,
            lineAlignment: sfpdf.PdfVerticalAlignment.middle,
          ),
        );
        g!.drawString(
          _dateStr,
          metaFont,
          brush: whiteBrush,
          bounds: Rect.fromLTWH(colSec * 2 + 4, y + 2, colSec - 8, 16),
          format: sfpdf.PdfStringFormat(
            alignment: sfpdf.PdfTextAlignment.center,
            lineAlignment: sfpdf.PdfVerticalAlignment.middle,
          ),
        );
        y += 20;

        g!.drawRectangle(
          brush: iceBlue,
          bounds: Rect.fromLTWH(0, y, pageWidth, 18),
        );
        double cx = 0;
        g!.drawString(
          'S.N.',
          headerFont,
          brush: navyTextBrush,
          bounds: Rect.fromLTWH(cx + 1, y + 2, snW - 2, 14),
          format: sfpdf.PdfStringFormat(
            alignment: sfpdf.PdfTextAlignment.center,
          ),
        );
        cx += snW;
        g!.drawString(
          'Employee Name',
          headerFont,
          brush: navyTextBrush,
          bounds: Rect.fromLTWH(cx + 1, y + 2, empNameW - 2, 14),
        );
        cx += empNameW;
        g!.drawString(
          'Performance Indicator',
          headerFont,
          brush: navyTextBrush,
          bounds: Rect.fromLTWH(cx + 1, y + 2, indW - 2, 14),
        );
        cx += indW;
        g!.drawString(
          'Cascading %',
          headerFont,
          brush: navyTextBrush,
          bounds: Rect.fromLTWH(cx + 1, y + 2, casW - 2, 14),
          format: sfpdf.PdfStringFormat(
            alignment: sfpdf.PdfTextAlignment.center,
          ),
        );
        cx += casW;
        g!.drawString(
          '$month Plan',
          headerFont,
          brush: navyTextBrush,
          bounds: Rect.fromLTWH(cx + 1, y + 2, planW - 2, 14),
          format: sfpdf.PdfStringFormat(
            alignment: sfpdf.PdfTextAlignment.center,
          ),
        );
        cx += planW;
        g!.drawString(
          'AGP',
          headerFont,
          brush: navyTextBrush,
          bounds: Rect.fromLTWH(cx + 1, y + 2, agpW - 2, 14),
          format: sfpdf.PdfStringFormat(
            alignment: sfpdf.PdfTextAlignment.center,
          ),
        );
        cx += agpW;
        g!.drawString(
          'Signature',
          headerFont,
          brush: navyTextBrush,
          bounds: Rect.fromLTWH(cx + 1, y + 2, sigW - 2, 14),
          format: sfpdf.PdfStringFormat(
            alignment: sfpdf.PdfTextAlignment.center,
          ),
        );
        y += 18;
      }

      drawPageHeader();

      final rowBorderPen = sfpdf.PdfPen(
        sfpdf.PdfColor(176, 196, 216),
        width: 0.4,
      );
      final groupBorderPen = sfpdf.PdfPen(sfpdf.PdfColor(0, 0, 0), width: 0.8);

      for (final group in groups) {
        final groupRowCount = group.indicatorRows.length;
        final groupH = groupRowCount * rowH;

        if (y + groupH > pageHeight - pageBottomMargin) {
          g!.drawString(
            'CONFIDENTIAL  |  $_selectedPeriod  |  Continued...',
            footerFont,
            brush: navyTextBrush,
            bounds: Rect.fromLTWH(0, pageHeight - 14, pageWidth, 12),
            format: sfpdf.PdfStringFormat(
              alignment: sfpdf.PdfTextAlignment.center,
            ),
          );
          addPage();
          drawPageHeader();
        }

        double rowY = y;
        for (int ri = 0; ri < group.indicatorRows.length; ri++) {
          final row = group.indicatorRows[ri];
          final rowBrush = ri % 2 == 0 ? rowOdd : rowEven;
          g!.drawRectangle(
            brush: rowBrush,
            bounds: Rect.fromLTWH(0, rowY, pageWidth, rowH),
          );
          g!.drawRectangle(
            brush: orangeBrush,
            bounds: Rect.fromLTWH(0, rowY, snW, rowH),
          );
          if (ri == 0) {
            g!.drawString(
              '${row.sn}',
              cellFont,
              brush: blackBrush,
              bounds: Rect.fromLTWH(1, rowY + 2, snW - 2, rowH - 4),
              format: sfpdf.PdfStringFormat(
                alignment: sfpdf.PdfTextAlignment.center,
                lineAlignment: sfpdf.PdfVerticalAlignment.middle,
              ),
            );
          }
          if (ri == 0) {
            g!.drawRectangle(
              brush: empNameBrush,
              bounds: Rect.fromLTWH(snW, rowY, empNameW, groupH),
            );
            g!.drawString(
              group.employeeName,
              cellFont,
              brush: sfpdf.PdfSolidBrush(sfpdf.PdfColor(26, 58, 107)),
              bounds: Rect.fromLTWH(snW + 2, rowY, empNameW - 4, groupH),
              format: sfpdf.PdfStringFormat(
                alignment: sfpdf.PdfTextAlignment.left,
                lineAlignment: sfpdf.PdfVerticalAlignment.middle,
              ),
            );
          }
          double cx = snW + empNameW;
          g!.drawString(
            row.template.name,
            cellFont,
            brush: blackBrush,
            bounds: Rect.fromLTWH(cx + 1, rowY + 2, indW - 2, rowH - 4),
            format: sfpdf.PdfStringFormat(
              lineAlignment: sfpdf.PdfVerticalAlignment.middle,
            ),
          );
          cx += indW;
          final casStr = row.cascadeValue != null
              ? '${row.cascadeValue!.toStringAsFixed(1)}%'
              : '—';
          g!.drawString(
            casStr,
            cellFont,
            brush: blackBrush,
            bounds: Rect.fromLTWH(cx + 1, rowY + 2, casW - 2, rowH - 4),
            format: sfpdf.PdfStringFormat(
              alignment: sfpdf.PdfTextAlignment.center,
              lineAlignment: sfpdf.PdfVerticalAlignment.middle,
            ),
          );
          cx += casW;
          final monthVms = row.empMonthData[month] ?? [];
          final vm = monthVms.firstWhere(
            (v) => v.template.indicatorKey == row.template.indicatorKey,
            orElse: () => _KpiViewModel(template: row.template),
          );
          g!.drawString(
            _formatPlanValueForVm(vm),
            cellFont,
            brush: blackBrush,
            bounds: Rect.fromLTWH(cx + 1, rowY + 2, planW - 2, rowH - 4),
            format: sfpdf.PdfStringFormat(
              alignment: sfpdf.PdfTextAlignment.right,
              lineAlignment: sfpdf.PdfVerticalAlignment.middle,
            ),
          );
          cx += planW;
          g!.drawString(
            _formatAgpValueForVm(vm),
            cellFont,
            brush: blackBrush,
            bounds: Rect.fromLTWH(cx + 1, rowY + 2, agpW - 2, rowH - 4),
            format: sfpdf.PdfStringFormat(
              alignment: sfpdf.PdfTextAlignment.right,
              lineAlignment: sfpdf.PdfVerticalAlignment.middle,
            ),
          );
          // Signature cell — blank
          g!.drawLine(
            rowBorderPen,
            Offset(0, rowY + rowH),
            Offset(pageWidth, rowY + rowH),
          );
          rowY += rowH;
        }
        g!.drawLine(
          groupBorderPen,
          Offset(0, y + groupH),
          Offset(pageWidth, y + groupH),
        );
        y += groupH;
      }

      g!.drawString(
        'CONFIDENTIAL INTERNAL DOCUMENT  |  $_selectedPeriod  |  All Staff | $month',
        footerFont,
        brush: navyTextBrush,
        bounds: Rect.fromLTWH(0, pageHeight - 14, pageWidth, 12),
        format: sfpdf.PdfStringFormat(alignment: sfpdf.PdfTextAlignment.center),
      );

      final bytes = Uint8List.fromList(await document.save());
      document.dispose();
      return bytes;
    } catch (e) {
      return null;
    }
  }

  // ── ALL STAFF SINGLE MONTH EXCEL ──────────────────────────────────────────
  Future<Uint8List?> _buildAllStaffSingleMonthExcel() async {
    if (_allStaffEmployees.isEmpty || _selectedMonth == null) return null;
    try {
      final month = _selectedMonth!;
      final filteredTemplates =
          (_selectedIndicatorFilter == null ||
              _selectedIndicatorFilter == 'All Indicators')
          ? _kKpiTemplates
          : _kKpiTemplates
                .where((t) => t.name == _selectedIndicatorFilter)
                .toList();

      final List<_EmployeeGroup> groups = [];
      int empSn = 1;
      for (final emp in _allStaffEmployees) {
        final username = emp['username'] as String? ?? '';
        final fullName = emp['full_name'] as String? ?? username;
        final empMonthData = _allStaffFullYearData[username] ?? {};
        final List<_IndicatorRowData> indicatorRows = [];
        for (final template in filteredTemplates) {
          double? cascadeValue;
          final monthVms = empMonthData[month] ?? [];
          final vm = monthVms.firstWhere(
            (v) => v.template.indicatorKey == template.indicatorKey,
            orElse: () => _KpiViewModel(template: template),
          );
          if (vm.cascadeValue != null) cascadeValue = vm.cascadeValue;
          indicatorRows.add(
            _IndicatorRowData(
              sn: empSn,
              template: template,
              cascadeValue: cascadeValue,
              empMonthData: empMonthData,
            ),
          );
        }
        if (indicatorRows.isNotEmpty) {
          groups.add(
            _EmployeeGroup(
              employeeName: fullName,
              username: username,
              indicatorRows: indicatorRows,
            ),
          );
          empSn++;
        }
      }

      if (groups.isEmpty) return null;

      final workbook = xlsio.Workbook();
      final sheet = workbook.worksheets[0];
      sheet.name = 'All Staff $month';

      // Columns: S.N(1) + EmpName(2) + Indicator(3) + Cascade(4) + Plan(5) + AGP(6) + Signature(7)
      sheet
          .getRangeByIndex(1, 1)
          .setText('Plan Display Dashboard — All Staff | $month');
      sheet.getRangeByIndex(1, 1).cellStyle.bold = true;
      sheet.getRangeByIndex(1, 1).cellStyle.fontSize = 13;
      sheet.getRangeByIndex(1, 1).cellStyle.backColor = '#E58A1F';
      sheet.getRangeByIndex(1, 1).cellStyle.fontColor = '#FFFFFF';
      sheet.getRangeByIndex(1, 1, 1, 7).merge();

      sheet.getRangeByIndex(2, 1).setText('All Staff');
      sheet.getRangeByIndex(2, 2).setText(_displayBranch);
      sheet.getRangeByIndex(2, 3).setText(_dateStr);
      sheet.getRangeByIndex(2, 4).setText('Period: $_selectedPeriod');
      for (int c = 1; c <= 4; c++) {
        sheet.getRangeByIndex(2, c).cellStyle.bold = true;
        sheet.getRangeByIndex(2, c).cellStyle.backColor = '#4472C4';
        sheet.getRangeByIndex(2, c).cellStyle.fontColor = '#FFFFFF';
      }

      const int headerRow = 4;
      sheet.getRangeByIndex(headerRow, 1).setText('S.N.');
      sheet.getRangeByIndex(headerRow, 2).setText('Employee Name');
      sheet.getRangeByIndex(headerRow, 3).setText('Performance Indicator');
      sheet.getRangeByIndex(headerRow, 4).setText('Cascading %');
      sheet.getRangeByIndex(headerRow, 5).setText('$month Plan');
      sheet.getRangeByIndex(headerRow, 6).setText('AGP');
      sheet.getRangeByIndex(headerRow, 7).setText('Signature');
      for (int c = 1; c <= 7; c++) {
        sheet.getRangeByIndex(headerRow, c).cellStyle.bold = true;
        sheet.getRangeByIndex(headerRow, c).cellStyle.backColor = '#D9E8F5';
        sheet.getRangeByIndex(headerRow, c).cellStyle.fontColor = '#0F1B29';
        sheet.getRangeByIndex(headerRow, c).cellStyle.borders.all.lineStyle =
            xlsio.LineStyle.thin;
      }

      sheet.getRangeByIndex(1, 1).columnWidth = 5;
      sheet.getRangeByIndex(1, 2).columnWidth = 22;
      sheet.getRangeByIndex(1, 3).columnWidth = 30;
      sheet.getRangeByIndex(1, 4).columnWidth = 12;
      sheet.getRangeByIndex(1, 5).columnWidth = 18;
      sheet.getRangeByIndex(1, 6).columnWidth = 18;
      sheet.getRangeByIndex(1, 7).columnWidth = 30;

      int dataRow = headerRow + 1;
      for (final group in groups) {
        final groupStartRow = dataRow;
        final groupEndRow = dataRow + group.indicatorRows.length - 1;

        for (int ri = 0; ri < group.indicatorRows.length; ri++) {
          final row = group.indicatorRows[ri];
          final rowBg = ri % 2 == 0 ? '#FFFFFF' : '#F5F8FB';

          if (ri == 0) {
            sheet.getRangeByIndex(dataRow, 1).setNumber(row.sn.toDouble());
          }
          sheet.getRangeByIndex(dataRow, 1).cellStyle.backColor = '#E58A1F';
          sheet.getRangeByIndex(dataRow, 1).cellStyle.bold = true;
          sheet.getRangeByIndex(dataRow, 1).cellStyle.hAlign =
              xlsio.HAlignType.center;
          sheet.getRangeByIndex(dataRow, 1).cellStyle.borders.all.lineStyle =
              xlsio.LineStyle.thin;

          if (ri == 0) {
            sheet.getRangeByIndex(dataRow, 2).setText(group.employeeName);
            if (group.indicatorRows.length > 1) {
              sheet.getRangeByIndex(groupStartRow, 2, groupEndRow, 2).merge();
            }
            sheet.getRangeByIndex(dataRow, 2).cellStyle.bold = true;
            sheet.getRangeByIndex(dataRow, 2).cellStyle.backColor = '#EEF4FF';
            sheet.getRangeByIndex(dataRow, 2).cellStyle.fontColor = '#1A3A6B';
            sheet.getRangeByIndex(dataRow, 2).cellStyle.vAlign =
                xlsio.VAlignType.center;
            sheet.getRangeByIndex(dataRow, 2).cellStyle.borders.all.lineStyle =
                xlsio.LineStyle.thin;
          }

          sheet.getRangeByIndex(dataRow, 3).setText(row.template.name);
          sheet.getRangeByIndex(dataRow, 3).cellStyle.backColor = rowBg;
          sheet.getRangeByIndex(dataRow, 3).cellStyle.borders.all.lineStyle =
              xlsio.LineStyle.thin;

          final casStr = row.cascadeValue != null
              ? '${row.cascadeValue!.toStringAsFixed(2)}%'
              : '—';
          sheet.getRangeByIndex(dataRow, 4).setText(casStr);
          sheet.getRangeByIndex(dataRow, 4).cellStyle.backColor = rowBg;
          sheet.getRangeByIndex(dataRow, 4).cellStyle.hAlign =
              xlsio.HAlignType.center;
          sheet.getRangeByIndex(dataRow, 4).cellStyle.borders.all.lineStyle =
              xlsio.LineStyle.thin;

          final monthVms = row.empMonthData[month] ?? [];
          final vm = monthVms.firstWhere(
            (v) => v.template.indicatorKey == row.template.indicatorKey,
            orElse: () => _KpiViewModel(template: row.template),
          );

          final planRaw = vm.planValue;
          if (planRaw != null && planRaw != 0) {
            if (row.template.isPercentage) {
              sheet
                  .getRangeByIndex(dataRow, 5)
                  .setText('${planRaw.toStringAsFixed(2)}%');
            } else if (row.template.isFinancial) {
              sheet.getRangeByIndex(dataRow, 5).setNumber(planRaw * 1000.0);
            } else {
              sheet.getRangeByIndex(dataRow, 5).setNumber(planRaw);
            }
          } else {
            sheet.getRangeByIndex(dataRow, 5).setText('—');
          }
          sheet.getRangeByIndex(dataRow, 5).cellStyle.backColor = rowBg;
          sheet.getRangeByIndex(dataRow, 5).cellStyle.hAlign =
              xlsio.HAlignType.right;
          sheet.getRangeByIndex(dataRow, 5).cellStyle.borders.all.lineStyle =
              xlsio.LineStyle.thin;

          final agpRaw = vm.agpValue;
          if (!row.template.isPercentage && agpRaw != null && agpRaw != 0) {
            if (row.template.isFinancial) {
              sheet.getRangeByIndex(dataRow, 6).setNumber(agpRaw * 1000.0);
            } else {
              sheet.getRangeByIndex(dataRow, 6).setNumber(agpRaw);
            }
          } else {
            sheet.getRangeByIndex(dataRow, 6).setText('—');
          }
          sheet.getRangeByIndex(dataRow, 6).cellStyle.backColor = rowBg;
          sheet.getRangeByIndex(dataRow, 6).cellStyle.hAlign =
              xlsio.HAlignType.right;
          sheet.getRangeByIndex(dataRow, 6).cellStyle.borders.all.lineStyle =
              xlsio.LineStyle.thin;

          // Signature — blank and editable
          sheet.getRangeByIndex(dataRow, 7).setText('');
          sheet.getRangeByIndex(dataRow, 7).cellStyle.backColor = rowBg;
          sheet.getRangeByIndex(dataRow, 7).cellStyle.borders.all.lineStyle =
              xlsio.LineStyle.thin;

          dataRow++;
        }
      }

      final bytes = Uint8List.fromList(workbook.saveAsStream());
      workbook.dispose();
      return bytes;
    } catch (e) {
      return null;
    }
  }

  // ── Helper: format plan/agp for a given KpiViewModel (used in Full Year) ──
  String _formatPlanValueForVm(_KpiViewModel vm) {
    final v = vm.planValue;
    if (v == null) return '—';
    if (v == 0) return '0';
    if (vm.template.isPercentage) return '${v.toStringAsFixed(2)}%';
    if (vm.template.isFinancial) return _fmtNumber(v * 1000.0);
    return _fmtNumber(v);
  }

  String _formatAgpValueForVm(_KpiViewModel vm) {
    if (vm.template.isPercentage) return '—';
    final v = vm.agpValue;
    if (v == null) return '—';
    if (v == 0) return '0';
    if (vm.template.isFinancial) return _fmtNumber(v * 1000.0);
    return _fmtNumber(v);
  }

  List<Widget> _buildVerticalQuote() {
    final quote = _currentQuote;
    return [
      Text(
        quote,
        textAlign: TextAlign.center,
        style: GoogleFonts.merriweather(
          fontSize: 7.sp,
          color: const Color(0xFFDC2626),
          fontWeight: FontWeight.w700,
          height: 1.5,
        ),
      ),
    ];
  }

  // ── Selector Widget ───────────────────────────────────────────────────────
  Widget _buildSelectorDropdown() {
    final filtered = _selectorSearch.isEmpty
        ? null
        : _selectorSearch.toLowerCase();

    final filteredBranches = _availableBranches
        .where((b) => filtered == null || b.toLowerCase().contains(filtered))
        .toList();
    final filteredEmployees = _allEmployees
        .where(
          (e) =>
              filtered == null ||
              (e['full_name'] as String? ?? '').toLowerCase().contains(
                filtered,
              ) ||
              (e['username'] as String? ?? '').toLowerCase().contains(filtered),
        )
        .toList();

    String currentLabel;
    if (_allStaffMode) {
      currentLabel = 'All Staff';
    } else if (_mode == _PlanDashboardMode.branch) {
      currentLabel = _selectedBranch ?? 'Select Branch / Employee';
    } else {
      currentLabel =
          _selectedEmployeeData?['full_name'] as String? ??
          'Select Branch / Employee';
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        GestureDetector(
          onTap: () => setState(() => _showSelector = !_showSelector),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(6.0),
              border: Border.all(color: const Color(0xFF600000), width: 1.5),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    currentLabel,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.merriweather(
                      fontSize: 9.sp,
                      fontWeight: FontWeight.bold,
                      color: Colors.black,
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                Icon(
                  _showSelector
                      ? Icons.keyboard_arrow_up
                      : Icons.keyboard_arrow_down,
                  size: 16,
                  color: const Color(0xFF600000),
                ),
              ],
            ),
          ),
        ),
        if (_showSelector)
          Material(
            elevation: 8,
            borderRadius: BorderRadius.circular(6.0),
            child: Container(
              width: 260,
              constraints: const BoxConstraints(maxHeight: 320),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(6.0),
                border: Border.all(color: const Color(0xFF600000), width: 1),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.all(6),
                    child: TextField(
                      controller: _searchController,
                      onChanged: (v) => setState(() => _selectorSearch = v),
                      decoration: InputDecoration(
                        hintText: 'Search...',
                        hintStyle: GoogleFonts.inter(fontSize: 8.sp),
                        prefixIcon: const Icon(Icons.search, size: 16),
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 6,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(4.0),
                        ),
                      ),
                    ),
                  ),
                  Flexible(
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // ── ALL STAFF option — ALWAYS AVAILABLE ──────────
                          InkWell(
                            onTap: _selectAllStaff,
                            child: Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                              color: _allStaffMode
                                  ? const Color(0xFF1A3A6B).withAlpha(40)
                                  : Colors.transparent,
                              decoration: const BoxDecoration(
                                border: Border(
                                  bottom: BorderSide(
                                    color: Color(0xFFEEEEEE),
                                    width: 0.5,
                                  ),
                                ),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(4),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF1A3A6B),
                                      borderRadius: BorderRadius.circular(4.0),
                                    ),
                                    child: const Icon(
                                      Icons.groups_rounded,
                                      size: 12,
                                      color: Colors.white,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'All Staff',
                                      style: GoogleFonts.merriweather(
                                        fontSize: 8.sp,
                                        fontWeight: FontWeight.w700,
                                        color: const Color(0xFF1A3A6B),
                                      ),
                                    ),
                                  ),
                                  if (_allStaffMode)
                                    const Icon(
                                      Icons.check_circle,
                                      size: 14,
                                      color: Color(0xFF1A3A6B),
                                    ),
                                ],
                              ),
                            ),
                          ),
                          if (filteredBranches.isNotEmpty) ...[
                            Container(
                              width: double.infinity,
                              color: const Color(0xFFea9423),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              child: Text(
                                'BRANCHES',
                                style: GoogleFonts.merriweather(
                                  fontSize: 7.sp,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                            ...filteredBranches.map(
                              (b) => InkWell(
                                onTap: () => _selectBranch(b),
                                child: Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 8,
                                  ),
                                  color:
                                      _selectedBranch == b &&
                                          _mode == _PlanDashboardMode.branch
                                      ? const Color(0xFFE58A1F).withAlpha(40)
                                      : Colors.transparent,
                                  child: Row(
                                    children: [
                                      const Icon(
                                        Icons.account_balance_rounded,
                                        size: 12,
                                        color: Color(0xFFE58A1F),
                                      ),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: Text(
                                          b,
                                          overflow: TextOverflow.ellipsis,
                                          style: GoogleFonts.merriweather(
                                            fontSize: 8.sp,
                                            fontWeight: FontWeight.w600,
                                            color: Colors.black87,
                                          ),
                                        ),
                                      ),
                                      if (_selectedBranch == b &&
                                          _mode == _PlanDashboardMode.branch)
                                        const Icon(
                                          Icons.check_circle,
                                          size: 14,
                                          color: Color(0xFFE58A1F),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                          if (filteredEmployees.isNotEmpty) ...[
                            Container(
                              width: double.infinity,
                              color: const Color(0xFF1A3A6B),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              child: Text(
                                'EMPLOYEES',
                                style: GoogleFonts.merriweather(
                                  fontSize: 7.sp,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                            ...filteredEmployees.map(
                              (e) => InkWell(
                                onTap: () => _selectEmployee(e),
                                child: Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 8,
                                  ),
                                  color:
                                      _selectedEmployeeUsername == e['username']
                                      ? const Color(0xFF1A3A6B).withAlpha(30)
                                      : Colors.transparent,
                                  child: Row(
                                    children: [
                                      const Icon(
                                        Icons.person_rounded,
                                        size: 12,
                                        color: Color(0xFF1A3A6B),
                                      ),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              e['full_name'] as String? ??
                                                  e['username'] as String? ??
                                                  '',
                                              overflow: TextOverflow.ellipsis,
                                              style: GoogleFonts.merriweather(
                                                fontSize: 8.sp,
                                                fontWeight: FontWeight.w600,
                                                color: Colors.black87,
                                              ),
                                            ),
                                            if ((e['branch'] as String?)
                                                    ?.isNotEmpty ==
                                                true)
                                              Text(
                                                e['branch'] as String,
                                                overflow: TextOverflow.ellipsis,
                                                style: GoogleFonts.inter(
                                                  fontSize: 7.sp,
                                                  color: Colors.black54,
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                      if (_selectedEmployeeUsername ==
                                          e['username'])
                                        const Icon(
                                          Icons.check_circle,
                                          size: 14,
                                          color: Color(0xFF1A3A6B),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                          if (filteredBranches.isEmpty &&
                              filteredEmployees.isEmpty)
                            Padding(
                              padding: const EdgeInsets.all(12),
                              child: Text(
                                'No results found',
                                style: GoogleFonts.inter(
                                  fontSize: 8.sp,
                                  color: Colors.grey,
                                ),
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
      ],
    );
  }

  Widget _buildMonthSelector() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(6.0),
        border: Border.all(color: const Color(0xFF600000), width: 1.5),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: _selectedMonth,
          hint: Text(
            'Select Month',
            style: GoogleFonts.merriweather(
              fontSize: 9.sp,
              fontWeight: FontWeight.bold,
              color: Colors.black54,
            ),
          ),
          isDense: true,
          style: GoogleFonts.merriweather(
            fontSize: 9.sp,
            fontWeight: FontWeight.bold,
            color: Colors.black,
          ),
          onChanged: (v) {
            if (v != null) {
              // Dispose old controllers before clearing
              for (final c in _mappedControllers.values) {
                c.dispose();
              }
              setState(() {
                _selectedMonth = v;
                // Clear stale data immediately on month change
                _kpiViewModels = [];
                _fullYearData = {};
                _allStaffFullYearData = {};
                _allStaffEmployees = [];
                _mappedAmounts = {};
                _mappedControllers.clear();
                // CRITICAL: Do NOT reset _allStaffMode when changing month.
                // Staff and Month selectors are completely independent.
                // If switching away from Full Year in All Staff mode, keep All Staff active.
              });
              _loadPlanData();
            }
          },
          items: _kMonthsWithFullYear
              .map(
                (m) => DropdownMenuItem(
                  value: m,
                  child: Text(
                    m,
                    style: GoogleFonts.merriweather(
                      fontSize: 9.sp,
                      fontWeight: FontWeight.bold,
                      color: m == 'Full Year (July–June)'
                          ? const Color(0xFF1A3A6B)
                          : Colors.black,
                    ),
                  ),
                ),
              )
              .toList(),
        ),
      ),
    );
  }

  /// Performance Indicator filter dropdown.
  Widget _buildIndicatorFilterDropdown() {
    final items = <String>[
      'All Indicators',
      ..._kKpiTemplates.map((t) => t.name),
    ];
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(6.0),
        border: Border.all(color: const Color(0xFF1A3A6B), width: 1.5),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: _selectedIndicatorFilter,
          isDense: true,
          style: GoogleFonts.merriweather(
            fontSize: 9.sp,
            fontWeight: FontWeight.bold,
            color: Colors.black,
          ),
          hint: Text(
            'Select Performance Indicator',
            style: GoogleFonts.merriweather(
              fontSize: 9.sp,
              color: Colors.black54,
            ),
          ),
          onChanged: (v) {
            if (v != null) {
              setState(() => _selectedIndicatorFilter = v);
            }
          },
          items: items
              .map(
                (m) => DropdownMenuItem(
                  value: m,
                  child: Text(
                    m,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.merriweather(
                      fontSize: 9.sp,
                      fontWeight: FontWeight.bold,
                      color: m == 'All Indicators'
                          ? const Color(0xFF1A3A6B)
                          : Colors.black,
                    ),
                  ),
                ),
              )
              .toList(),
        ),
      ),
    );
  }

  Widget _buildOutputButton() {
    final bool busy = _isCapturing;
    return Tooltip(
      message: 'Output / Picture Mode',
      child: InkWell(
        onTap: busy
            ? null
            : () => setState(() {
                _showSelector = false;
              }),
        borderRadius: BorderRadius.circular(6.0),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: const Color(0xFF1A3A6B),
            borderRadius: BorderRadius.circular(6.0),
            border: Border.all(color: const Color(0xFF1A3A6B), width: 1.5),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (busy)
                SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              else
                Icon(Icons.camera_alt_rounded, size: 14, color: Colors.white),
              const SizedBox(width: 5),
              Text(
                busy
                    ? (_exportingFormat?.toUpperCase() ?? 'Exporting...')
                    : 'Output',
                style: GoogleFonts.inter(
                  fontSize: 8.sp,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
              const SizedBox(width: 3),
              Icon(Icons.keyboard_arrow_down, size: 14, color: Colors.white),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildOutputMenu() {
    return Container(
      margin: const EdgeInsets.only(top: 4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8.0),
        border: Border.all(color: const Color(0xFF1A3A6B), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(30),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Header
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: const BoxDecoration(
              color: Color(0xFF1A3A6B),
              borderRadius: BorderRadius.vertical(top: Radius.circular(6)),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.camera_alt_rounded,
                  size: 14,
                  color: Colors.white,
                ),
                const SizedBox(width: 6),
                Text(
                  'Output / Picture Mode',
                  style: GoogleFonts.inter(
                    fontSize: 8.sp,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                const Spacer(),
                Text(
                  'Select format to export',
                  style: GoogleFonts.inter(
                    fontSize: 7.sp,
                    color: Colors.white70,
                  ),
                ),
              ],
            ),
          ),
          // Format options
          _buildFormatOption(
            icon: Icons.image_rounded,
            label: 'PNG',
            subtitle: 'Highest quality image — best for sharing',
            format: 'png',
            color: const Color(0xFF1565C0),
          ),
          const Divider(height: 1, color: Color(0xFFEEEEEE)),
          _buildFormatOption(
            icon: Icons.photo_rounded,
            label: 'JPG / JPEG',
            subtitle: 'Compact image — smaller file size',
            format: 'jpg',
            color: const Color(0xFF2E7D32),
          ),
          const Divider(height: 1, color: Color(0xFFEEEEEE)),
          _buildFormatOption(
            icon: Icons.picture_as_pdf_rounded,
            label: 'PDF',
            subtitle: 'Professional report — landscape layout',
            format: 'pdf',
            color: const Color(0xFFC62828),
          ),
        ],
      ),
    );
  }

  Widget _buildFormatOption({
    required IconData icon,
    required String label,
    required String subtitle,
    required String format,
    required Color color,
  }) {
    final bool isExporting = _isCapturing && _exportingFormat == format;
    return InkWell(
      onTap: _isCapturing ? null : () => _exportDashboard(format),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: color.withAlpha(20),
                borderRadius: BorderRadius.circular(6.0),
                border: Border.all(color: color.withAlpha(60), width: 1),
              ),
              child: isExporting
                  ? Center(
                      child: SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: color,
                        ),
                      ),
                    )
                  : Icon(icon, size: 18, color: color),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: GoogleFonts.inter(
                      fontSize: 9.sp,
                      fontWeight: FontWeight.w700,
                      color: Colors.black87,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: GoogleFonts.inter(
                      fontSize: 7.sp,
                      color: Colors.black54,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.chevron_right_rounded,
              size: 16,
              color: color.withAlpha(150),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildQuoteSelectorButton() {
    return Tooltip(
      message: 'Change Quote',
      child: InkWell(
        onTap: () => setState(() => _showQuoteSelector = !_showQuoteSelector),
        borderRadius: BorderRadius.circular(6.0),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          decoration: BoxDecoration(
            color: _showQuoteSelector
                ? const Color(0xFFDC2626).withAlpha(20)
                : Colors.white,
            borderRadius: BorderRadius.circular(6.0),
            border: Border.all(color: const Color(0xFFDC2626), width: 1.5),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.format_quote_rounded,
                size: 14,
                color: const Color(0xFFDC2626),
              ),
              const SizedBox(width: 4),
              Text(
                'Quote',
                style: GoogleFonts.inter(
                  fontSize: 8.sp,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFFDC2626),
                ),
              ),
              const SizedBox(width: 2),
              Icon(
                _showQuoteSelector
                    ? Icons.keyboard_arrow_up
                    : Icons.keyboard_arrow_down,
                size: 14,
                color: const Color(0xFFDC2626),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildQuoteSelectorDropdown() {
    return Container(
      margin: const EdgeInsets.only(top: 4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8.0),
        border: Border.all(color: const Color(0xFFDC2626), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(30),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: const BoxDecoration(
              color: Color(0xFFDC2626),
              borderRadius: BorderRadius.vertical(top: Radius.circular(6)),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.format_quote_rounded,
                  size: 14,
                  color: Colors.white,
                ),
                const SizedBox(width: 6),
                Text(
                  'Select Dashboard Quote',
                  style: GoogleFonts.merriweather(
                    fontSize: 8.sp,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                const Spacer(),
                if (_isSavingQuote)
                  const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  ),
              ],
            ),
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 280),
            child: SingleChildScrollView(
              child: Column(
                children: List.generate(_quotes.length, (i) {
                  final isSelected = i == _selectedQuoteIndex;
                  return InkWell(
                    onTap: _isSavingQuote ? null : () => _saveSelectedQuote(i),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? const Color(0xFFDC2626).withAlpha(15)
                            : Colors.transparent,
                        border: Border(
                          bottom: BorderSide(
                            color: const Color(0xFFEEEEEE),
                            width: 0.5,
                          ),
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 22,
                            height: 22,
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? const Color(0xFFDC2626)
                                  : const Color(0xFFEEEEEE),
                              shape: BoxShape.circle,
                            ),
                            child: Center(
                              child: isSelected
                                  ? const Icon(
                                      Icons.check,
                                      size: 12,
                                      color: Colors.white,
                                    )
                                  : Text(
                                      '${i + 1}',
                                      style: GoogleFonts.inter(
                                        fontSize: 7.sp,
                                        fontWeight: FontWeight.bold,
                                        color: Colors.black54,
                                      ),
                                    ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _quotes[i],
                              style: GoogleFonts.merriweather(
                                fontSize: 7.5.sp,
                                fontWeight: isSelected
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: isSelected
                                    ? const Color(0xFFDC2626)
                                    : Colors.black87,
                                height: 1.4,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Export Bar (Screenshot | PNG | PDF | Excel) ──────────────────────────
  Widget _buildExportBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8.0),
        border: Border.all(color: const Color(0xFF1A3A6B), width: 1.2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(18),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Export',
            style: GoogleFonts.inter(
              fontSize: 8.sp,
              fontWeight: FontWeight.w700,
              color: const Color(0xFF1A3A6B),
            ),
          ),
          const SizedBox(width: 8),
          _buildExportChip(
            emoji: '📸',
            label: 'Screenshot',
            format: 'screenshot',
            color: const Color(0xFF600000),
          ),
          const SizedBox(width: 6),
          _buildExportChip(
            emoji: '🖼',
            label: 'PNG',
            format: 'png',
            color: const Color(0xFF1565C0),
          ),
          const SizedBox(width: 6),
          _buildExportChip(
            emoji: '📄',
            label: 'PDF',
            format: 'pdf',
            color: const Color(0xFFC62828),
          ),
          const SizedBox(width: 6),
          _buildExportChip(
            emoji: '📊',
            label: 'Excel',
            format: 'excel',
            color: const Color(0xFF2E7D32),
          ),
        ],
      ),
    );
  }

  Widget _buildExportChip({
    required String emoji,
    required String label,
    required String format,
    required Color color,
  }) {
    final bool isExporting = _isCapturing && _exportingFormat == format;
    final bool anyBusy = _isCapturing;
    return Tooltip(
      message: 'Export as $label',
      child: InkWell(
        onTap: anyBusy ? null : () => _exportDashboard(format),
        borderRadius: BorderRadius.circular(6.0),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(6.0),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (isExporting)
                SizedBox(
                  width: 12,
                  height: 12,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              else
                Text(emoji, style: const TextStyle(fontSize: 12)),
              const SizedBox(width: 4),
              Text(
                isExporting ? '...' : label,
                style: GoogleFonts.inter(
                  fontSize: 8.sp,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPhotoModeButton() {
    final bool busy = _isCapturing && _exportingFormat == 'png';
    return Tooltip(
      message:
          'Share Photo — generates a complete high-resolution image of the AGP Plan and opens the native share sheet',
      child: InkWell(
        onTap: busy ? null : () => _exportDashboard('png'),
        borderRadius: BorderRadius.circular(6.0),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: const Color(0xFF600000),
            borderRadius: BorderRadius.circular(6.0),
            border: Border.all(color: const Color(0xFF600000), width: 1.5),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (busy)
                const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              else
                const Text('📸', style: TextStyle(fontSize: 13)),
              const SizedBox(width: 5),
              Text(
                busy ? 'Sharing...' : 'Share Photo',
                style: GoogleFonts.inter(
                  fontSize: 8.sp,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final agpTotals = _calcTotalAgp();
    final screenWidth = MediaQuery.of(context).size.width;
    final bool isMobile = screenWidth < 768;

    // Minimum table width for mobile horizontal scroll
    const double minTableWidth =
        52.0 + 190.0 + 125.0 + 125.0 + 125.0 + 32.0; // 649px

    return GestureDetector(
      onTap: () {
        if (_showSelector) {
          setState(() {
            _showSelector = false;
            _selectorSearch = '';
            _searchController.clear();
          });
        }
      },
      child: Container(
        color: const Color(0xFFFFFFFF),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Controls row — wraps on small screens
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _buildSelectorDropdown(),
                  _buildMonthSelector(),
                  _buildIndicatorFilterDropdown(),
                ],
              ),
              const SizedBox(height: 8),
              // Export bar — Screenshot | PNG | PDF | Excel
              _buildExportBar(),
              const SizedBox(height: 8),

              // Main dashboard card
              Container(
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.black, width: 1.5),
                  borderRadius: BorderRadius.circular(2.0),
                ),
                child: Column(
                  children: [
                    // ── RESPONSIVE HEADER ─────────────────────────────
                    isMobile ? _buildMobileHeader() : _buildDesktopHeader(),

                    // ── FULL YEAR TABLE or MONTHLY TABLE ──────────────
                    if (_selectedMonth == 'Full Year (July–June)' ||
                        _allStaffMode)
                      _buildFullYearTable()
                    else
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            minWidth: isMobile
                                ? minTableWidth
                                : (screenWidth - 36),
                          ),
                          child: Column(
                            children: [
                              // ── ICE-BLUE COLUMN HEADERS (#D9E8F5) ─────
                              _buildTableHeader(),

                              // ── TABLE ROWS ────────────────────────────
                              if (_isLoading)
                                ..._buildSkeletonRows()
                              else
                                ..._buildKpiRows(),

                              // ── TOTAL AGP ROW ─────────────────────────
                              if (!_isLoading && agpTotals['totalPlan']! > 0)
                                _buildTotalRow(agpTotals),
                            ],
                          ),
                        ),
                      ),

                    // ── FOOTER ────────────────────────────────────────
                    _buildFooter(),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Desktop Header (three equal columns) ─────────────────────────────────
  Widget _buildDesktopHeader() {
    return Column(
      children: [
        // Orange title bar — "Plan Display Dashboard" centered
        Container(
          color: const Color(0xFFE58A1F),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          child: Center(
            child: Text(
              'Plan Display Dashboard',
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              maxLines: 1,
              style: GoogleFonts.inter(
                fontSize: 13.sp,
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
            ),
          ),
        ),
        // Blue metadata row — three columns
        Container(
          color: const Color(0xFF4472C4),
          child: IntrinsicHeight(
            child: Row(
              children: [
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      border: Border(
                        right: BorderSide(
                          color: Colors.white.withAlpha(80),
                          width: 1,
                        ),
                      ),
                    ),
                    child: Text(
                      _displayName,
                      textAlign: TextAlign.center,
                      overflow: TextOverflow.ellipsis,
                      maxLines: 1,
                      style: GoogleFonts.inter(
                        fontSize: 11.sp,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      border: Border(
                        right: BorderSide(
                          color: Colors.white.withAlpha(80),
                          width: 1,
                        ),
                      ),
                    ),
                    child: Text(
                      _displayBranch,
                      textAlign: TextAlign.center,
                      overflow: TextOverflow.ellipsis,
                      maxLines: 1,
                      style: GoogleFonts.inter(
                        fontSize: 11.sp,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    child: Text(
                      _dateStr,
                      textAlign: TextAlign.center,
                      overflow: TextOverflow.ellipsis,
                      maxLines: 1,
                      style: GoogleFonts.inter(
                        fontSize: 11.sp,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // ── Mobile Header (two-row compact structure) ─────────────────────────────
  Widget _buildMobileHeader() {
    return Column(
      children: [
        // Orange title bar
        Container(
          color: const Color(0xFFE58A1F),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          child: Center(
            child: Text(
              'Plan Display Dashboard',
              overflow: TextOverflow.ellipsis,
              maxLines: 1,
              style: GoogleFonts.inter(
                fontSize: 11.sp,
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
            ),
          ),
        ),
        // Blue metadata row — two rows on mobile
        Container(
          color: const Color(0xFF4472C4),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              // Row 1: Primary branch name
              Text(
                _displayName,
                overflow: TextOverflow.ellipsis,
                maxLines: 1,
                style: GoogleFonts.inter(
                  fontSize: 10.sp,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 2),
              // Row 2: Context + date
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _displayBranch,
                      overflow: TextOverflow.ellipsis,
                      maxLines: 1,
                      style: GoogleFonts.inter(
                        fontSize: 8.sp,
                        fontWeight: FontWeight.w500,
                        color: Colors.white.withAlpha(210),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    _dateStr,
                    overflow: TextOverflow.ellipsis,
                    maxLines: 1,
                    style: GoogleFonts.inter(
                      fontSize: 8.sp,
                      fontWeight: FontWeight.w500,
                      color: Colors.white.withAlpha(210),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ── Table Header ──────────────────────────────────────────────────────────
  Widget _buildTableHeader() {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(
          top: BorderSide(color: Colors.black, width: 1.0),
          bottom: BorderSide(color: Colors.black, width: 1.5),
        ),
      ),
      child: Row(
        children: [
          // S.N. fixed width — very narrow
          SizedBox(
            width: 44,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 7),
              decoration: const BoxDecoration(
                border: Border(
                  right: BorderSide(color: Colors.black, width: 1.0),
                ),
              ),
              child: Text(
                'S.N.',
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.inter(
                  fontSize: 9.sp,
                  fontWeight: FontWeight.w900,
                  color: Colors.black,
                  letterSpacing: 0.2,
                ),
              ),
            ),
          ),
          // Performance Indicator — compact
          SizedBox(
            width: 170,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 7),
              decoration: const BoxDecoration(
                border: Border(
                  right: BorderSide(color: Colors.black, width: 1.0),
                ),
              ),
              child: Text(
                'Performance Indicator',
                textAlign: TextAlign.left,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.inter(
                  fontSize: 9.sp,
                  fontWeight: FontWeight.w900,
                  color: Colors.black,
                  letterSpacing: 0.2,
                ),
              ),
            ),
          ),
          // Cascading %age — compact
          SizedBox(
            width: 110,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 7),
              decoration: const BoxDecoration(
                border: Border(
                  right: BorderSide(color: Colors.black, width: 1.0),
                ),
              ),
              child: Text(
                'Cascading %age',
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.inter(
                  fontSize: 9.sp,
                  fontWeight: FontWeight.w900,
                  color: Colors.black,
                  letterSpacing: 0.2,
                ),
              ),
            ),
          ),
          // Plan — compact
          SizedBox(
            width: 110,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 7),
              decoration: const BoxDecoration(
                border: Border(
                  right: BorderSide(color: Colors.black, width: 1.0),
                ),
              ),
              child: Text(
                '$_selectedMonth Plan',
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.inter(
                  fontSize: 9.sp,
                  fontWeight: FontWeight.w900,
                  color: Colors.black,
                  letterSpacing: 0.2,
                ),
              ),
            ),
          ),
          // AGP — compact
          SizedBox(
            width: 110,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 7),
              decoration: const BoxDecoration(
                border: Border(
                  right: BorderSide(color: Colors.black, width: 1.0),
                ),
              ),
              child: Text(
                'AGP',
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.inter(
                  fontSize: 9.sp,
                  fontWeight: FontWeight.w900,
                  color: Colors.black,
                  letterSpacing: 0.2,
                ),
              ),
            ),
          ),
          // Signature — final column
          SizedBox(
            width: 120,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 7),
              child: Text(
                'Signature',
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.inter(
                  fontSize: 9.sp,
                  fontWeight: FontWeight.w900,
                  color: Colors.black,
                  letterSpacing: 0.2,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Footer ────────────────────────────────────────────────────────────────
  Widget _buildFooter() {
    final footerText = _selectedMonth == 'Full Year (July–June)'
        ? 'CONFIDENTIAL INTERNAL DOCUMENT  |  $_selectedPeriod  |  Full Year (July–June)'
        : 'CONFIDENTIAL INTERNAL DOCUMENT  |  $_selectedPeriod  |  ${_selectedMonth ?? ''}';
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: Color(0xFFD9E8F5), width: 1.0)),
      ),
      child: Text(
        footerText,
        textAlign: TextAlign.center,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: GoogleFonts.inter(
          fontSize: 7.sp,
          fontWeight: FontWeight.w500,
          color: const Color(0xFF0F1B29),
          letterSpacing: 0.3,
        ),
      ),
    );
  }

  Widget _headerCell(
    String text, {
    int flex = 1,
    TextAlign align = TextAlign.center,
  }) {
    return Expanded(
      flex: flex,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 6),
        decoration: const BoxDecoration(
          border: Border(right: BorderSide(color: Colors.black, width: 1.0)),
        ),
        child: Text(
          text,
          textAlign: align,
          maxLines: 1,
          softWrap: false,
          overflow: TextOverflow.ellipsis,
          style: GoogleFonts.inter(
            fontSize: 9.sp,
            fontWeight: FontWeight.w900,
            color: Colors.black,
            letterSpacing: 0.2,
          ),
        ),
      ),
    );
  }

  // ── Skeleton rows during loading ──────────────────────────────────────────
  List<Widget> _buildSkeletonRows() {
    return List.generate(_kKpiTemplates.length, (i) {
      final template = _kKpiTemplates[i];
      // All white rows matching reference image
      const rowColor = Colors.white;
      return Container(
        color: rowColor,
        child: Row(
          children: [
            SizedBox(
              width: 44,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 5),
                decoration: const BoxDecoration(
                  color: Color(0xFFE58A1F),
                  border: Border(
                    right: BorderSide(color: Colors.black, width: 1.0),
                    bottom: BorderSide(color: Colors.black, width: 0.8),
                  ),
                ),
                child: Text(
                  '${i + 1}',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.inter(
                    fontSize: 9.sp,
                    fontWeight: FontWeight.w800,
                    color: const Color(0xFF1A1A1A),
                  ),
                ),
              ),
            ),
            SizedBox(
              width: 170,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 5),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  border: Border(
                    right: BorderSide(color: Colors.black, width: 1.0),
                    bottom: BorderSide(color: Colors.black, width: 0.8),
                  ),
                ),
                child: Text(
                  template.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(
                    fontSize: 9.sp,
                    fontWeight: FontWeight.w700,
                    color: Colors.black,
                  ),
                ),
              ),
            ),
            SizedBox(
              width: 110,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 5),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  border: Border(
                    right: BorderSide(color: Colors.black, width: 1.0),
                    bottom: BorderSide(color: Colors.black, width: 0.8),
                  ),
                ),
                child: Center(
                  child: SizedBox(
                    width: 12,
                    height: 12,
                    child: CircularProgressIndicator(
                      strokeWidth: 1.5,
                      color: Colors.black.withAlpha(120),
                    ),
                  ),
                ),
              ),
            ),
            SizedBox(
              width: 110,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 5),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  border: Border(
                    right: BorderSide(color: Colors.black, width: 1.0),
                    bottom: BorderSide(color: Colors.black, width: 0.8),
                  ),
                ),
                child: Center(
                  child: SizedBox(
                    width: 12,
                    height: 12,
                    child: CircularProgressIndicator(
                      strokeWidth: 1.5,
                      color: const Color(0xFFE58A1F).withAlpha(120),
                    ),
                  ),
                ),
              ),
            ),
            SizedBox(
              width: 110,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 5),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  border: Border(
                    bottom: BorderSide(color: Colors.black, width: 0.8),
                  ),
                ),
                child: const SizedBox.shrink(),
              ),
            ),
          ],
        ),
      );
    });
  }

  // ── KPI rows (always 11) ──────────────────────────────────────────────────
  List<Widget> _buildKpiRows() {
    final List<Widget> rows = [];

    final vms = _kpiViewModels.isNotEmpty
        ? _kpiViewModels
        : _kKpiTemplates.map((t) => _KpiViewModel(template: t)).toList();

    int sn = 1;
    for (final vm in vms) {
      final isExpanded = _expandedIndicators.contains(vm.template.indicatorKey);
      final hasChildren = vm.hasChildren;

      // All white rows — matching reference image
      const rowColor = Colors.white;
      // S.N. always orange matching reference image
      const snBgColor = Color(0xFFE58A1F);

      final planStr = _formatPlanValue(vm);
      final agpStr = _formatAgpValue(vm);
      final cascadeStr = _formatCascadeValue(vm);
      final indicatorKey = vm.template.indicatorKey;

      rows.add(
        GestureDetector(
          onTap: hasChildren
              ? () {
                  setState(() {
                    if (isExpanded) {
                      _expandedIndicators.remove(indicatorKey);
                    } else {
                      _expandedIndicators.add(indicatorKey);
                    }
                  });
                }
              : null,
          child: Container(
            color: rowColor,
            child: Row(
              children: [
                // S.N — fixed 44px (very narrow)
                SizedBox(
                  width: 44,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 2,
                      vertical: 5,
                    ),
                    decoration: const BoxDecoration(
                      color: Color(0xFFE58A1F),
                      border: Border(
                        right: BorderSide(color: Colors.black, width: 1.0),
                        bottom: BorderSide(color: Colors.black, width: 0.8),
                      ),
                    ),
                    child: Text(
                      '$sn',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.inter(
                        fontSize: 9.sp,
                        fontWeight: FontWeight.w800,
                        color: Colors.black,
                      ),
                    ),
                  ),
                ),
                // Performance Indicator — 170px compact
                SizedBox(
                  width: 170,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 5,
                    ),
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      border: Border(
                        right: BorderSide(color: Colors.black, width: 1.0),
                        bottom: BorderSide(color: Colors.black, width: 0.8),
                      ),
                    ),
                    child: Row(
                      children: [
                        if (hasChildren)
                          Icon(
                            isExpanded
                                ? Icons.keyboard_arrow_down
                                : Icons.keyboard_arrow_right,
                            size: 13,
                            color: Colors.black,
                          ),
                        if (hasChildren) const SizedBox(width: 1),
                        Expanded(
                          child: Text(
                            vm.template.name,
                            textAlign: TextAlign.left,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.inter(
                              fontSize: 9.sp,
                              fontWeight: FontWeight.w700,
                              color: Colors.black,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                // Cascading %age — 110px compact
                SizedBox(
                  width: 110,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 3,
                      vertical: 5,
                    ),
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      border: Border(
                        right: BorderSide(color: Colors.black, width: 1.0),
                        bottom: BorderSide(color: Colors.black, width: 0.8),
                      ),
                    ),
                    child: Text(
                      cascadeStr,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      softWrap: false,
                      style: GoogleFonts.inter(
                        fontSize: 9.sp,
                        fontWeight: FontWeight.w800,
                        color: Colors.black,
                      ),
                    ),
                  ),
                ),
                // Plan — 110px compact
                SizedBox(
                  width: 110,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 3,
                      vertical: 5,
                    ),
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      border: Border(
                        right: BorderSide(color: Colors.black, width: 1.0),
                        bottom: BorderSide(color: Colors.black, width: 0.8),
                      ),
                    ),
                    child: Text(
                      planStr,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      softWrap: false,
                      style: GoogleFonts.inter(
                        fontSize: 9.sp,
                        fontWeight: FontWeight.w800,
                        color: Colors.black,
                      ),
                    ),
                  ),
                ),
                // AGP — 110px compact
                SizedBox(
                  width: 110,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 3,
                      vertical: 5,
                    ),
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      border: Border(
                        right: BorderSide(color: Colors.black, width: 1.0),
                        bottom: BorderSide(color: Colors.black, width: 0.8),
                      ),
                    ),
                    child: Text(
                      agpStr,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      softWrap: false,
                      style: GoogleFonts.inter(
                        fontSize: 9.sp,
                        fontWeight: FontWeight.w800,
                        color: Colors.black,
                      ),
                    ),
                  ),
                ),
                // Signature — blank final column
                SizedBox(
                  width: 120,
                  child: Container(
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      border: Border(
                        bottom: BorderSide(color: Colors.black, width: 0.8),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );

      // Sub-rows (expanded)
      if (isExpanded && hasChildren) {
        for (final sub in vm.subRows) {
          final subName = _subRowDisplayName(sub);
          final subPlanStr = _formatSubPlan(sub, vm.template);
          final subAgpStr = _formatSubAgp(sub, vm.template);
          // All white sub-rows matching reference image
          const subRowColor = Colors.white;

          rows.add(
            Container(
              color: subRowColor,
              child: Row(
                children: [
                  SizedBox(
                    width: 44,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 2,
                        vertical: 5,
                      ),
                      decoration: const BoxDecoration(
                        color: Color(0xFFE58A1F),
                        border: Border(
                          right: BorderSide(color: Colors.black, width: 1.0),
                          bottom: BorderSide(color: Colors.black, width: 0.8),
                        ),
                      ),
                      child: const SizedBox.shrink(),
                    ),
                  ),
                  SizedBox(
                    width: 170,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 5,
                      ),
                      decoration: const BoxDecoration(
                        color: Colors.white,
                        border: Border(
                          right: BorderSide(color: Colors.black, width: 1.0),
                          bottom: BorderSide(color: Colors.black, width: 0.8),
                        ),
                      ),
                      child: Text(
                        '• $subName',
                        textAlign: TextAlign.left,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.inter(
                          fontSize: 8.5.sp,
                          fontWeight: FontWeight.w700,
                          color: Colors.black,
                        ),
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 110,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 3,
                        vertical: 5,
                      ),
                      decoration: const BoxDecoration(
                        color: Colors.white,
                        border: Border(
                          right: BorderSide(color: Colors.black, width: 1.0),
                          bottom: BorderSide(color: Colors.black, width: 0.8),
                        ),
                      ),
                      child: const SizedBox.shrink(),
                    ),
                  ),
                  SizedBox(
                    width: 110,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 3,
                        vertical: 5,
                      ),
                      decoration: const BoxDecoration(
                        color: Colors.white,
                        border: Border(
                          right: BorderSide(color: Colors.black, width: 1.0),
                          bottom: BorderSide(color: Colors.black, width: 0.8),
                        ),
                      ),
                      child: Text(
                        subPlanStr,
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        softWrap: false,
                        style: GoogleFonts.inter(
                          fontSize: 8.5.sp,
                          fontWeight: FontWeight.w700,
                          color: Colors.black,
                        ),
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 110,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 3,
                        vertical: 5,
                      ),
                      decoration: const BoxDecoration(
                        color: Colors.white,
                        border: Border(
                          right: BorderSide(color: Colors.black, width: 1.0),
                          bottom: BorderSide(color: Colors.black, width: 0.8),
                        ),
                      ),
                      child: Text(
                        subAgpStr,
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        softWrap: false,
                        style: GoogleFonts.inter(
                          fontSize: 8.5.sp,
                          fontWeight: FontWeight.w700,
                          color: Colors.black,
                        ),
                      ),
                    ),
                  ),
                  // Signature — blank final column for sub-rows
                  SizedBox(
                    width: 120,
                    child: Container(
                      decoration: const BoxDecoration(
                        color: Colors.white,
                        border: Border(
                          bottom: BorderSide(color: Colors.black, width: 0.8),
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

      sn++;
    }

    return rows;
  }

  Widget _buildTotalRow(Map<String, double> agpTotals) {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(
          top: BorderSide(color: Colors.black, width: 2.0),
          bottom: BorderSide(color: Colors.black, width: 1.0),
        ),
      ),
      child: Row(
        children: [
          // S.N. + Label + Cascading — spans first 3 columns (44+170+110 = 324px)
          SizedBox(
            width: 44 + 170 + 110,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
              decoration: const BoxDecoration(
                border: Border(
                  right: BorderSide(color: Colors.black, width: 1.0),
                ),
              ),
              child: Text(
                'Total AGP',
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.inter(
                  fontSize: 10.sp,
                  fontWeight: FontWeight.w900,
                  color: Colors.black,
                ),
              ),
            ),
          ),
          // Total Plan — 110px
          SizedBox(
            width: 110,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 8),
              decoration: const BoxDecoration(
                border: Border(
                  right: BorderSide(color: Colors.black, width: 1.0),
                ),
              ),
              child: Text(
                _fmtNumber(agpTotals['totalPlan']!),
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                softWrap: false,
                style: GoogleFonts.inter(
                  fontSize: 9.sp,
                  fontWeight: FontWeight.w800,
                  color: Colors.black,
                ),
              ),
            ),
          ),
          // AGP Total — 110px
          SizedBox(
            width: 110,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 8),
              child: Text(
                _fmtNumber(agpTotals['totalAgp']!),
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                softWrap: false,
                style: GoogleFonts.inter(
                  fontSize: 9.sp,
                  fontWeight: FontWeight.w800,
                  color: Colors.black,
                ),
              ),
            ),
          ),
          // Signature — blank final column in total row
          const SizedBox(width: 120, child: SizedBox.shrink()),
        ],
      ),
    );
  }

  // Quote panel removed — no longer rendered in the UI

  // ── Full Year Table Widget ────────────────────────────────────────────────
  // Wide horizontal table: SN | Indicator | Cascade | JUL Plan | JUL AGP | ... | JUN Plan | JUN AGP
  Widget _buildFullYearTable() {
    // Dispatch to All Staff table when in All Staff mode
    if (_allStaffMode) {
      return _buildAllStaffFullYearTable();
    }

    // Fixed column widths
    const double snW = 44.0;
    const double indW = 170.0;
    const double casW = 90.0;
    const double monthSubColW = 88.0; // per Plan or AGP sub-column

    if (_isLoading) {
      return Container(
        height: 200,
        alignment: Alignment.center,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(color: Color(0xFFE58A1F)),
            const SizedBox(height: 12),
            Text(
              'Loading Full Year data...',
              style: GoogleFonts.inter(fontSize: 9.sp, color: Colors.black54),
            ),
          ],
        ),
      );
    }

    if (_fullYearData.isEmpty) {
      return Container(
        height: 120,
        alignment: Alignment.center,
        child: Text(
          'No Full Year data available.',
          style: GoogleFonts.inter(fontSize: 9.sp, color: Colors.black54),
        ),
      );
    }

    // Apply indicator filter (null or 'All Indicators' = show all)
    final filteredTemplates =
        (_selectedIndicatorFilter == null ||
            _selectedIndicatorFilter == 'All Indicators')
        ? _kKpiTemplates
        : _kKpiTemplates
              .where((t) => t.name == _selectedIndicatorFilter)
              .toList();

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── MONTH GROUP HEADER ROW ─────────────────────────────────────
          Row(
            children: [
              // Fixed columns placeholder
              SizedBox(
                width: snW + indW + casW,
                child: Container(
                  height: 28,
                  decoration: const BoxDecoration(
                    color: Color(0xFF1A3A6B),
                    border: Border(
                      right: BorderSide(color: Colors.black, width: 1.0),
                      bottom: BorderSide(color: Colors.black, width: 1.0),
                    ),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    'Full Year (July–June)',
                    style: GoogleFonts.inter(
                      fontSize: 8.sp,
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
              // Month group headers — always Plan+AGP columns for alignment
              ..._kMonths.map((month) {
                final abbr =
                    _kMonthAbbr[month] ?? month.substring(0, 3).toUpperCase();
                return SizedBox(
                  width: monthSubColW * 2,
                  child: Container(
                    height: 28,
                    decoration: BoxDecoration(
                      color: const Color(0xFF1A3A6B),
                      border: Border(
                        right: BorderSide(
                          color: Colors.white.withAlpha(80),
                          width: 1.0,
                        ),
                        bottom: BorderSide(color: Colors.black, width: 1.0),
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      abbr,
                      style: GoogleFonts.inter(
                        fontSize: 8.sp,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                      ),
                    ),
                  ),
                );
              }),
              // Signature group header
              SizedBox(
                width: 120,
                child: Container(
                  height: 28,
                  decoration: const BoxDecoration(
                    color: Color(0xFF1A3A6B),
                    border: Border(
                      bottom: BorderSide(color: Colors.black, width: 1.0),
                    ),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    'Signature',
                    style: GoogleFonts.inter(
                      fontSize: 8.sp,
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ],
          ),

          // ── PLAN/AGP SUB-HEADER ROW ────────────────────────────────────
          Row(
            children: [
              // S.N.
              SizedBox(
                width: snW,
                child: Container(
                  height: 30,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 2,
                    vertical: 4,
                  ),
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    border: Border(
                      right: BorderSide(color: Colors.black, width: 1.0),
                      bottom: BorderSide(color: Colors.black, width: 1.5),
                    ),
                  ),
                  child: Text(
                    'S.N.',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.inter(
                      fontSize: 8.sp,
                      fontWeight: FontWeight.w900,
                      color: Colors.black,
                    ),
                  ),
                ),
              ),
              // Performance Indicator
              SizedBox(
                width: indW,
                child: Container(
                  height: 30,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 4,
                  ),
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    border: Border(
                      right: BorderSide(color: Colors.black, width: 1.0),
                      bottom: BorderSide(color: Colors.black, width: 1.5),
                    ),
                  ),
                  child: Text(
                    'Performance Indicator',
                    style: GoogleFonts.inter(
                      fontSize: 8.sp,
                      fontWeight: FontWeight.w900,
                      color: Colors.black,
                    ),
                  ),
                ),
              ),
              // Cascading %age
              SizedBox(
                width: casW,
                child: Container(
                  height: 30,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 2,
                    vertical: 4,
                  ),
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    border: Border(
                      right: BorderSide(color: Colors.black, width: 1.0),
                      bottom: BorderSide(color: Colors.black, width: 1.5),
                    ),
                  ),
                  child: Text(
                    'Cascading %',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.inter(
                      fontSize: 8.sp,
                      fontWeight: FontWeight.w900,
                      color: Colors.black,
                    ),
                  ),
                ),
              ),
              // Plan/AGP sub-headers for each month — always both columns
              ..._kMonths.expand(
                (month) => [
                  SizedBox(
                    width: monthSubColW,
                    child: Container(
                      height: 30,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 2,
                        vertical: 4,
                      ),
                      decoration: const BoxDecoration(
                        color: Colors.white,
                        border: Border(
                          right: BorderSide(color: Colors.black, width: 0.8),
                          bottom: BorderSide(color: Colors.black, width: 1.5),
                        ),
                      ),
                      child: Text(
                        'Plan',
                        textAlign: TextAlign.center,
                        style: GoogleFonts.inter(
                          fontSize: 8.sp,
                          fontWeight: FontWeight.w900,
                          color: Colors.black,
                        ),
                      ),
                    ),
                  ),
                  SizedBox(
                    width: monthSubColW,
                    child: Container(
                      height: 30,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 2,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        border: Border(
                          right: BorderSide(
                            color: Colors.black,
                            width: month == 'June' ? 1.0 : 1.0,
                          ),
                          bottom: const BorderSide(
                            color: Colors.black,
                            width: 1.5,
                          ),
                        ),
                      ),
                      child: Text(
                        'AGP',
                        textAlign: TextAlign.center,
                        style: GoogleFonts.inter(
                          fontSize: 8.sp,
                          fontWeight: FontWeight.w900,
                          color: Colors.black,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              // Signature sub-header
              SizedBox(
                width: 120,
                child: Container(
                  height: 30,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 2,
                    vertical: 4,
                  ),
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    border: Border(
                      bottom: BorderSide(color: Colors.black, width: 1.5),
                    ),
                  ),
                  child: Text(
                    'Signature',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.inter(
                      fontSize: 8.sp,
                      fontWeight: FontWeight.w900,
                      color: Colors.black,
                    ),
                  ),
                ),
              ),
            ],
          ),

          // ── DATA ROWS ──────────────────────────────────────────────────
          ...List.generate(filteredTemplates.length, (idx) {
            final template = filteredTemplates[idx];
            final showAgp = _isAgpIndicator(template.indicatorKey);
            return Row(
              children: [
                // S.N.
                SizedBox(
                  width: snW,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 2,
                      vertical: 5,
                    ),
                    decoration: const BoxDecoration(
                      color: Color(0xFFE58A1F),
                      border: Border(
                        right: BorderSide(color: Colors.black, width: 1.0),
                        bottom: BorderSide(color: Colors.black, width: 0.8),
                      ),
                    ),
                    child: Text(
                      '${idx + 1}',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.inter(
                        fontSize: 8.sp,
                        fontWeight: FontWeight.w800,
                        color: Colors.black,
                      ),
                    ),
                  ),
                ),
                // Performance Indicator
                SizedBox(
                  width: indW,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 5,
                    ),
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      border: Border(
                        right: BorderSide(color: Colors.black, width: 1.0),
                        bottom: BorderSide(color: Colors.black, width: 0.8),
                      ),
                    ),
                    child: Text(
                      template.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.inter(
                        fontSize: 8.sp,
                        fontWeight: FontWeight.w700,
                        color: Colors.black,
                      ),
                    ),
                  ),
                ),
                // Cascading %age
                SizedBox(
                  width: casW,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 2,
                      vertical: 5,
                    ),
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      border: Border(
                        right: BorderSide(color: Colors.black, width: 1.0),
                        bottom: BorderSide(color: Colors.black, width: 0.8),
                      ),
                    ),
                    child: Text(
                      _mode == _PlanDashboardMode.branch ? '100.00%' : '—',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.inter(
                        fontSize: 8.sp,
                        fontWeight: FontWeight.w700,
                        color: Colors.black,
                      ),
                    ),
                  ),
                ),
                // Month data cells — AGP column always present; value only for Deposit/CB
                ..._kMonths.expand((month) {
                  final monthVms = _fullYearData[month] ?? [];
                  final vm = monthVms.firstWhere(
                    (v) => v.template.indicatorKey == template.indicatorKey,
                    orElse: () => _KpiViewModel(template: template),
                  );
                  final planStr = _formatPlanValueForVm(vm);
                  final agpStr = showAgp ? _formatAgpValueForVm(vm) : '';
                  return [
                    SizedBox(
                      width: monthSubColW,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 3,
                          vertical: 5,
                        ),
                        decoration: const BoxDecoration(
                          color: Colors.white,
                          border: Border(
                            right: BorderSide(color: Colors.black, width: 0.8),
                            bottom: BorderSide(color: Colors.black, width: 0.8),
                          ),
                        ),
                        child: Text(
                          planStr,
                          textAlign: TextAlign.right,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.inter(
                            fontSize: 8.sp,
                            fontWeight: FontWeight.w700,
                            color: Colors.black,
                          ),
                        ),
                      ),
                    ),
                    SizedBox(
                      width: monthSubColW,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 3,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          border: Border(
                            right: BorderSide(
                              color: Colors.black,
                              width: month == 'June' ? 0 : 1.0,
                            ),
                            bottom: const BorderSide(
                              color: Colors.black,
                              width: 0.8,
                            ),
                          ),
                        ),
                        child: Text(
                          agpStr,
                          textAlign: TextAlign.right,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.inter(
                            fontSize: 8.sp,
                            fontWeight: FontWeight.w700,
                            color: showAgp ? Colors.black : Colors.black38,
                          ),
                        ),
                      ),
                    ),
                  ];
                }),
                // Signature cell — blank final column
                SizedBox(
                  width: 120,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 3,
                      vertical: 5,
                    ),
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      border: Border(
                        bottom: BorderSide(color: Colors.black, width: 0.8),
                      ),
                    ),
                  ),
                ),
              ],
            );
          }),
        ],
      ),
    );
  }

  // ── All Staff Full Year Table ─────────────────────────────────────────────
  // Columns: S.N | Employee Name | Performance Indicator | Cascading Point |
  //          July Plan | July AGP | August Plan | July AGP | ... | June Plan | June AGP
  // AGP values: actual only for Deposit and Customer Base; blank for all others.
  // Employee Name appears ONCE per employee, vertically centered across all indicator rows.
  // First 4 columns are sticky (fixed left panel), monthly columns scroll horizontally.
  Widget _buildAllStaffFullYearTable() {
    if (_isLoading) {
      return Container(
        height: 200,
        alignment: Alignment.center,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(color: Color(0xFFE58A1F)),
            const SizedBox(height: 12),
            Text(
              'Loading All Staff data...',
              style: GoogleFonts.inter(fontSize: 9.sp, color: Colors.black54),
            ),
          ],
        ),
      );
    }

    if (_allStaffEmployees.isEmpty) {
      return Container(
        height: 120,
        alignment: Alignment.center,
        child: Text(
          'No staff data available.',
          style: GoogleFonts.inter(fontSize: 9.sp, color: Colors.black54),
        ),
      );
    }

    // Determine which months to show
    final bool isFullYear = _selectedMonth == 'Full Year (July–June)';
    final List<String> displayMonths = isFullYear
        ? _kMonths
        : (_selectedMonth != null ? [_selectedMonth!] : _kMonths);

    // Apply indicator filter
    final filteredTemplates =
        (_selectedIndicatorFilter == null ||
            _selectedIndicatorFilter == 'All Indicators')
        ? _kKpiTemplates
        : _kKpiTemplates
              .where((t) => t.name == _selectedIndicatorFilter)
              .toList();

    // Column widths for fixed (sticky) columns
    const double snW = 44.0;
    const double empNameW = 160.0;
    const double indW = 160.0;
    const double casW = 90.0;
    const double fixedW = snW + empNameW + indW + casW;

    // Monthly column widths
    const double monthPlanW = 88.0;
    const double monthAgpW = 88.0;
    const double monthPairW = monthPlanW + monthAgpW;

    // Signature column width
    const double sigW = 120.0;

    const double rowH = 34.0;
    const double headerGroupH = 26.0;
    const double headerSubH = 28.0;

    // Build employee groups — S.N. counts employees (one per group)
    final List<_EmployeeGroup> groups = [];
    int empSn = 1; // S.N. per employee, not per indicator row
    for (final emp in _allStaffEmployees) {
      final username = emp['username'] as String? ?? '';
      final fullName = emp['full_name'] as String? ?? username;
      final empMonthData = _allStaffFullYearData[username] ?? {};

      final List<_IndicatorRowData> indicatorRows = [];
      for (final template in filteredTemplates) {
        double? cascadeValue;
        for (final month in displayMonths) {
          final monthVms = empMonthData[month] ?? [];
          final vm = monthVms.firstWhere(
            (v) => v.template.indicatorKey == template.indicatorKey,
            orElse: () => _KpiViewModel(template: template),
          );
          if (vm.cascadeValue != null) {
            cascadeValue = vm.cascadeValue;
            break;
          }
        }
        indicatorRows.add(
          _IndicatorRowData(
            sn: empSn, // S.N. is the employee number
            template: template,
            cascadeValue: cascadeValue,
            empMonthData: empMonthData,
          ),
        );
      }

      if (indicatorRows.isNotEmpty) {
        groups.add(
          _EmployeeGroup(
            employeeName: fullName,
            username: username,
            indicatorRows: indicatorRows,
          ),
        );
        empSn++; // Increment per employee only
      }
    }

    if (groups.isEmpty) {
      return Container(
        height: 120,
        alignment: Alignment.center,
        child: Text(
          'No data available for the selected filters.',
          style: GoogleFonts.inter(fontSize: 9.sp, color: Colors.black54),
        ),
      );
    }

    // Total scrollable width: fixed + months + signature
    final double scrollableW = displayMonths.length * monthPairW + sigW;
    final double totalTableW = fixedW + scrollableW;

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: SizedBox(
        width: totalTableW,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── MONTH GROUP HEADER ROW ─────────────────────────────────────
            Row(
              children: [
                // Fixed columns placeholder
                SizedBox(
                  width: fixedW,
                  child: Container(
                    height: headerGroupH,
                    decoration: const BoxDecoration(
                      color: Color(0xFF1A3A6B),
                      border: Border(
                        right: BorderSide(color: Colors.black, width: 1.0),
                        bottom: BorderSide(color: Colors.black, width: 1.0),
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      isFullYear
                          ? 'Full Year (July–June)'
                          : 'All Staff | ${_selectedMonth ?? ''}',
                      style: GoogleFonts.inter(
                        fontSize: 8.sp,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
                // Month group headers
                ...displayMonths.map((month) {
                  final abbr =
                      _kMonthAbbr[month] ?? month.substring(0, 3).toUpperCase();
                  return SizedBox(
                    width: monthPairW,
                    child: Container(
                      height: headerGroupH,
                      decoration: BoxDecoration(
                        color: const Color(0xFF1A3A6B),
                        border: Border(
                          right: BorderSide(
                            color: Colors.white.withAlpha(80),
                            width: 1.0,
                          ),
                          bottom: const BorderSide(
                            color: Colors.black,
                            width: 1.0,
                          ),
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        abbr,
                        style: GoogleFonts.inter(
                          fontSize: 8.sp,
                          fontWeight: FontWeight.w900,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  );
                }),
                // Signature header
                SizedBox(
                  width: sigW,
                  child: Container(
                    height: headerGroupH,
                    decoration: const BoxDecoration(
                      color: Color(0xFF1A3A6B),
                      border: Border(
                        bottom: BorderSide(color: Colors.black, width: 1.0),
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      'Signature',
                      style: GoogleFonts.inter(
                        fontSize: 8.sp,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ],
            ),

            // ── PLAN/AGP SUB-HEADER ROW ────────────────────────────────────
            Row(
              children: [
                // S.N.
                SizedBox(
                  width: snW,
                  child: Container(
                    height: headerSubH,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 2,
                      vertical: 4,
                    ),
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      border: Border(
                        right: BorderSide(color: Colors.black, width: 1.0),
                        bottom: BorderSide(color: Colors.black, width: 1.5),
                      ),
                    ),
                    child: Text(
                      'S.N.',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.inter(
                        fontSize: 8.sp,
                        fontWeight: FontWeight.w900,
                        color: Colors.black,
                      ),
                    ),
                  ),
                ),
                // Employee Name
                SizedBox(
                  width: empNameW,
                  child: Container(
                    height: headerSubH,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 4,
                    ),
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      border: Border(
                        right: BorderSide(color: Colors.black, width: 1.0),
                        bottom: BorderSide(color: Colors.black, width: 1.5),
                      ),
                    ),
                    child: Text(
                      'Employee Name',
                      style: GoogleFonts.inter(
                        fontSize: 8.sp,
                        fontWeight: FontWeight.w900,
                        color: Colors.black,
                      ),
                    ),
                  ),
                ),
                // Performance Indicator
                SizedBox(
                  width: indW,
                  child: Container(
                    height: headerSubH,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 4,
                    ),
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      border: Border(
                        right: BorderSide(color: Colors.black, width: 1.0),
                        bottom: BorderSide(color: Colors.black, width: 1.5),
                      ),
                    ),
                    child: Text(
                      'Performance Indicator',
                      style: GoogleFonts.inter(
                        fontSize: 8.sp,
                        fontWeight: FontWeight.w900,
                        color: Colors.black,
                      ),
                    ),
                  ),
                ),
                // Cascading %
                SizedBox(
                  width: casW,
                  child: Container(
                    height: headerSubH,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 2,
                      vertical: 4,
                    ),
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      border: Border(
                        right: BorderSide(color: Colors.black, width: 1.0),
                        bottom: BorderSide(color: Colors.black, width: 1.5),
                      ),
                    ),
                    child: Text(
                      'Cascading %',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.inter(
                        fontSize: 8.sp,
                        fontWeight: FontWeight.w900,
                        color: Colors.black,
                      ),
                    ),
                  ),
                ),
                // Plan/AGP sub-headers for each month
                ...displayMonths.expand(
                  (month) => [
                    SizedBox(
                      width: monthPlanW,
                      child: Container(
                        height: headerSubH,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 2,
                          vertical: 4,
                        ),
                        decoration: const BoxDecoration(
                          color: Colors.white,
                          border: Border(
                            right: BorderSide(color: Colors.black, width: 0.8),
                            bottom: BorderSide(color: Colors.black, width: 1.5),
                          ),
                        ),
                        child: Text(
                          'Plan',
                          textAlign: TextAlign.center,
                          style: GoogleFonts.inter(
                            fontSize: 8.sp,
                            fontWeight: FontWeight.w900,
                            color: Colors.black,
                          ),
                        ),
                      ),
                    ),
                    SizedBox(
                      width: monthAgpW,
                      child: Container(
                        height: headerSubH,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 2,
                          vertical: 4,
                        ),
                        decoration: const BoxDecoration(
                          color: Colors.white,
                          border: Border(
                            right: BorderSide(color: Colors.black, width: 1.0),
                            bottom: BorderSide(color: Colors.black, width: 1.5),
                          ),
                        ),
                        child: Text(
                          'AGP',
                          textAlign: TextAlign.center,
                          style: GoogleFonts.inter(
                            fontSize: 8.sp,
                            fontWeight: FontWeight.w900,
                            color: Colors.black,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                // Signature sub-header
                SizedBox(
                  width: sigW,
                  child: Container(
                    height: headerSubH,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 2,
                      vertical: 4,
                    ),
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      border: Border(
                        bottom: BorderSide(color: Colors.black, width: 1.5),
                      ),
                    ),
                    child: Text(
                      'Signature',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.inter(
                        fontSize: 8.sp,
                        fontWeight: FontWeight.w900,
                        color: Colors.black,
                      ),
                    ),
                  ),
                ),
              ],
            ),

            // ── DATA ROWS ──────────────────────────────────────────────────
            ...groups.map((group) {
              final groupRowCount = group.indicatorRows.length;
              final groupTotalH = groupRowCount * rowH;

              // Build the indicator rows column (all columns except Employee Name)
              final List<Widget>
              indicatorRowWidgets = group.indicatorRows.asMap().entries.map((
                entry,
              ) {
                final ri = entry.key;
                final row = entry.value;
                final showAgp = _isAgpIndicator(row.template.indicatorKey);
                final isLastInGroup = ri == groupRowCount - 1;
                final bottomBorderW = isLastInGroup ? 1.5 : 0.5;

                return SizedBox(
                  height: rowH,
                  child: Row(
                    children: [
                      // S.N. — only show on first row of employee group
                      SizedBox(
                        width: snW,
                        height: rowH,
                        child: Container(
                          decoration: BoxDecoration(
                            color: const Color(0xFFE58A1F),
                            border: Border(
                              right: const BorderSide(
                                color: Colors.black,
                                width: 1.0,
                              ),
                              bottom: BorderSide(
                                color: Colors.black,
                                width: bottomBorderW,
                              ),
                            ),
                          ),
                          alignment: Alignment.center,
                          child: ri == 0
                              ? Text(
                                  '${row.sn}',
                                  textAlign: TextAlign.center,
                                  style: GoogleFonts.inter(
                                    fontSize: 8.sp,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.black,
                                  ),
                                )
                              : const SizedBox.shrink(),
                        ),
                      ),
                      // Employee Name placeholder — actual name rendered in Stack below
                      SizedBox(
                        width: empNameW,
                        height: rowH,
                        child: Container(
                          decoration: BoxDecoration(
                            color: Colors.transparent,
                            border: Border(
                              right: const BorderSide(
                                color: Colors.black,
                                width: 1.0,
                              ),
                              bottom: BorderSide(
                                color: Colors.black,
                                width: bottomBorderW,
                              ),
                            ),
                          ),
                        ),
                      ),
                      // Performance Indicator
                      SizedBox(
                        width: indW,
                        height: rowH,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            border: Border(
                              right: const BorderSide(
                                color: Colors.black,
                                width: 1.0,
                              ),
                              bottom: BorderSide(
                                color: Colors.black,
                                width: bottomBorderW,
                              ),
                            ),
                          ),
                          child: Text(
                            row.template.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.inter(
                              fontSize: 8.sp,
                              fontWeight: FontWeight.w700,
                              color: Colors.black,
                            ),
                          ),
                        ),
                      ),
                      // Cascading %
                      SizedBox(
                        width: casW,
                        height: rowH,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 2,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            border: Border(
                              right: const BorderSide(
                                color: Colors.black,
                                width: 1.0,
                              ),
                              bottom: BorderSide(
                                color: Colors.black,
                                width: bottomBorderW,
                              ),
                            ),
                          ),
                          child: Text(
                            row.cascadeValue != null
                                ? '${row.cascadeValue!.toStringAsFixed(2)}%'
                                : '—',
                            textAlign: TextAlign.center,
                            style: GoogleFonts.inter(
                              fontSize: 8.sp,
                              fontWeight: FontWeight.w700,
                              color: Colors.black,
                            ),
                          ),
                        ),
                      ),
                      // Monthly data cells
                      ...displayMonths.expand((month) {
                        final monthVms = row.empMonthData[month] ?? [];
                        final vm = monthVms.firstWhere(
                          (v) =>
                              v.template.indicatorKey ==
                              row.template.indicatorKey,
                          orElse: () => _KpiViewModel(template: row.template),
                        );
                        final planStr = _formatPlanValueForVm(vm);
                        final agpStr = showAgp ? _formatAgpValueForVm(vm) : '';
                        return [
                          SizedBox(
                            width: monthPlanW,
                            height: rowH,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 3,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                border: Border(
                                  right: const BorderSide(
                                    color: Colors.black,
                                    width: 0.8,
                                  ),
                                  bottom: BorderSide(
                                    color: Colors.black,
                                    width: bottomBorderW,
                                  ),
                                ),
                              ),
                              child: Text(
                                planStr,
                                textAlign: TextAlign.right,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: GoogleFonts.inter(
                                  fontSize: 8.sp,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.black,
                                ),
                              ),
                            ),
                          ),
                          SizedBox(
                            width: monthAgpW,
                            height: rowH,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 3,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                border: Border(
                                  right: const BorderSide(
                                    color: Colors.black,
                                    width: 1.0,
                                  ),
                                  bottom: BorderSide(
                                    color: Colors.black,
                                    width: bottomBorderW,
                                  ),
                                ),
                              ),
                              child: Text(
                                agpStr,
                                textAlign: TextAlign.right,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: GoogleFonts.inter(
                                  fontSize: 8.sp,
                                  fontWeight: FontWeight.w700,
                                  color: showAgp
                                      ? Colors.black
                                      : Colors.black38,
                                ),
                              ),
                            ),
                          ),
                        ];
                      }),
                      // Signature cell — blank for handwritten signature
                      SizedBox(
                        width: sigW,
                        height: rowH,
                        child: Container(
                          decoration: BoxDecoration(
                            color: Colors.white,
                            border: Border(
                              bottom: BorderSide(
                                color: Colors.black,
                                width: bottomBorderW,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }).toList();

              // Use Stack to overlay the merged Employee Name cell on top of the indicator rows
              return SizedBox(
                height: groupTotalH,
                child: Stack(
                  children: [
                    // Indicator rows column (full width, all columns)
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: indicatorRowWidgets,
                    ),
                    // Employee Name merged cell — overlays the placeholder area
                    Positioned(
                      left: snW,
                      top: 0,
                      width: empNameW,
                      height: groupTotalH,
                      child: Container(
                        decoration: const BoxDecoration(
                          color: Color(0xFFEEF4FF),
                          border: Border(
                            right: BorderSide(color: Colors.black, width: 1.0),
                            bottom: BorderSide(color: Colors.black, width: 1.5),
                          ),
                        ),
                        alignment: Alignment.centerLeft,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 4,
                        ),
                        child: Text(
                          group.employeeName,
                          textAlign: TextAlign.left,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.inter(
                            fontSize: 8.sp,
                            fontWeight: FontWeight.w800,
                            color: const Color(0xFF1A3A6B),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }),
          ],
        ),
      ),
    );
  }

  // Helper: build a fixed header cell
  Widget _fyHeaderCell(
    double w,
    double h,
    String text, {
    bool isOrange = false,
    bool isLast = false,
    bool center = false,
  }) {
    return SizedBox(
      width: w,
      height: h,
      child: Container(
        decoration: BoxDecoration(
          color: isOrange ? const Color(0xFFE58A1F) : const Color(0xFF1A3A6B),
          border: Border(
            right: BorderSide(
              color: Colors.white.withAlpha(isLast ? 0 : 80),
              width: 1.0,
            ),
            bottom: const BorderSide(color: Colors.black, width: 1.0),
          ),
        ),
        alignment: center ? Alignment.center : Alignment.centerLeft,
        padding: EdgeInsets.symmetric(horizontal: center ? 2 : 4, vertical: 2),
        child: Text(
          text,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          textAlign: center ? TextAlign.center : TextAlign.left,
          style: GoogleFonts.inter(
            fontSize: 7.5.sp,
            fontWeight: FontWeight.w900,
            color: Colors.white,
          ),
        ),
      ),
    );
  }

  // Helper: build a fixed data cell
  Widget _fyDataCell(
    double w,
    double h,
    String text, {
    bool isOrange = false,
    bool isLast = false,
    bool center = false,
  }) {
    return SizedBox(
      width: w,
      height: h,
      child: Container(
        decoration: BoxDecoration(
          color: isOrange ? const Color(0xFFE58A1F) : Colors.white,
          border: Border(
            right: BorderSide(color: Colors.black, width: isLast ? 1.5 : 0.8),
            bottom: const BorderSide(color: Colors.black, width: 0.5),
          ),
        ),
        alignment: center ? Alignment.center : Alignment.centerLeft,
        padding: EdgeInsets.symmetric(horizontal: center ? 2 : 4, vertical: 3),
        child: Text(
          text,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          textAlign: center ? TextAlign.center : TextAlign.left,
          style: GoogleFonts.inter(
            fontSize: 8.sp,
            fontWeight: FontWeight.w700,
            color: Colors.black,
          ),
        ),
      ),
    );
  }
}

// ─── EMPLOYEE GROUP DATA MODEL ────────────────────────────────────────────────
// Groups all indicator rows for a single employee in the All Staff Full Year table.
class _EmployeeGroup {
  final String employeeName;
  final String username;
  final List<_IndicatorRowData> indicatorRows;

  const _EmployeeGroup({
    required this.employeeName,
    required this.username,
    required this.indicatorRows,
  });
}

// ─── INDICATOR ROW DATA MODEL ─────────────────────────────────────────────────
// Represents one indicator row within an employee group.
class _IndicatorRowData {
  final int sn;
  final _KpiTemplate template;
  final double? cascadeValue;
  final Map<String, List<_KpiViewModel>> empMonthData;

  const _IndicatorRowData({
    required this.sn,
    required this.template,
    required this.cascadeValue,
    required this.empMonthData,
  });
}

// ─── INDIVIDUAL PLAN TAB ──────────────────────────────────────────────────────

class _IndividualPlanTab extends StatefulWidget {
  final bool isHussienh;
  const _IndividualPlanTab({required this.isHussienh});
  @override
  State<_IndividualPlanTab> createState() => _IndividualPlanTabState();
}

class _IndividualPlanTabState extends State<_IndividualPlanTab> {
  bool _isLoading = false;
  Map<String, dynamic> _planResult = {};
  String _selectedMonth = 'July';
  final String _selectedPeriod = '2026/2027';
  List<Map<String, dynamic>> _employees = [];
  String? _selectedEmployeeUsername;
  bool _isCapturing = false;
  String? _exportingType; // 'png' | 'pdf' | 'xlsx' | null
  bool _showAgpView = false; // AGP toggle
  /// AGP multiplier loaded from Supabase app_settings (default 1.40).
  /// Applied ONLY to Deposit when AGP View is ON. Never modifies original DB values.
  double _agpMultiplier = 1.40;

  // Branch selector for hussienh (multi-branch support)
  List<String> _availableBranches = [];
  String? _selectedBranch;

  StaffUser? get _user => SupabaseService.instance.currentUser;

  /// Calculate AGP Deposit: always from original × multiplier (never double-multiply).
  double _agpDeposit(double originalDeposit) =>
      _showAgpView ? originalDeposit * _agpMultiplier : originalDeposit;

  @override
  void initState() {
    super.initState();
    _loadAgpMultiplier();
    if (widget.isHussienh) {
      _loadBranchesAndEmployees();
    } else {
      _loadMyPlan();
    }
  }

  Future<void> _loadAgpMultiplier() async {
    try {
      final m = await SupabaseService.instance.getAgpMultiplier();
      if (mounted) setState(() => _agpMultiplier = m);
    } catch (_) {}
  }

  Future<void> _loadBranchesAndEmployees() async {
    try {
      // Load available branches for hussienh
      final branches = await SupabaseService.instance
          .getBranchSelectorOptions()
          .timeout(const Duration(seconds: 10), onTimeout: () => []);
      final userBranch = _user?.branch ?? 'Arsi Negele Branch';
      final defaultBranch = branches.contains(userBranch)
          ? userBranch
          : (branches.isNotEmpty ? branches.first : userBranch);
      if (mounted) {
        setState(() {
          _availableBranches = branches.isNotEmpty ? branches : [userBranch];
          _selectedBranch = defaultBranch;
        });
      }
      await _loadEmployeesForBranch(defaultBranch);
    } catch (_) {
      await _loadEmployees();
    }
  }

  Future<void> _loadEmployeesForBranch(String branchName) async {
    try {
      final emps = await SupabaseService.instance.getEmployeesForBranchByName(
        branchName,
      );
      if (mounted) {
        setState(() {
          _employees = emps;
          _selectedEmployeeUsername = null;
          _planResult = {};
          if (emps.isNotEmpty) {
            _selectedEmployeeUsername = emps.first['username'] as String?;
            _loadPlanForEmployee(_selectedEmployeeUsername!);
          }
        });
      }
    } catch (_) {}
  }

  Future<void> _loadEmployees() async {
    try {
      final emps = await SupabaseService.instance.getArsiNegeleEmployees();
      if (mounted) {
        setState(() {
          _employees = emps;
          if (emps.isNotEmpty && _selectedEmployeeUsername == null) {
            _selectedEmployeeUsername = emps.first['username'] as String?;
            _loadPlanForEmployee(_selectedEmployeeUsername!);
          }
        });
      }
    } catch (_) {}
  }

  Future<void> _loadMyPlan() async {
    final username = _user?.username ?? '';
    if (username.isEmpty) return;
    await _loadPlanForEmployee(username);
  }

  Future<void> _loadPlanForEmployee(String username) async {
    if (!mounted) return;
    setState(() => _isLoading = true);
    try {
      final result = await SupabaseService.instance.getEmployeeIndividualPlan(
        employeeUsername: username,
        planPeriod: _selectedPeriod,
        month: _selectedMonth,
      );
      if (mounted) {
        setState(() {
          _planResult = result;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _planResult = {'error': e.toString(), 'rows': []};
          _isLoading = false;
        });
      }
    }
  }

  String get _currentEmployeeUsername {
    if (widget.isHussienh) return _selectedEmployeeUsername ?? '';
    return _user?.username ?? '';
  }

  // ─── PNG EXPORT ───────────────────────────────────────────────────────────

  Future<void> _captureAndShare() async {
    setState(() => _isCapturing = true);
    try {
      final bytes = await _buildIndividualPlanPng();
      if (bytes == null) throw Exception('Failed to generate PNG');
      final empData = _planResult['employee'] as Map<String, dynamic>? ?? {};
      final empName = (empData['full_name'] as String? ?? 'employee')
          .replaceAll(' ', '_');
      final fileName = 'individual_plan_${empName}_$_selectedMonth.png';
      await saveOrShareFile(
        bytes: bytes,
        fileName: fileName,
        mimeType: 'image/png',
        shareText:
            'Individual Plan — ${empData['full_name'] ?? ''} | $_selectedPeriod | $_selectedMonth',
      );
      await SupabaseService.instance.logIndividualPlanExport(
        employeeUsername: _currentEmployeeUsername,
        planPeriod: _selectedPeriod,
        month: _selectedMonth,
        exportType: 'png',
        fileName: fileName,
        fileSize: bytes.length,
        generatedBy: _user?.username,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Export failed: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isCapturing = false);
    }
  }

  // ─── PDF EXPORT ───────────────────────────────────────────────────────────

  Future<void> _exportPdf() async {
    setState(() => _exportingType = 'pdf');
    try {
      final rows = List<Map<String, dynamic>>.from(
        _planResult['rows'] as List? ?? [],
      );
      if (rows.isEmpty) throw Exception('No data to export');
      final empData = _planResult['employee'] as Map<String, dynamic>? ?? {};
      final position = _planResult['position'] as String? ?? '';
      final empName = empData['full_name'] as String? ?? 'Employee';
      final staffId = empData['staff_id'] as String? ?? '';
      final branch = empData['branch'] as String? ?? '';

      final document = sfpdf.PdfDocument();
      document.pageSettings.orientation = sfpdf.PdfPageOrientation.portrait;
      document.pageSettings.margins.all = 20;

      final navyBrush = sfpdf.PdfSolidBrush(sfpdf.PdfColor(27, 54, 93));
      final orangeBrush = sfpdf.PdfSolidBrush(sfpdf.PdfColor(210, 90, 21));
      final whiteBrush = sfpdf.PdfSolidBrush(sfpdf.PdfColor(255, 255, 255));
      final darkBrush = sfpdf.PdfSolidBrush(sfpdf.PdfColor(31, 41, 55));
      final rowBlueBrush = sfpdf.PdfSolidBrush(sfpdf.PdfColor(234, 240, 248));

      final titleFont = sfpdf.PdfStandardFont(
        sfpdf.PdfFontFamily.helvetica,
        14,
        style: sfpdf.PdfFontStyle.bold,
      );
      final metaFont = sfpdf.PdfStandardFont(sfpdf.PdfFontFamily.helvetica, 9);
      final metaBoldFont = sfpdf.PdfStandardFont(
        sfpdf.PdfFontFamily.helvetica,
        9,
        style: sfpdf.PdfFontStyle.bold,
      );
      final headerFont = sfpdf.PdfStandardFont(
        sfpdf.PdfFontFamily.helvetica,
        10,
        style: sfpdf.PdfFontStyle.bold,
      );
      final cellFont = sfpdf.PdfStandardFont(sfpdf.PdfFontFamily.helvetica, 9);
      final footerFont = sfpdf.PdfStandardFont(
        sfpdf.PdfFontFamily.helvetica,
        8,
        style: sfpdf.PdfFontStyle.bold,
      );

      void drawPage(
        sfpdf.PdfPage page,
        List<Map<String, dynamic>> pageRows,
        bool isFirst,
      ) {
        final g = page.graphics;
        final pageWidth = page.getClientSize().width;
        final pageHeight = page.getClientSize().height;
        double y = 0;

        if (isFirst) {
          // Navy header
          g.drawRectangle(
            brush: navyBrush,
            bounds: Rect.fromLTWH(0, 0, pageWidth, 80),
          );
          g.drawString(
            'AWASH BANK INDIVIDUAL PLAN DASHBOARD',
            titleFont,
            brush: whiteBrush,
            bounds: Rect.fromLTWH(10, 8, pageWidth - 20, 22),
          );
          g.drawString(
            'Employee Name:',
            metaBoldFont,
            brush: sfpdf.PdfSolidBrush(sfpdf.PdfColor(255, 255, 255)),
            bounds: Rect.fromLTWH(10, 34, 100, 14),
          );
          g.drawString(
            empName,
            metaFont,
            brush: sfpdf.PdfSolidBrush(sfpdf.PdfColor(187, 222, 251)),
            bounds: Rect.fromLTWH(115, 34, pageWidth - 125, 14),
          );
          g.drawString(
            'Role/Position:',
            metaBoldFont,
            brush: sfpdf.PdfSolidBrush(sfpdf.PdfColor(255, 255, 255)),
            bounds: Rect.fromLTWH(10, 50, 100, 14),
          );
          g.drawString(
            position,
            metaFont,
            brush: sfpdf.PdfSolidBrush(sfpdf.PdfColor(187, 222, 251)),
            bounds: Rect.fromLTWH(115, 50, pageWidth - 125, 14),
          );
          g.drawString(
            'Branch: $branch  |  Period: $_selectedPeriod  |  Month: $_selectedMonth',
            metaFont,
            brush: sfpdf.PdfSolidBrush(sfpdf.PdfColor(187, 222, 251)),
            bounds: Rect.fromLTWH(10, 66, pageWidth - 20, 14),
          );
          y = 90;
        } else {
          y = 10;
        }

        // Orange column header
        const double rowH = 24.0;
        const double col1W = 0.0;
        final col2X = pageWidth * 0.55;
        final col3X = pageWidth * 0.80;
        final col1W2 = col2X - col1W - 4;
        final col2W = col3X - col2X - 4;
        final col3W = pageWidth - col3X - 4;

        g.drawRectangle(
          brush: orangeBrush,
          bounds: Rect.fromLTWH(0, y, pageWidth, rowH),
        );
        g.drawString(
          'Indicator',
          headerFont,
          brush: whiteBrush,
          bounds: Rect.fromLTWH(col1W + 4, y + 6, col1W2, rowH - 4),
        );
        g.drawString(
          'Individual Target Amount',
          headerFont,
          brush: whiteBrush,
          bounds: Rect.fromLTWH(col2X + 4, y + 6, col2W, rowH - 4),
          format: sfpdf.PdfStringFormat(
            alignment: sfpdf.PdfTextAlignment.right,
          ),
        );
        g.drawString(
          'Cascade %',
          headerFont,
          brush: whiteBrush,
          bounds: Rect.fromLTWH(col3X + 4, y + 6, col3W, rowH - 4),
          format: sfpdf.PdfStringFormat(
            alignment: sfpdf.PdfTextAlignment.right,
          ),
        );
        y += rowH;

        for (int i = 0; i < pageRows.length; i++) {
          if (y + rowH > pageHeight - 30) break;
          final row = pageRows[i];
          final isPercentage = row['is_percentage'] == true;
          final isFinancial = !isPercentage && _isFinancialRow(row);
          final rawName = row['indicator_name'] as String? ?? '';
          final name = _mapIndividualPlanDisplayName(rawName);
          final alreadyDiv = row['account_div100_applied'] == true;
          final indTarget =
              (row['individual_target'] as num?)?.toDouble() ?? 0.0;
          final cascadePct =
              (row['cascade_percentage'] as num?)?.toDouble() ?? 0.0;

          final rowBg = i % 2 == 0
              ? sfpdf.PdfSolidBrush(sfpdf.PdfColor(255, 255, 255))
              : rowBlueBrush;
          g.drawRectangle(
            brush: rowBg,
            bounds: Rect.fromLTWH(0, y, pageWidth, rowH),
          );
          g.drawString(
            name,
            cellFont,
            brush: darkBrush,
            bounds: Rect.fromLTWH(col1W + 4, y + 5, col1W2, rowH - 4),
          );
          g.drawString(
            _fmt(
              indTarget,
              isPercentage: isPercentage,
              isFinancial: isFinancial,
              indicatorName: alreadyDiv ? '' : name,
              accountDivApplied: alreadyDiv,
            ),
            cellFont,
            brush: navyBrush,
            bounds: Rect.fromLTWH(col2X + 4, y + 5, col2W, rowH - 4),
            format: sfpdf.PdfStringFormat(
              alignment: sfpdf.PdfTextAlignment.right,
            ),
          );
          g.drawString(
            _fmtCascade(cascadePct),
            cellFont,
            brush: orangeBrush,
            bounds: Rect.fromLTWH(col3X + 4, y + 5, col3W, rowH - 4),
            format: sfpdf.PdfStringFormat(
              alignment: sfpdf.PdfTextAlignment.right,
            ),
          );
          y += rowH;
        }

        // Footer
        g.drawString(
          'CONFIDENTIAL INTERNAL DOCUMENT',
          footerFont,
          brush: navyBrush,
          bounds: Rect.fromLTWH(0, pageHeight - 20, pageWidth, 16),
          format: sfpdf.PdfStringFormat(
            alignment: sfpdf.PdfTextAlignment.center,
          ),
        );
      }

      // Split rows across pages
      final firstPage = document.pages.add();
      const double firstPageRowH = 24.0;
      final firstPageHeight = firstPage.getClientSize().height;
      final firstPageAvail =
          firstPageHeight - 90 - 24 - 30; // header + col header + footer
      final rowsPerFirstPage = (firstPageAvail / firstPageRowH).floor();

      if (rows.length <= rowsPerFirstPage) {
        drawPage(firstPage, rows, true);
      } else {
        drawPage(firstPage, rows.sublist(0, rowsPerFirstPage), true);
        int offset = rowsPerFirstPage;
        while (offset < rows.length) {
          final nextPage = document.pages.add();
          final nextAvail = nextPage.getClientSize().height - 10 - 24 - 30;
          final rowsPerPage = (nextAvail / firstPageRowH).floor();
          final end = (offset + rowsPerPage).clamp(0, rows.length);
          drawPage(nextPage, rows.sublist(offset, end), false);
          offset = end;
        }
      }

      final bytes = Uint8List.fromList(await document.save());
      document.dispose();

      final fileName =
          'individual_plan_${empName.replaceAll(' ', '_')}_$_selectedMonth.pdf';
      await saveOrShareFile(
        bytes: bytes,
        fileName: fileName,
        mimeType: 'application/pdf',
        shareText:
            'Individual Plan PDF — $empName | $_selectedPeriod | $_selectedMonth',
      );
      await SupabaseService.instance.logIndividualPlanExport(
        employeeUsername: _currentEmployeeUsername,
        planPeriod: _selectedPeriod,
        month: _selectedMonth,
        exportType: 'pdf',
        fileName: fileName,
        fileSize: bytes.length,
        generatedBy: _user?.username,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('PDF export failed: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _exportingType = null);
    }
  }

  // ─── EXCEL EXPORT ─────────────────────────────────────────────────────────

  Future<void> _exportExcel() async {
    setState(() => _exportingType = 'xlsx');
    try {
      final rows = List<Map<String, dynamic>>.from(
        _planResult['rows'] as List? ?? [],
      );
      if (rows.isEmpty) throw Exception('No data to export');
      final empData = _planResult['employee'] as Map<String, dynamic>? ?? {};
      final position = _planResult['position'] as String? ?? '';
      final empName = empData['full_name'] as String? ?? 'Employee';
      final staffId = empData['staff_id'] as String? ?? '';
      final branch = empData['branch'] as String? ?? '';

      final workbook = xlsio.Workbook();
      final sheet = workbook.worksheets[0];
      sheet.name = 'Individual Plan';

      // Header rows
      sheet.getRangeByName('A1').setText('AWASH BANK — Individual Plan');
      sheet.getRangeByName('A1').cellStyle.bold = true;
      sheet.getRangeByName('A1').cellStyle.fontSize = 14;
      sheet.getRangeByName('A1').cellStyle.backColor = '#1A237E';
      sheet.getRangeByName('A1').cellStyle.fontColor = '#FFFFFF';
      sheet
          .getRangeByName('A2')
          .setText(
            '$empName | $staffId | $position | $branch | $_selectedPeriod | $_selectedMonth',
          );
      sheet.getRangeByName('A2').cellStyle.fontColor = '#1565C0';
      sheet.getRangeByName('A3').setText('INDIVIDUAL PLAN');
      sheet.getRangeByName('A3').cellStyle.bold = true;
      sheet.getRangeByName('A3').cellStyle.fontColor = '#E65100';

      // Column headers
      sheet.getRangeByName('A5').setText('Indicator');
      sheet.getRangeByName('B5').setText('Individual Target Amount');
      sheet.getRangeByName('C5').setText('Cascade %');
      sheet.getRangeByName('D5').setText('Is Percentage');
      sheet.getRangeByName('E5').setText('Branch Monthly Target');

      for (final col in ['A5', 'B5', 'C5', 'D5', 'E5']) {
        sheet.getRangeByName(col).cellStyle.bold = true;
        sheet.getRangeByName(col).cellStyle.backColor = '#E8EAF6';
        sheet.getRangeByName(col).cellStyle.fontColor = '#1A237E';
      }

      // Data rows — ALL rows, not just visible
      for (int i = 0; i < rows.length; i++) {
        final row = rows[i];
        final isPercentage = row['is_percentage'] == true;
        final isFinancial = !isPercentage && _isFinancialRow(row);
        final rawName = row['indicator_name'] as String? ?? '';
        final name = _mapIndividualPlanDisplayName(rawName);
        final alreadyDiv = row['account_div100_applied'] == true;
        final indTarget = (row['individual_target'] as num?)?.toDouble() ?? 0.0;
        final cascadePct =
            (row['cascade_percentage'] as num?)?.toDouble() ?? 0.0;
        final branchMonthly =
            (row['branch_monthly_target'] as num?)?.toDouble() ?? 0.0;
        final excelRow = i + 6;

        sheet.getRangeByIndex(excelRow, 1).setText(name);
        sheet
            .getRangeByIndex(excelRow, 2)
            .setNumber(
              double.tryParse(
                    _fmt(
                      indTarget,
                      isPercentage: isPercentage,
                      isFinancial: isFinancial,
                      indicatorName: alreadyDiv ? '' : name,
                      accountDivApplied: alreadyDiv,
                    ).replaceAll(',', ''),
                  ) ??
                  indTarget,
            );
        sheet.getRangeByIndex(excelRow, 3).setNumber(cascadePct);
        sheet.getRangeByIndex(excelRow, 4).setText(isPercentage ? 'Yes' : 'No');
        sheet.getRangeByIndex(excelRow, 5).setNumber(branchMonthly);

        // Alternate row color
        if (i % 2 == 1) {
          for (int c = 1; c <= 5; c++) {
            sheet.getRangeByIndex(excelRow, c).cellStyle.backColor = '#F8F9FF';
          }
        }
      }

      // Auto-fit columns
      sheet.autoFitColumn(1);
      sheet.autoFitColumn(2);
      sheet.autoFitColumn(3);
      sheet.autoFitColumn(4);
      sheet.autoFitColumn(5);

      final bytes = Uint8List.fromList(workbook.saveAsStream());
      workbook.dispose();

      final fileName =
          'individual_plan_${empName.replaceAll(' ', '_')}_$_selectedMonth.xlsx';
      await saveOrShareFile(
        bytes: bytes,
        fileName: fileName,
        mimeType:
            'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
        shareText:
            'Individual Plan Excel — $empName | $_selectedPeriod | $_selectedMonth',
      );
      await SupabaseService.instance.logIndividualPlanExport(
        employeeUsername: _currentEmployeeUsername,
        planPeriod: _selectedPeriod,
        month: _selectedMonth,
        exportType: 'xlsx',
        fileName: fileName,
        fileSize: bytes.length,
        generatedBy: _user?.username,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Excel export failed: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _exportingType = null);
    }
  }

  bool _isFinancialRow(Map<String, dynamic> row) {
    if (row['is_percentage'] == true) return false;
    final cat = (row['indicator_category'] as String? ?? '').toLowerCase();
    if (cat == 'deposit' || cat == 'loan' || cat == 'fcy') return true;
    final name = (row['indicator_name'] as String? ?? '').toLowerCase();
    const kw = [
      'deposit',
      'loan',
      'financing',
      'advance',
      'wadiah',
      'amana',
      'saving',
      'foreign currency',
      'foreign',
      'remittance',
      'swift',
      'fcy',
    ];
    for (final k in kw) {
      if (name.contains(k)) return true;
    }
    // Also check indicator_key for fcy
    final key = (row['indicator_key'] as String? ?? '').toLowerCase();
    if (key == 'fcy_generated') return true;
    return false;
  }

  Future<Uint8List?> _buildIndividualPlanPng() async {
    final rows = List<Map<String, dynamic>>.from(
      _planResult['rows'] as List? ?? [],
    );
    if (rows.isEmpty) return null;
    final empData = _planResult['employee'] as Map<String, dynamic>? ?? {};
    final position = _planResult['position'] as String? ?? '';
    const double colW = 1100.0, rowH = 40.0, headerH = 130.0, colHeaderH = 44.0;
    final double totalHeight = headerH + colHeaderH + (rows.length * rowH) + 60;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder, Rect.fromLTWH(0, 0, colW, totalHeight));

    // White background
    canvas.drawRect(
      Rect.fromLTWH(0, 0, colW, totalHeight),
      Paint()..color = Colors.white,
    );

    // Navy header
    canvas.drawRect(
      Rect.fromLTWH(0, 0, colW, headerH),
      Paint()..color = const Color(0xFF1B365D),
    );

    canvas.drawParagraph(
      _buildParagraph(
        'AWASH BANK INDIVIDUAL PLAN DASHBOARD',
        ui.TextStyle(
          color: Colors.white,
          fontSize: 18,
          fontWeight: FontWeight.bold,
        ),
        colW - 20,
      ),
      const Offset(14, 12),
    );
    canvas.drawParagraph(
      _buildParagraph(
        'Employee Name: ${empData['full_name'] as String? ?? '—'}',
        ui.TextStyle(
          color: const Color(0xFFBBDEFB),
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
        colW - 20,
      ),
      const Offset(14, 44),
    );
    canvas.drawParagraph(
      _buildParagraph(
        'Role/Position: $position',
        ui.TextStyle(color: const Color(0xFFBBDEFB), fontSize: 12),
        colW - 20,
      ),
      const Offset(14, 64),
    );
    canvas.drawParagraph(
      _buildParagraph(
        'Branch: ${empData['branch'] as String? ?? '—'}  |  Period: $_selectedPeriod  |  Month: $_selectedMonth',
        ui.TextStyle(color: const Color(0xFFBBDEFB), fontSize: 12),
        colW - 20,
      ),
      const Offset(14, 84),
    );
    canvas.drawParagraph(
      _buildParagraph(
        'INDIVIDUAL PLAN',
        ui.TextStyle(
          color: const Color(0xFFFFCC80),
          fontSize: 13,
          fontWeight: FontWeight.bold,
        ),
        colW - 20,
      ),
      const Offset(14, 108),
    );

    double y = headerH;

    // Orange column header
    canvas.drawRect(
      Rect.fromLTWH(0, y, colW, colHeaderH),
      Paint()..color = const Color(0xFFD25A15),
    );
    final hStyle = ui.TextStyle(
      color: Colors.white,
      fontSize: 13,
      fontWeight: FontWeight.bold,
    );
    canvas.drawParagraph(
      _buildParagraph('Indicator', hStyle, 580),
      Offset(10, y + 14),
    );
    canvas.drawParagraph(
      _buildParagraph(
        'Individual Target Amount',
        hStyle,
        300,
        align: ui.TextAlign.right,
      ),
      Offset(590, y + 14),
    );
    canvas.drawParagraph(
      _buildParagraph('Cascade %', hStyle, 180, align: ui.TextAlign.right),
      Offset(900, y + 14),
    );
    y += colHeaderH;

    for (int i = 0; i < rows.length; i++) {
      final row = rows[i];
      final isPercentage = row['is_percentage'] == true;
      final isFinancial = !isPercentage && _isFinancialRow(row);
      final rawName = row['indicator_name'] as String? ?? '';
      final name = _mapIndividualPlanDisplayName(rawName);
      final alreadyDiv = row['account_div100_applied'] == true;
      final indTarget = (row['individual_target'] as num?)?.toDouble() ?? 0.0;
      final cascadePct = (row['cascade_percentage'] as num?)?.toDouble() ?? 0.0;

      // Alternating rows
      canvas.drawRect(
        Rect.fromLTWH(0, y, colW, rowH),
        Paint()..color = i % 2 == 0 ? Colors.white : const Color(0xFFEAF0F8),
      );
      // Thin navy border
      canvas.drawLine(
        Offset(0, y + rowH),
        Offset(colW, y + rowH),
        Paint()
          ..color = const Color(0xFF1B365D).withAlpha(40)
          ..strokeWidth = 0.5,
      );

      canvas.drawParagraph(
        _buildParagraph(
          name,
          ui.TextStyle(
            color: const Color(0xFF1F2937),
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
          580,
        ),
        Offset(10, y + 13),
      );
      canvas.drawParagraph(
        _buildParagraph(
          _fmt(
            indTarget,
            isPercentage: isPercentage,
            isFinancial: isFinancial,
            indicatorName: alreadyDiv ? '' : name,
            accountDivApplied: alreadyDiv,
          ),
          ui.TextStyle(
            color: const Color(0xFF1B365D),
            fontSize: 13,
            fontWeight: FontWeight.bold,
          ),
          300,
          align: ui.TextAlign.right,
        ),
        Offset(590, y + 13),
      );
      canvas.drawParagraph(
        _buildParagraph(
          _fmtCascade(cascadePct),
          ui.TextStyle(
            color: const Color(0xFFD25A15),
            fontSize: 12,
            fontWeight: FontWeight.bold,
          ),
          180,
          align: ui.TextAlign.right,
        ),
        Offset(900, y + 13),
      );
      y += rowH;
    }

    // Footer
    canvas.drawLine(
      Offset(0, y + 8),
      Offset(colW, y + 8),
      Paint()
        ..color = const Color(0xFF1B365D).withAlpha(80)
        ..strokeWidth = 1,
    );
    canvas.drawParagraph(
      _buildParagraph(
        'CONFIDENTIAL INTERNAL DOCUMENT',
        ui.TextStyle(
          color: const Color(0xFF1B365D),
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
        colW,
        align: ui.TextAlign.center,
      ),
      Offset(0, y + 16),
    );

    final picture = recorder.endRecording();
    final img = await picture.toImage(colW.toInt(), totalHeight.toInt());
    final byteData = await img.toByteData(format: ui.ImageByteFormat.png);
    return byteData?.buffer.asUint8List();
  }

  @override
  Widget build(BuildContext context) {
    final empData = _planResult['employee'] as Map<String, dynamic>? ?? {};
    final position = _planResult['position'] as String? ?? '';
    final rows = List<Map<String, dynamic>>.from(
      _planResult['rows'] as List? ?? [],
    );
    final hasError = _planResult.containsKey('error') && rows.isEmpty;
    final errorMsg = _planResult['error'] as String? ?? '';

    return Column(
      children: [
        // ── BRANCH SELECTOR (hussienh multi-branch support) ────────────────
        if (widget.isHussienh && _availableBranches.length > 1)
          Container(
            color: const Color(0xFF0F2340),
            padding: EdgeInsets.symmetric(horizontal: 3.w, vertical: 0.6.h),
            child: Row(
              children: [
                Text(
                  'Branch:',
                  style: GoogleFonts.inter(
                    color: Colors.white70,
                    fontSize: 9.sp,
                  ),
                ),
                SizedBox(width: 2.w),
                Expanded(
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: _selectedBranch,
                      dropdownColor: const Color(0xFF0F2340),
                      style: GoogleFonts.inter(
                        color: Colors.white,
                        fontSize: 9.sp,
                      ),
                      icon: const Icon(
                        Icons.arrow_drop_down,
                        color: Colors.white70,
                      ),
                      isExpanded: true,
                      items: _availableBranches.map((b) {
                        return DropdownMenuItem(
                          value: b,
                          child: Text(b, overflow: TextOverflow.ellipsis),
                        );
                      }).toList(),
                      onChanged: (val) {
                        if (val != null && val != _selectedBranch) {
                          setState(() => _selectedBranch = val);
                          _loadEmployeesForBranch(val);
                        }
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
        // ── EMPLOYEE SELECTOR (hussienh/manager view) ──────────────────────
        if (widget.isHussienh && _employees.isNotEmpty)
          Container(
            color: _kNavy,
            padding: EdgeInsets.symmetric(horizontal: 3.w, vertical: 1.h),
            child: Row(
              children: [
                Text(
                  'Employee:',
                  style: GoogleFonts.inter(
                    color: Colors.white70,
                    fontSize: 9.sp,
                  ),
                ),
                SizedBox(width: 2.w),
                Expanded(
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: _selectedEmployeeUsername,
                      dropdownColor: _kNavy,
                      style: GoogleFonts.inter(
                        color: Colors.white,
                        fontSize: 9.sp,
                      ),
                      icon: const Icon(
                        Icons.arrow_drop_down,
                        color: Colors.white70,
                      ),
                      isExpanded: true,
                      items: _employees.map((e) {
                        final uname = e['username'] as String? ?? '';
                        final fname = e['full_name'] as String? ?? uname;
                        return DropdownMenuItem(
                          value: uname,
                          child: Text(fname, overflow: TextOverflow.ellipsis),
                        );
                      }).toList(),
                      onChanged: (val) {
                        if (val != null) {
                          setState(() => _selectedEmployeeUsername = val);
                          _loadPlanForEmployee(val);
                        }
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
        // ── MONTH SELECTOR + EXPORT BUTTONS ───────────────────────────────
        Container(
          color: _kNavy,
          padding: EdgeInsets.symmetric(horizontal: 3.w, vertical: 0.8.h),
          child: Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 28,
                  child: ListView.builder(
                    scrollDirection: Axis.horizontal,
                    itemCount: _kMonths.length,
                    itemBuilder: (_, i) {
                      final m = _kMonths[i];
                      final selected = m == _selectedMonth;
                      return GestureDetector(
                        onTap: () {
                          setState(() => _selectedMonth = m);
                          final uname = widget.isHussienh
                              ? (_selectedEmployeeUsername ?? '')
                              : (_user?.username ?? '');
                          if (uname.isNotEmpty) _loadPlanForEmployee(uname);
                        },
                        child: Container(
                          margin: const EdgeInsets.only(right: 5),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: selected
                                ? _kOrange
                                : Colors.white.withAlpha(25),
                            borderRadius: BorderRadius.circular(14.0),
                            border: Border.all(
                              color: selected ? _kOrange : Colors.white30,
                            ),
                          ),
                          child: Text(
                            m,
                            style: GoogleFonts.inter(
                              color: selected ? Colors.white : Colors.white60,
                              fontSize: 8.sp,
                              fontWeight: selected
                                  ? FontWeight.bold
                                  : FontWeight.normal,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
              _exportButton(
                icon: Icons.image_rounded,
                label: 'PNG',
                isLoading: _isCapturing,
                onTap: _captureAndShare,
                color: const Color(0xFF1565C0),
              ),
              const SizedBox(width: 4),
              _exportButton(
                icon: Icons.picture_as_pdf_rounded,
                label: 'PDF',
                isLoading: _exportingType == 'pdf',
                onTap: _exportPdf,
                color: const Color(0xFFE53935),
              ),
              const SizedBox(width: 4),
              _exportButton(
                icon: Icons.table_chart_rounded,
                label: 'XLS',
                isLoading: _exportingType == 'xlsx',
                onTap: _exportExcel,
                color: const Color(0xFF2E7D32),
              ),
            ],
          ),
        ),
        Expanded(
          child: _isLoading
              ? const Center(child: CircularProgressIndicator())
              : hasError
              ? Center(
                  child: Padding(
                    padding: EdgeInsets.all(4.w),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          errorMsg == 'NO_DATA'
                              ? Icons.folder_off_rounded
                              : Icons.info_outline_rounded,
                          size: 36,
                          color: errorMsg == 'NO_DATA'
                              ? Colors.red[400]
                              : Colors.orange[400],
                        ),
                        SizedBox(height: 1.h),
                        Text(
                          errorMsg == 'NO_DATA'
                              ? 'PLAN NO DATA\n\nNo source documents are currently active for this branch.\nThe Branch Manager must upload both:\n• Financial & Non-Financial Plan\n• Cascading Point / Guidelines\n\nIndividual plans will be generated automatically after both documents are saved.'
                              : errorMsg.contains('Configuration')
                              ? 'No KPI indicators found for this position in the uploaded documents.\n\nThe Branch Manager must upload:\n• Financial & Non-Financial Plan\n• Cascading Point / Guidelines\n\nEnsure the uploaded Cascading Point document contains indicators for position: ${position.isNotEmpty ? position : 'this role'}.'
                              : errorMsg.contains('Cannot Cascade')
                              ? errorMsg
                              : 'Unable to load plan: $errorMsg',
                          textAlign: TextAlign.center,
                          style: GoogleFonts.inter(
                            color: errorMsg == 'NO_DATA'
                                ? Colors.red[700]
                                : Colors.grey[700],
                            fontSize: 10.sp,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : CustomScrollView(
                  slivers: [
                    // ── DASHBOARD HEADER ─────────────────────────────────────
                    SliverToBoxAdapter(
                      child: Container(
                        color: _kNavy,
                        padding: EdgeInsets.symmetric(
                          horizontal: 4.w,
                          vertical: 1.5.h,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'AWASH BANK INDIVIDUAL PLAN DASHBOARD',
                              style: GoogleFonts.inter(
                                color: Colors.white,
                                fontSize: 12.sp,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 0.5,
                              ),
                            ),
                            SizedBox(height: 0.8.h),
                            _metaRow(
                              'Employee Name:',
                              empData['full_name'] as String? ?? '—',
                            ),
                            _metaRow(
                              'Role/Position:',
                              position.isNotEmpty
                                  ? position
                                  : (empData['role'] as String? ?? '—'),
                            ),
                            _metaRow(
                              'Branch:',
                              empData['branch'] as String? ?? '—',
                            ),
                            _metaRow('Period:', _selectedPeriod),
                          ],
                        ),
                      ),
                    ),
                    // ── AGP TOGGLE ───────────────────────────────────────────
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: 3.w,
                          vertical: 0.8.h,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            GestureDetector(
                              onTap: () =>
                                  setState(() => _showAgpView = !_showAgpView),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 200),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: _showAgpView
                                      ? const Color(0xFF1B5E20)
                                      : const Color(0xFF1B5E20).withAlpha(30),
                                  borderRadius: BorderRadius.circular(20.0),
                                  border: Border.all(
                                    color: const Color(0xFF1B5E20),
                                    width: 1.5,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.auto_graph_rounded,
                                      size: 14,
                                      color: _showAgpView
                                          ? Colors.white
                                          : const Color(0xFF1B5E20),
                                    ),
                                    const SizedBox(width: 5),
                                    Text(
                                      _showAgpView ? 'AGP View ON' : 'AGP View',
                                      style: GoogleFonts.inter(
                                        fontSize: 9.sp,
                                        fontWeight: FontWeight.bold,
                                        color: _showAgpView
                                            ? Colors.white
                                            : const Color(0xFF1B5E20),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            if (_showAgpView) ...[
                              const SizedBox(height: 8),
                              Builder(
                                builder: (context) {
                                  final agpRows =
                                      List<Map<String, dynamic>>.from(
                                        _planResult['rows'] as List? ?? [],
                                      );
                                  Map<String, dynamic>? tdRow;
                                  try {
                                    tdRow = agpRows.firstWhere(
                                      (r) =>
                                          (r['indicator_name'] as String? ?? '')
                                              .toLowerCase()
                                              .trim() ==
                                          'total deposit',
                                    );
                                  } catch (_) {}
                                  final individualMonthly = tdRow != null
                                      ? (tdRow['individual_target'] as num?)
                                                ?.toDouble() ??
                                            0.0
                                      : 0.0;
                                  final agpAmount = _agpDeposit(
                                    individualMonthly,
                                  );
                                  return Container(
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      gradient: const LinearGradient(
                                        colors: [
                                          Color(0xFF1B5E20),
                                          Color(0xFF2E7D32),
                                        ],
                                        begin: Alignment.topLeft,
                                        end: Alignment.bottomRight,
                                      ),
                                      borderRadius: BorderRadius.circular(10.0),
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            const Icon(
                                              Icons.auto_graph_rounded,
                                              color: Colors.white,
                                              size: 16,
                                            ),
                                            const SizedBox(width: 6),
                                            Text(
                                              'AGP Plan — Individual',
                                              style: GoogleFonts.inter(
                                                color: Colors.white,
                                                fontSize: 10.sp,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                            const Spacer(),
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 8,
                                                    vertical: 3,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: Colors.white.withAlpha(
                                                  40,
                                                ),
                                                borderRadius:
                                                    BorderRadius.circular(10.0),
                                              ),
                                              child: Text(
                                                '+40%',
                                                style: GoogleFonts.inter(
                                                  color: const Color(
                                                    0xFFFFCC80,
                                                  ),
                                                  fontSize: 9.sp,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 8),
                                        Container(
                                          padding: const EdgeInsets.all(8),
                                          decoration: BoxDecoration(
                                            color: Colors.white.withAlpha(20),
                                            borderRadius: BorderRadius.circular(
                                              8.0,
                                            ),
                                          ),
                                          child: Row(
                                            children: [
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Text(
                                                      'Normal Deposit',
                                                      style: GoogleFonts.inter(
                                                        color: Colors.white70,
                                                        fontSize: 7.5.sp,
                                                      ),
                                                    ),
                                                    const SizedBox(height: 2),
                                                    Text(
                                                      _fmt(
                                                        individualMonthly,
                                                        isFinancial: true,
                                                      ),
                                                      style: GoogleFonts.inter(
                                                        color: Colors.white,
                                                        fontSize: 10.sp,
                                                        fontWeight:
                                                            FontWeight.bold,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              Padding(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 8,
                                                    ),
                                                child: Text(
                                                  '×${_agpMultiplier.toStringAsFixed(2)} =',
                                                  style: GoogleFonts.inter(
                                                    color: const Color(
                                                      0xFFFFCC80,
                                                    ),
                                                    fontSize: 11.sp,
                                                    fontWeight: FontWeight.bold,
                                                  ),
                                                ),
                                              ),
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.end,
                                                  children: [
                                                    Text(
                                                      'AGP Deposit',
                                                      textAlign:
                                                          TextAlign.right,
                                                      style: GoogleFonts.inter(
                                                        color: Colors.white70,
                                                        fontSize: 7.5.sp,
                                                      ),
                                                    ),
                                                    const SizedBox(height: 2),
                                                    Text(
                                                      _fmt(
                                                        agpAmount,
                                                        isFinancial: true,
                                                      ),
                                                      textAlign:
                                                          TextAlign.right,
                                                      style: GoogleFonts.inter(
                                                        color: const Color(
                                                          0xFFFFCC80,
                                                        ),
                                                        fontSize: 11.sp,
                                                        fontWeight:
                                                            FontWeight.bold,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          'AGP applies only to Total Deposit Amount. Other indicators unchanged.',
                                          style: GoogleFonts.inter(
                                            color: Colors.white60,
                                            fontSize: 7.5.sp,
                                            fontStyle: FontStyle.italic,
                                          ),
                                        ),
                                      ],
                                    ),
                                  );
                                },
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    // ── PLAN TABLE ───────────────────────────────────────────
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.symmetric(horizontal: 3.w),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (rows.isEmpty)
                              Container(
                                color: Colors.white,
                                padding: EdgeInsets.all(4.w),
                                child: Center(
                                  child: Text(
                                    'No indicators configured for this position.',
                                    style: GoogleFonts.inter(
                                      color: Colors.grey,
                                      fontSize: 10.sp,
                                    ),
                                  ),
                                ),
                              )
                            else ...[
                              // Table header
                              Container(
                                color: _kOrange,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 9,
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      flex: 5,
                                      child: Text(
                                        'Indicator',
                                        style: GoogleFonts.inter(
                                          fontSize: 9.sp,
                                          fontWeight: FontWeight.bold,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                    Expanded(
                                      flex: 4,
                                      child: Text(
                                        'Individual Target Amount',
                                        textAlign: TextAlign.right,
                                        style: GoogleFonts.inter(
                                          fontSize: 9.sp,
                                          fontWeight: FontWeight.bold,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                    Expanded(
                                      flex: 2,
                                      child: Text(
                                        'Cascade %',
                                        textAlign: TextAlign.right,
                                        style: GoogleFonts.inter(
                                          fontSize: 9.sp,
                                          fontWeight: FontWeight.bold,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              for (int i = 0; i < rows.length; i++)
                                _buildIndividualPlanRow(
                                  rows[i],
                                  i,
                                  isLast: i == rows.length - 1,
                                ),
                              // Footer
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 10,
                                ),
                                decoration: BoxDecoration(
                                  border: Border(
                                    top: BorderSide(
                                      color: _kNavy.withAlpha(80),
                                    ),
                                  ),
                                ),
                                child: Text(
                                  'CONFIDENTIAL INTERNAL DOCUMENT',
                                  textAlign: TextAlign.center,
                                  style: GoogleFonts.inter(
                                    fontSize: 8.sp,
                                    color: _kNavy,
                                    fontWeight: FontWeight.w600,
                                    letterSpacing: 1.0,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    SliverToBoxAdapter(child: SizedBox(height: 3.h)),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _exportButton({
    required IconData icon,
    required String label,
    required bool isLoading,
    required VoidCallback onTap,
    required Color color,
  }) {
    return GestureDetector(
      onTap: isLoading ? null : onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        decoration: BoxDecoration(
          color: color.withAlpha(200),
          borderRadius: BorderRadius.circular(6.0),
        ),
        child: isLoading
            ? const SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, color: Colors.white, size: 13),
                  const SizedBox(width: 3),
                  Text(
                    label,
                    style: GoogleFonts.inter(
                      color: Colors.white,
                      fontSize: 8.sp,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _buildIndividualPlanRow(
    Map<String, dynamic> row,
    int index, {
    bool isLast = false,
  }) {
    final isPercentage = row['is_percentage'] == true;
    final isFinancial = !isPercentage && _isFinancialRow(row);
    // Apply Card display name mapping: ATM Card Issuance → Card Recruitment, Active ATM Card → Card Activation
    final rawName = row['indicator_name'] as String? ?? '';
    final name = _mapIndividualPlanDisplayName(rawName);
    final alreadyDiv = row['account_div100_applied'] == true;
    final indTarget = (row['individual_target'] as num?)?.toDouble() ?? 0.0;
    final cascadePct = (row['cascade_percentage'] as num?)?.toDouble() ?? 0.0;

    return Container(
      decoration: BoxDecoration(
        color: index % 2 == 0 ? _kRowWhite : _kRowBlue,
        border: Border(
          bottom: BorderSide(color: _kNavy.withAlpha(30), width: 0.5),
        ),
        borderRadius: isLast
            ? const BorderRadius.only(
                bottomLeft: Radius.circular(8),
                bottomRight: Radius.circular(8),
              )
            : null,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      child: Row(
        children: [
          Expanded(
            flex: 5,
            child: Text(
              name,
              overflow: TextOverflow.ellipsis,
              maxLines: 2,
              style: GoogleFonts.inter(
                fontSize: 9.sp,
                color: const Color(0xFF1F2937),
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          Expanded(
            flex: 4,
            child: Text(
              _fmt(
                indTarget,
                isPercentage: isPercentage,
                isFinancial: isFinancial,
                indicatorName: alreadyDiv ? '' : name,
                accountDivApplied: alreadyDiv,
              ),
              textAlign: TextAlign.right,
              style: GoogleFonts.inter(
                fontSize: 9.sp,
                color: _kNavy,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              _fmtCascade(cascadePct),
              textAlign: TextAlign.right,
              style: GoogleFonts.inter(fontSize: 8.sp, color: _kOrange),
            ),
          ),
        ],
      ),
    );
  }

  /// Map raw indicator names to user-facing display names for individual plan rows.
  /// Mirrors the _subRowDisplayName() logic used in the Plan Dashboard.
  String _mapIndividualPlanDisplayName(String rawName) {
    final n = rawName.toLowerCase().trim();
    if (n.contains('atm card issuance') ||
        n == 'card requirement' ||
        n == 'card issuance') {
      return 'Card Recruitment';
    }
    if (n.contains('active atm card') ||
        n == 'card activation' ||
        n == 'atm card activation') {
      return 'Card Activation';
    }
    return rawName;
  }
}

// ─── UPLOAD PLANS TAB ─────────────────────────────────────────────────────────
// Upload → Review → Save flow:
//   1. Select file → stage to Supabase Storage (pending_review)
//   2. Parse document data (Excel/CSV client-side; manual entry for PDF/PNG/JPG)
//   3. Show Review with file name, date/time, status, Preview
//   4. Require Save confirmation before applying as active source
//   5. On Save: promote to plan_source_uploads, apply parsed data to DB,
//      auto-calculate all Individual Plans

class _UploadPlansTab extends StatefulWidget {
  final VoidCallback? onSaved;
  const _UploadPlansTab({this.onSaved});
  @override
  State<_UploadPlansTab> createState() => _UploadPlansTabState();
}

class _UploadPlansTabState extends State<_UploadPlansTab> {
  // Two upload categories only:
  // 1. Financial & Non-Financial Plan  → uploadType: 'financial_nonfinancial_plan'
  // 2. Cascading Point / Guidelines    → uploadType: 'position_cascading_point'
  bool _isUploadingFinancialPlan = false;
  bool _isUploadingCascadingPoint = false;
  // Staged records pending Save confirmation
  Map<String, dynamic>? _stagedFinancialPlan;
  Map<String, dynamic>? _stagedCascadingPoint;
  String? _financialPlanError;
  String? _cascadingPointError;
  bool _isSavingFinancialPlan = false;
  bool _isSavingCascadingPoint = false;
  bool _isAutoCalculating = false;

  // Parsed data from uploaded documents (Excel/CSV or OCR from images)
  List<Map<String, dynamic>>? _parsedFinancialPlanRows;
  List<Map<String, dynamic>>? _parsedCascadeRows;

  // OCR processing status messages
  String? _financialPlanOcrStatus;
  String? _cascadingPointOcrStatus;

  // Document source info
  Map<String, dynamic> _docSourceInfo = {};
  bool _isLoadingSourceInfo = true;

  // Document plan status and CSO count
  String _planStatus = 'NO_DATA'; // PLAN_ACTIVE | PLAN_INCOMPLETE | NO_DATA
  int _activeCsoCount = 0;

  /// Current user's branch — all uploads/saves are scoped to this branch.
  String get _currentBranch =>
      SupabaseService.instance.currentUser?.branch ?? 'Arsi Negele Branch';

  @override
  void initState() {
    super.initState();
    _loadDocumentSourceInfo();
  }

  Future<void> _loadDocumentSourceInfo() async {
    setState(() => _isLoadingSourceInfo = true);
    try {
      final results = await Future.wait([
        SupabaseService.instance.getDocumentSourceInfo(
          branchName: _currentBranch,
          planPeriod: '2026/2027',
        ),
        SupabaseService.instance.getDocumentPlanStatus(
          branchName: _currentBranch,
          planPeriod: '2026/2027',
        ),
        SupabaseService.instance.getActiveCsoCount(_currentBranch),
      ]);
      if (mounted) {
        setState(() {
          _docSourceInfo = results[0] as Map<String, dynamic>;
          _planStatus = results[1] as String;
          _activeCsoCount = results[2] as int;
          _isLoadingSourceInfo = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoadingSourceInfo = false);
    }
  }

  /// Parse Excel/CSV bytes into plan rows (Financial & Non-Financial Plan).
  /// Returns null if the file is not parseable (PDF/PNG/JPG).
  List<Map<String, dynamic>>? _parsePlanBytes(
    Uint8List bytes,
    String fileName,
  ) {
    final ext = fileName.split('.').last.toLowerCase();
    if (ext != 'xlsx' && ext != 'csv') return null;
    try {
      if (ext == 'csv') return _parseCsvPlan(bytes);
      return _parseXlsxPlan(bytes);
    } catch (e) {
      debugPrint('_parsePlanBytes error: $e');
      return null;
    }
  }

  List<Map<String, dynamic>>? _parseCsvPlan(Uint8List bytes) {
    final content = String.fromCharCodes(bytes);
    final lines = content
        .split('\n')
        .where((l) => l.trim().isNotEmpty)
        .toList();
    if (lines.length < 2) return null;
    final months = [
      'july',
      'august',
      'september',
      'october',
      'november',
      'december',
      'january',
      'february',
      'march',
      'april',
      'may',
      'june',
    ];
    final rows = <Map<String, dynamic>>[];
    for (int i = 1; i < lines.length; i++) {
      final parts = lines[i]
          .split(',')
          .map((p) => p.trim().replaceAll('"', ''))
          .toList();
      if (parts.isEmpty || parts[0].isEmpty) continue;
      final indicatorName = parts[0];
      final category = parts.length > 1 ? parts[1] : 'General';
      final bbf = parts.length > 2
          ? (double.tryParse(parts[2].replaceAll(',', '')) ?? 0.0)
          : 0.0;
      final row = <String, dynamic>{
        'indicator_name': indicatorName,
        'indicator_category': category,
        'indicator_order': i,
        'is_percentage':
            indicatorName.toLowerCase().contains('%') ||
            indicatorName.toLowerCase().contains('rate'),
        'bbf_value': bbf,
        'cascade_indicator_key': _inferCascadeKey(indicatorName),
      };
      for (int m = 0; m < months.length; m++) {
        final colIdx = m + 3;
        row['${months[m]}_value'] = parts.length > colIdx
            ? (double.tryParse(parts[colIdx].replaceAll(',', '')) ?? 0.0)
            : 0.0;
      }
      rows.add(row);
    }
    return rows.isEmpty ? null : rows;
  }

  List<Map<String, dynamic>>? _parseXlsxPlan(Uint8List bytes) {
    try {
      final content = String.fromCharCodes(
        bytes.where((b) => b >= 32 && b < 127).toList(),
      );
      final rows = <Map<String, dynamic>>[];
      final lines = content
          .split(RegExp(r'[\n\r]+'))
          .where((l) => l.trim().length > 3)
          .toList();
      int order = 1;
      for (final line in lines) {
        if (line.startsWith('<') || line.startsWith('?') || line.length < 3) {
          continue;
        }
        if (RegExp(r'[a-zA-Z]{3,}').hasMatch(line) && !line.contains('<?xml')) {
          final cleaned = line.replaceAll(RegExp(r'[<>"/\\]'), ' ').trim();
          if (cleaned.length > 3 && cleaned.length < 100) {
            rows.add({
              'indicator_name': cleaned.substring(
                0,
                cleaned.length > 60 ? 60 : cleaned.length,
              ),
              'indicator_category': 'General',
              'indicator_order': order++,
              'is_percentage': false,
              'bbf_value': 0.0,
              'cascade_indicator_key': _inferCascadeKey(cleaned),
              'july_value': 0.0,
              'august_value': 0.0,
              'september_value': 0.0,
              'october_value': 0.0,
              'november_value': 0.0,
              'december_value': 0.0,
              'january_value': 0.0,
              'february_value': 0.0,
              'march_value': 0.0,
              'april_value': 0.0,
              'may_value': 0.0,
              'june_value': 0.0,
            });
            if (rows.length >= 30) break;
          }
        }
      }
      return rows.isEmpty ? null : rows;
    } catch (_) {
      return null;
    }
  }

  /// Parse Excel/CSV bytes into Cascade rows.
  List<Map<String, dynamic>>? _parseCascadeBytes(
    Uint8List bytes,
    String fileName,
  ) {
    final ext = fileName.split('.').last.toLowerCase();
    if (ext != 'xlsx' && ext != 'csv') return null;
    try {
      if (ext == 'csv') return _parseCsvCascade(bytes);
      return null; // xlsx cascade: store doc, parse on server side
    } catch (e) {
      debugPrint('_parseCascadeBytes error: $e');
      return null;
    }
  }

  List<Map<String, dynamic>>? _parseCsvCascade(Uint8List bytes) {
    final content = String.fromCharCodes(bytes);
    final lines = content
        .split('\n')
        .where((l) => l.trim().isNotEmpty)
        .toList();
    if (lines.length < 2) return null;
    final rows = <Map<String, dynamic>>[];
    for (int i = 1; i < lines.length; i++) {
      final parts = lines[i]
          .split(',')
          .map((p) => p.trim().replaceAll('"', ''))
          .toList();
      if (parts.length < 3) continue;
      final indicatorKey = parts[0];
      final indicatorName = parts.length > 1 ? parts[1] : parts[0];
      final positionTitle = parts.length > 2 ? parts[2] : '';
      final cascadePct = parts.length > 3
          ? (double.tryParse(
                  parts[3].replaceAll('%', '').replaceAll(',', ''),
                ) ??
                0.0)
          : 0.0;
      final unit = parts.length > 4 ? parts[4] : '';
      if (indicatorKey.isEmpty || positionTitle.isEmpty) continue;
      rows.add({
        'indicator_key': indicatorKey,
        'indicator_name': indicatorName,
        'indicator_display_name': indicatorName,
        'position_title': _normalizePositionTitle(positionTitle),
        'cascade_percentage': cascadePct,
        'unit': unit,
      });
    }
    return rows.isEmpty ? null : rows;
  }

  String _normalizePositionTitle(String raw) {
    final p = raw.toLowerCase().trim();
    if (p.contains('branch manager') || p == 'bm') return 'Branch Manager';
    if ((p.contains('business') && p.contains('customer')) || p == 'bcsm') {
      return 'Business & Customer Service Manager';
    }
    if (p.contains('operations manager') || p == 'om') {
      return 'Operations Manager';
    }
    if (p.contains('relationship officer') || p == 'ro') {
      return 'Relationship Officer';
    }
    if (p.contains('customer service officer') || p == 'cso') {
      return 'Customer Service Officer';
    }
    return raw;
  }

  String? _inferCascadeKey(String indicatorName) {
    final n = indicatorName.toLowerCase();
    if (n.contains('total deposit') || n.contains('deposit')) {
      return 'total_deposit';
    }
    if (n.contains('loan') || n.contains('financing')) {
      return 'loan_disbursement';
    }
    if (n.contains('customer base') || n.contains('customer')) {
      return 'customer_base';
    }
    if (n.contains('deposit account')) return 'deposit_account';
    if (n.contains('account')) return 'account_opening';
    if (n.contains('saving')) return 'saving_mobilization';
    if (n.contains('wadiah') || n.contains('amana')) return 'wadiah_amana';
    return null;
  }

  Future<void> _stageDocument(String uploadType) async {
    final isFinancialPlan = uploadType == 'financial_nonfinancial_plan';
    setState(() {
      if (isFinancialPlan) {
        _isUploadingFinancialPlan = true;
        _financialPlanError = null;
        _parsedFinancialPlanRows = null;
        _financialPlanOcrStatus = null;
      } else {
        _isUploadingCascadingPoint = true;
        _cascadingPointError = null;
        _parsedCascadeRows = null;
        _cascadingPointOcrStatus = null;
      }
    });
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf', 'png', 'jpg', 'jpeg', 'xlsx', 'csv'],
        withData: true,
      );
      if (result == null || result.files.isEmpty) {
        setState(() {
          if (isFinancialPlan) {
            _isUploadingFinancialPlan = false;
          } else {
            _isUploadingCascadingPoint = false;
          }
        });
        return;
      }
      final file = result.files.first;
      final bytes = file.bytes;
      if (bytes == null) {
        setState(() {
          if (isFinancialPlan) {
            _isUploadingFinancialPlan = false;
            _financialPlanError = 'Could not read file bytes.';
          } else {
            _isUploadingCascadingPoint = false;
            _cascadingPointError = 'Could not read file bytes.';
          }
        });
        return;
      }
      final ext = file.extension?.toLowerCase() ?? 'bin';
      final mimeMap = {
        'pdf': 'application/pdf',
        'png': 'image/png',
        'jpg': 'image/jpeg',
        'jpeg': 'image/jpeg',
        'xlsx':
            'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
        'csv': 'text/csv',
      };
      final mime = mimeMap[ext] ?? 'application/octet-stream';

      // Parse document data:
      // - Excel/CSV: parse client-side
      // - Image (PNG/JPG) or PDF: use OCR via OpenAI Vision API
      List<Map<String, dynamic>>? parsed;
      final isImage = ext == 'png' || ext == 'jpg' || ext == 'jpeg';
      final isPdf = ext == 'pdf';

      if (isFinancialPlan) {
        if (ext == 'xlsx' || ext == 'csv') {
          parsed = _parsePlanBytes(bytes, file.name);
        } else if (isImage || isPdf) {
          // Use OCR for image/PDF files
          final ocrMime = isPdf ? 'application/pdf' : mime;
          if (mounted) {
            setState(
              () => _financialPlanOcrStatus = 'Reading document with AI...',
            );
          }
          parsed = await SupabaseService.instance.extractPlanDataFromImageOcr(
            bytes,
            ocrMime,
            onStatus: (status) {
              if (mounted) setState(() => _financialPlanOcrStatus = status);
            },
          );
          if (mounted) {
            setState(
              () => _financialPlanOcrStatus = parsed != null
                  ? 'Extracted ${parsed.length} indicators from document ✓'
                  : 'Could not extract data from image — document will be saved as reference',
            );
          }
        }
      } else {
        if (ext == 'csv') {
          parsed = _parseCascadeBytes(bytes, file.name);
        } else if (isImage || isPdf) {
          // Use OCR for image/PDF files
          final ocrMime = isPdf ? 'application/pdf' : mime;
          if (mounted) {
            setState(
              () => _cascadingPointOcrStatus =
                  'Reading cascading guidelines with AI...',
            );
          }
          parsed = await SupabaseService.instance
              .extractCascadeDataFromImageOcr(
                bytes,
                ocrMime,
                onStatus: (status) {
                  if (mounted) {
                    setState(() => _cascadingPointOcrStatus = status);
                  }
                },
              );
          if (mounted) {
            setState(
              () => _cascadingPointOcrStatus = parsed != null
                  ? 'Extracted ${parsed.length} cascading rules from document ✓'
                  : 'Could not extract data from image — document will be saved as reference',
            );
          }
        }
      }

      final stageResult = await SupabaseService.instance.stagePlanDocument(
        fileBytes: bytes,
        fileName: file.name,
        mimeType: mime,
        uploadType: uploadType,
        planPeriod: '2026/2027',
        branchName: _currentBranch,
      );
      if (mounted) {
        setState(() {
          if (isFinancialPlan) {
            _isUploadingFinancialPlan = false;
            if (stageResult['success'] == true) {
              _stagedFinancialPlan = {
                ...stageResult['record'] as Map<String, dynamic>,
                'file_size_bytes': bytes.length,
              };
              _parsedFinancialPlanRows = parsed;
            } else {
              _financialPlanError =
                  stageResult['error']?.toString() ?? 'Upload failed';
            }
          } else {
            _isUploadingCascadingPoint = false;
            if (stageResult['success'] == true) {
              _stagedCascadingPoint = {
                ...stageResult['record'] as Map<String, dynamic>,
                'file_size_bytes': bytes.length,
              };
              _parsedCascadeRows = parsed;
            } else {
              _cascadingPointError =
                  stageResult['error']?.toString() ?? 'Upload failed';
            }
          }
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          if (isFinancialPlan) {
            _isUploadingFinancialPlan = false;
            _financialPlanError = e.toString();
          } else {
            _isUploadingCascadingPoint = false;
            _cascadingPointError = e.toString();
          }
        });
      }
    }
  }

  Future<void> _confirmSave(String uploadType) async {
    final isFinancialPlan = uploadType == 'financial_nonfinancial_plan';
    final staged = isFinancialPlan
        ? _stagedFinancialPlan
        : _stagedCascadingPoint;
    if (staged == null) return;

    // Use auto-parsed data only — no manual entry
    final List<Map<String, dynamic>>? dataToSave = isFinancialPlan
        ? _parsedFinancialPlanRows
        : _parsedCascadeRows;

    // Show confirmation dialog
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            const Icon(Icons.save_rounded, color: Color(0xFF1565C0)),
            const SizedBox(width: 8),
            Text(
              'Confirm Save',
              style: GoogleFonts.inter(fontWeight: FontWeight.bold),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Save this document as the active source?',
              style: GoogleFonts.inter(fontSize: 10.sp),
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFF0F4FF),
                borderRadius: BorderRadius.circular(8.0),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    staged['file_name'] as String? ?? '',
                    style: GoogleFonts.inter(
                      fontWeight: FontWeight.bold,
                      fontSize: 9.sp,
                    ),
                  ),
                  Text(
                    isFinancialPlan
                        ? 'Financial & Non-Financial Plan'
                        : 'Cascading Point / Guidelines',
                    style: GoogleFonts.inter(
                      color: Colors.grey[600],
                      fontSize: 9.sp,
                    ),
                  ),
                  if (dataToSave != null)
                    Text(
                      '${dataToSave.length} indicators parsed from document — will be applied as authoritative source.',
                      style: GoogleFonts.inter(
                        color: Colors.green[700],
                        fontSize: 9.sp,
                      ),
                    )
                  else
                    Text(
                      'Document saved as reference. Existing plan data will be used for calculations.',
                      style: GoogleFonts.inter(
                        color: Colors.orange[700],
                        fontSize: 9.sp,
                      ),
                    ),
                  // CSO info for cascading point
                  if (!isFinancialPlan && _activeCsoCount > 0) ...[
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.blue[50],
                        borderRadius: BorderRadius.circular(6.0),
                        border: Border.all(color: Colors.blue.withAlpha(100)),
                      ),
                      child: Text(
                        'Active CSOs in $_currentBranch: $_activeCsoCount\n'
                        'CSO cascade % will be divided by $_activeCsoCount automatically.',
                        style: GoogleFonts.inter(
                          fontSize: 8.sp,
                          color: Colors.blue[800],
                        ),
                      ),
                    ),
                  ],
                  if (!isFinancialPlan && _activeCsoCount == 0) ...[
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.orange[50],
                        borderRadius: BorderRadius.circular(6.0),
                        border: Border.all(color: Colors.orange.withAlpha(100)),
                      ),
                      child: Text(
                        'Warning: No active Customer Service Officers found in $_currentBranch.\n'
                        'CSO cascade % cannot be divided. Add CSOs to the employee database first.',
                        style: GoogleFonts.inter(
                          fontSize: 8.sp,
                          color: Colors.orange[800],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'After saving, all Individual Plans will be automatically recalculated for all employees in this branch.',
              style: GoogleFonts.inter(fontSize: 9.sp, color: Colors.grey[700]),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Cancel', style: GoogleFonts.inter()),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF1565C0),
            ),
            child: Text(
              'Save & Apply',
              style: GoogleFonts.inter(color: Colors.white),
            ),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    setState(() {
      if (isFinancialPlan) {
        _isSavingFinancialPlan = true;
      } else {
        _isSavingCascadingPoint = true;
      }
    });

    try {
      final saveResult = await SupabaseService.instance
          .confirmSaveStagedDocument(
            stagingId: staged['id'] as String,
            branchName: _currentBranch,
            planPeriod: '2026/2027',
            uploadType: uploadType,
            filePath: staged['file_path'] as String,
            fileSize: staged['file_size_bytes'] as int? ?? 0,
            mimeType:
                staged['mime_type'] as String? ?? 'application/octet-stream',
            parsedBranchPlanRows: isFinancialPlan ? dataToSave : null,
            parsedCascadeRows: !isFinancialPlan ? dataToSave : null,
          );

      if (saveResult['success'] == true) {
        // Auto-calculate all Individual Plans for this branch only
        setState(() => _isAutoCalculating = true);
        await SupabaseService.instance.calculateAllIndividualPlans(
          branchName: _currentBranch,
          planPeriod: '2026/2027',
          month: 'July',
        );
        if (mounted) {
          setState(() {
            _isAutoCalculating = false;
            if (isFinancialPlan) {
              _isSavingFinancialPlan = false;
              _stagedFinancialPlan = null;
              _parsedFinancialPlanRows = null;
            } else {
              _isSavingCascadingPoint = false;
              _stagedCascadingPoint = null;
              _parsedCascadeRows = null;
            }
          });
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                '${isFinancialPlan ? 'Financial & Non-Financial Plan' : 'Cascading Point / Guidelines'} saved and activated. Individual Plans recalculated.',
              ),
              backgroundColor: Colors.green,
              duration: const Duration(seconds: 4),
            ),
          );
          await _loadDocumentSourceInfo();
          widget.onSaved?.call();
        }
      } else {
        throw Exception(saveResult['error'] ?? 'Save failed');
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          if (isFinancialPlan) {
            _isSavingFinancialPlan = false;
          } else {
            _isSavingCascadingPoint = false;
          }
          _isAutoCalculating = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Save failed: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _discardStaged(String uploadType) async {
    final isFinancialPlan = uploadType == 'financial_nonfinancial_plan';
    final staged = isFinancialPlan
        ? _stagedFinancialPlan
        : _stagedCascadingPoint;
    if (staged == null) return;
    await SupabaseService.instance.discardStagedDocument(
      staged['id'] as String,
      staged['file_path'] as String,
    );
    if (mounted) {
      setState(() {
        if (isFinancialPlan) {
          _stagedFinancialPlan = null;
          _parsedFinancialPlanRows = null;
        } else {
          _stagedCascadingPoint = null;
          _parsedCascadeRows = null;
        }
      });
    }
  }

  Widget _buildDocumentSourceBadge(String uploadType) {
    final isFinancialPlan = uploadType == 'financial_nonfinancial_plan';
    // Check for active source document of this type
    final docs = (_docSourceInfo['active_uploads'] as List<dynamic>? ?? [])
        .cast<Map<String, dynamic>>();
    Map<String, dynamic>? doc;
    try {
      doc = docs.firstWhere(
        (d) =>
            d['upload_type'] == uploadType ||
            (isFinancialPlan &&
                (d['upload_type'] == 'annual_branch_plan' ||
                    d['upload_type'] == 'non_financial_plan')),
      );
    } catch (_) {
      doc = null;
    }
    // Fallback: use legacy keys
    if (doc == null) {
      final legacyDoc = isFinancialPlan
          ? (_docSourceInfo['branch_plan_doc'] ??
                _docSourceInfo['non_financial_plan_doc'])
          : _docSourceInfo['cascade_doc'];
      if (legacyDoc == null) return const SizedBox.shrink();
      doc = legacyDoc as Map<String, dynamic>;
    }

    final fileName = doc['file_name'] as String? ?? '';
    final uploadedAt = doc['uploaded_at'] as String? ?? '';
    final dateStr = uploadedAt.length >= 10
        ? uploadedAt.substring(0, 10)
        : uploadedAt;
    final hasParsed = isFinancialPlan
        ? (_docSourceInfo['has_parsed_branch_plan'] == true)
        : (_docSourceInfo['has_parsed_cascade'] == true);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.green[50],
        borderRadius: BorderRadius.circular(8.0),
        border: Border.all(color: Colors.green.withAlpha(100)),
      ),
      child: Row(
        children: [
          Icon(
            hasParsed ? Icons.verified_rounded : Icons.description_rounded,
            size: 16,
            color: Colors.green[700],
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Active Source: $fileName',
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(
                    fontSize: 9.sp,
                    fontWeight: FontWeight.bold,
                    color: Colors.green[800],
                  ),
                ),
                Text(
                  hasParsed
                      ? 'Document data parsed & applied  •  $dateStr'
                      : 'Saved $dateStr  •  Upload Excel/CSV to parse data automatically',
                  style: GoogleFonts.inter(
                    fontSize: 8.sp,
                    color: Colors.green[700],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildUploadCard({
    required String title,
    required String subtitle,
    required IconData icon,
    required Color color,
    required bool isUploading,
    required bool isSaving,
    required String uploadType,
    required Map<String, dynamic>? staged,
    String? errorMessage,
  }) {
    return Container(
      margin: EdgeInsets.only(bottom: 2.h),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12.0),
        border: Border.all(color: color.withAlpha(80)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(12),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: EdgeInsets.symmetric(horizontal: 4.w, vertical: 1.5.h),
            decoration: BoxDecoration(
              color: color.withAlpha(20),
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(12),
                topRight: Radius.circular(12),
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: color.withAlpha(30),
                    borderRadius: BorderRadius.circular(10.0),
                  ),
                  child: Icon(icon, color: color, size: 22),
                ),
                SizedBox(width: 3.w),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: GoogleFonts.inter(
                          fontSize: 11.sp,
                          fontWeight: FontWeight.bold,
                          color: const Color(0xFF1F2937),
                        ),
                      ),
                      Text(
                        subtitle,
                        style: GoogleFonts.inter(
                          fontSize: 9.sp,
                          color: Colors.grey[600],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 4.w, vertical: 1.5.h),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Active source badge
                if (!_isLoadingSourceInfo)
                  _buildDocumentSourceBadge(uploadType),

                // Staged review section
                if (staged != null) ...[
                  Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF0F4FF),
                      borderRadius: BorderRadius.circular(8.0),
                      border: Border.all(color: color.withAlpha(100)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.pending_actions_rounded,
                              size: 16,
                              color: color,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'Pending Review',
                              style: GoogleFonts.inter(
                                fontWeight: FontWeight.bold,
                                fontSize: 9.sp,
                                color: color,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          staged['file_name'] as String? ?? '',
                          style: GoogleFonts.inter(
                            fontSize: 9.sp,
                            fontWeight: FontWeight.w600,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          'Uploaded: ${(staged['uploaded_at'] as String? ?? '').length >= 16 ? (staged['uploaded_at'] as String).substring(0, 16).replaceAll('T', ' ') : staged['uploaded_at'] ?? ''}',
                          style: GoogleFonts.inter(
                            fontSize: 8.sp,
                            color: Colors.grey[600],
                          ),
                        ),
                        Text(
                          'Status: Pending Save Confirmation',
                          style: GoogleFonts.inter(
                            fontSize: 8.sp,
                            color: Colors.orange[700],
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 8),
                        // Parsed data preview (auto-parsed from Excel/CSV)
                        _buildParsedDataPreview(uploadType),
                        Row(
                          children: [
                            Expanded(
                              child: ElevatedButton.icon(
                                onPressed: isSaving || _isAutoCalculating
                                    ? null
                                    : () => _confirmSave(uploadType),
                                icon: isSaving || _isAutoCalculating
                                    ? const SizedBox(
                                        width: 14,
                                        height: 14,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: Colors.white,
                                        ),
                                      )
                                    : const Icon(
                                        Icons.check_circle_rounded,
                                        size: 16,
                                      ),
                                label: Text(
                                  _isAutoCalculating
                                      ? 'Calculating…'
                                      : isSaving
                                      ? 'Saving…'
                                      : 'Save & Apply',
                                  style: GoogleFonts.inter(fontSize: 9.sp),
                                ),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFF1565C0),
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 8,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            OutlinedButton(
                              onPressed: isSaving
                                  ? null
                                  : () => _discardStaged(uploadType),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: Colors.red,
                                side: BorderSide(color: Colors.red),
                                padding: const EdgeInsets.symmetric(
                                  vertical: 8,
                                  horizontal: 12,
                                ),
                              ),
                              child: Text(
                                'Discard',
                                style: GoogleFonts.inter(fontSize: 9.sp),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
                if (errorMessage != null)
                  Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.red[50],
                      borderRadius: BorderRadius.circular(8.0),
                      border: Border.all(color: Colors.red.withAlpha(120)),
                    ),
                    child: Text(
                      'Error: $errorMessage',
                      style: GoogleFonts.inter(
                        color: Colors.red[800],
                        fontSize: 9.sp,
                      ),
                    ),
                  ),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: isUploading
                        ? null
                        : () => _stageDocument(uploadType),
                    icon: isUploading
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.upload_rounded, size: 18),
                    label: Text(
                      isUploading
                          ? (() {
                              final ocrStatus =
                                  uploadType == 'financial_nonfinancial_plan'
                                  ? _financialPlanOcrStatus
                                  : _cascadingPointOcrStatus;
                              if (ocrStatus != null &&
                                  ocrStatus.isNotEmpty &&
                                  !ocrStatus.contains('✓')) {
                                return 'Reading document…';
                              }
                              return 'Uploading…';
                            })()
                          : staged != null
                          ? 'Replace Document'
                          : 'Select & Upload',
                      style: GoogleFonts.inter(fontWeight: FontWeight.w600),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: color,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8.0),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildParsedDataPreview(String uploadType) {
    final isFinancialPlan = uploadType == 'financial_nonfinancial_plan';
    final parsed = isFinancialPlan
        ? _parsedFinancialPlanRows
        : _parsedCascadeRows;
    final ocrStatus = isFinancialPlan
        ? _financialPlanOcrStatus
        : _cascadingPointOcrStatus;
    final isProcessing = isFinancialPlan
        ? _isUploadingFinancialPlan
        : _isUploadingCascadingPoint;

    // Show OCR status while processing
    if (ocrStatus != null && (parsed == null || parsed.isEmpty)) {
      final isSuccess = ocrStatus.contains('✓');
      return Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: isSuccess ? Colors.green[50] : Colors.blue[50],
          borderRadius: BorderRadius.circular(6.0),
          border: Border.all(
            color: isSuccess
                ? Colors.green.withAlpha(100)
                : Colors.blue.withAlpha(100),
          ),
        ),
        child: Row(
          children: [
            if (!isSuccess && isProcessing)
              SizedBox(
                width: 12,
                height: 12,
                child: CircularProgressIndicator(
                  strokeWidth: 1.5,
                  color: Colors.blue[700],
                ),
              )
            else
              Icon(
                isSuccess
                    ? Icons.check_circle_outline_rounded
                    : Icons.info_outline_rounded,
                size: 14,
                color: isSuccess ? Colors.green[700] : Colors.blue[700],
              ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                ocrStatus,
                style: GoogleFonts.inter(
                  fontSize: 8.5.sp,
                  color: isSuccess ? Colors.green[800] : Colors.blue[800],
                ),
              ),
            ),
          ],
        ),
      );
    }

    if (parsed == null || parsed.isEmpty) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: Colors.green[50],
        borderRadius: BorderRadius.circular(6.0),
        border: Border.all(color: Colors.green.withAlpha(100)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.check_circle_outline_rounded,
                size: 14,
                color: Colors.green[700],
              ),
              const SizedBox(width: 4),
              Text(
                '${parsed.length} indicators extracted from document',
                style: GoogleFonts.inter(
                  fontSize: 8.5.sp,
                  fontWeight: FontWeight.bold,
                  color: Colors.green[800],
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          for (int i = 0; i < parsed.length && i < 3; i++)
            Text(
              '• ${parsed[i]['indicator_name'] as String? ?? parsed[i]['position_title'] as String? ?? ''}',
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.inter(
                fontSize: 8.sp,
                color: Colors.green[700],
              ),
            ),
          if (parsed.length > 3)
            Text(
              '  …and ${parsed.length - 3} more',
              style: GoogleFonts.inter(
                fontSize: 8.sp,
                color: Colors.green[600],
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: EdgeInsets.all(4.w),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: EdgeInsets.symmetric(horizontal: 4.w, vertical: 2.h),
            decoration: BoxDecoration(
              color: _kNavy,
              borderRadius: BorderRadius.circular(12.0),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.upload_file_rounded,
                  color: Colors.white,
                  size: 28,
                ),
                SizedBox(width: 3.w),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Upload Plans',
                        style: GoogleFonts.inter(
                          color: Colors.white,
                          fontSize: 13.sp,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        '$_currentBranch  •  2026/2027',
                        style: GoogleFonts.inter(
                          color: const Color(0xFFBBDEFB),
                          fontSize: 9.sp,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          SizedBox(height: 1.h),
          // ── DOCUMENT PLAN STATUS BANNER ──────────────────────────────────
          if (!_isLoadingSourceInfo) _buildPlanStatusBanner(),
          SizedBox(height: 1.h),
          if (_isAutoCalculating)
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.blue[50],
                borderRadius: BorderRadius.circular(8.0),
                border: Border.all(color: Colors.blue.withAlpha(100)),
              ),
              child: Row(
                children: [
                  const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Auto-calculating Individual Plans for all employees…',
                      style: GoogleFonts.inter(
                        fontSize: 9.sp,
                        color: Colors.blue[800],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          _buildUploadCard(
            title: 'Financial & Non-Financial Plan',
            subtitle:
                'Upload the Financial & Non-Financial Plan (PNG/JPG/PDF auto-read via AI; Excel/CSV also supported)',
            icon: Icons.account_tree_rounded,
            color: _kNavy,
            isUploading: _isUploadingFinancialPlan,
            isSaving: _isSavingFinancialPlan,
            uploadType: 'financial_nonfinancial_plan',
            staged: _stagedFinancialPlan,
            errorMessage: _financialPlanError,
          ),
          _buildUploadCard(
            title: 'Cascading Point / Guidelines',
            subtitle:
                'Upload the Cascading Point / Guidelines (PNG/JPG/PDF auto-read via AI; CSV also supported)',
            icon: Icons.account_balance_wallet_rounded,
            color: _kOrange,
            isUploading: _isUploadingCascadingPoint,
            isSaving: _isSavingCascadingPoint,
            uploadType: 'position_cascading_point',
            staged: _stagedCascadingPoint,
            errorMessage: _cascadingPointError,
          ),
          // ── CSO COUNT INFO ───────────────────────────────────────────────
          _buildCsoCountInfo(),
          SizedBox(height: 1.h),
          Container(
            padding: EdgeInsets.all(3.w),
            decoration: BoxDecoration(
              color: const Color(0xFFF3F4F6),
              borderRadius: BorderRadius.circular(8.0),
              border: Border.all(color: const Color(0xFFE5E7EB)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.info_outline_rounded,
                      size: 16,
                      color: Color(0xFF6B7280),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Document-Driven Plan Notes',
                      style: GoogleFonts.inter(
                        fontSize: 9.sp,
                        fontWeight: FontWeight.bold,
                        color: const Color(0xFF374151),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  '• Upload Excel (.xlsx) or CSV for automatic data parsing.\n'
                  '• PDF/PNG/JPG files are stored securely as reference documents.\n'
                  '• After Save, uploaded document data becomes the authoritative source.\n'
                  '• Financial & Non-Financial Plan + Cascading Point / Guidelines → Individual Plans.\n'
                  '• CSO cascade % is automatically divided by the active CSO count in this branch.\n'
                  '• Replacing a document automatically re-reads and recalculates everything.\n'
                  '• Deleting either source document clears the dependent plan data (NO DATA).\n'
                  '• Branch Managers can only upload, replace, and delete their own branch documents.\n'
                  '• No manual plan amounts or cascading percentages are entered during upload.',
                  style: GoogleFonts.inter(
                    fontSize: 8.sp,
                    color: const Color(0xFF6B7280),
                    height: 1.6,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPlanStatusBanner() {
    Color bannerColor;
    IconData bannerIcon;
    String bannerText;
    Color textColor;

    switch (_planStatus) {
      case 'PLAN_ACTIVE':
        bannerColor = Colors.green[50]!;
        bannerIcon = Icons.check_circle_rounded;
        bannerText = 'PLAN ACTIVE — Both source documents uploaded and active.';
        textColor = Colors.green[800]!;
        break;
      case 'PLAN_INCOMPLETE':
        bannerColor = Colors.orange[50]!;
        bannerIcon = Icons.warning_amber_rounded;
        bannerText =
            'PLAN INCOMPLETE — One source document is missing. Upload both documents to activate the plan.';
        textColor = Colors.orange[800]!;
        break;
      default:
        bannerColor = Colors.red[50]!;
        bannerIcon = Icons.cancel_rounded;
        bannerText =
            'PLAN NO DATA — No source documents uploaded. Upload both documents to generate plans.';
        textColor = Colors.red[800]!;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: bannerColor,
        borderRadius: BorderRadius.circular(8.0),
        border: Border.all(color: textColor.withAlpha(80)),
      ),
      child: Row(
        children: [
          Icon(bannerIcon, size: 18, color: textColor),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              bannerText,
              style: GoogleFonts.inter(
                fontSize: 9.sp,
                color: textColor,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCsoCountInfo() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: _activeCsoCount > 0 ? Colors.blue[50] : Colors.orange[50],
        borderRadius: BorderRadius.circular(8.0),
        border: Border.all(
          color: (_activeCsoCount > 0 ? Colors.blue : Colors.orange).withAlpha(
            100,
          ),
        ),
      ),
      child: Row(
        children: [
          Icon(
            Icons.people_rounded,
            size: 18,
            color: _activeCsoCount > 0 ? Colors.blue[700] : Colors.orange[700],
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Active Customer Service Officers: $_activeCsoCount',
                  style: GoogleFonts.inter(
                    fontSize: 9.sp,
                    fontWeight: FontWeight.bold,
                    color: _activeCsoCount > 0
                        ? Colors.blue[800]
                        : Colors.orange[800],
                  ),
                ),
                Text(
                  _activeCsoCount > 0
                      ? 'CSO cascade % will be divided by $_activeCsoCount automatically (from Employee database).'
                      : 'No active CSOs found. CSO cascade % cannot be divided until CSOs are added.',
                  style: GoogleFonts.inter(
                    fontSize: 8.sp,
                    color: _activeCsoCount > 0
                        ? Colors.blue[700]
                        : Colors.orange[700],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─── REVIEW TAB ───────────────────────────────────────────────────────────────
// Shows active plan source documents with hussienh-only delete control.

class _ReviewTab extends StatefulWidget {
  final bool isHussienh;
  const _ReviewTab({required this.isHussienh});
  @override
  State<_ReviewTab> createState() => _ReviewTabState();
}

class _ReviewTabState extends State<_ReviewTab> {
  bool _isLoading = true;
  List<Map<String, dynamic>> _activeDocuments = [];
  List<Map<String, dynamic>> _stagingDocuments = [];
  List<Map<String, dynamic>> _indicatorMappings = [];
  final Set<String> _deletingIds = {};
  final Set<String> _reprocessingIds = {};
  bool _showMappings = false;
  bool _isDeletingAll = false;

  /// Current user's branch — Review shows only this branch's documents.
  String get _currentBranch =>
      SupabaseService.instance.currentUser?.branch ?? 'Arsi Negele Branch';

  /// Can delete: hussienh (super admin) or the branch manager of this branch.
  bool get _canDelete =>
      widget.isHussienh ||
      (SupabaseService.instance.currentUser?.isManager == true);

  @override
  void initState() {
    super.initState();
    _loadDocuments();
  }

  Future<void> _loadDocuments() async {
    setState(() => _isLoading = true);
    try {
      final activeUploads = await SupabaseService.instance
          .getActivePlanSourceUploads(
            branchName: _currentBranch,
            planPeriod: '2026/2027',
          );
      final staged = await SupabaseService.instance.getStagedDocuments(
        branchName: _currentBranch,
        planPeriod: '2026/2027',
      );
      final mappings = await SupabaseService.instance.getPlanIndicatorMappings(
        branchName: _currentBranch,
        planPeriod: '2026/2027',
      );
      if (mounted) {
        setState(() {
          _activeDocuments = activeUploads;
          _stagingDocuments = staged
              .where((d) => d['status'] == 'pending_review')
              .toList();
          _indicatorMappings = mappings;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _deleteDocument(Map<String, dynamic> doc) async {
    if (!_canDelete) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            const Icon(Icons.delete_forever_rounded, color: Colors.red),
            const SizedBox(width: 8),
            Text(
              'Delete Document',
              style: GoogleFonts.inter(fontWeight: FontWeight.bold),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Permanently delete this document?',
              style: GoogleFonts.inter(fontSize: 10.sp),
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.red[50],
                borderRadius: BorderRadius.circular(8.0),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    doc['file_name'] as String? ?? '',
                    style: GoogleFonts.inter(
                      fontWeight: FontWeight.bold,
                      fontSize: 9.sp,
                    ),
                  ),
                  Text(
                    _uploadTypeLabel(doc['upload_type'] as String? ?? ''),
                    style: GoogleFonts.inter(
                      color: Colors.grey[600],
                      fontSize: 9.sp,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'This will remove the document from Supabase Storage and deactivate it as a calculation source. This action cannot be undone.',
              style: GoogleFonts.inter(fontSize: 9.sp, color: Colors.red[700]),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Cancel', style: GoogleFonts.inter()),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: Text(
              'Delete',
              style: GoogleFonts.inter(color: Colors.white),
            ),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    final id = doc['id'] as String;
    setState(() => _deletingIds.add(id));
    try {
      final currentUser = SupabaseService.instance.currentUser;
      final ok = await SupabaseService.instance.deletePlanSourceDocument(
        uploadId: id,
        filePath: doc['file_path'] as String,
        deletedBy: currentUser?.username ?? 'manager',
        deleteReason:
            'Deleted by ${currentUser?.username ?? 'manager'} from Review tab',
        branchName: _currentBranch,
        planPeriod: '2026/2027',
        uploadType: doc['upload_type'] as String?,
      );
      if (ok && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Document deleted and removed from active sources.'),
            backgroundColor: Colors.green,
          ),
        );
        await _loadDocuments();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Delete failed: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _deletingIds.remove(id));
    }
  }

  Future<void> _deleteAllDocuments() async {
    if (!_canDelete) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            const Icon(Icons.delete_sweep_rounded, color: Colors.red),
            const SizedBox(width: 8),
            Text(
              'Delete ALL Documents',
              style: GoogleFonts.inter(fontWeight: FontWeight.bold),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Delete ALL plan documents (pending and active)?',
              style: GoogleFonts.inter(
                fontSize: 10.sp,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.red[50],
                borderRadius: BorderRadius.circular(8.0),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${_activeDocuments.length} active + ${_stagingDocuments.length} pending documents will be deleted.',
                    style: GoogleFonts.inter(
                      fontSize: 9.sp,
                      color: Colors.red[800],
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'All documents will be removed from Supabase Storage and deactivated as calculation sources.',
                    style: GoogleFonts.inter(
                      fontSize: 9.sp,
                      color: Colors.red[700],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'This action cannot be undone. Branch Plans and Individual Plans will fall back to manually entered data.',
              style: GoogleFonts.inter(fontSize: 9.sp, color: Colors.red[700]),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Cancel', style: GoogleFonts.inter()),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: Text(
              'Delete ALL',
              style: GoogleFonts.inter(color: Colors.white),
            ),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    setState(() => _isDeletingAll = true);
    try {
      final currentUser = SupabaseService.instance.currentUser;
      final result = await SupabaseService.instance.deleteAllPlanDocuments(
        branchName: _currentBranch,
        planPeriod: '2026/2027',
        deletedBy: currentUser?.username ?? 'manager',
      );
      if (mounted) {
        if (result['success'] == true) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'All plan documents deleted (${result['deleted_count']} files removed).',
              ),
              backgroundColor: Colors.green,
            ),
          );
          await _loadDocuments();
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Delete all failed: ${result['error']}'),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Delete all failed: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isDeletingAll = false);
    }
  }

  Future<void> _reprocessOcr(Map<String, dynamic> doc) async {
    final id = doc['id'] as String? ?? '';
    final filePath = doc['file_path'] as String? ?? '';
    final mimeType = doc['mime_type'] as String? ?? 'image/jpeg';
    final uploadType = doc['upload_type'] as String? ?? '';
    if (id.isEmpty || filePath.isEmpty) return;

    setState(() => _reprocessingIds.add(id));
    String statusMsg = 'Starting OCR re-processing...';

    try {
      final result = await SupabaseService.instance.reprocessDocumentOcr(
        uploadId: id,
        branchName: _currentBranch,
        planPeriod: '2026/2027',
        uploadType: uploadType,
        filePath: filePath,
        mimeType: mimeType,
        onStatus: (status) {
          statusMsg = status;
          if (mounted) setState(() {});
        },
      );
      if (mounted) {
        if (result['success'] == true) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'OCR re-processing complete: ${result['extracted_count']} items extracted. Individual Plans recalculated.',
              ),
              backgroundColor: Colors.green,
              duration: const Duration(seconds: 5),
            ),
          );
          await _loadDocuments();
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('OCR re-processing failed: ${result['error']}'),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('OCR re-processing error: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _reprocessingIds.remove(id));
    }
  }

  String _uploadTypeLabel(String type) {
    switch (type) {
      case 'annual_branch_plan':
        return 'Financial & Non-Financial Plan';
      case 'non_financial_plan':
        return 'Financial & Non-Financial Plan';
      case 'financial_nonfinancial_plan':
        return 'Financial & Non-Financial Plan';
      case 'position_cascading_point':
        return 'Cascading Point / Guidelines';
      default:
        return type;
    }
  }

  Color _uploadTypeColor(String type) {
    return (type == 'position_cascading_point')
        ? const Color(0xFFE65100)
        : const Color(0xFF1565C0);
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) return const Center(child: CircularProgressIndicator());

    return RefreshIndicator(
      onRefresh: _loadDocuments,
      child: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Container(
              margin: EdgeInsets.all(3.w),
              padding: EdgeInsets.symmetric(horizontal: 4.w, vertical: 1.5.h),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF1A237E), Color(0xFF283593)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(10.0),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.rate_review_rounded,
                    color: Colors.white,
                    size: 24,
                  ),
                  SizedBox(width: 3.w),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Document Review',
                          style: GoogleFonts.inter(
                            color: Colors.white,
                            fontSize: 12.sp,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          '$_currentBranch  •  2026/2027',
                          style: GoogleFonts.inter(
                            color: const Color(0xFFBBDEFB),
                            fontSize: 9.sp,
                          ),
                        ),
                      ],
                    ),
                  ),
                  // Delete All button — branch manager or hussienh only
                  if (_canDelete &&
                      (_activeDocuments.isNotEmpty ||
                          _stagingDocuments.isNotEmpty))
                    _isDeletingAll
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : TextButton.icon(
                            onPressed: _deleteAllDocuments,
                            icon: const Icon(
                              Icons.delete_sweep_rounded,
                              size: 16,
                              color: Colors.red,
                            ),
                            label: Text(
                              'Delete All',
                              style: GoogleFonts.inter(
                                color: Colors.red,
                                fontSize: 8.sp,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            style: TextButton.styleFrom(
                              backgroundColor: Colors.red.withAlpha(30),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                            ),
                          ),
                ],
              ),
            ),
          ),

          // Pending review section
          if (_stagingDocuments.isNotEmpty) ...[
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 3.w, vertical: 0.5.h),
                child: Row(
                  children: [
                    const Icon(
                      Icons.pending_actions_rounded,
                      size: 16,
                      color: Color(0xFFE65100),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Pending Save Confirmation',
                      style: GoogleFonts.inter(
                        fontSize: 10.sp,
                        fontWeight: FontWeight.bold,
                        color: const Color(0xFFE65100),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            SliverList(
              delegate: SliverChildBuilderDelegate(
                (_, i) =>
                    _buildDocumentCard(_stagingDocuments[i], isPending: true),
                childCount: _stagingDocuments.length,
              ),
            ),
          ],

          // Active documents section
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 3.w, vertical: 0.5.h),
              child: Row(
                children: [
                  const Icon(
                    Icons.check_circle_rounded,
                    size: 16,
                    color: Color(0xFF1565C0),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'Active Source Documents',
                    style: GoogleFonts.inter(
                      fontSize: 10.sp,
                      fontWeight: FontWeight.bold,
                      color: const Color(0xFF1565C0),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (_activeDocuments.isEmpty)
            SliverToBoxAdapter(
              child: Center(
                child: Padding(
                  padding: EdgeInsets.all(4.w),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.folder_open_rounded,
                        size: 48,
                        color: Colors.grey[400],
                      ),
                      SizedBox(height: 1.h),
                      Text(
                        'No active plan documents.\nUpload and save documents to see them here.',
                        textAlign: TextAlign.center,
                        style: GoogleFonts.inter(
                          color: Colors.grey,
                          fontSize: 10.sp,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            )
          else
            SliverList(
              delegate: SliverChildBuilderDelegate(
                (_, i) =>
                    _buildDocumentCard(_activeDocuments[i], isPending: false),
                childCount: _activeDocuments.length,
              ),
            ),

          // Plan ↔ Performance Indicator Mappings section
          if (_indicatorMappings.isNotEmpty) ...[
            SliverToBoxAdapter(
              child: GestureDetector(
                onTap: () => setState(() => _showMappings = !_showMappings),
                child: Container(
                  margin: EdgeInsets.symmetric(
                    horizontal: 3.w,
                    vertical: 0.5.h,
                  ),
                  padding: EdgeInsets.symmetric(horizontal: 3.w, vertical: 1.h),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF0F4FF),
                    borderRadius: BorderRadius.circular(8.0),
                    border: Border.all(color: const Color(0xFFBBDEFB)),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.link_rounded,
                        size: 18,
                        color: Color(0xFF1565C0),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Plan ↔ Performance Indicator Mappings',
                              style: GoogleFonts.inter(
                                fontSize: 10.sp,
                                fontWeight: FontWeight.bold,
                                color: const Color(0xFF1565C0),
                              ),
                            ),
                            Text(
                              '${_indicatorMappings.length} indicators linked via cascade key',
                              style: GoogleFonts.inter(
                                fontSize: 8.sp,
                                color: Colors.grey[600],
                              ),
                            ),
                          ],
                        ),
                      ),
                      Icon(
                        _showMappings
                            ? Icons.expand_less_rounded
                            : Icons.expand_more_rounded,
                        color: const Color(0xFF1565C0),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (_showMappings)
              SliverToBoxAdapter(
                child: Container(
                  margin: EdgeInsets.symmetric(horizontal: 3.w),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(8.0),
                    border: Border.all(color: const Color(0xFFE8EAF6)),
                  ),
                  child: Column(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        decoration: const BoxDecoration(
                          color: Color(0xFF1A237E),
                          borderRadius: BorderRadius.only(
                            topLeft: Radius.circular(8),
                            topRight: Radius.circular(8),
                          ),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              flex: 4,
                              child: Text(
                                'Branch Plan Indicator',
                                style: GoogleFonts.inter(
                                  color: Colors.white,
                                  fontSize: 8.sp,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            Expanded(
                              flex: 3,
                              child: Text(
                                'Cascade Key',
                                style: GoogleFonts.inter(
                                  color: const Color(0xFFFFCC80),
                                  fontSize: 8.sp,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            Expanded(
                              flex: 3,
                              child: Text(
                                'KPI Category',
                                textAlign: TextAlign.right,
                                style: GoogleFonts.inter(
                                  color: const Color(0xFFBBDEFB),
                                  fontSize: 8.sp,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      for (int i = 0; i < _indicatorMappings.length; i++)
                        Container(
                          color: i % 2 == 0
                              ? Colors.white
                              : const Color(0xFFF8F9FF),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 7,
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                flex: 4,
                                child: Text(
                                  _indicatorMappings[i]['branch_plan_indicator_name']
                                          as String? ??
                                      '',
                                  overflow: TextOverflow.ellipsis,
                                  maxLines: 2,
                                  style: GoogleFonts.inter(
                                    fontSize: 8.sp,
                                    color: const Color(0xFF1F2937),
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                              Expanded(
                                flex: 3,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFE8EAF6),
                                    borderRadius: BorderRadius.circular(4.0),
                                  ),
                                  child: Text(
                                    _indicatorMappings[i]['cascade_indicator_key']
                                            as String? ??
                                        '',
                                    overflow: TextOverflow.ellipsis,
                                    style: GoogleFonts.inter(
                                      fontSize: 7.sp,
                                      color: const Color(0xFF1A237E),
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ),
                              Expanded(
                                flex: 3,
                                child: Text(
                                  _indicatorMappings[i]['kpi_category']
                                          as String? ??
                                      '',
                                  textAlign: TextAlign.right,
                                  overflow: TextOverflow.ellipsis,
                                  style: GoogleFonts.inter(
                                    fontSize: 8.sp,
                                    color: const Color(0xFFE65100),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
          ],

          SliverToBoxAdapter(child: SizedBox(height: 3.h)),
        ],
      ),
    );
  }

  Widget _buildDocumentCard(
    Map<String, dynamic> doc, {
    required bool isPending,
  }) {
    final id = doc['id'] as String? ?? '';
    final fileName = doc['file_name'] as String? ?? 'Document';
    final uploadType = doc['upload_type'] as String? ?? '';
    final uploadedAt = doc['uploaded_at'] as String? ?? '';
    final fileSize = (doc['file_size'] as num?)?.toInt() ?? 0;
    final mimeType = doc['mime_type'] as String? ?? '';
    final isDeleting = _deletingIds.contains(id);
    final isReprocessing = _reprocessingIds.contains(id);
    final typeColor = _uploadTypeColor(uploadType);
    final typeLabel = _uploadTypeLabel(uploadType);
    final dateStr = uploadedAt.length >= 16
        ? uploadedAt.substring(0, 16).replaceAll('T', ' ')
        : uploadedAt;
    final fileSizeStr = fileSize > 0
        ? fileSize > 1024 * 1024
              ? '${(fileSize / (1024 * 1024)).toStringAsFixed(1)} MB'
              : '${(fileSize / 1024).toStringAsFixed(0)} KB'
        : '';

    // Show Re-process OCR button for image/PDF documents that are active (not pending)
    final isImageOrPdf = mimeType.contains('image') || mimeType.contains('pdf');
    final canReprocess = !isPending && isImageOrPdf && _canDelete;

    return Container(
      margin: EdgeInsets.symmetric(horizontal: 3.w, vertical: 0.5.h),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10.0),
        border: Border.all(
          color: isPending
              ? Colors.orange.withAlpha(100)
              : typeColor.withAlpha(60),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(10),
            blurRadius: 4,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Padding(
        padding: EdgeInsets.all(3.w),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: typeColor.withAlpha(20),
                    borderRadius: BorderRadius.circular(8.0),
                  ),
                  child: Icon(
                    isPending
                        ? Icons.pending_actions_rounded
                        : Icons.description_rounded,
                    color: typeColor,
                    size: 22,
                  ),
                ),
                SizedBox(width: 3.w),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        fileName,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.inter(
                          fontSize: 10.sp,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF1F2937),
                        ),
                      ),
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: typeColor.withAlpha(20),
                              borderRadius: BorderRadius.circular(4.0),
                            ),
                            child: Text(
                              typeLabel,
                              style: GoogleFonts.inter(
                                fontSize: 7.sp,
                                color: typeColor,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: isPending
                                  ? Colors.orange.withAlpha(30)
                                  : Colors.green.withAlpha(30),
                              borderRadius: BorderRadius.circular(4.0),
                            ),
                            child: Text(
                              isPending ? 'Pending' : 'Active Source',
                              style: GoogleFonts.inter(
                                fontSize: 7.sp,
                                color: isPending
                                    ? Colors.orange[800]
                                    : Colors.green[800],
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                      Text(
                        '$dateStr${fileSizeStr.isNotEmpty ? '  •  $fileSizeStr' : ''}',
                        style: GoogleFonts.inter(
                          fontSize: 8.sp,
                          color: Colors.grey[500],
                        ),
                      ),
                    ],
                  ),
                ),
                // branch manager or hussienh delete button for active documents
                if (_canDelete && !isPending)
                  isDeleting
                      ? const SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : IconButton(
                          onPressed: () => _deleteDocument(doc),
                          icon: const Icon(
                            Icons.delete_outline_rounded,
                            color: Colors.red,
                            size: 20,
                          ),
                          tooltip: 'Delete document',
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 32,
                            minHeight: 32,
                          ),
                        ),
              ],
            ),
            // Re-process OCR button for image/PDF documents
            if (canReprocess) ...[
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: isReprocessing ? null : () => _reprocessOcr(doc),
                  icon: isReprocessing
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.auto_fix_high_rounded, size: 16),
                  label: Text(
                    isReprocessing
                        ? 'Re-processing with AI...'
                        : 'Re-process with AI (OCR)',
                    style: GoogleFonts.inter(
                      fontSize: 8.5.sp,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: typeColor,
                    side: BorderSide(color: typeColor.withAlpha(150)),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  'Use this if AI extraction failed during upload or if you want to re-read the document.',
                  style: GoogleFonts.inter(
                    fontSize: 7.5.sp,
                    color: Colors.grey[500],
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ─── HELPER: metadata row widget ─────────────────────────────────────────────
Widget _metaRow(String label, String value) {
  return Padding(
    padding: const EdgeInsets.only(bottom: 2),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 110,
          child: Text(
            label,
            style: GoogleFonts.inter(
              color: Colors.white,
              fontSize: 9.sp,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: GoogleFonts.inter(
              color: const Color(0xFFBBDEFB),
              fontSize: 9.sp,
            ),
          ),
        ),
      ],
    ),
  );
}

// ─── BRANCH DEPOSIT PLAN SECTION ─────────────────────────────────────────────
/// Displays the Branch Deposit Plan with position cascading breakdown.
/// Appears ABOVE the Loan Plan on the Branch Plan Dashboard.
/// Shows: Branch Total Deposit Target + cascading for BM/BCSM/OM/RO/CSO Pool.
/// CSO Pool = Branch Target × 25% (Deposit-specific), Individual CSO = Pool ÷ Active CSOs.
class _BranchDepositPlanSection extends StatelessWidget {
  final Map<String, dynamic> depositCascading;
  final bool isLoading;
  final String selectedMonth;
  final String selectedPeriod;
  final String branchName;

  const _BranchDepositPlanSection({
    required this.depositCascading,
    required this.isLoading,
    required this.selectedMonth,
    required this.selectedPeriod,
    required this.branchName,
  });

  String _fmtEtb(double value) {
    if (value == 0) return 'ETB 0.00';
    final bool hasDec = (value - value.truncateToDouble()).abs() >= 0.005;
    final String formatted = hasDec
        ? value.toStringAsFixed(2)
        : '${value.truncate()}.00';
    final parts = formatted.split('.');
    final intPart = parts[0];
    final decPart = parts.length > 1 ? parts[1] : '00';
    final buffer = StringBuffer();
    for (int i = 0; i < intPart.length; i++) {
      if (i > 0 && (intPart.length - i) % 3 == 0) buffer.write(',');
      buffer.write(intPart[i]);
    }
    return 'ETB ${buffer.toString()}.$decPart';
  }

  String _fmtPct(double pct) => '${pct.toStringAsFixed(0)}%';

  @override
  Widget build(BuildContext context) {
    const Color navyColor = Color(0xFF1B365D);
    const Color orangeColor = Color(0xFFD25A15);
    const Color depositGreen = Color(0xFF1B5E20);

    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 3.w, vertical: 1.h),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12.0),
          border: Border.all(color: depositGreen.withAlpha(80)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withAlpha(15),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Section header
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: depositGreen,
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(12.0),
                  topRight: Radius.circular(12.0),
                ),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.account_balance_wallet_rounded,
                    color: Colors.white,
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'BRANCH DEPOSIT PLAN',
                          style: GoogleFonts.inter(
                            color: Colors.white,
                            fontSize: 11.sp,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 0.5,
                          ),
                        ),
                        Text(
                          'FY $selectedPeriod — $selectedMonth',
                          style: GoogleFonts.inter(
                            color: Colors.white70,
                            fontSize: 8.sp,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withAlpha(40),
                      borderRadius: BorderRadius.circular(8.0),
                    ),
                    child: Text(
                      'Deposit',
                      style: GoogleFonts.inter(
                        color: const Color(0xFFFFCC80),
                        fontSize: 8.sp,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            if (isLoading)
              const Padding(
                padding: EdgeInsets.all(20),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (depositCascading.isEmpty ||
                depositCascading['error'] != null)
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  depositCascading['error'] as String? ??
                      'No Deposit plan data available. Upload a Branch Plan to get started.',
                  style: GoogleFonts.inter(
                    color: Colors.grey[600],
                    fontSize: 9.sp,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              )
            else ...[
              // Branch Total Deposit Target
              Container(
                margin: const EdgeInsets.all(12),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      depositGreen.withAlpha(20),
                      depositGreen.withAlpha(8),
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(8.0),
                  border: Border.all(color: depositGreen.withAlpha(60)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Branch Total Deposit Target',
                            style: GoogleFonts.inter(
                              color: depositGreen,
                              fontSize: 8.sp,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _fmtEtb(
                              (depositCascading['branch_deposit_target']
                                          as num?)
                                      ?.toDouble() ??
                                  0.0,
                            ),
                            style: GoogleFonts.inter(
                              color: depositGreen,
                              fontSize: 14.sp,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          'Active CSOs',
                          style: GoogleFonts.inter(
                            color: Colors.grey[600],
                            fontSize: 7.5.sp,
                          ),
                        ),
                        Text(
                          '${(depositCascading['active_cso_count'] as int?) ?? 0}',
                          style: GoogleFonts.inter(
                            color: navyColor,
                            fontSize: 13.sp,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              // Cascading breakdown table
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Column(
                  children: [
                    // Column header
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: orangeColor,
                        borderRadius: BorderRadius.circular(4.0),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            flex: 3,
                            child: Text(
                              'Position',
                              style: GoogleFonts.inter(
                                color: Colors.white,
                                fontSize: 8.sp,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          SizedBox(
                            width: 50,
                            child: Text(
                              'Rate',
                              textAlign: TextAlign.center,
                              style: GoogleFonts.inter(
                                color: Colors.white,
                                fontSize: 8.sp,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          Expanded(
                            flex: 3,
                            child: Text(
                              'Deposit Target',
                              textAlign: TextAlign.right,
                              style: GoogleFonts.inter(
                                color: Colors.white,
                                fontSize: 8.sp,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 1),
                    // Data rows
                    ...() {
                      final cascading = List<Map<String, dynamic>>.from(
                        depositCascading['cascading'] as List? ?? [],
                      );
                      return cascading.asMap().entries.map((entry) {
                        final i = entry.key;
                        final row = entry.value;
                        final isCso = row['is_cso'] == true;
                        final pos = row['position'] as String? ?? '';
                        final posShort =
                            row['position_short'] as String? ?? pos;
                        final pct =
                            (row['cascade_pct'] as num?)?.toDouble() ?? 0.0;
                        final target =
                            (row['individual_target'] as num?)?.toDouble() ??
                            0.0;
                        final csoPoolTarget = (row['cso_pool_target'] as num?)
                            ?.toDouble();
                        final csoCount = row['cso_count'] as int?;

                        return Container(
                          color: i % 2 == 0
                              ? Colors.white
                              : const Color(0xFFEAF0F8),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    flex: 3,
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          posShort,
                                          style: GoogleFonts.inter(
                                            fontSize: 9.sp,
                                            fontWeight: FontWeight.bold,
                                            color: isCso
                                                ? depositGreen
                                                : navyColor,
                                          ),
                                        ),
                                        Text(
                                          pos,
                                          overflow: TextOverflow.ellipsis,
                                          style: GoogleFonts.inter(
                                            fontSize: 7.5.sp,
                                            color: Colors.grey[600],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  SizedBox(
                                    width: 50,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: isCso
                                            ? depositGreen.withAlpha(30)
                                            : orangeColor.withAlpha(25),
                                        borderRadius: BorderRadius.circular(
                                          4.0,
                                        ),
                                      ),
                                      child: Text(
                                        _fmtPct(pct),
                                        textAlign: TextAlign.center,
                                        style: GoogleFonts.inter(
                                          fontSize: 8.sp,
                                          fontWeight: FontWeight.bold,
                                          color: isCso
                                              ? depositGreen
                                              : orangeColor,
                                        ),
                                      ),
                                    ),
                                  ),
                                  Expanded(
                                    flex: 3,
                                    child: Text(
                                      _fmtEtb(target),
                                      textAlign: TextAlign.right,
                                      style: GoogleFonts.inter(
                                        fontSize: 9.sp,
                                        fontWeight: FontWeight.bold,
                                        color: navyColor,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              // CSO Pool detail row
                              if (isCso &&
                                  csoPoolTarget != null &&
                                  csoCount != null &&
                                  csoCount > 0)
                                Padding(
                                  padding: const EdgeInsets.only(top: 3),
                                  child: Text(
                                    'Pool: ${_fmtEtb(csoPoolTarget)} ÷ $csoCount CSOs = ${_fmtEtb(target)} each',
                                    style: GoogleFonts.inter(
                                      fontSize: 7.5.sp,
                                      color: depositGreen,
                                      fontStyle: FontStyle.italic,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        );
                      }).toList();
                    }(),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],
          ],
        ),
      ),
    );
  }
}

// ─── AGP INDICATOR RESTRICTION ───────────────────────────────────────────────
// AGP is ONLY calculated and displayed for these two indicators.
// All other indicators show Plan only — no AGP column, no AGP value.
bool _isAgpIndicator(String indicatorKey) {
  final k = indicatorKey.toLowerCase().trim();
  return k == 'deposit' || k == 'customer_base';
}

class _KpiCard extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color color;
  final String? subtitle = null;
  final bool isAgpActive = false;
  final double agpMultiplier = 1.0;

  const _KpiCard({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    // Orange for AGP-active cards, blue for normal
    const Color kOrange = Color(0xFFD25A15);
    const Color kNavy = Color(0xFF1B365D);
    final Color accentColor = isAgpActive ? kOrange : color;

    return Expanded(
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14.0),
          border: Border.all(
            color: isAgpActive ? kOrange.withAlpha(80) : color.withAlpha(60),
            width: isAgpActive ? 1.5 : 1.0,
          ),
          boxShadow: [
            BoxShadow(
              color: isAgpActive ? kOrange.withAlpha(30) : color.withAlpha(25),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header strip with gradient + icon + label
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: isAgpActive
                      ? [kOrange, kOrange.withAlpha(210)]
                      : [color, color.withAlpha(210)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(13),
                ),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: Colors.white.withAlpha(50),
                      borderRadius: BorderRadius.circular(5.0),
                    ),
                    child: Icon(icon, size: 11, color: Colors.white),
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      label,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.inter(
                        fontSize: 8,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                        letterSpacing: 0.3,
                      ),
                    ),
                  ),
                  if (isAgpActive)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withAlpha(50),
                        borderRadius: BorderRadius.circular(4.0),
                        border: Border.all(
                          color: Colors.white.withAlpha(80),
                          width: 0.5,
                        ),
                      ),
                      child: Text(
                        '×${agpMultiplier.toStringAsFixed(2)}',
                        style: GoogleFonts.inter(
                          fontSize: 7,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            // Value area with strong number display
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 9, 8, 5),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      value,
                      style: GoogleFonts.inter(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: accentColor,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  if (subtitle != null && subtitle!.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(
                      subtitle!,
                      overflow: TextOverflow.ellipsis,
                      maxLines: 1,
                      style: GoogleFonts.inter(
                        fontSize: 7.5,
                        color: Colors.grey.shade500,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            // Progress indicator bar at bottom
            Container(
              height: 4,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: isAgpActive
                      ? [kOrange, kNavy.withAlpha(120)]
                      : [color, color.withAlpha(60)],
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                ),
                borderRadius: const BorderRadius.vertical(
                  bottom: Radius.circular(13),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
