import 'package:flutter/material.dart';

import '../../services/deposit_performance_service.dart';
import './deposit_export.dart';
import './deposit_file_io.dart'
    if (dart.library.js_interop) './deposit_file_web.dart';
import './deposit_ui.dart';

const String _na = 'Not available';

enum _Kind { text, number, date }

class _Col {
  final String title;
  final String key;
  final double width;
  final _Kind kind;
  const _Col(this.title, this.key, this.width, this.kind);
  bool get number => kind == _Kind.number;
}

/// Filter operators for numeric columns.
enum _NumOp { any, eq, gt, gte, lt, lte, between }

class _NumFilter {
  _NumOp op = _NumOp.any;
  String a = '';
  String b = '';
  bool get active => op != _NumOp.any;
}

/// Customer-level records for the selected employee from the latest published
/// report, shown as a full 15-column table with sorting on every column,
/// dynamic filters, Reset All and Excel / PDF / Word export. Source values are
/// shown exactly as stored; nothing is recalculated.
class DepCustomerPanel extends StatefulWidget {
  final List<Map<String, dynamic>> rows;
  final String scopeLabel;
  final String reportLabel;

  /// Reports the rows currently visible (filtered + sorted) to the parent so
  /// the full-dashboard screenshot reflects the same view.
  final ValueChanged<List<Map<String, dynamic>>>? onViewChanged;

  /// Reports a short text describing active filters and sorting.
  final ValueChanged<String>? onViewNote;

  /// Renders every row at full height with no controls (used for the
  /// full-dashboard screenshot). [rows] are shown exactly as given, because
  /// the caller already applied the live filters and sorting.
  final bool expandAll;

  /// Text describing the active filters/sort, shown in the capture copy.
  final String viewNote;

  /// Capture only: show the "CUSTOMER RECORDS" heading and notices (first
  /// chunk only) and the total record count across all chunks.
  final bool showHeading;
  final int? totalCount;

  /// Total pixel width of the 15-column table (used to size the capture).
  static double get tableWidth =>
      _DepCustomerPanelState._cols.fold<double>(0, (a, c) => a + c.width) + 16;

  const DepCustomerPanel({
    super.key,
    required this.rows,
    this.scopeLabel = '',
    this.reportLabel = '',
    this.onViewChanged,
    this.onViewNote,
    this.expandAll = false,
    this.viewNote = '',
    this.showHeading = true,
    this.totalCount,
  });

  @override
  State<DepCustomerPanel> createState() => _DepCustomerPanelState();
}

class _DepCustomerPanelState extends State<DepCustomerPanel> {
  final _hCtl = ScrollController();
  final _vCtl = ScrollController();

  static const _cols = <_Col>[
    _Col('Employee ID', 'employee_staff_id', 130, _Kind.text),
    _Col('Employee Name', 'employee_name', 170, _Kind.text),
    _Col('Position', 'position_raw', 170, _Kind.text),
    _Col('Branch', 'branch_raw', 120, _Kind.text),
    _Col('Account Number', 'account_number', 150, _Kind.text),
    _Col('Customer_Name', 'customer_name', 190, _Kind.text),
    _Col('Customer_Contact', 'customer_contact', 130, _Kind.text),
    _Col(
      'Outstanding Deposit-Yesterday',
      'yesterday_deposit',
      170,
      _Kind.number,
    ),
    _Col('Outstanding Deposit_Today', 'deposit_today', 160, _Kind.number),
    _Col(
      'Deposit Difference Today_vs_Yesterday',
      'diff_vs_yesterday',
      190,
      _Kind.number,
    ),
    _Col('Account Junebalance', 'june30_balance', 150, _Kind.number),
    _Col(
      'Deposit Difference Today_vs_June30',
      'diff_vs_june30',
      190,
      _Kind.number,
    ),
    _Col('AccountBalance AtMonthEnd', 'month_end_balance', 170, _Kind.number),
    _Col('Target Plan', 'target_plan', 130, _Kind.number),
    _Col('Date', 'row_date', 110, _Kind.date),
  ];

  // Filterable text columns (partial / exact search).
  static const _textFilterKeys = <String>[
    'account_number',
    'customer_name',
    'customer_contact',
  ];
  // Filterable numeric columns.
  static const _numFilterKeys = <String>[
    'yesterday_deposit',
    'deposit_today',
    'diff_vs_yesterday',
    'june30_balance',
    'diff_vs_june30',
    'month_end_balance',
  ];

  String? _sortKey;
  bool _asc = true;
  bool _showFilters = false;
  bool _exporting = false;

  final Map<String, TextEditingController> _textCtl = {};
  final Map<String, bool> _exact = {};
  final Map<String, _NumFilter> _num = {};
  final Map<String, TextEditingController> _numA = {};
  final Map<String, TextEditingController> _numB = {};

  List<Map<String, dynamic>> _view = const [];

  @override
  void initState() {
    super.initState();
    for (final k in _textFilterKeys) {
      _textCtl[k] = TextEditingController();
      _exact[k] = false;
    }
    for (final k in _numFilterKeys) {
      _num[k] = _NumFilter();
      _numA[k] = TextEditingController();
      _numB[k] = TextEditingController();
    }
    _recompute(notify: false);
    WidgetsBinding.instance.addPostFrameCallback((_) => _notify());
  }

  @override
  void didUpdateWidget(covariant DepCustomerPanel old) {
    super.didUpdateWidget(old);
    if (!identical(old.rows, widget.rows)) {
      _recompute(notify: false);
      WidgetsBinding.instance.addPostFrameCallback((_) => _notify());
    }
  }

  @override
  void dispose() {
    _hCtl.dispose();
    _vCtl.dispose();
    for (final c in [..._textCtl.values, ..._numA.values, ..._numB.values]) {
      c.dispose();
    }
    super.dispose();
  }

  void _notify() {
    if (!mounted) return;
    widget.onViewChanged?.call(_view);
    final fc = _activeFilterCount();
    final sc = _sortKey == null
        ? null
        : _cols.firstWhere((c) => c.key == _sortKey);
    widget.onViewNote?.call(
      'Customer view: ${_view.length} of ${widget.rows.length} records'
      '${fc > 0 ? ' • $fc filter(s) active' : ''}'
      '${sc != null ? ' • sorted by ${sc.title} (${_sortHint(sc)})' : ''}',
    );
  }

  // ── Value helpers ────────────────────────────────────────────────────────
  static String _money(dynamic v) {
    final m = Money.fromJson(v);
    return m == null ? _na : m.format();
  }

  static String _text(dynamic v) {
    final s = (v ?? '').toString().trim();
    return s.isEmpty ? _na : s;
  }

  static bool _blank(dynamic v) => (v ?? '').toString().trim().isEmpty;

  static bool _isBelow(Map<String, dynamic> r) {
    final m = Money.fromJson(r['diff_vs_june30']);
    return m != null && m.isNegative;
  }

  /// Display text for one cell (same text is used for the exports).
  static String _display(_Col c, Map<String, dynamic> r) {
    final v = r[c.key];
    switch (c.kind) {
      case _Kind.number:
        return _money(v);
      case _Kind.date:
        return v == null ? _na : depFormatDate(v);
      case _Kind.text:
        if (c.key == 'account_number' || c.key == 'customer_name') {
          return _blank(v) ? 'Missing in source' : v.toString().trim();
        }
        return _text(v);
    }
  }

  /// Export text: blank when genuinely absent, never a placeholder.
  static String _exportText(_Col c, Map<String, dynamic> r) {
    final v = r[c.key];
    if (_blank(v)) return '';
    switch (c.kind) {
      case _Kind.number:
        final m = Money.fromJson(v);
        return m == null ? v.toString().trim() : m.format();
      case _Kind.date:
        return depFormatDate(v);
      case _Kind.text:
        return v.toString().trim();
    }
  }

  static DateTime? _dateOf(dynamic v) =>
      v == null ? null : DateTime.tryParse(v.toString());

  // ── Filtering ────────────────────────────────────────────────────────────
  bool _anyFilter() {
    for (final k in _textFilterKeys) {
      if (_textCtl[k]!.text.trim().isNotEmpty) return true;
    }
    for (final k in _numFilterKeys) {
      if (_num[k]!.active) return true;
    }
    return false;
  }

  int _activeFilterCount() {
    var n = 0;
    for (final k in _textFilterKeys) {
      if (_textCtl[k]!.text.trim().isNotEmpty) n++;
    }
    for (final k in _numFilterKeys) {
      if (_num[k]!.active) n++;
    }
    return n;
  }

  bool _matches(Map<String, dynamic> r) {
    for (final k in _textFilterKeys) {
      final q = _textCtl[k]!.text.trim().toLowerCase();
      if (q.isEmpty) continue;
      final v = (r[k] ?? '').toString().trim().toLowerCase();
      if (_exact[k] == true ? v != q : !v.contains(q)) return false;
    }
    for (final k in _numFilterKeys) {
      final f = _num[k]!;
      if (!f.active) continue;
      final m = Money.fromJson(r[k]);
      if (m == null) return false; // missing values never match a numeric test
      final a = Money.tryParse(f.a);
      final b = Money.tryParse(f.b);
      final cmpA = a == null ? null : m.cents.compareTo(a.cents);
      switch (f.op) {
        case _NumOp.any:
          break;
        case _NumOp.eq:
          if (cmpA == null || cmpA != 0) return false;
        case _NumOp.gt:
          if (cmpA == null || cmpA <= 0) return false;
        case _NumOp.gte:
          if (cmpA == null || cmpA < 0) return false;
        case _NumOp.lt:
          if (cmpA == null || cmpA >= 0) return false;
        case _NumOp.lte:
          if (cmpA == null || cmpA > 0) return false;
        case _NumOp.between:
          if (a == null || b == null) return false;
          final lo = a.cents <= b.cents ? a : b;
          final hi = a.cents <= b.cents ? b : a;
          if (m.cents.compareTo(lo.cents) < 0 ||
              m.cents.compareTo(hi.cents) > 0) {
            return false;
          }
      }
    }
    return true;
  }

  // ── Sorting ──────────────────────────────────────────────────────────────
  int _compare(_Col c, Map<String, dynamic> x, Map<String, dynamic> y) {
    final vx = x[c.key];
    final vy = y[c.key];
    final bx = _blank(vx);
    final by = _blank(vy);
    // Missing values always sink to the bottom, in both directions.
    if (bx && by) return 0;
    if (bx) return 2;
    if (by) return -2;
    int r;
    switch (c.kind) {
      case _Kind.number:
        final mx = Money.fromJson(vx);
        final my = Money.fromJson(vy);
        if (mx == null && my == null) {
          r = 0;
        } else if (mx == null) {
          return 2;
        } else if (my == null) {
          return -2;
        } else {
          r = mx.cents.compareTo(my.cents);
        }
      case _Kind.date:
        final dx = _dateOf(vx);
        final dy = _dateOf(vy);
        if (dx == null || dy == null) {
          r = vx.toString().compareTo(vy.toString());
        } else {
          r = dx.compareTo(dy);
        }
      case _Kind.text:
        final sx = vx.toString().trim();
        final sy = vy.toString().trim();
        final nx = num.tryParse(sx);
        final ny = num.tryParse(sy);
        if (nx != null && ny != null && sx.length < 16 && sy.length < 16) {
          r = nx.compareTo(ny); // numeric-looking IDs sort naturally
        } else {
          r = sx.toLowerCase().compareTo(sy.toLowerCase());
        }
    }
    return _asc ? r : -r;
  }

  void _recompute({bool notify = true}) {
    if (widget.expandAll) {
      _view = widget.rows;
      return;
    }
    var list = widget.rows.where(_matches).toList();
    if (_sortKey != null) {
      final c = _cols.firstWhere((e) => e.key == _sortKey);
      // Stable sort: decorate with the original index.
      final idx = {for (var i = 0; i < list.length; i++) list[i]: i};
      list.sort((a, b) {
        final r = _compare(c, a, b);
        if (r == 2 || r == -2) return r.sign; // blanks last regardless of dir
        return r != 0 ? r : (idx[a]! - idx[b]!);
      });
    }
    _view = list;
    if (notify) _notify();
  }

  void _toggleSort(_Col c) {
    setState(() {
      if (_sortKey == c.key) {
        _asc = !_asc;
      } else {
        _sortKey = c.key;
        _asc = true;
      }
      _recompute();
    });
  }

  void _resetAll() {
    setState(() {
      for (final k in _textFilterKeys) {
        _textCtl[k]!.clear();
        _exact[k] = false;
      }
      for (final k in _numFilterKeys) {
        _num[k] = _NumFilter();
        _numA[k]!.clear();
        _numB[k]!.clear();
      }
      _sortKey = null;
      _asc = true;
      _recompute();
    });
  }

  String _sortHint(_Col c) {
    switch (c.kind) {
      case _Kind.text:
        return _asc ? 'A → Z' : 'Z → A';
      case _Kind.number:
        return _asc ? 'Smallest → Largest' : 'Largest → Smallest';
      case _Kind.date:
        return _asc ? 'Oldest → Newest' : 'Newest → Oldest';
    }
  }

  // ── Export ───────────────────────────────────────────────────────────────
  Future<void> _export(String fmt, bool filteredOnly) async {
    if (_exporting) return;
    final source = filteredOnly ? _view : _sortedAll();
    if (source.isEmpty) {
      depSnack(context, 'There are no records to export.', error: true);
      return;
    }
    setState(() => _exporting = true);
    try {
      final rows = source
          .map((r) => _cols.map((c) => _exportText(c, r)).toList())
          .toList();
      final stamp = DateTime.now().millisecondsSinceEpoch;
      final title = 'Deposit Performance - ${widget.scopeLabel}'.trim();
      final info = <String>[
        if (widget.reportLabel.isNotEmpty) widget.reportLabel,
        'Records: ${rows.length}'
            '${filteredOnly && rows.length != widget.rows.length ? ' of ${widget.rows.length} (filtered)' : ' (all records)'}',
        if (_sortKey != null)
          'Sorted by: ${_cols.firstWhere((c) => c.key == _sortKey).title} (${_sortHint(_cols.firstWhere((c) => c.key == _sortKey))})',
        'Exported: ${depFormatDateTime(DateTime.now().toIso8601String())}',
      ];
      final base = 'Deposit_Performance_$stamp';
      switch (fmt) {
        case 'xlsx':
          await depSaveFile(
            DepositExport.buildXlsx(rows: rows, title: title, infoLines: info),
            '$base.xlsx',
            DepositExport.xlsxMime,
          );
        case 'pdf':
          await depSaveFile(
            await DepositExport.buildPdf(
              rows: rows,
              title: title,
              infoLines: info,
            ),
            '$base.pdf',
            DepositExport.pdfMime,
          );
        case 'docx':
          await depSaveFile(
            DepositExport.buildDocx(rows: rows, title: title, infoLines: info),
            '$base.docx',
            DepositExport.docxMime,
          );
      }
      if (mounted) {
        depSnack(
          context,
          '${fmt.toUpperCase()} export ready (${rows.length} records).',
        );
      }
    } catch (e) {
      if (mounted) {
        depSnack(
          context,
          'Export failed: ${e.toString().replaceAll('Exception: ', '')}',
          error: true,
        );
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  /// All of the employee's records (no filters), keeping the active sort.
  List<Map<String, dynamic>> _sortedAll() {
    final list = List<Map<String, dynamic>>.from(widget.rows);
    if (_sortKey != null) {
      final c = _cols.firstWhere((e) => e.key == _sortKey);
      final idx = {for (var i = 0; i < list.length; i++) list[i]: i};
      list.sort((a, b) {
        final r = _compare(c, a, b);
        if (r == 2 || r == -2) return r.sign;
        return r != 0 ? r : (idx[a]! - idx[b]!);
      });
    }
    return list;
  }

  Widget _exportMenu() {
    final filtered = _anyFilter();
    PopupMenuItem<String> item(String v, String label, IconData i) =>
        PopupMenuItem<String>(
          value: v,
          child: Row(
            children: [
              Icon(i, size: 18, color: DepColors.navy),
              const SizedBox(width: 8),
              Text(label),
            ],
          ),
        );
    return PopupMenuButton<String>(
      enabled: !_exporting && widget.rows.isNotEmpty,
      tooltip: 'Export',
      onSelected: (v) {
        final parts = v.split(':');
        _export(parts[0], parts[1] == 'filtered');
      },
      itemBuilder: (_) => [
        if (filtered) ...[
          item(
            'xlsx:filtered',
            'Excel (.xlsx) – filtered results',
            Icons.table_chart_rounded,
          ),
          item(
            'pdf:filtered',
            'PDF (.pdf) – filtered results',
            Icons.picture_as_pdf_rounded,
          ),
          item(
            'docx:filtered',
            'Word (.docx) – filtered results',
            Icons.description_rounded,
          ),
          const PopupMenuDivider(),
        ],
        item(
          'xlsx:all',
          'Excel (.xlsx) – all records',
          Icons.table_chart_rounded,
        ),
        item(
          'pdf:all',
          'PDF (.pdf) – all records',
          Icons.picture_as_pdf_rounded,
        ),
        item(
          'docx:all',
          'Word (.docx) – all records',
          Icons.description_rounded,
        ),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: DepColors.navy,
          borderRadius: BorderRadius.circular(8.0),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _exporting
                ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(
                    Icons.download_rounded,
                    size: 16,
                    color: Colors.white,
                  ),
            const SizedBox(width: 6),
            Text('Export', style: DepText.label.copyWith(color: Colors.white)),
          ],
        ),
      ),
    );
  }

  // ── Build ────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final all = widget.rows;
    if (all.isEmpty) {
      return DepCard(
        color: DepColors.orangeSoft,
        child: Row(
          children: [
            const Icon(Icons.info_outline_rounded, color: DepColors.orange),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'No customer records exist for this employee in the latest published report. If the report was uploaded before customer records were supported, tap "Read report & publish employee rows" again on the Deposit Performance page.',
                style: DepText.body,
              ),
            ),
          ],
        ),
      );
    }

    final rows = _view;
    final below = rows.where(_isBelow).length;
    final missingName = all.where((r) => _blank(r['customer_name'])).length;
    final missingAcc = all.where((r) => _blank(r['account_number'])).length;
    final totalWidth = _cols.fold<double>(0, (a, c) => a + c.width) + 16;
    final rowCount = rows.length;
    final tableHeight = widget.expandAll
        ? (rowCount * 46.0 + 52.0)
        : (rowCount * 46.0 + 52.0).clamp(150.0, 520.0);
    final fc = _activeFilterCount();
    final shown = widget.expandAll
        ? (widget.totalCount ?? rows.length)
        : rows.length;
    final heading = widget.expandAll || rows.length == all.length
        ? 'CUSTOMER RECORDS ($shown)'
        : 'CUSTOMER RECORDS (${rows.length} of ${all.length})';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.showHeading)
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              Text(heading, style: DepText.label),
              if (below > 0 && !widget.expandAll)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: DepColors.negative.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(20.0),
                  ),
                  child: Text(
                    '$below Below June 30 Baseline',
                    style: DepText.label.copyWith(color: DepColors.negative),
                  ),
                ),
            ],
          ),
        if (!widget.expandAll) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              OutlinedButton.icon(
                onPressed: () => setState(() => _showFilters = !_showFilters),
                icon: Icon(
                  _showFilters
                      ? Icons.filter_list_off_rounded
                      : Icons.filter_list_rounded,
                  size: 18,
                ),
                label: Text(fc > 0 ? 'Filters ($fc)' : 'Filters'),
              ),
              TextButton.icon(
                onPressed: (fc > 0 || _sortKey != null) ? _resetAll : null,
                icon: const Icon(Icons.restart_alt_rounded, size: 18),
                label: const Text('Reset All'),
              ),
              _exportMenu(),
              if (_sortKey != null)
                Text(
                  'Sorted: ${_cols.firstWhere((c) => c.key == _sortKey).title} • ${_sortHint(_cols.firstWhere((c) => c.key == _sortKey))}',
                  style: DepText.muted,
                ),
            ],
          ),
          if (_showFilters) ...[const SizedBox(height: 8), _filterPanel()],
        ] else if (widget.viewNote.isNotEmpty && widget.showHeading) ...[
          const SizedBox(height: 4),
          Text(widget.viewNote, style: DepText.muted),
        ],
        if (!widget.expandAll && (missingName > 0 || missingAcc > 0)) ...[
          const SizedBox(height: 8),
          DepCard(
            color: DepColors.orangeSoft,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.warning_amber_rounded,
                  color: DepColors.orange,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Data-quality issue in the source file: '
                    '${missingName > 0 ? '$missingName record(s) have no Customer_Name' : ''}'
                    '${(missingName > 0 && missingAcc > 0) ? ' and ' : ''}'
                    '${missingAcc > 0 ? '$missingAcc record(s) have no Account Number' : ''}. '
                    'They are shown as "Missing in source".',
                    style: DepText.body,
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 8),
        if (rows.isEmpty)
          DepCard(
            color: DepColors.navySoft,
            child: Row(
              children: [
                const Icon(Icons.search_off_rounded, color: DepColors.navy),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'No records match the current filters. Tap "Reset All" to see all ${all.length} records.',
                    style: DepText.body,
                  ),
                ),
              ],
            ),
          )
        else
          Container(
            height: widget.expandAll ? null : tableHeight,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12.0),
              border: Border.all(color: DepColors.line),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12.0),
              child: widget.expandAll
                  ? SizedBox(
                      width: totalWidth,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _headerRow(),
                          for (var i = 0; i < rows.length; i++)
                            SizedBox(height: 46, child: _dataRow(rows[i], i)),
                        ],
                      ),
                    )
                  : Scrollbar(
                      controller: _hCtl,
                      thumbVisibility: true,
                      notificationPredicate: (n) => n.depth == 0,
                      child: SingleChildScrollView(
                        controller: _hCtl,
                        scrollDirection: Axis.horizontal,
                        child: SizedBox(
                          width: totalWidth,
                          child: Column(
                            children: [
                              _headerRow(),
                              Expanded(
                                child: Scrollbar(
                                  controller: _vCtl,
                                  thumbVisibility: true,
                                  child: ListView.builder(
                                    controller: _vCtl,
                                    itemCount: rows.length,
                                    itemExtent: 46,
                                    itemBuilder: (_, i) => _dataRow(rows[i], i),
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
      ],
    );
  }

  // ── Filter panel ─────────────────────────────────────────────────────────
  InputDecoration _deco(String label) => InputDecoration(
    labelText: label,
    isDense: true,
    filled: true,
    fillColor: Colors.white,
    contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(8.0),
      borderSide: const BorderSide(color: DepColors.line),
    ),
  );

  static const _opLabels = <_NumOp, String>{
    _NumOp.any: 'Any',
    _NumOp.eq: '= Equals',
    _NumOp.gt: '> Greater than',
    _NumOp.gte: '≥ At least',
    _NumOp.lt: '< Less than',
    _NumOp.lte: '≤ At most',
    _NumOp.between: 'Between (range)',
  };

  Widget _filterPanel() {
    Widget textFilter(String key) {
      final col = _cols.firstWhere((c) => c.key == key);
      return SizedBox(
        width: 260,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _textCtl[key],
              decoration: _deco(col.title),
              onChanged: (_) => setState(_recompute),
            ),
            Row(
              children: [
                SizedBox(
                  height: 28,
                  width: 28,
                  child: Checkbox(
                    value: _exact[key],
                    visualDensity: VisualDensity.compact,
                    onChanged: (v) => setState(() {
                      _exact[key] = v ?? false;
                      _recompute();
                    }),
                  ),
                ),
                Text('Exact match', style: DepText.muted),
              ],
            ),
          ],
        ),
      );
    }

    Widget numFilter(String key) {
      final col = _cols.firstWhere((c) => c.key == key);
      final f = _num[key]!;
      return SizedBox(
        width: 260,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DropdownButtonFormField<_NumOp>(
              isExpanded: true,
              initialValue: f.op,
              decoration: _deco(col.title),
              items: _NumOp.values
                  .map(
                    (o) => DropdownMenuItem(
                      value: o,
                      child: Text(
                        _opLabels[o]!,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  )
                  .toList(),
              onChanged: (v) => setState(() {
                f.op = v ?? _NumOp.any;
                _recompute();
              }),
            ),
            if (f.op != _NumOp.any) ...[
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _numA[key],
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                        signed: true,
                      ),
                      decoration: _deco(
                        f.op == _NumOp.between ? 'From' : 'Value',
                      ),
                      onChanged: (v) => setState(() {
                        f.a = v;
                        _recompute();
                      }),
                    ),
                  ),
                  if (f.op == _NumOp.between) ...[
                    const SizedBox(width: 6),
                    Expanded(
                      child: TextField(
                        controller: _numB[key],
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                          signed: true,
                        ),
                        decoration: _deco('To'),
                        onChanged: (v) => setState(() {
                          f.b = v;
                          _recompute();
                        }),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ],
        ),
      );
    }

    return DepCard(
      child: Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          ..._textFilterKeys.map(textFilter),
          ..._numFilterKeys.map(numFilter),
        ],
      ),
    );
  }

  // ── Table rows ───────────────────────────────────────────────────────────
  Widget _headerRow() {
    return Container(
      height: 52,
      color: DepColors.navy,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        children: _cols.map((c) {
          final active = _sortKey == c.key;
          final label = Text(
            c.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: c.number ? TextAlign.right : TextAlign.left,
            style: DepText.label.copyWith(
              color: Colors.white,
              fontSize: 11,
              fontWeight: FontWeight.w800,
            ),
          );
          final icon = Icon(
            active
                ? (_asc
                      ? Icons.arrow_upward_rounded
                      : Icons.arrow_downward_rounded)
                : Icons.unfold_more_rounded,
            size: 14,
            color: active ? DepColors.orange : Colors.white70,
          );
          return SizedBox(
            width: c.width,
            child: InkWell(
              onTap: widget.expandAll ? null : () => _toggleSort(c),
              child: Tooltip(
                message: active
                    ? 'Sorted ${_sortHint(c)} – tap to reverse'
                    : 'Sort by ${c.title}',
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Row(
                    mainAxisAlignment: c.number
                        ? MainAxisAlignment.end
                        : MainAxisAlignment.start,
                    children: [
                      Flexible(child: label),
                      const SizedBox(width: 2),
                      icon,
                    ],
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _dataRow(Map<String, dynamic> r, int i) {
    final below = _isBelow(r);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: below
            ? const Color(0xFFFFF4F4)
            : (i.isEven ? Colors.white : DepColors.rowAlt),
        border: const Border(bottom: BorderSide(color: DepColors.line)),
      ),
      child: Row(
        children: List.generate(_cols.length, (ci) {
          final c = _cols[ci];
          final v = _display(c, r);
          final isMissing = v == _na || v == 'Missing in source';
          final isJune30 = c.key == 'diff_vs_june30';
          final isDiffY = c.key == 'diff_vs_yesterday';
          final negMoney =
              (isJune30 && below) ||
              (isDiffY &&
                  (Money.fromJson(r['diff_vs_yesterday'])?.isNegative ??
                      false));
          final isCustomerKey =
              c.key == 'account_number' || c.key == 'customer_name';
          return SizedBox(
            width: c.width,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Align(
                alignment: c.number
                    ? Alignment.centerRight
                    : Alignment.centerLeft,
                child: (isJune30 && below)
                    ? Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            v,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: DepText.number.copyWith(
                              fontSize: 12,
                              color: DepColors.negative,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Container(
                            margin: const EdgeInsets.only(top: 2),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 1,
                            ),
                            decoration: BoxDecoration(
                              color: DepColors.negative,
                              borderRadius: BorderRadius.circular(10.0),
                            ),
                            child: Text(
                              'Below June 30 Baseline',
                              style: DepText.label.copyWith(
                                color: Colors.white,
                                fontSize: 8.5,
                              ),
                            ),
                          ),
                        ],
                      )
                    : Text(
                        v,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        textAlign: c.number ? TextAlign.right : TextAlign.left,
                        style: (c.number ? DepText.number : DepText.body)
                            .copyWith(
                              fontSize: 12,
                              fontStyle: isMissing
                                  ? FontStyle.italic
                                  : FontStyle.normal,
                              color: negMoney
                                  ? DepColors.negative
                                  : (isMissing
                                        ? (isCustomerKey
                                              ? DepColors.negative
                                              : DepColors.muted)
                                        : DepColors.text),
                              fontWeight: (negMoney || isCustomerKey)
                                  ? FontWeight.w800
                                  : FontWeight.w500,
                            ),
                      ),
              ),
            ),
          );
        }),
      ),
    );
  }
}
