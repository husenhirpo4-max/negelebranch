import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:sizer/sizer.dart';

import '../../services/supabase_service.dart';
import '../../widgets/app_bar_widget.dart';

// ─── Formatting helpers ───────────────────────────────────────────────────────
String _fmtNum(double v) {
  final String raw = v.toStringAsFixed(2);
  final parts = raw.split('.');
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

String _fmtBirr(double v) => 'Birr ${_fmtNum(v)}';
String _fmtAcct(double v) => '${v.toStringAsFixed(0)} Accts';
String _fmtPct(double v) => '${(v * 100).toStringAsFixed(1)}%';

// ─── Position cascade percentages (authoritative — from existing plan config) ─
// These are the fixed position-level cascade percentages used for display only.
// They do NOT modify any stored Branch Plan value.
const Map<String, double> _kDepositCascade = {
  'Branch Manager': 0.30,
  'Business & Customer Service Manager': 0.25,
  'Operations Manager': 0.10,
  'Relationship Officer': 0.10, // pool
  'Customer Service Officer': 0.25, // pool
};
const Map<String, double> _kAccountCascade = {
  'Branch Manager': 0.10,
  'Business & Customer Service Manager': 0.20,
  'Operations Manager': 0.15,
  'Relationship Officer': 0.15, // pool
  'Customer Service Officer': 0.40, // pool
};
const Map<String, double> _kDigRecCascade = {
  'Branch Manager': 0.10,
  'Business & Customer Service Manager': 0.25,
  'Operations Manager': 0.15,
  'Relationship Officer': 0.15,
  'Customer Service Officer': 0.35,
};
const Map<String, double> _kDigActCascade = {
  'Branch Manager': 0.10,
  'Business & Customer Service Manager': 0.15,
  'Operations Manager': 0.25,
  'Relationship Officer': 0.15,
  'Customer Service Officer': 0.35,
};
const Map<String, double> _kFcyCascade = {
  'Branch Manager': 0.80,
  'Business & Customer Service Manager': 0.05,
  'Operations Manager': 0.05,
  'Relationship Officer': 0.10,
  'Customer Service Officer': 0.00,
};

// ─── Score Card Screen ────────────────────────────────────────────────────────
class ArsiNegeleScorecard extends StatefulWidget {
  const ArsiNegeleScorecard({super.key});

  @override
  State<ArsiNegeleScorecard> createState() => _ArsiNegeleScorecardsState();
}

class _ArsiNegeleScorecardsState extends State<ArsiNegeleScorecard>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  // Live headcount from DB
  int _nCso = 1;
  int _nRo = 1;
  bool _loadingCounts = true;

  // Authoritative Branch Plan from Supabase — NO optional targets
  bool _loadingPlan = true;
  List<Map<String, dynamic>> _branchPlanRows = [];
  static const String _planPeriod = '2026/2027';
  static const String _branchName = 'Arsi Negele Branch';

  // Derived branch-level values from saved plan (authoritative)
  double _branchConvDeposit = 0.0;
  double _branchIfbDeposit = 0.0;
  double _branchTotalDeposit = 0.0;
  double _branchAccountGrowth = 0.0;
  double _branchFcy = 0.0;
  double _branchDigRec = 0.0;
  double _branchDigAct = 0.0;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 5, vsync: this);
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() {
      _loadingCounts = true;
      _loadingPlan = true;
    });
    await Future.wait([_loadBranchPlan(), _loadLiveCounts()]);
  }

  Future<void> _loadBranchPlan() async {
    try {
      final rows = await SupabaseService.instance
          .getBranchTotalPlan(branchName: _branchName, planPeriod: _planPeriod)
          .timeout(const Duration(seconds: 15), onTimeout: () => []);
      if (mounted) {
        setState(() {
          _branchPlanRows = rows;
          _deriveBranchValues(rows);
          _loadingPlan = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _loadingPlan = false);
    }
  }

  /// Extract authoritative branch-level values from the saved plan.
  /// CRITICAL: Optional Branch Target has ZERO influence here.
  void _deriveBranchValues(List<Map<String, dynamic>> rows) {
    // Use annual branch_target column for scorecard display
    for (final row in rows) {
      final key = (row['cascade_indicator_key'] as String? ?? '').toLowerCase();
      final name = (row['indicator_name'] as String? ?? '').toLowerCase();
      final target = (row['branch_target'] as num?)?.toDouble() ?? 0.0;

      if (key == 'deposit' || name.contains('total deposit')) {
        _branchTotalDeposit = target > 0
            ? target * 1000.0
            : _branchTotalDeposit;
      }
      if (name.contains('conv') &&
          name.contains('deposit') &&
          !name.contains('ifb')) {
        _branchConvDeposit = target > 0 ? target * 1000.0 : _branchConvDeposit;
      }
      if (name.contains('ifb') && name.contains('deposit')) {
        _branchIfbDeposit = target > 0 ? target * 1000.0 : _branchIfbDeposit;
      }
      if (key == 'accounts_birr_1000' || name.contains('birr 1000')) {
        _branchAccountGrowth = target > 0 ? target : _branchAccountGrowth;
      }
      if (key == 'fcy_generated' || name.contains('fcy')) {
        _branchFcy = target > 0 ? target * 1000.0 : _branchFcy;
      }
      if (key == 'digital_recruitment') {
        _branchDigRec = target > 0 ? target : _branchDigRec;
      }
      if (key == 'digital_activation') {
        _branchDigAct = target > 0 ? target : _branchDigAct;
      }
    }
    // If total deposit not found separately, derive from conv + ifb
    if (_branchTotalDeposit == 0.0 &&
        (_branchConvDeposit > 0 || _branchIfbDeposit > 0)) {
      _branchTotalDeposit = _branchConvDeposit + _branchIfbDeposit;
    }
  }

  Future<void> _loadLiveCounts() async {
    try {
      final cso = await SupabaseService.instance.getActiveCsoCount(_branchName);
      final ro = await _getActiveRoCount(_branchName);
      if (mounted) {
        setState(() {
          _nCso = cso > 0 ? cso : 1;
          _nRo = ro > 0 ? ro : 1;
          _loadingCounts = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _loadingCounts = false);
    }
  }

  Future<int> _getActiveRoCount(String branchName) async {
    try {
      final client = SupabaseService.instance.client;
      final res = await client
          .from('staff_users')
          .select('id')
          .eq('branch', branchName)
          .eq('is_active', true)
          .or('position.ilike.%relationship officer%,position.ilike.%RO%');
      return (res as List).length;
    } catch (_) {
      return 1;
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  bool get _isLoading => _loadingCounts || _loadingPlan;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF0F4FF),
      appBar: AppBarWidget(
        title: 'Score Card — Arsi Negele Branch',
        showBackButton: true,
      ),
      body: Column(
        children: [
          _buildCompactHeader(),
          _buildTabBar(),
          Expanded(
            child: _isLoading
                ? _buildLoadingState()
                : TabBarView(
                    controller: _tabController,
                    children: [
                      _buildMasterTable(),
                      _buildPositionScorecard('Branch Manager'),
                      _buildPositionScorecard(
                        'Business & Customer Service Manager',
                      ),
                      _buildPositionScorecard('Operations Manager'),
                      _buildStaffScorecards(),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  // ─── Compact Header ─────────────────────────────────────────────────────────
  Widget _buildCompactHeader() {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.black,
        border: Border(bottom: BorderSide(color: Color(0xFF600000), width: 3)),
      ),
      child: Column(
        children: [
          // Top row: branch name + period
          Container(
            padding: EdgeInsets.symmetric(horizontal: 4.w, vertical: 1.h),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    _branchName,
                    style: GoogleFonts.merriweather(
                      fontSize: 13.sp,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF59E0B),
                    borderRadius: BorderRadius.circular(4.0),
                  ),
                  child: Text(
                    'FY $_planPeriod',
                    style: GoogleFonts.merriweather(
                      fontSize: 9.sp,
                      fontWeight: FontWeight.w700,
                      color: Colors.black,
                    ),
                  ),
                ),
              ],
            ),
          ),
          // Summary chips row
          Container(
            color: const Color(0xFF1B365D),
            padding: EdgeInsets.symmetric(horizontal: 3.w, vertical: 0.8.h),
            child: _loadingPlan
                ? Center(
                    child: Text(
                      'Loading branch plan...',
                      style: GoogleFonts.inter(
                        fontSize: 9.sp,
                        color: Colors.white70,
                      ),
                    ),
                  )
                : SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _summaryChip(
                          'Total Deposit',
                          _branchTotalDeposit > 0
                              ? _fmtBirr(_branchTotalDeposit)
                              : '—',
                        ),
                        const SizedBox(width: 8),
                        _summaryChip(
                          'Conv. Deposit',
                          _branchConvDeposit > 0
                              ? _fmtBirr(_branchConvDeposit)
                              : '—',
                        ),
                        const SizedBox(width: 8),
                        _summaryChip(
                          'IFB Deposit',
                          _branchIfbDeposit > 0
                              ? _fmtBirr(_branchIfbDeposit)
                              : '—',
                        ),
                        const SizedBox(width: 8),
                        _summaryChip(
                          'Acct Growth',
                          _branchAccountGrowth > 0
                              ? _fmtAcct(_branchAccountGrowth)
                              : '—',
                        ),
                        const SizedBox(width: 8),
                        _summaryChip(
                          'FCY',
                          _branchFcy > 0 ? _fmtBirr(_branchFcy) : '—',
                        ),
                        const SizedBox(width: 8),
                        _summaryChip(
                          'Dig. Rec.',
                          _branchDigRec > 0
                              ? _branchDigRec.toStringAsFixed(0)
                              : '—',
                        ),
                        const SizedBox(width: 8),
                        _summaryChip(
                          'Dig. Act.',
                          _branchDigAct > 0
                              ? _branchDigAct.toStringAsFixed(0)
                              : '—',
                        ),
                        const SizedBox(width: 8),
                        _summaryChip('CSO Count', '$_nCso', accent: true),
                        const SizedBox(width: 8),
                        _summaryChip('RO Count', '$_nRo', accent: true),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _summaryChip(String label, String value, {bool accent = false}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: accent
            ? const Color(0xFFF59E0B).withAlpha(30)
            : Colors.white.withAlpha(15),
        borderRadius: BorderRadius.circular(4.0),
        border: Border.all(
          color: accent ? const Color(0xFFF59E0B) : Colors.white30,
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: GoogleFonts.inter(
              fontSize: 7.5.sp,
              color: Colors.white60,
              fontWeight: FontWeight.w500,
            ),
          ),
          Text(
            value,
            style: GoogleFonts.merriweather(
              fontSize: 8.5.sp,
              fontWeight: FontWeight.w700,
              color: accent ? const Color(0xFFF59E0B) : Colors.white,
            ),
          ),
        ],
      ),
    );
  }

  // ─── Tab Bar ────────────────────────────────────────────────────────────────
  Widget _buildTabBar() {
    return Container(
      color: const Color(0xFF1B365D),
      child: TabBar(
        controller: _tabController,
        isScrollable: true,
        labelColor: const Color(0xFFF59E0B),
        unselectedLabelColor: Colors.white60,
        indicatorColor: const Color(0xFFF59E0B),
        indicatorWeight: 3,
        labelStyle: GoogleFonts.merriweather(
          fontSize: 9.sp,
          fontWeight: FontWeight.w700,
        ),
        unselectedLabelStyle: GoogleFonts.inter(fontSize: 9.sp),
        tabs: const [
          Tab(text: 'Master Table'),
          Tab(text: 'BM'),
          Tab(text: 'BCSM'),
          Tab(text: 'OM'),
          Tab(text: 'RO / CSO'),
        ],
      ),
    );
  }

  Widget _buildLoadingState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const CircularProgressIndicator(color: Color(0xFFF59E0B)),
          const SizedBox(height: 16),
          Text(
            'Loading authoritative Branch Plan...',
            style: GoogleFonts.inter(
              fontSize: 10.sp,
              color: const Color(0xFF6B7280),
            ),
          ),
        ],
      ),
    );
  }

  // ─── Master Cascading Table ─────────────────────────────────────────────────
  Widget _buildMasterTable() {
    final indicators = _buildMasterIndicators();
    return SingleChildScrollView(
      padding: EdgeInsets.all(3.w),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionHeader('Consolidated Master Cascading Table'),
          const SizedBox(height: 10),
          _buildInfoNote(),
          const SizedBox(height: 10),
          _masterTableWidget(indicators),
        ],
      ),
    );
  }

  Widget _buildInfoNote() {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF8E1),
        borderRadius: BorderRadius.circular(6.0),
        border: Border.all(color: const Color(0xFFF59E0B)),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.info_outline_rounded,
            size: 14,
            color: Color(0xFFF59E0B),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'All targets are sourced directly from the authoritative saved Branch Plan in Supabase. '
              'Optional targets have no influence on any calculation.',
              style: GoogleFonts.inter(
                fontSize: 8.5.sp,
                color: const Color(0xFF78350F),
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<_MasterIndicator> _buildMasterIndicators() {
    return [
      _MasterIndicator(
        name: 'Incr. Retail Conv. Deposit',
        branchTarget: _branchConvDeposit > 0
            ? _fmtBirr(_branchConvDeposit)
            : '—',
        cascades: _kDepositCascade,
        branchValue: _branchConvDeposit,
        isPool: true,
        nRo: _nRo,
        nCso: _nCso,
      ),
      _MasterIndicator(
        name: 'Incr. Retail IFB Deposit',
        branchTarget: _branchIfbDeposit > 0 ? _fmtBirr(_branchIfbDeposit) : '—',
        cascades: _kDepositCascade,
        branchValue: _branchIfbDeposit,
        isPool: true,
        nRo: _nRo,
        nCso: _nCso,
      ),
      _MasterIndicator(
        name: 'FCY Generated',
        branchTarget: _branchFcy > 0 ? _fmtBirr(_branchFcy) : '—',
        cascades: _kFcyCascade,
        branchValue: _branchFcy,
        isPool: false,
        nRo: _nRo,
        nCso: _nCso,
      ),
      _MasterIndicator(
        name: 'NPL Reduction (Max 2%)',
        branchTarget: 'Compliance',
        cascades: const {},
        branchValue: 0,
        isPool: false,
        nRo: _nRo,
        nCso: _nCso,
        isCompliance: true,
      ),
      _MasterIndicator(
        name: 'Loans Under Special Mention (Max 3%)',
        branchTarget: 'Compliance',
        cascades: const {},
        branchValue: 0,
        isPool: false,
        nRo: _nRo,
        nCso: _nCso,
        isCompliance: true,
      ),
      _MasterIndicator(
        name: 'Account Growth (≥Birr 1,000)',
        branchTarget: _branchAccountGrowth > 0
            ? _fmtAcct(_branchAccountGrowth)
            : '—',
        cascades: _kAccountCascade,
        branchValue: _branchAccountGrowth,
        isPool: true,
        nRo: _nRo,
        nCso: _nCso,
      ),
      _MasterIndicator(
        name: 'Digital Channel Recruitment',
        branchTarget: _branchDigRec > 0
            ? _branchDigRec.toStringAsFixed(0)
            : '—',
        cascades: _kDigRecCascade,
        branchValue: _branchDigRec,
        isPool: true,
        nRo: _nRo,
        nCso: _nCso,
      ),
      _MasterIndicator(
        name: 'Digital Channel Activation',
        branchTarget: _branchDigAct > 0
            ? _branchDigAct.toStringAsFixed(0)
            : '—',
        cascades: _kDigActCascade,
        branchValue: _branchDigAct,
        isPool: true,
        nRo: _nRo,
        nCso: _nCso,
      ),
    ];
  }

  Widget _masterTableWidget(List<_MasterIndicator> indicators) {
    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: const Color(0xFF600000), width: 2),
        borderRadius: BorderRadius.circular(6.0),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Column(
          children: [
            // Header row
            Container(
              color: const Color(0xFF1B365D),
              child: Row(
                children: [
                  _tableHeaderCell('Indicator', width: 180),
                  _tableHeaderCell('Branch Target', width: 130),
                  _tableHeaderCell('BM (30%)', width: 110),
                  _tableHeaderCell('BCSM (25%)', width: 110),
                  _tableHeaderCell('OM (10%)', width: 110),
                  _tableHeaderCell('RO Pool (10%)', width: 120),
                  _tableHeaderCell('CSO Pool (25%)', width: 120),
                ],
              ),
            ),
            ...indicators.asMap().entries.map((e) {
              final isEven = e.key.isEven;
              final ind = e.value;
              return Container(
                color: isEven ? Colors.white : const Color(0xFFF0F4FF),
                child: Row(
                  children: [
                    _tableDataCell(ind.name, width: 180, bold: true),
                    _tableDataCell(
                      ind.branchTarget,
                      width: 130,
                      color: const Color(0xFF1B365D),
                    ),
                    _tableDataCell(
                      ind.isCompliance ? 'Joint Action' : ind.bmValue,
                      width: 110,
                    ),
                    _tableDataCell(
                      ind.isCompliance ? '—' : ind.bcsmValue,
                      width: 110,
                    ),
                    _tableDataCell(
                      ind.isCompliance ? '—' : ind.omValue,
                      width: 110,
                    ),
                    _tableDataCell(
                      ind.isCompliance ? 'Joint Action' : ind.roValue,
                      width: 120,
                    ),
                    _tableDataCell(
                      ind.isCompliance ? '—' : ind.csoValue,
                      width: 120,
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

  Widget _tableHeaderCell(String text, {required double width}) {
    return Container(
      width: width,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
      decoration: const BoxDecoration(
        border: Border(right: BorderSide(color: Color(0xFF4A7BB0), width: 0.5)),
      ),
      child: Text(
        text,
        style: GoogleFonts.merriweather(
          fontSize: 8.sp,
          fontWeight: FontWeight.w700,
          color: Colors.white,
        ),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }

  Widget _tableDataCell(
    String text, {
    required double width,
    bool bold = false,
    Color? color,
  }) {
    return Container(
      width: width,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      decoration: BoxDecoration(
        border: Border(
          right: BorderSide(color: Colors.grey.shade300, width: 0.5),
          bottom: BorderSide(color: Colors.grey.shade200, width: 0.5),
        ),
      ),
      child: Text(
        text,
        style: GoogleFonts.inter(
          fontSize: 8.sp,
          fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
          color: color ?? const Color(0xFF374151),
        ),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }

  // ─── Position Scorecard ─────────────────────────────────────────────────────
  Widget _buildPositionScorecard(String position) {
    final kpis = _buildPositionKpis(position);
    return ListView(
      padding: EdgeInsets.all(3.w),
      children: [
        _sectionHeader(position),
        const SizedBox(height: 10),
        ...kpis.map((kpi) => _kpiCard(kpi)),
      ],
    );
  }

  List<_KpiCard> _buildPositionKpis(String position) {
    final List<_KpiCard> kpis = [];

    // Deposit
    if (_branchConvDeposit > 0) {
      final pct = _kDepositCascade[position] ?? 0.0;
      kpis.add(
        _KpiCard(
          title: 'Incr. Retail Conv. Deposit',
          target: _fmtBirr(_branchConvDeposit * pct),
          formula: '${_fmtPct(pct)} of Branch Conv. Deposit',
          category: 'deposit',
        ),
      );
    }
    if (_branchIfbDeposit > 0) {
      final pct = _kDepositCascade[position] ?? 0.0;
      kpis.add(
        _KpiCard(
          title: 'Incr. Retail IFB Deposit',
          target: _fmtBirr(_branchIfbDeposit * pct),
          formula: '${_fmtPct(pct)} of Branch IFB Deposit',
          category: 'deposit',
        ),
      );
    }

    // FCY
    if (_branchFcy > 0) {
      final pct = _kFcyCascade[position] ?? 0.0;
      if (pct > 0) {
        kpis.add(
          _KpiCard(
            title: 'FCY Generated',
            target: _fmtBirr(_branchFcy * pct),
            formula: '${_fmtPct(pct)} of Branch FCY',
            category: 'fcy',
          ),
        );
      }
    }

    // NPL / SPM — compliance only for BM and RO
    if (position == 'Branch Manager' || position == 'Relationship Officer') {
      kpis.add(
        _KpiCard(
          title: 'NPL Reduction',
          target: 'Max 2% — Joint Action',
          formula: 'Compliance',
          category: 'compliance',
        ),
      );
      kpis.add(
        _KpiCard(
          title: 'Loans Under Special Mention',
          target: 'Max 3% — Joint Action',
          formula: 'Compliance',
          category: 'compliance',
        ),
      );
    }

    // Account Growth
    if (_branchAccountGrowth > 0) {
      final pct = _kAccountCascade[position] ?? 0.0;
      kpis.add(
        _KpiCard(
          title: 'Account Growth (≥Birr 1,000)',
          target: _fmtAcct(_branchAccountGrowth * pct),
          formula: '${_fmtPct(pct)} of Branch',
          category: 'account',
        ),
      );
    }

    // Digital Recruitment
    if (_branchDigRec > 0) {
      final pct = _kDigRecCascade[position] ?? 0.0;
      kpis.add(
        _KpiCard(
          title: 'Digital Channel Recruitment',
          target: (_branchDigRec * pct).toStringAsFixed(0),
          formula: '${_fmtPct(pct)} of Branch',
          category: 'digital',
        ),
      );
    }

    // Digital Activation
    if (_branchDigAct > 0) {
      final pct = _kDigActCascade[position] ?? 0.0;
      kpis.add(
        _KpiCard(
          title: 'Digital Channel Activation',
          target: (_branchDigAct * pct).toStringAsFixed(0),
          formula: '${_fmtPct(pct)} of Branch',
          category: 'digital',
        ),
      );
    }

    if (kpis.isEmpty) {
      kpis.add(
        _KpiCard(
          title: 'No plan data available',
          target: '—',
          formula: 'Branch Plan not yet loaded',
          category: 'info',
        ),
      );
    }

    return kpis;
  }

  Widget _kpiCard(_KpiCard kpi) {
    final Color headerColor = _categoryColor(kpi.category);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8.0),
        border: Border.all(color: headerColor.withAlpha(60), width: 1),
        boxShadow: [
          BoxShadow(
            color: headerColor.withAlpha(20),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header strip
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: headerColor,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(7),
              ),
            ),
            child: Text(
              kpi.title,
              style: GoogleFonts.merriweather(
                fontSize: 9.sp,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          // Body
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        kpi.target,
                        style: GoogleFonts.merriweather(
                          fontSize: 12.sp,
                          fontWeight: FontWeight.w800,
                          color: const Color(0xFFF59E0B),
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        kpi.formula,
                        style: GoogleFonts.inter(
                          fontSize: 8.sp,
                          color: const Color(0xFF6B7280),
                          fontWeight: FontWeight.w500,
                        ),
                        overflow: TextOverflow.ellipsis,
                        maxLines: 2,
                      ),
                    ],
                  ),
                ),
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: const Color(0xFFF59E0B).withAlpha(100),
                      width: 2,
                    ),
                  ),
                  child: Icon(
                    _categoryIcon(kpi.category),
                    size: 16,
                    color: const Color(0xFFF59E0B).withAlpha(180),
                  ),
                ),
              ],
            ),
          ),
          // Bottom accent bar
          Container(
            height: 3,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [const Color(0xFFF59E0B), headerColor],
              ),
              borderRadius: const BorderRadius.vertical(
                bottom: Radius.circular(7),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Color _categoryColor(String cat) {
    switch (cat) {
      case 'deposit':
        return const Color(0xFF1B365D);
      case 'fcy':
        return const Color(0xFFE65100);
      case 'compliance':
        return const Color(0xFFB71C1C);
      case 'account':
        return const Color(0xFF4A148C);
      case 'digital':
        return const Color(0xFF006064);
      default:
        return const Color(0xFF374151);
    }
  }

  IconData _categoryIcon(String cat) {
    switch (cat) {
      case 'deposit':
        return Icons.account_balance_rounded;
      case 'fcy':
        return Icons.currency_exchange_rounded;
      case 'compliance':
        return Icons.warning_amber_rounded;
      case 'account':
        return Icons.group_add_rounded;
      case 'digital':
        return Icons.phone_android_rounded;
      default:
        return Icons.info_outline_rounded;
    }
  }

  // ─── RO / CSO Scorecards ────────────────────────────────────────────────────
  Widget _buildStaffScorecards() {
    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          Container(
            color: const Color(0xFF1B365D),
            child: TabBar(
              labelColor: const Color(0xFFF59E0B),
              unselectedLabelColor: Colors.white60,
              indicatorColor: const Color(0xFFF59E0B),
              labelStyle: GoogleFonts.merriweather(
                fontSize: 9.sp,
                fontWeight: FontWeight.w700,
              ),
              tabs: [
                Tab(text: 'RO (N=$_nRo)'),
                Tab(text: 'CSO (N=$_nCso)'),
              ],
            ),
          ),
          Expanded(
            child: TabBarView(
              children: [
                _buildPoolScorecard('Relationship Officer', _nRo),
                _buildPoolScorecard('Customer Service Officer', _nCso),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPoolScorecard(String position, int count) {
    final poolKpis = _buildPositionKpis(position);
    // For pool positions, divide pool allocation by headcount
    final dividedKpis = poolKpis.map((kpi) {
      if (kpi.category == 'compliance' || kpi.category == 'info') return kpi;
      // Try to parse target and divide by count
      final rawTarget = kpi.target;
      // Only divide numeric targets
      return _KpiCard(
        title: kpi.title,
        target: _dividePoolTarget(rawTarget, count),
        formula: '${kpi.formula} ÷ $count',
        category: kpi.category,
      );
    }).toList();

    return ListView(
      padding: EdgeInsets.all(3.w),
      children: [
        _sectionHeader('$position — Individual (N=$count)'),
        const SizedBox(height: 10),
        ...dividedKpis.map((kpi) => _kpiCard(kpi)),
      ],
    );
  }

  String _dividePoolTarget(String target, int count) {
    if (count <= 0) return target;
    // Try to extract numeric value
    final cleaned = target.replaceAll(RegExp(r'[^0-9.]'), '');
    final v = double.tryParse(cleaned);
    if (v == null || v == 0) return target;
    final divided = v / count;
    if (target.startsWith('Birr')) return _fmtBirr(divided);
    if (target.contains('Accts')) return _fmtAcct(divided);
    return divided.toStringAsFixed(0);
  }

  // ─── Shared helpers ─────────────────────────────────────────────────────────
  Widget _sectionHeader(String title) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF1B365D),
        borderRadius: BorderRadius.circular(6.0),
      ),
      child: Text(
        title,
        style: GoogleFonts.merriweather(
          fontSize: 11.sp,
          fontWeight: FontWeight.w700,
          color: Colors.white,
        ),
      ),
    );
  }
}

// ─── Data models ──────────────────────────────────────────────────────────────
class _MasterIndicator {
  final String name;
  final String branchTarget;
  final Map<String, double> cascades;
  final double branchValue;
  final bool isPool;
  final int nRo;
  final int nCso;
  final bool isCompliance;

  _MasterIndicator({
    required this.name,
    required this.branchTarget,
    required this.cascades,
    required this.branchValue,
    required this.isPool,
    required this.nRo,
    required this.nCso,
    this.isCompliance = false,
  });

  String _fmt(double v, String originalTarget) {
    if (v == 0) return '—';
    if (originalTarget.startsWith('Birr') || originalTarget.contains('Birr')) {
      return _fmtBirr(v);
    }
    if (originalTarget.contains('Accts')) return _fmtAcct(v);
    return v.toStringAsFixed(0);
  }

  String get bmValue {
    final pct = cascades['Branch Manager'] ?? 0.0;
    return '${_fmt(branchValue * pct, branchTarget)} (${_fmtPct(pct)})';
  }

  String get bcsmValue {
    final pct = cascades['Business & Customer Service Manager'] ?? 0.0;
    return '${_fmt(branchValue * pct, branchTarget)} (${_fmtPct(pct)})';
  }

  String get omValue {
    final pct = cascades['Operations Manager'] ?? 0.0;
    return '${_fmt(branchValue * pct, branchTarget)} (${_fmtPct(pct)})';
  }

  String get roValue {
    final pct = cascades['Relationship Officer'] ?? 0.0;
    final poolVal = branchValue * pct;
    final perRo = nRo > 0 ? poolVal / nRo : poolVal;
    return '${_fmt(perRo, branchTarget)} (${_fmtPct(pct)})';
  }

  String get csoValue {
    final pct = cascades['Customer Service Officer'] ?? 0.0;
    final poolVal = branchValue * pct;
    final perCso = nCso > 0 ? poolVal / nCso : poolVal;
    return '${_fmt(perCso, branchTarget)} (${_fmtPct(pct)})';
  }
}

class _KpiCard {
  final String title;
  final String target;
  final String formula;
  final String category;

  const _KpiCard({
    required this.title,
    required this.target,
    required this.formula,
    required this.category,
  });
}
