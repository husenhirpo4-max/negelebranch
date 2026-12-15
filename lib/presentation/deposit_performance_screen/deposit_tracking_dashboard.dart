import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image/image.dart' as img;

import '../../services/deposit_performance_service.dart';
import '../../services/supabase_service.dart';
import './deposit_capture_io.dart'
    if (dart.library.js_interop) './deposit_capture_web.dart';
import './deposit_file_io.dart'
    if (dart.library.js_interop) './deposit_file_web.dart';
import './deposit_below_baseline_panel.dart';
import './deposit_customer_panel.dart';
import './deposit_depositor_analysis.dart';
import './deposit_employee_customers_table.dart';
import './deposit_table.dart';
import './deposit_ui.dart';

const Color kAibOrange = DepColors.orange;
const Color kAibBlue = DepColors.navy;

/// AIB Employee Performance & Deposit Tracking Dashboard (managers).
/// Every figure comes from the latest published report of the manager's
/// authorized branch. KPI values are aggregates of the visible rows only;
/// a missing value is never treated as zero.
class DepositTrackingDashboard extends StatefulWidget {
  const DepositTrackingDashboard({super.key});

  @override
  State<DepositTrackingDashboard> createState() =>
      _DepositTrackingDashboardState();
}

class _DepositTrackingDashboardState extends State<DepositTrackingDashboard> {
  final _svc = DepositPerformanceService.instance;

  bool _loading = true;
  bool _capturing = false;
  String? _error;
  Map<String, dynamic> _ref = {};
  List> _all = [];

  String? _branch; // selected branch (single authorized branch for managers)
  String? _employee; // employee key = Employee ID|Branch; null = all employees

  List> _customers = [];
  Map<String, dynamic> _customerReport = {};
  bool _customersLoading = false;
  String? _customerError;
  String _customerMatchedBy = '';

  // Live view of the customer table (after the user's filters + sorting).
  // Both the screenshot and selection-based CSV export use this so it matches
  // the exact rows currently selected/filtered on screen.
  List> _customerView = [];
  String _customerViewNote = '';

  // Every customer record of the active report (branch-restricted by the
  // server). Source of truth for the selectable 4th KPI metric.
  List> _allCustomers = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// Stable key from the report row: Employee ID + Branch (never name alone).
  static String _keyOf(Map<String, dynamic> r) {
    final id = (r['employee_staff_id'] ?? '').toString().trim().toUpperCase();
    final br = (r['branch_raw'] ?? '').toString().trim().toUpperCase();
    if (id.isEmpty) {
      return 'NAME:${(r['employee_name'] ?? r['employee_username'] ?? '').toString().trim().toUpperCase()}|$br';
    }
    return '$id|$br';
  }

  Future<void> _loadCustomers() async {
    final key = _employee;
    if (key == null) {
      setState(() {
        _customers = [];
        _customerError = null;
      });
      return;
    }
    final row = _all.where((r) => _keyOf(r) == key).toList();
    final sid = row.isEmpty
        ? null
        : (row.first['employee_staff_id'] ?? '').toString().trim();
    final ename = row.isEmpty
        ? null
        : (row.first['employee_name'] ?? '').toString().trim();
    if ((sid == null || sid.isEmpty) && (ename == null || ename.isEmpty)) {
      setState(() {
        _customers = [];
        _customerError = null;
      });
      return;
    }
    setState(() {
      _customersLoading = true;
      _customerError = null;
    });
    try {
      final res = await _svc.employeeCustomers(
        employeeStaffId: sid,
        employeeName: ename,
      );
      if (!mounted || _employee != key) return;
      // The server already restricts rows to the manager's authorized branch,
      // the active report and this employee (normalized ID, then name).
      final list = ((res['rows'] as List?) ?? const [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      setState(() {
        _customers = list;
        _customerMatchedBy = (res['matched_by'] ?? '').toString();
        _customerReport = Map<String, dynamic>.from(
          (res['report'] as Map?) ?? const {},
        );
        _customersLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _customerError = DepositPerformanceService.friendly(e);
        _customersLoading = false;
      });
    }
  }

  Future<void> _loadAllCustomers() async {
    try {
      final res = await _svc.activeCustomerRows();
      if (!mounted) return;
      setState(() {
        _allCustomers = ((res['rows'] as List?) ?? const [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _allCustomers = []);
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        _svc.activeReference(),
        _svc.activeReportOverviewFull(),
      ]);
      if (!mounted) return;
      final rows = List>.from(
        results[1] as List>,
      );
      // Employees present in the customer file but missing from the published
      // overview (e.g. unmatched summary row) are appended, never duplicated.
      // Dedupe on Employee ID alone (falling back to name) so a differing
      // branch label between the summary and customer rows cannot hide or
      // duplicate an employee.
      try {
        final extra = await _svc.overviewMissingEmployees();
        String idOnly(Map<String, dynamic> r) {
          final id = (r['employee_staff_id'] ?? '')
              .toString()
              .replaceAll(RegExp(r'[^A-Za-z0-9]'), '')
              .toUpperCase();
          if (id.isNotEmpty) return 'ID:$id';
          final nm = (r['employee_name'] ?? r['employee_username'] ?? '')
              .toString()
              .replaceAll(RegExp(r'[^A-Za-z0-9]'), '')
              .toUpperCase();
          return 'NAME:$nm';
        }

        final have = rows.map(idOnly).toSet();
        for (final e in extra) {
          if (have.add(idOnly(e))) rows.add(e);
        }
      } catch (_) {
        // Function not available yet: keep the existing list unchanged.
      }
      if (!mounted) return;
      final branchName = SupabaseService.instance.currentUser?.branch ?? '';
      setState(() {
        _ref = results[0] as Map<String, dynamic>;
        _all = rows;
        _branch ??= branchName.isEmpty ? null : branchName;
        if (_employee != null && !rows.any((r) => _keyOf(r) == _employee)) {
          _employee = null;
        }
        _loading = false;
      });
      _loadCustomers();
      _loadAllCustomers();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = DepositPerformanceService.friendly(e);
        _loading = false;
      });
    }
  }

  List> get _rows => _employee == null
      ? _all
      : _all.where((r) => _keyOf(r) == _employee).toList();

  // ── Aggregates (null-aware: missing values are skipped, never zero) ──────
  Money? _sum(List> rows, String key) {
    Money? total;
    for (final r in rows) {
      final m = Money.fromJson(r[key]);
      if (m == null) continue;
      total = total == null ? m : total + m;
    }
    return total;
  }

  int? _sumMapped(List> rows) {
    int? total;
    for (final r in rows) {
      final v = r['mapped_accounts_count'];
      final n = v is num ? v.toInt() : int.tryParse('${v ?? ''}');
      if (n == null) continue;
      total = (total ?? 0) + n;
    }
    return total;
  }

  /// Removes repeated source rows for the same employee (Employee ID + Branch).
  List> _uniqueByEmployee(
    List> rows,
  ) {
    final seen = <String>{};
    final out = >[];
    for (final r in rows) {
      if (seen.add(_keyOf(r))) out.add(r);
    }
    return out;
  }

  String _avgMapped(List> rows) {
    var n = 0;
    var t = 0;
    for (final r in rows) {
      final v = r['mapped_accounts_count'];
      final x = v is num ? v.toInt() : int.tryParse('${v ?? ''}');
      if (x == null) continue;
      n++;
      t += x;
    }
    return n == 0 ? depNA : (t / n).toStringAsFixed(1);
  }

  // ── Selectable 4th KPI metric ────────────────────────────────────────────
  static const String _mAvg = 'AVG Mapped Account';
  static const String _mYday = 'Outstanding Deposit-Yesterday';
  static const String _mToday = 'Outstanding Deposit_Today';
  static const String _mDiffY = 'Deposit Difference Today_vs_Yesterday';
  static const String _mJune = 'Account Junebalance';
  static const String _mDiffJ = 'Deposit Difference Today_vs_June30';
  static const String _mMonthEnd = 'Account Balance AtMonthEnd';
  static const String _mTarget = 'Target Plan';
  static const List<String> _metricOptions = [
    _mAvg,
    _mYday,
    _mToday,
    _mDiffY,
    _mJune,
    _mDiffJ,
    _mMonthEnd,
    _mTarget,
  ];
  String _metric = _mAvg;

  /// Customer-level records in scope of the current Employee filter, with
  /// repeated source rows removed (same employee + account + customer).
  List> _scopedCustomers() {
    final ids = _uniqueByEmployee(_rows)
        .map(
          (r) => (r['employee_staff_id'] ?? '').toString().trim().toUpperCase(),
        )
        .where((s) => s.isNotEmpty)
        .toSet();
    final seen = <String>{};
    final out = >[];
    for (final c in _allCustomers) {
      final eid = (c['employee_staff_id'] ?? '')
          .toString()
          .trim()
          .toUpperCase();
      if (_employee != null && !ids.contains(eid)) continue;
      final acc = (c['account_number'] ?? '').toString().trim().toUpperCase();
      final nm = (c['customer_name'] ?? '').toString().trim().toUpperCase();
      // Rows without an account number cannot be matched as duplicates.
      final k = acc.isEmpty ? 'ROW:${c['id']}' : '$eid|$acc|$nm';
      if (seen.add(k)) out.add(c);
    }
    return out;
  }

  /// Title + value (+ negative flag) of the selectable metric card.
  ({String caption, String value, bool negative}) _metricCard(
    List> rows,
  ) {
    final cust = _scopedCustomers();
    final useCust = cust.isNotEmpty;
    final uniq = _uniqueByEmployee(rows);

    // Customer field name differs from the employee-level column for Today.
    Money? total(String empKey, String custKey) =>
        useCust ? _sum(cust, custKey) : _sum(uniq, empKey);

    ({String caption, String value, bool negative}) money(
      String caption,
      Money? m,
    ) => (
      caption: caption,
      value: m?.format() ?? depNA,
      negative: m?.isNegative ?? false,
    );

    switch (_metric) {
      case _mYday:
        return money(
          '(4) OUTSTANDING DEPOSIT-YESTERDAY',
          total('yesterday_deposit', 'yesterday_deposit'),
        );
      case _mToday:
        return money(
          '(4) OUTSTANDING DEPOSIT_TODAY',
          total('deposit_balance', 'deposit_today'),
        );
      case _mDiffY:
        return money(
          '(4) DEPOSIT DIFFERENCE TODAY_VS_YESTERDAY',
          total('diff_vs_yesterday', 'diff_vs_yesterday'),
        );
      case _mJune:
        return money(
          '(4) ACCOUNT JUNEBALANCE',
          total('june30_balance', 'june30_balance'),
        );
      case _mDiffJ:
        return money(
          '(4) DEPOSIT DIFFERENCE TODAY_VS_JUNE30',
          total('diff_vs_june30', 'diff_vs_june30'),
        );
      case _mMonthEnd:
        return money(
          '(4) ACCOUNT BALANCE ATMONTHEND',
          total('month_end_balance', 'month_end_balance'),
        );
      case _mTarget:
        return money('(4) TARGET PLAN', total('target_plan', 'target_plan'));
      case _mAvg:
      default:
        if (useCust) {
          // Distinct accounts per employee, averaged across employees.
          final perEmp = <String, Set<String>>{};
          for (final c in cust) {
            final eid = (c['employee_staff_id'] ?? '')
                .toString()
                .trim()
                .toUpperCase();
            final acc = (c['account_number'] ?? '').toString().trim();
            if (eid.isEmpty || acc.isEmpty) continue;
            perEmp.putIfAbsent(eid, () => <String>{}).add(acc.toUpperCase());
          }
          if (perEmp.isNotEmpty) {
            final t = perEmp.values.fold<int>(0, (a, s) => a + s.length);
            return (
              caption: '(4) AVG MAPPED ACCOUNTS',
              value: (t / perEmp.length).toStringAsFixed(1),
              negative: false,
            );
          }
        }
        return (
          caption: '(4) AVG MAPPED ACCOUNTS',
          value: _avgMapped(uniq),
          negative: false,
        );
    }
  }

  // ── Full-dashboard capture ───────────────────────────────────────────────
  // Renders the ENTIRE dashboard (filters, KPIs, employee table and the
  // full customer table with the active filters + sorting) in a hidden 1x1
  // clipped layer as a
  // stack of independent segments, each captured with a public toImage() call
  // and stitched into one PNG. Chunking the customer rows keeps every bitmap
  // within GPU limits, so no row or column is ever clipped or dropped.
  static const int _captureChunk = 120; // customer rows per segment

  Future<void> _capture() async {
    if (_capturing || _rows.isEmpty) return;
    setState(() => _capturing = true);
    OverlayEntry? entry;
    try {
      final width = [
        DepTable.total + 48,
        DepCustomerPanel.tableWidth + 48,
        1400.0,
      ].reduce((a, b) => a > b ? a : b);

      final custRows = _employee == null
          ? const >[]
          : List>.from(_customerView);
      final chunks = <List>>[];
      for (var i = 0; i < custRows.length; i += _captureChunk) {
        final end = (i + _captureChunk > custRows.length)
            ? custRows.length
            : i + _captureChunk;
        chunks.add(custRows.sublist(i, end));
      }

      final topKey = GlobalKey();
      final chunkKeys = List.generate(chunks.length, (_) => GlobalKey());
      final footKey = GlobalKey();

      Widget seg(GlobalKey k, Widget child) => RepaintBoundary(
        key: k,
        child: Material(
          color: const Color(0xFFEEF1F8),
          child: MediaQuery(
            data: MediaQuery.of(context).copyWith(
              size: Size(width, 2000),
              textScaler: TextScaler.noScaling,
            ),
            child: child,
          ),
        ),
      );

      entry = OverlayEntry(
        builder: (_) => Positioned(
          left: 0,
          top: 0,
          width: 1,
          height: 1,
          child: IgnorePointer(
            child: ClipRect(
              child: OverflowBox(
                alignment: Alignment.topLeft,
                minWidth: width,
                maxWidth: width,
                minHeight: 0,
                maxHeight: double.infinity,
                child: SizedBox(
                  width: width,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      seg(topKey, _captureTop(width)),
                      for (var i = 0; i < chunks.length; i++)
                        seg(
                          chunkKeys[i],
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 24),
                            child: DepCustomerPanel(
                              key: ValueKey('cap-$i'),
                              rows: chunks[i],
                              expandAll: true,
                              showHeading: i == 0,
                              totalCount: custRows.length,
                              viewNote: i == 0 ? _customerViewNote : '',
                            ),
                          ),
                        ),
                      seg(
                        footKey,
                        Padding(
                          padding: const EdgeInsets.all(16),
                          child: Center(
                            child: Text(
                              'Performance Data | AIB | © ${DateTime.now().year}',
                              style: DepText.muted,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      Overlay.of(context).insert(entry);
      // Let fonts load and the full tree lay out and paint before capturing.
      await Future.delayed(const Duration(milliseconds: 1200));
      await WidgetsBinding.instance.endOfFrame;
      await WidgetsBinding.instance.endOfFrame;

      final keys = <GlobalKey>[topKey, ...chunkKeys, footKey];
      var totalH = 0.0;
      final boundaries = <RenderRepaintBoundary>[];
      for (final k in keys) {
        final b =
            k.currentContext?.findRenderObject() as RenderRepaintBoundary?;
        if (b == null) throw StateError('Dashboard not rendered.');
        boundaries.add(b);
        totalH += b.size.height;
      }

      // High resolution (3x) by default; only lowered when the stitched bitmap
      // would exceed memory limits. Content is never dropped.
      var ratio = 3.0;
      while ((width * ratio) * (totalH * ratio) > 220000000 && ratio > 1.0) {
        ratio -= 0.25;
      }
      while (width * ratio > 16000 && ratio > 1.0) {
        ratio -= 0.25;
      }

      Uint8List png;
      if (boundaries.length == 1) {
        final image = await boundaries.first.toImage(pixelRatio: ratio);
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        image.dispose();
        if (data == null) throw StateError('Could not encode image.');
        png = data.buffer.asUint8List();
      } else {
        final outW = (width * ratio).round();
        final outH = (totalH * ratio).ceil() + boundaries.length;
        final canvasImg = img.Image(width: outW, height: outH, numChannels: 4);
        img.fill(canvasImg, color: img.ColorRgba8(238, 241, 248, 255));
        var yPx = 0;
        for (final b in boundaries) {
          final tile = await b.toImage(pixelRatio: ratio);
          final bd = await tile.toByteData(format: ui.ImageByteFormat.rawRgba);
          final tw = tile.width;
          final th = tile.height;
          tile.dispose();
          if (bd == null) throw StateError('Could not read image slice.');
          final slice = img.Image.fromBytes(
            width: tw,
            height: th,
            bytes: bd.buffer,
            numChannels: 4,
          );
          img.compositeImage(canvasImg, slice, dstX: 0, dstY: yPx);
          yPx += th;
        }
        png = Uint8List.fromList(img.encodePng(canvasImg));
      }

      final stamp = DateTime.now().millisecondsSinceEpoch;
      await depSaveImage(png, 'AIB_Deposit_Dashboard_$stamp.png');
      if (mounted) depSnack(context, 'Full dashboard image ready.');
    } catch (e) {
      if (mounted) {
        depSnack(context, 'Screenshot failed. Please try again.', error: true);
      }
    } finally {
      entry?.remove();
      if (mounted) setState(() => _capturing = false);
    }
  }

  /// Everything above the customer table for the screenshot.
  Widget _captureTop(double width) {
    const pad = 24.0;
    final rows = _rows;
    final cur = rows.isNotEmpty
        ? (rows.first['currency'] ?? 'ETB').toString()
        : 'ETB';
    return Padding(
      padding: const EdgeInsets.fromLTRB(pad, pad, pad, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _captureHeader(),
          const SizedBox(height: 12),
          _filters(true),
          const SizedBox(height: 12),
          _kpis(rows, cur, width - pad * 2),
          const SizedBox(height: 12),
          _tableCard(rows, true),
        ],
      ),
    );
  }

  // ── UI ───────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: DepColors.bg,
      body: Column(
        children: [
          _banner(),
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
                    child: LayoutBuilder(
                      builder: (context, c) => SingleChildScrollView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        child: _dashboardBody(
                          forCapture: false,
                          width: c.maxWidth,
                        ),
                      ),
                    ),
                  ),
          ),
          if (!_loading && _error == null && _all.isNotEmpty) _bottomBar(),
        ],
      ),
    );
  }

  Widget _roundAction({
    required IconData icon,
    required Color color,
    required String tooltip,
    required VoidCallback? onPressed,
    bool busy = false,
  }) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onPressed,
        child: Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            color: onPressed == null ? color.withValues(alpha: 0.4) : color,
            shape: BoxShape.circle,
          ),
          child: busy
              ? const Padding(
                  padding: EdgeInsets.all(13),
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : Icon(icon, color: Colors.white, size: 24),
        ),
      ),
    );
  }

  Widget _banner() {
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: DepColors.line)),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(4, 8, 12, 10),
          child: Row(
            children: [
              IconButton(
                icon: const Icon(
                  Icons.arrow_back_rounded,
                  color: DepColors.navy,
                ),
                onPressed: () => Navigator.of(context).maybePop(),
              ),
              Expanded(
                child: Text(
                  'AIB | EMPLOYEE PERFORMANCE &\nDEPOSIT TRACKING DASHBOARD',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: DepColors.navy,
                    height: 1.25,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              _roundAction(
                icon: Icons.refresh_rounded,
                color: kAibOrange,
                tooltip: 'Refresh',
                onPressed: _load,
              ),
              const SizedBox(width: 8),
              _roundAction(
                icon: Icons.photo_camera_rounded,
                color: const Color(0xFF1E88E5),
                tooltip: 'Download full dashboard screenshot',
                onPressed: (_rows.isEmpty || _capturing) ? null : _capture,
                busy: _capturing,
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Bottom bar: Performance Insights + Export ────────────────────────────
  Widget _bottomBar() {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: DepColors.line)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          child: Row(
            children: [
              Expanded(
                flex: 5,
                child: InkWell(
                  borderRadius: BorderRadius.circular(14.0),
                  onTap: _rows.isEmpty ? null : _showInsights,
                  child: Container(
                    height: 48,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(
                      color: DepColors.navySoft,
                      borderRadius: BorderRadius.circular(14.0),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.bar_chart_rounded,
                          color: DepColors.navy,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Performance Insights',
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: DepColors.navy,
                            ),
                          ),
                        ),
                        const Icon(
                          Icons.chevron_right_rounded,
                          color: DepColors.navy,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 3,
                child: PopupMenuButton<String>(
                  enabled: _rows.isNotEmpty,
                  onSelected: (v) {
                    if (v == 'csv') _exportCsv();
                    if (v == 'png') _capture();
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(
                      value: 'csv',
                      child: Text('Export table (CSV)'),
                    ),
                    PopupMenuItem(
                      value: 'png',
                      child: Text('Full dashboard image (PNG)'),
                    ),
                  ],
                  child: Container(
                    height: 48,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(
                      color: kAibOrange,
                      borderRadius: BorderRadius.circular(14.0),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(
                          Icons.file_download_outlined,
                          color: Colors.white,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'Export',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                        const Icon(
                          Icons.keyboard_arrow_down_rounded,
                          color: Colors.white,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _csvCell(Object? v) {
    final s = (v ?? '').toString();
    return (s.contains(',') || s.contains('"') || s.contains('\n'))
        ? '"${s.replaceAll('"', '""')}"'
        : s;
  }

  Future<void> _exportCsv() async {
    final hasCustomerSelection = _employee != null && _customerView.isNotEmpty;
    try {
      final stamp = DateTime.now().millisecondsSinceEpoch;
      if (hasCustomerSelection) {
        final rows = _customerView;
        const head = [
          'Customer Name',
          'Account Number',
          'Deposit Today',
          'June 30 Balance',
          'Difference vs June 30',
          'Employee ID',
          'Employee Name',
          'Branch',
        ];
        final sb = StringBuffer('\uFEFF${head.map(_csvCell).join(',')}\r\n');
        for (final r in rows) {
          final custName =
              r['customer_name'] ?? r['account_holder'] ?? r['name'] ?? '';
          final acctNo =
              r['account_number'] ?? r['acct_no'] ?? r['account_no'] ?? '';
          final depToday =
              r['deposit_today'] ??
              r['deposit_balance'] ??
              r['current_balance'] ??
              '';
          final june30 = r['june30_balance'] ?? r['baseline_balance'] ?? '';
          final diff = r['diff_vs_june30'] ??
              depDifference(depToday, june30, r['difference'])
                  ?.format(signed: true) ??
              '';
          final empId = r['employee_staff_id'] ?? r['staff_id'] ?? '';
          final empName = r['employee_name'] ?? r['employee_username'] ?? '';
          final br = r['branch_raw'] ?? _branch ?? '';

          sb.write(
            '${[
              custName,
              acctNo,
              depToday,
              june30,
              diff,
              empId,
              empName,
              br,
            ].map(_csvCell).join(',')}\r\n',
          );
        }

        await depSaveFile(
          Uint8List.fromList(utf8.encode(sb.toString())),
          'AIB_Deposit_Selected_Customers_$stamp.csv',
          'text/csv',
        );
        if (mounted) {
          depSnack(context, 'Exported ${rows.length} selected customer rows.');
        }
        return;
      }

      final rows = _uniqueByEmployee(_rows);
      if (rows.isEmpty) {
        if (mounted) {
          depSnack(
            context,
            'No rows in current selection to export.',
            error: true,
          );
        }
        return;
      }
      const head = [
        'Employee ID',
        'Employee Name',
        'Number Of Mapped Account',
        'Outstanding Deposit_Today',
        'Deposit Difference Today_Vs_Yesterday',
        'Account Junebalance',
        'Deposit Difference Today_vs_June30',
        'Account Balance AtMonthEnd',
        'Target Plan',
      ];
      const keys = [
        'employee_staff_id',
        'employee_name',
        'mapped_accounts_count',
        'deposit_balance',
        'diff_vs_yesterday',
        'june30_balance',
        'diff_vs_june30',
        'month_end_balance',
        'target_plan',
      ];
      final sb = StringBuffer('\uFEFF${head.map(_csvCell).join(',')}\r\n');
      for (final r in rows) {
        sb.write(
          '${keys.map((k) => _csvCell(k == 'employee_name' ? (r[k] ?? r['employee_username']) : r[k])).join(',')}\r\n',
        );
      }
      await depSaveFile(
        Uint8List.fromList(utf8.encode(sb.toString())),
        'AIB_Deposit_Employees_$stamp.csv',
        'text/csv',
      );
      if (mounted) {
        depSnack(context, 'Exported ${rows.length} employee rows.');
      }
    } catch (e) {
      if (mounted) {
        depSnack(context, 'Export failed: $e', error: true);
      }
    }
  }

  // ── Performance insights (computed from the visible real rows only) ──────
  void _showInsights() {
    final rows = _uniqueByEmployee(_rows);
    final withDiff =
        rows
            .map((r) => (r: r, d: Money.fromJson(r['diff_vs_june30'])))
            .where((e) => e.d != null)
            .toList()
          ..sort((a, b) => b.d!.approx.compareTo(a.d!.approx));
    final up = withDiff.where((e) => !e.d!.isNegative && !e.d!.isZero).length;
    final down = withDiff.where((e) => e.d!.isNegative).length;
    String nm(Map<String, dynamic> r) =>
        (r['employee_name'] ?? r['employee_username'] ?? '').toString();

    Widget line(String label, String value, {Color? color}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Expanded(child: Text(label, style: DepText.body)),
          Text(
            value,
            style: DepText.number.copyWith(
              color: color ?? DepColors.text,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18.0)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Performance Insights', style: DepText.h2),
              const SizedBox(height: 8),
              if (withDiff.isEmpty)
                Text(
                  'No deposit difference vs June 30 is available in the report.',
                  style: DepText.muted,
                )
              else ...[
                line(
                  'Employees above June 30',
                  '$up',
                  color: DepColors.positive,
                ),
                line(
                  'Employees below June 30',
                  '$down',
                  color: DepColors.negative,
                ),
                const Divider(height: 18),
                line(
                  'Highest increase: ${nm(withDiff.first.r)}',
                  withDiff.first.d!.format(signed: true),
                  color: withDiff.first.d!.isNegative
                      ? DepColors.negative
                      : DepColors.positive,
                ),
                line(
                  'Lowest: ${nm(withDiff.last.r)}',
                  withDiff.last.d!.format(signed: true),
                  color: withDiff.last.d!.isNegative
                      ? DepColors.negative
                      : DepColors.positive,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _dashboardBody({required bool forCapture, required double width}) {
    final pad = forCapture ? 24.0 : 12.0;
    final rows = _rows;
    final cur = rows.isNotEmpty
        ? (rows.first['currency'] ?? 'ETB').toString()
        : 'ETB';

    return Padding(
      padding: EdgeInsets.all(pad),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (forCapture) ...[_captureHeader(), const SizedBox(height: 12)],
          _filters(forCapture),
          const SizedBox(height: 12),
          if (_all.isEmpty)
            _emptyNotice()
          else if (rows.isEmpty)
            _notFoundNotice()
          else ...[
            _kpis(rows, cur, width - pad * 2),
            const SizedBox(height: 18),
            Padding(
              padding: const EdgeInsets.only(left: 2, bottom: 10),
              child: Row(
                children: [
                  const Icon(Icons.groups_rounded, color: DepColors.navy),
                  const SizedBox(width: 10),
                  Text(
                    'Detailed Employee Breakdown',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: DepColors.navyDeep,
                    ),
                  ),
                ],
              ),
            ),
            _tableCard(rows, forCapture),
            if (_employee != null) ...[
              const SizedBox(height: 12),
              _customerSection(),
            ],
            const SizedBox(height: 10),
            Center(
              child: Text(
                'Performance Data | AIB | © ${DateTime.now().year}',
                style: DepText.muted,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _captureHeader() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      decoration: BoxDecoration(
        color: kAibOrange,
        borderRadius: BorderRadius.circular(8.0),
      ),
      child: Text(
        'AIB | EMPLOYEE PERFORMANCE & DEPOSIT TRACKING DASHBOARD',
        style: GoogleFonts.plusJakartaSans(
          fontSize: 22,
          fontWeight: FontWeight.w800,
          color: Colors.white,
        ),
      ),
    );
  }

  // ── Filters: Branch + Employee dropdowns ─────────────────────────────────
  Widget _filters(bool forCapture) {
    final branchName = _branch ?? '—';
    final seen = <String>{};
    final emps = <MapEntry<String, String>>[];
    for (final r in _all) {
      final k = _keyOf(r);
      if (!seen.add(k)) continue;
      final n = (r['employee_name'] ?? r['employee_username'] ?? '').toString();
      final id = (r['employee_staff_id'] ?? '').toString();
      emps.add(MapEntry(k, id.isEmpty ? n : '$n ($id)'));
    }
    emps.sort((a, b) => a.value.toLowerCase().compareTo(b.value.toLowerCase()));

    Widget fieldShell({
      required IconData icon,
      required String label,
      required Widget child,
    }) => Container(
      padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14.0),
        border: Border.all(color: DepColors.line),
        boxShadow: const [
          BoxShadow(
            color: Color(0x141B2A74),
            blurRadius: 10,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        children: [
          Icon(icon, color: DepColors.navy, size: 30),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: DepColors.navy,
                    letterSpacing: 0.4,
                  ),
                ),
                child,
              ],
            ),
          ),
        ],
      ),
    );

    final valueStyle = GoogleFonts.plusJakartaSans(
      fontSize: 16,
      fontWeight: FontWeight.w800,
      color: DepColors.navyDeep,
    );

    final branchField = fieldShell(
      icon: Icons.location_on_rounded,
      label: 'BRANCH',
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          isExpanded: true,
          isDense: true,
          value: _branch,
          style: valueStyle,
          icon: const Icon(
            Icons.keyboard_arrow_down_rounded,
            color: DepColors.navy,
          ),
          items: [
            DropdownMenuItem(
              value: _branch,
              child: Text(branchName, overflow: TextOverflow.ellipsis),
            ),
          ],
          onChanged: forCapture ? null : (_) {},
        ),
      ),
    );

    final empField = fieldShell(
      icon: Icons.groups_rounded,
      label: 'EMPLOYEE',
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String?>(
          key: ValueKey('emp-$_employee-${_all.length}'),
          isExpanded: true,
          isDense: true,
          value: _employee,
          style: valueStyle,
          icon: const Icon(
            Icons.keyboard_arrow_down_rounded,
            color: DepColors.navy,
          ),
          items: [
            const DropdownMenuItem<String?>(
              value: null,
              child: Text('All Employees'),
            ),
            ...emps.map(
              (e) => DropdownMenuItem<String?>(
                value: e.key,
                child: Text(e.value, overflow: TextOverflow.ellipsis),
              ),
            ),
          ],
          onChanged: forCapture
              ? null
              : (v) {
                  setState(() {
                    _employee = v;
                    _customers = [];
                    _customerView = [];
                    _customerViewNote = '';
                  });
                  _loadCustomers();
                },
        ),
      ),
    );

    Widget metaItem(IconData icon, String label, String value) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, color: DepColors.navy, size: 26),
        const SizedBox(width: 8),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: DepText.muted,
                overflow: TextOverflow.ellipsis,
              ),
              Text(
                value,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: DepColors.navyDeep,
                ),
              ),
            ],
          ),
        ),
      ],
    );

    final source = (_ref['original_filename'] ?? '').toString();
    final meta = Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: DepColors.navySoft,
        borderRadius: BorderRadius.circular(14.0),
      ),
      child: Wrap(
        spacing: 18,
        runSpacing: 8,
        children: [
          metaItem(
            Icons.description_rounded,
            'Source:',
            source.isEmpty ? depNA : source,
          ),
          metaItem(
            Icons.calendar_month_rounded,
            'Report date:',
            _ref['performance_date'] == null
                ? depNA
                : depFormatDate(_ref['performance_date']),
          ),
          metaItem(
            Icons.groups_rounded,
            'Employees:',
            '${_rows.length} of ${_all.length}',
          ),
        ],
      ),
    );

    return LayoutBuilder(
      builder: (context, c) {
        final wide = c.maxWidth > 640;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            wide
                ? Row(
                    children: [
                      Expanded(child: branchField),
                      const SizedBox(width: 12),
                      Expanded(child: empField),
                    ],
                  )
                : Column(
                    children: [
                      branchField,
                      const SizedBox(height: 10),
                      empField,
                    ],
                  ),
            const SizedBox(height: 10),
            meta,
          ],
        );
      },
    );
  }

  /// "Name (ID) – Branch" of the selected employee, for export titles.
  String _scopeLabel() {
    final row = _employee == null
        ? null
        : _all.where((r) => _keyOf(r) == _employee).toList();
    if (row == null || row.isEmpty) return _branch ?? '';
    final n = (row.first['employee_name'] ?? '').toString().trim();
    final id = (row.first['employee_staff_id'] ?? '').toString().trim();
    final br = (row.first['branch_raw'] ?? _branch ?? '').toString().trim();
    return '$n${id.isEmpty ? '' : ' ($id)'}${br.isEmpty ? '' : ' – $br'}';
  }

  /// Report traceability line for exports.
  String _reportLabel() {
    final rep = _customerReport;
    if (rep.isEmpty) return '';
    return 'Report ${(rep['id'] ?? '').toString().split('-').first}'
        ' • ${rep['original_filename'] ?? ''}'
        ' • ${rep['reference_status'] ?? ''}'
        ' • uploaded ${depFormatDateTime(rep['uploaded_at'])}'
        '${rep['performance_date'] == null ? '' : ' • reporting date ${depFormatDate(rep['performance_date'])}'}';
  }

  Widget _customerSection() {
    if (_customersLoading) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Center(
          child: CircularProgressIndicator(color: DepColors.orange),
        ),
      );
    }
    if (_customerError != null) {
      return DepEmpty(
        icon: Icons.error_outline_rounded,
        message: _customerError!,
      );
    }
    final rep = _customerReport;
    final cur = _rows.isNotEmpty
        ? (_rows.first['currency'] ?? 'ETB').toString()
        : 'ETB';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (rep.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              'Report ${(rep['id'] ?? '').toString().split('-').first} • ${rep['reference_status'] ?? ''} • uploaded ${depFormatDateTime(rep['uploaded_at'])}'
              '${rep['performance_date'] == null ? '' : ' • reporting date ${depFormatDate(rep['performance_date'])}'}',
              style: DepText.muted,
            ),
          ),
        DepEmployeeCustomersTable(
          key: ValueKey('cust-$_employee'),
          rows: _customers,
          employeeLabel: _scopeLabel(),
          currency: cur,
          matchedBy: _customerMatchedBy,
        ),
        const SizedBox(height: 12),
        DepBelowBaselinePanel(
          key: ValueKey('below-$_employee'),
          rows: _customers,
          scopeLabel: _scopeLabel(),
          reportLabel: _reportLabel(),
          currency: cur,
        ),
        const SizedBox(height: 12),
        DepDepositorAnalysis(
          key: ValueKey('analysis-$_employee'),
          rows: _customers,
          scopeLabel: _scopeLabel(),
          reportLabel: _reportLabel(),
          currency: cur,
        ),
        const SizedBox(height: 12),
        DepCustomerPanel(
          rows: _customers,
          scopeLabel: _scopeLabel(),
          reportLabel: _reportLabel(),
          onViewChanged: (v) => _customerView = v,
          onViewNote: (n) => _customerViewNote = n,
        ),
      ],
    );
  }

  Widget _emptyNotice() => DepCard(
    color: DepColors.navySoft,
    child: Row(
      children: [
        const Icon(Icons.info_outline_rounded, color: DepColors.navy),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            'No published employee rows exist for the active report of this branch. Upload a report and tap "Read report & publish employee rows" on the Deposit Performance page.',
            style: DepText.body,
          ),
        ),
      ],
    ),
  );

  Widget _notFoundNotice() => DepCard(
    color: DepColors.orangeSoft,
    child: Row(
      children: [
        const Icon(Icons.info_outline_rounded, color: DepColors.orange),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            'This employee was not found in the latest published report.',
            style: DepText.body,
          ),
        ),
      ],
    ),
  );

  // ── KPI cards ────────────────────────────────────────────────────────────
  Widget _kpis(List> rows, String cur, double w) {
    final dep = _sum(rows, 'deposit_balance');
    final mapped = _sumMapped(rows);
    final net = _sum(rows, 'diff_vs_june30');
    final mc = _metricCard(rows);
    final cards = [
      DepKpiCard(
        caption: '(1) TOTAL OUTSTANDING DEPOSITS TODAY',
        value: dep?.format() ?? depNA,
        icon: Icons.savings_rounded,
        accent: kAibOrange,
      ),
      DepKpiCard(
        caption: '(2) TOTAL MAPPED ACCOUNTS',
        value: mapped == null ? depNA : _thousands(mapped),
        icon: Icons.groups_rounded,
        accent: kAibBlue,
      ),
      DepKpiCard(
        caption: '(3) NET DEPOSIT DIFF (VS JUNE 30)',
        value: net?.format() ?? depNA,
        icon: Icons.trending_up_rounded,
        accent: kAibOrange,
        valueColor: (net?.isNegative ?? false) ? DepColors.negative : null,
      ),
      DepKpiCard(
        caption: mc.caption,
        value: mc.value,
        icon: Icons.assignment_ind_rounded,
        accent: kAibBlue,
        valueColor: mc.negative ? DepColors.negative : null,
        metricOptions: _metricOptions,
        metricSelected: _metric,
        onMetricChanged: (v) => setState(() => _metric = v),
      ),
    ];
    final cols = w > 1000 ? 4 : (w > 560 ? 2 : 1);
    const gap = 12.0;
    final cw = (w - gap * (cols - 1)) / cols;
    return Wrap(
      spacing: gap,
      runSpacing: gap,
      children: cards.map((x) => SizedBox(width: cw, child: x)).toList(),
    );
  }

  String _thousands(int n) => n.toString().replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (m) => ',',
  );

  // ── Table card ───────────────────────────────────────────────────────────
  Widget _tableCard(List> rows, bool forCapture) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12.0),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1A1B2A74),
            blurRadius: 14,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12.0),
        child: DepDataTable(rows: rows, expanded: forCapture),
      ),
    );
  }
}
