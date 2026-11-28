import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../services/deposit_performance_service.dart';
import '../../services/supabase_service.dart';
import './deposit_ui.dart';

/// Deposit Performance Dashboard. Opened automatically after a manager
/// confirms a document as the active reference. All data is read from
/// Supabase (active reference + published employee records); nothing is
/// derived from temporary browser state and no figures are invented.
class DepositDashboardScreen extends StatefulWidget {
  final String? successMessage;
  const DepositDashboardScreen({super.key, this.successMessage});

  @override
  State<DepositDashboardScreen> createState() => _DepositDashboardScreenState();
}

class _DepositDashboardScreenState extends State<DepositDashboardScreen> {
  final _svc = DepositPerformanceService.instance;

  bool _loading = true;
  String? _error;
  bool _isManager = false;
  Map<String, dynamic> _ref = {};
  List<Map<String, dynamic>> _rows = [];
  List<Map<String, dynamic>> _employees = [];
  Map<String, dynamic>? _profile;
  String? _profileError;

  String? _employee; // username; null = all employees (managers only)
  String _employeeLabel = 'All Employees';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (widget.successMessage != null && mounted) {
        depSnack(context, widget.successMessage!);
      }
    });
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final access = await _svc.access();
      final mgr = access['is_manager'] == true;
      final ref = await _svc.activeReference();
      List<Map<String, dynamic>> rows;
      List<Map<String, dynamic>> emps = _employees;
      Map<String, dynamic>? profile;
      String? profileError;
      if (mgr) {
        try {
          rows = await _svc.activeReportOverview();
        } catch (e) {
          rows = const [];
          profileError = DepositPerformanceService.friendly(e);
        }
        if (_employees.isEmpty) {
          try {
            emps = await _svc.branchEmployees();
          } catch (e) {
            emps = const [];
            profileError ??= DepositPerformanceService.friendly(e);
          }
        }
        if (_employee != null) {
          rows = rows
              .where(
                (r) =>
                    (r['employee_username'] ?? '').toString().toUpperCase() ==
                    _employee!.toUpperCase(),
              )
              .toList();
        }
      } else {
        rows = const [];
      }
      if (!mgr || _employee != null) {
        try {
          profile = await _svc.employeeProfile(mgr ? _employee : null);
          profileError = null;
        } catch (e) {
          profileError = DepositPerformanceService.friendly(e);
        }
      }
      if (!mounted) return;
      setState(() {
        _isManager = mgr;
        _ref = ref;
        _rows = rows;
        _employees = emps;
        _profile = profile;
        _profileError = profileError;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = DepositPerformanceService.friendly(e);
        _loading = false;
      });
    }
  }

  Future<void> _openEmployeePicker() async {
    final picked = await showModalBottomSheet<_EmpChoice>(
      context: context,
      isScrollControlled: true,
      backgroundColor: DepColors.bg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18.0)),
      ),
      builder: (ctx) => _EmployeePickerSheet(employees: _employees),
    );
    if (picked == null) return;
    setState(() {
      _employee = picked.username;
      _employeeLabel = picked.label;
    });
    _load();
  }

  Future<void> _viewDocument() async {
    final id = _ref['id']?.toString();
    if (id == null) return;
    try {
      final url = await _svc.signedUrl(id);
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (e) {
      if (mounted) {
        depSnack(context, DepositPerformanceService.friendly(e), error: true);
      }
    }
  }

  void _clearFilters() {
    setState(() {
      _employee = null;
      _employeeLabel = 'All Employees';
    });
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final branch = SupabaseService.instance.currentUser?.branch ?? '';
    return Scaffold(
      backgroundColor: DepColors.bg,
      body: Column(
        children: [
          DepHeader(
            title: 'Deposit Performance',
            subtitle: '$branch • Dashboard',
            actions: [
              IconButton(
                icon: const Icon(Icons.refresh_rounded, color: Colors.white),
                onPressed: _load,
              ),
            ],
          ),
          Expanded(
            child: _loading
                ? const Center(
                    child: CircularProgressIndicator(color: DepColors.orange),
                  )
                : _error != null
                ? Center(
                    child: DepEmpty(
                      icon: Icons.error_outline_rounded,
                      message: _error!,
                    ),
                  )
                : RefreshIndicator(
                    color: DepColors.orange,
                    onRefresh: _load,
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(14, 14, 14, 32),
                      children: [
                        _referenceHeader(),
                        const SizedBox(height: 12),
                        if (_ref['exists'] == true || _rows.isNotEmpty) ...[
                          _filters(),
                          const SizedBox(height: 12),
                        ],
                        if (_profile != null || _profileError != null) ...[
                          _profileSection(),
                          const SizedBox(height: 12),
                        ],
                        if (_rows.isEmpty)
                          (_profile != null
                              ? const SizedBox.shrink()
                              : _emptyState())
                        else ...[
                          _summaryCards(),
                          const SizedBox(height: 12),
                          _isManager ? _table() : _ownList(),
                        ],
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  // ── Active reference header ───────────────────────────────────────────────
  Widget _referenceHeader() {
    final exists = _ref['exists'] == true;
    if (!exists) {
      return DepCard(
        child: Column(
          children: [
            const DepEmpty(
              icon: Icons.description_outlined,
              message:
                  'No deposit performance reference document has been uploaded for this branch yet.',
            ),
            if (_isManager)
              ElevatedButton.icon(
                style: depPrimaryButton(),
                onPressed: () => Navigator.of(context).maybePop(),
                icon: const Icon(Icons.upload_file_rounded),
                label: const Text('Go to upload'),
              ),
          ],
        ),
      );
    }
    final fy = (_ref['financial_year'] ?? '').toString();
    return DepCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('ACTIVE REFERENCE', style: DepText.label),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 3,
                ),
                decoration: BoxDecoration(
                  color: DepColors.positive.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(20.0),
                ),
                child: Text(
                  'Active',
                  style: DepText.label.copyWith(color: DepColors.positive),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (_isManager) ...[
            Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: DepColors.navySoft,
                    borderRadius: BorderRadius.circular(12.0),
                  ),
                  child: const Icon(
                    Icons.description_rounded,
                    color: DepColors.navy,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    (_ref['original_filename'] ?? '').toString(),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: DepText.body.copyWith(
                      fontWeight: FontWeight.w800,
                      fontSize: 14,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
          ],
          Wrap(
            spacing: 18,
            runSpacing: 6,
            children: [
              _meta(
                'Performance date',
                _ref['performance_date'] == null
                    ? 'Not specified'
                    : depFormatDate(_ref['performance_date']),
              ),
              _meta('Financial year', fy.isEmpty ? 'Not specified' : fy),
              if (_isManager)
                _meta('Last upload', depFormatDateTime(_ref['uploaded_at'])),
            ],
          ),
          if (_isManager) ...[
            const SizedBox(height: 10),
            OutlinedButton.icon(
              style: depSecondaryButton(),
              onPressed: _viewDocument,
              icon: const Icon(Icons.open_in_new_rounded, size: 18),
              label: const Text('View Document'),
            ),
          ],
        ],
      ),
    );
  }

  Widget _meta(String k, String v) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(k.toUpperCase(), style: DepText.label),
      const SizedBox(height: 2),
      Text(v, style: DepText.body.copyWith(fontWeight: FontWeight.w700)),
    ],
  );

  // ── Filters ───────────────────────────────────────────────────────────────
  Widget _filters() {
    final active = _employee != null;
    return DepCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_isManager) ...[
            InkWell(
              borderRadius: BorderRadius.circular(10.0),
              onTap: _openEmployeePicker,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 13,
                ),
                decoration: BoxDecoration(
                  color: DepColors.orangeSoft,
                  borderRadius: BorderRadius.circular(10.0),
                  border: Border.all(color: DepColors.orange),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.person_search_rounded,
                      color: DepColors.orange,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('EMPLOYEE NAME', style: DepText.label),
                          Text(
                            _employeeLabel,
                            overflow: TextOverflow.ellipsis,
                            style: DepText.body.copyWith(
                              fontWeight: FontWeight.w800,
                              color: DepColors.navy,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Icon(
                      Icons.arrow_drop_down_rounded,
                      color: DepColors.navy,
                    ),
                  ],
                ),
              ),
            ),
            if (active)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: _clearFilters,
                  icon: const Icon(
                    Icons.clear_rounded,
                    size: 18,
                    color: DepColors.orange,
                  ),
                  label: const Text(
                    'Clear selection',
                    style: TextStyle(color: DepColors.orange),
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }

  // ── Selected employee profile (seven fields) ──────────────────────────────
  static const _na = 'Not available';

  String _amount(dynamic v, String cur) {
    final m = Money.fromJson(v);
    return m == null ? _na : '${m.format()} $cur';
  }

  Widget _profileSection() {
    if (_profile == null) {
      return DepCard(
        color: DepColors.navySoft,
        child: Row(
          children: [
            const Icon(Icons.info_outline_rounded, color: DepColors.navy),
            const SizedBox(width: 10),
            Expanded(child: Text(_profileError ?? _na, style: DepText.body)),
          ],
        ),
      );
    }
    final p = _profile!;
    final status = (p['status'] ?? 'ok').toString();
    final statusMsg = status == 'no_active_report'
        ? 'No active deposit performance report is available for this branch.'
        : status == 'report_not_processed'
        ? (_isManager
              ? 'The active report is saved, but its employee rows have not been published yet. Go back to Deposit Performance and tap "Read report & publish employee rows".'
              : 'The active report is saved, but its employee performance data has not yet been published by your Branch Manager.')
        : status == 'employee_not_in_report'
        ? 'Employee data not found in the latest active deposit performance report.'
        : null;
    final cur = (p['currency'] ?? 'ETB').toString();
    final name = (p['employee_name'] ?? '').toString();
    final position = (p['position'] ?? '').toString();
    final mappedCount = p['mapped_accounts_count'] is num
        ? (p['mapped_accounts_count'] as num).toInt()
        : int.tryParse('${p['mapped_accounts_count'] ?? ''}');
    final diff =
        Money.fromJson(p['deposit_diff']) ??
        depDifference(p['todays_deposit'], p['june30_balance']);
    final neg = diff?.isNegative ?? false;
    final targetMoney = Money.fromJson(p['target_plan']);
    final targetText = targetMoney == null
        ? _na
        : '${targetMoney.format()} $cur';
    final monthEndDate = p['month_end_date'];

    Widget tile(String label, Widget value, IconData icon, {Color? accent}) {
      return DepCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 18, color: accent ?? DepColors.orange),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    label.toUpperCase(),
                    style: DepText.label,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            value,
          ],
        ),
      );
    }

    Widget valueText(String t, {bool unavailable = false, Color? color}) {
      return Text(
        t,
        style: unavailable
            ? DepText.muted
            : DepText.number.copyWith(
                fontSize: 17,
                color: color ?? DepColors.navy,
              ),
      );
    }

    final diffWidget = diff == null
        ? valueText(_na, unavailable: true)
        : DepDifferenceText(diff: diff, currency: cur);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (statusMsg != null) ...[
          DepCard(
            color: DepColors.orangeSoft,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.info_outline_rounded, color: DepColors.orange),
                const SizedBox(width: 10),
                Expanded(child: Text(statusMsg, style: DepText.body)),
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],
        DepCard(
          child: Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: DepColors.navySoft,
                  borderRadius: BorderRadius.circular(12.0),
                ),
                child: const Icon(Icons.person_rounded, color: DepColors.navy),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('EMPLOYEE NAME', style: DepText.label),
                    Text(
                      name.isEmpty ? _na : name,
                      style: DepText.h2.copyWith(
                        color: neg ? DepColors.negative : DepColors.navy,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text('POSITION', style: DepText.label),
                    Text(
                      position.isEmpty ? _na : position,
                      style: DepText.body.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        tile(
          'Mapped Accounts',
          mappedCount == null
              ? valueText(_na, unavailable: true)
              : Text(
                  '$mappedCount account${mappedCount == 1 ? '' : 's'}',
                  style: DepText.number.copyWith(color: DepColors.navy),
                ),
          Icons.account_balance_rounded,
          accent: DepColors.navy,
        ),
        const SizedBox(height: 10),
        LayoutBuilder(
          builder: (context, c) {
            final cols = c.maxWidth > 700 ? 4 : 2;
            const gap = 10.0;
            final w = (c.maxWidth - gap * (cols - 1)) / cols;
            Widget s(Widget x) => SizedBox(width: w, child: x);
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                s(
                  tile(
                    "Today's Deposit",
                    valueText(
                      _amount(p['todays_deposit'], cur),
                      unavailable: Money.fromJson(p['todays_deposit']) == null,
                    ),
                    Icons.savings_rounded,
                  ),
                ),
                s(
                  tile(
                    'Deposit Diff (Today vs. June 30)',
                    diffWidget,
                    neg
                        ? Icons.trending_down_rounded
                        : Icons.trending_up_rounded,
                    accent: neg ? DepColors.negative : DepColors.positive,
                  ),
                ),
                s(
                  tile(
                    monthEndDate == null
                        ? 'Month-End Balance'
                        : 'Month-End Balance (${depFormatDate(monthEndDate)})',
                    valueText(
                      _amount(p['month_end_balance'], cur),
                      unavailable:
                          Money.fromJson(p['month_end_balance']) == null,
                    ),
                    Icons.event_available_rounded,
                    accent: DepColors.navy,
                  ),
                ),
                s(
                  tile(
                    'Target Plan',
                    valueText(targetText, unavailable: targetMoney == null),
                    Icons.flag_rounded,
                  ),
                ),
              ],
            );
          },
        ),
      ],
    );
  }

  // ── Empty state (no verified structured data) ─────────────────────────────
  Widget _emptyState() {
    final hasRef = _ref['exists'] == true;
    final msg = !hasRef
        ? 'No active deposit performance report is available for this branch yet.'
        : hasRef
        ? 'Your deposit performance reference has been saved successfully. Employee-level performance details will appear when verified performance data is available.'
        : 'Employee-level performance details will appear once a reference is active and verified data is available.';
    return DepCard(
      color: DepColors.navySoft,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.info_outline_rounded, color: DepColors.navy),
          const SizedBox(width: 10),
          Expanded(child: Text(msg, style: DepText.body)),
        ],
      ),
    );
  }

  // ── Summary cards (computed from real rows only) ──────────────────────────
  Widget _summaryCards() {
    // Latest record per employee so the cards reflect each person once.
    final latest = <String, Map<String, dynamic>>{};
    for (final r in _rows) {
      final key = (r['employee_username'] ?? 'me').toString();
      final cur = latest[key];
      if (cur == null ||
          (r['performance_date'] ?? '').toString().compareTo(
                (cur['performance_date'] ?? '').toString(),
              ) >
              0) {
        latest[key] = r;
      }
    }
    var below = 0, above = 0, unchanged = 0;
    Money total = Money.zero;
    var totalCount = 0;
    for (final r in latest.values) {
      final d = depDifference(
        r['deposit_balance'],
        r['june30_balance'],
        r['difference'],
      );
      if (d != null) {
        if (d.isNegative) {
          below++;
        } else if (d.isZero) {
          unchanged++;
        } else {
          above++;
        }
      }
      final dep = Money.fromJson(r['deposit_balance']);
      if (dep != null) {
        total = total + dep;
        totalCount++;
      }
    }
    final cur = (_rows.first['currency'] ?? 'ETB').toString();
    return LayoutBuilder(
      builder: (context, c) {
        final cols = c.maxWidth > 900 ? 5 : 2;
        const gap = 10.0;
        final cw = (c.maxWidth - gap * (cols - 1)) / cols;
        Widget s(Widget w) => SizedBox(width: cw, child: w);
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            if (_isManager)
              s(
                DepStat(
                  label: 'Employees with data',
                  value: '${latest.length}',
                  icon: Icons.groups_rounded,
                ),
              ),
            s(
              DepStat(
                label: _isManager ? 'Latest balances total' : 'Latest balance',
                value: totalCount == 0 ? 'Unavailable' : total.format(),
                icon: Icons.account_balance_wallet_rounded,
                accent: DepColors.orange,
              ),
            ),
            s(
              DepStat(
                label: 'Below June 30',
                value: '$below',
                icon: Icons.trending_down_rounded,
                accent: DepColors.negative,
                valueColor: below > 0 ? DepColors.negative : null,
              ),
            ),
            s(
              DepStat(
                label: 'Above June 30',
                value: '$above',
                icon: Icons.trending_up_rounded,
                accent: DepColors.positive,
              ),
            ),
            s(
              DepStat(
                label: 'Unchanged',
                value: '$unchanged',
                icon: Icons.drag_handle_rounded,
              ),
            ),
            if (cur.isNotEmpty && totalCount > 0)
              s(
                DepStat(
                  label: 'Currency',
                  value: cur,
                  icon: Icons.payments_rounded,
                ),
              ),
          ],
        );
      },
    );
  }

  // ── Manager table ─────────────────────────────────────────────────────────
  Widget _table() {
    final head = DepText.label.copyWith(color: Colors.white);
    return DepCard(
      padding: EdgeInsets.zero,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14.0),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 760),
            child: Column(
              children: [
                Container(
                  color: DepColors.navy,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 12,
                  ),
                  child: Row(
                    children: [
                      SizedBox(width: 40, child: Text('NO.', style: head)),
                      SizedBox(
                        width: 190,
                        child: Text('EMPLOYEE NAME', style: head),
                      ),
                      SizedBox(
                        width: 110,
                        child: Text('PERFORMANCE DATE', style: head),
                      ),
                      SizedBox(
                        width: 130,
                        child: Text('DEPOSIT BALANCE', style: head),
                      ),
                      SizedBox(
                        width: 130,
                        child: Text('JUNE 30 BALANCE', style: head),
                      ),
                      SizedBox(
                        width: 160,
                        child: Text('DIFF. TODAY VS JUNE 30', style: head),
                      ),
                    ],
                  ),
                ),
                ...List.generate(_rows.length, (i) {
                  final r = _rows[i];
                  final diff = depDifference(
                    r['deposit_balance'],
                    r['june30_balance'],
                    r['difference'],
                  );
                  final neg = diff?.isNegative ?? false;
                  final cur = (r['currency'] ?? 'ETB').toString();
                  final dep = Money.fromJson(r['deposit_balance']);
                  final base = Money.fromJson(r['june30_balance']);
                  return Container(
                    decoration: BoxDecoration(
                      color: i.isEven ? Colors.white : const Color(0xFFFAFBFE),
                      border: const Border(
                        bottom: BorderSide(color: DepColors.line),
                      ),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 12,
                    ),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 40,
                          child: Text('${i + 1}', style: DepText.muted),
                        ),
                        SizedBox(
                          width: 190,
                          child: Text(
                            (r['employee_name'] ?? r['employee_username'] ?? '')
                                .toString(),
                            overflow: TextOverflow.ellipsis,
                            style: DepText.body.copyWith(
                              fontWeight: FontWeight.w700,
                              color: neg ? DepColors.negative : DepColors.text,
                            ),
                          ),
                        ),
                        SizedBox(
                          width: 110,
                          child: Text(
                            depFormatDate(r['performance_date']),
                            style: DepText.body,
                          ),
                        ),
                        SizedBox(
                          width: 130,
                          child: Text(
                            dep == null
                                ? 'Unavailable'
                                : '${dep.format()} $cur',
                            style: DepText.number,
                          ),
                        ),
                        SizedBox(
                          width: 130,
                          child: Text(
                            base == null
                                ? 'Unavailable'
                                : '${base.format()} $cur',
                            style: DepText.number,
                          ),
                        ),
                        SizedBox(
                          width: 160,
                          child: DepDifferenceText(diff: diff, currency: cur),
                        ),
                      ],
                    ),
                  );
                }),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ── Employee: own records only ────────────────────────────────────────────
  Widget _ownList() {
    final name = SupabaseService.instance.currentUser?.fullName ?? '';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('My records', style: DepText.h2),
        const SizedBox(height: 8),
        ..._rows.map((r) {
          final diff = depDifference(
            r['deposit_balance'],
            r['june30_balance'],
            r['difference'],
          );
          final neg = diff?.isNegative ?? false;
          final cur = (r['currency'] ?? 'ETB').toString();
          final dep = Money.fromJson(r['deposit_balance']);
          final base = Money.fromJson(r['june30_balance']);
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: DepCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    style: DepText.body.copyWith(
                      fontWeight: FontWeight.w700,
                      color: neg ? DepColors.negative : DepColors.text,
                    ),
                  ),
                  Text(
                    depFormatDate(r['performance_date']),
                    style: DepText.muted,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Deposit: ${dep == null ? 'Unavailable' : '${dep.format()} $cur'}',
                    style: DepText.number,
                  ),
                  Text(
                    'June 30: ${base == null ? 'Unavailable' : '${base.format()} $cur'}',
                    style: DepText.number,
                  ),
                  const SizedBox(height: 2),
                  DepDifferenceText(diff: diff, currency: cur),
                ],
              ),
            ),
          );
        }),
      ],
    );
  }
}

class _EmpChoice {
  final String? username; // null = All Employees
  final String label;
  const _EmpChoice(this.username, this.label);
}

/// Searchable employee selector. The list comes from dep_branch_employees,
/// which the server only returns to authorized managers of that branch.
class _EmployeePickerSheet extends StatefulWidget {
  final List<Map<String, dynamic>> employees;
  const _EmployeePickerSheet({required this.employees});

  @override
  State<_EmployeePickerSheet> createState() => _EmployeePickerSheetState();
}

class _EmployeePickerSheetState extends State<_EmployeePickerSheet> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final seen = <String>{};
    final list = widget.employees.where((e) {
      final u = (e['username'] ?? '').toString();
      if (u.isEmpty || !seen.add(u.toUpperCase())) return false;
      if (_q.isEmpty) return true;
      final hay = '${e['full_name']} ${e['staff_id'] ?? ''}'.toLowerCase();
      return hay.contains(_q.toLowerCase());
    }).toList();
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.7,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: TextField(
                autofocus: true,
                onChanged: (v) => setState(() => _q = v.trim()),
                decoration: InputDecoration(
                  hintText: 'Search employee name or ID',
                  prefixIcon: const Icon(Icons.search_rounded),
                  isDense: true,
                  filled: true,
                  fillColor: Colors.white,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10.0),
                  ),
                ),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.groups_rounded, color: DepColors.navy),
              title: Text(
                'All Employees',
                style: DepText.body.copyWith(fontWeight: FontWeight.w800),
              ),
              onTap: () => Navigator.pop(
                context,
                const _EmpChoice(null, 'All Employees'),
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: list.isEmpty
                  ? const DepEmpty(
                      icon: Icons.search_off_rounded,
                      message: 'No matching employees.',
                    )
                  : ListView.separated(
                      itemCount: list.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (_, i) {
                        final e = list[i];
                        final id = (e['staff_id'] ?? '').toString();
                        final label =
                            '${e['full_name']}${id.isEmpty ? '' : ' ($id)'}';
                        return ListTile(
                          leading: const Icon(
                            Icons.person_rounded,
                            color: DepColors.orange,
                          ),
                          title: Text(label, style: DepText.body),
                          onTap: () => Navigator.pop(
                            context,
                            _EmpChoice(e['username'].toString(), label),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
