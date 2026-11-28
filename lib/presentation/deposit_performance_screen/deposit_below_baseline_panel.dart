import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../services/deposit_performance_service.dart';
import './deposit_export.dart';
import './deposit_file_io.dart'
    if (dart.library.js_interop) './deposit_file_web.dart';
import './deposit_ui.dart';

enum _BSort { customer, account, contact, diff }

/// Customers of the selected employee whose "Deposit Difference
/// Today_vs_June30" is negative. Built only from the latest published report's
/// customer rows; totals use exact decimal money and each customer is counted
/// once (employee + account + customer name).
class DepBelowBaselinePanel extends StatefulWidget {
  final List<Map<String, dynamic>> rows;
  final String scopeLabel;
  final String reportLabel;
  final String currency;

  const DepBelowBaselinePanel({
    super.key,
    required this.rows,
    this.scopeLabel = '',
    this.reportLabel = '',
    this.currency = 'ETB',
  });

  @override
  State<DepBelowBaselinePanel> createState() => _DepBelowBaselinePanelState();
}

class _BRec {
  final String name;
  final String account;
  final String contact;
  final Money diff;
  const _BRec(this.name, this.account, this.contact, this.diff);
}

class _DepBelowBaselinePanelState extends State<DepBelowBaselinePanel> {
  final _search = TextEditingController();
  _BSort _sort = _BSort.diff;
  bool _asc = true; // most negative first by default
  bool _exporting = false;

  List<_BRec> _all = const [];

  @override
  void initState() {
    super.initState();
    _all = _build(widget.rows);
  }

  @override
  void didUpdateWidget(covariant DepBelowBaselinePanel old) {
    super.didUpdateWidget(old);
    if (!identical(old.rows, widget.rows)) {
      _all = _build(widget.rows);
    }
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  static String _t(dynamic v) => (v ?? '').toString().trim();

  /// Negative-difference customers, de-duplicated so nothing is counted twice.
  static List<_BRec> _build(List<Map<String, dynamic>> rows) {
    final seen = <String>{};
    final out = <_BRec>[];
    for (final r in rows) {
      final m = Money.fromJson(r['diff_vs_june30']);
      if (m == null || !m.isNegative) continue;
      final acc = _t(r['account_number']);
      final name = _t(r['customer_name']);
      final eid = _t(r['employee_staff_id']).toUpperCase();
      final key = acc.isEmpty
          ? 'ROW:${r['id'] ?? out.length}'
          : '$eid|${acc.toUpperCase()}|${name.toUpperCase()}';
      if (!seen.add(key)) continue;
      out.add(_BRec(name, acc, _t(r['customer_contact']), m));
    }
    return out;
  }

  List<_BRec> get _view {
    final q = _search.text.trim().toLowerCase();
    final list = q.isEmpty
        ? List<_BRec>.from(_all)
        : _all
              .where(
                (r) =>
                    r.name.toLowerCase().contains(q) ||
                    r.account.toLowerCase().contains(q) ||
                    r.contact.toLowerCase().contains(q),
              )
              .toList();
    int cmpText(String a, String b) {
      // Missing values always sink to the bottom.
      if (a.isEmpty && b.isEmpty) return 0;
      if (a.isEmpty) return 2;
      if (b.isEmpty) return -2;
      final r = a.toLowerCase().compareTo(b.toLowerCase());
      return _asc ? r : -r;
    }

    list.sort((x, y) {
      int r;
      switch (_sort) {
        case _BSort.customer:
          r = cmpText(x.name, y.name);
        case _BSort.account:
          r = cmpText(x.account, y.account);
        case _BSort.contact:
          r = cmpText(x.contact, y.contact);
        case _BSort.diff:
          r = x.diff.cents.compareTo(y.diff.cents);
          if (!_asc) r = -r;
      }
      return r.sign;
    });
    return list;
  }

  Money _total(List<_BRec> l) {
    var t = Money.zero;
    for (final r in l) {
      t = t + r.diff;
    }
    return t;
  }

  void _setSort(_BSort s) {
    setState(() {
      if (_sort == s) {
        _asc = !_asc;
      } else {
        _sort = s;
        _asc = true;
      }
    });
  }

  Future<void> _export(String fmt) async {
    if (_exporting) return;
    final list = _view;
    if (list.isEmpty) {
      depSnack(context, 'There are no records to export.', error: true);
      return;
    }
    setState(() => _exporting = true);
    try {
      const cols = <DepExportColumn>[
        DepExportColumn('Customer Name', 'name'),
        DepExportColumn('Account Number', 'account'),
        DepExportColumn('Customer Contact', 'contact'),
        DepExportColumn(
          'Deposit Difference Today_vs_June30',
          'diff',
          numeric: true,
        ),
      ];
      final rows = list
          .map((r) => [r.name, r.account, r.contact, r.diff.format()])
          .toList();
      final total = _total(list);
      final title = 'Below June 30 Baseline - ${widget.scopeLabel}'.trim();
      final info = <String>[
        if (widget.reportLabel.isNotEmpty) widget.reportLabel,
        'Affected customers: ${list.length}'
            '${list.length != _all.length ? ' of ${_all.length} (filtered)' : ''}',
        'Total negative difference: ${total.format()} ${widget.currency}',
        'Exported: ${depFormatDateTime(DateTime.now().toIso8601String())}',
      ];
      final base =
          'Below_June30_Baseline_${DateTime.now().millisecondsSinceEpoch}';
      switch (fmt) {
        case 'xlsx':
          await depSaveFile(
            DepositExport.buildXlsx(
              rows: rows,
              title: title,
              infoLines: info,
              columns: cols,
              sheetName: 'Below June 30 Baseline',
            ),
            '$base.xlsx',
            DepositExport.xlsxMime,
          );
        case 'pdf':
          await depSaveFile(
            await DepositExport.buildPdf(
              rows: rows,
              title: title,
              infoLines: info,
              columns: cols,
              columnWidths: const [200, 130, 130, 150],
            ),
            '$base.pdf',
            DepositExport.pdfMime,
          );
        case 'docx':
          await depSaveFile(
            DepositExport.buildDocx(
              rows: rows,
              title: title,
              infoLines: info,
              columns: cols,
              columnWidths: const [7000, 4500, 4500, 6400],
            ),
            '$base.docx',
            DepositExport.docxMime,
          );
      }
      if (mounted) {
        depSnack(
          context,
          '${fmt.toUpperCase()} export ready (${list.length} customers).',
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

  // ── UI ───────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final list = _view;
    final total = _total(list);
    final filtered = list.length != _all.length;

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16.0),
        border: Border.all(color: DepColors.line),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1A1B2A74),
            blurRadius: 14,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _titleBar(),
            Padding(
              padding: const EdgeInsets.all(12),
              child: _all.isEmpty
                  ? _noneNotice()
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _totals(list.length, total, filtered),
                        const SizedBox(height: 10),
                        _toolbar(),
                        const SizedBox(height: 10),
                        list.isEmpty ? _noMatch() : _list(list),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _titleBar() {
    return Container(
      color: DepColors.navy,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          const Icon(Icons.trending_down_rounded, color: DepColors.orange),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'BELOW JUNE 30 BASELINE',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                    letterSpacing: 0.3,
                  ),
                ),
                if (widget.scopeLabel.isNotEmpty)
                  Text(
                    widget.scopeLabel,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 11.5,
                      color: Colors.white70,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _noneNotice() {
    return Row(
      children: [
        const Icon(Icons.check_circle_rounded, color: DepColors.positive),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            widget.rows.isEmpty
                ? 'No customer records exist for this employee in the latest published report.'
                : 'No customers are below the June 30 baseline for this employee in the latest published report.',
            style: DepText.body,
          ),
        ),
      ],
    );
  }

  Widget _noMatch() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          const Icon(Icons.search_off_rounded, color: DepColors.navy),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'No customers match "${_search.text.trim()}". Clear the search to see all ${_all.length}.',
              style: DepText.body,
            ),
          ),
        ],
      ),
    );
  }

  Widget _totals(int count, Money total, bool filtered) {
    Widget box(String cap, String value, Color color, Color bg) => Expanded(
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(12.0),
          border: Border(left: BorderSide(color: color, width: 4)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(cap, style: DepText.label, maxLines: 2),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                value,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: color,
                ),
              ),
            ),
          ],
        ),
      ),
    );

    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        box(
          filtered
              ? 'AFFECTED CUSTOMERS (${_all.length} total)'
              : 'AFFECTED CUSTOMERS',
          '$count',
          DepColors.navy,
          DepColors.navySoft,
        ),
        const SizedBox(width: 10),
        box(
          'TOTAL NEGATIVE DIFFERENCE (${widget.currency})',
          total.format(),
          DepColors.negative,
          const Color(0xFFFFF4F4),
        ),
      ],
    );
  }

  Widget _toolbar() {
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

    final searchField = TextField(
      controller: _search,
      onChanged: (_) => setState(() {}),
      style: DepText.body,
      decoration: InputDecoration(
        hintText: 'Filter by name, account or contact',
        isDense: true,
        filled: true,
        fillColor: Colors.white,
        prefixIcon: const Icon(Icons.search_rounded, size: 18),
        suffixIcon: _search.text.isEmpty
            ? null
            : IconButton(
                icon: const Icon(Icons.close_rounded, size: 18),
                onPressed: () => setState(_search.clear),
              ),
        contentPadding: const EdgeInsets.symmetric(vertical: 10),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10.0),
          borderSide: const BorderSide(color: DepColors.navy),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10.0),
          borderSide: const BorderSide(color: DepColors.navy),
        ),
      ),
    );

    final sortField = Container(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        border: Border.all(color: DepColors.navy),
        borderRadius: BorderRadius.circular(10.0),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          DropdownButtonHideUnderline(
            child: DropdownButton<_BSort>(
              value: _sort,
              isDense: true,
              style: DepText.body,
              items: const [
                DropdownMenuItem(
                  value: _BSort.diff,
                  child: Text('Sort: Difference'),
                ),
                DropdownMenuItem(
                  value: _BSort.customer,
                  child: Text('Sort: Customer'),
                ),
                DropdownMenuItem(
                  value: _BSort.account,
                  child: Text('Sort: Account'),
                ),
                DropdownMenuItem(
                  value: _BSort.contact,
                  child: Text('Sort: Contact'),
                ),
              ],
              onChanged: (v) => setState(() {
                _sort = v ?? _BSort.diff;
                _asc = true;
              }),
            ),
          ),
          IconButton(
            tooltip: _asc ? 'Ascending' : 'Descending',
            visualDensity: VisualDensity.compact,
            icon: Icon(
              _asc ? Icons.arrow_upward_rounded : Icons.arrow_downward_rounded,
              size: 18,
              color: DepColors.orange,
            ),
            onPressed: () => setState(() => _asc = !_asc),
          ),
        ],
      ),
    );

    final exportBtn = PopupMenuButton<String>(
      enabled: !_exporting && _all.isNotEmpty,
      tooltip: 'Export',
      onSelected: _export,
      itemBuilder: (_) => [
        item('xlsx', 'Excel (.xlsx)', Icons.table_chart_rounded),
        item('pdf', 'PDF (.pdf)', Icons.picture_as_pdf_rounded),
        item('docx', 'Word (.docx)', Icons.description_rounded),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: DepColors.orange,
          borderRadius: BorderRadius.circular(10.0),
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

    return LayoutBuilder(
      builder: (context, c) {
        if (c.maxWidth > 640) {
          return Row(
            children: [
              Expanded(child: searchField),
              const SizedBox(width: 10),
              sortField,
              const SizedBox(width: 10),
              exportBtn,
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            searchField,
            const SizedBox(height: 8),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [sortField, exportBtn],
            ),
          ],
        );
      },
    );
  }

  /// Tappable column header (used on wide layouts).
  Widget _head(String t, _BSort s, {int flex = 1, bool right = false}) {
    final active = _sort == s;
    return Expanded(
      flex: flex,
      child: InkWell(
        onTap: () => _setSort(s),
        child: Row(
          mainAxisAlignment: right
              ? MainAxisAlignment.end
              : MainAxisAlignment.start,
          children: [
            Flexible(
              child: Text(
                t,
                overflow: TextOverflow.ellipsis,
                style: DepText.label.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(width: 2),
            Icon(
              active
                  ? (_asc
                        ? Icons.arrow_upward_rounded
                        : Icons.arrow_downward_rounded)
                  : Icons.unfold_more_rounded,
              size: 14,
              color: active ? DepColors.orange : Colors.white70,
            ),
          ],
        ),
      ),
    );
  }

  Widget _list(List<_BRec> list) {
    return LayoutBuilder(
      builder: (context, c) {
        final wide = c.maxWidth > 640;
        final maxH = list.length * (wide ? 48.0 : 78.0);
        return Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12.0),
            border: Border.all(color: DepColors.line),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12.0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (wide)
                  Container(
                    color: DepColors.navy,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 12,
                    ),
                    child: Row(
                      children: [
                        _head('Customer Name', _BSort.customer, flex: 4),
                        _head('Account Number', _BSort.account, flex: 3),
                        _head('Customer Contact', _BSort.contact, flex: 3),
                        _head(
                          'Deposit Diff vs June 30',
                          _BSort.diff,
                          flex: 3,
                          right: true,
                        ),
                      ],
                    ),
                  ),
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: maxH.clamp(0.0, 420.0),
                  ),
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: list.length,
                    itemBuilder: (_, i) =>
                        wide ? _wideRow(list[i], i) : _narrowRow(list[i], i),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Color _band(int i) => i.isEven ? Colors.white : DepColors.rowAlt;

  String _or(String v, String fallback) => v.isEmpty ? fallback : v;

  Widget _wideRow(_BRec r, int i) {
    return Container(
      height: 48,
      color: _band(i),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        children: [
          Expanded(
            flex: 4,
            child: Text(
              _or(r.name, 'Missing in source'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: DepText.body.copyWith(
                fontWeight: FontWeight.w600,
                color: r.name.isEmpty ? DepColors.negative : DepColors.text,
              ),
            ),
          ),
          Expanded(
            flex: 3,
            child: Text(
              _or(r.account, 'Missing in source'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: DepText.number.copyWith(
                color: r.account.isEmpty ? DepColors.negative : DepColors.text,
              ),
            ),
          ),
          Expanded(
            flex: 3,
            child: Text(
              _or(r.contact, 'Not available'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: DepText.body,
            ),
          ),
          Expanded(
            flex: 3,
            child: Text(
              r.diff.format(),
              textAlign: TextAlign.right,
              style: DepText.number.copyWith(
                color: DepColors.negative,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _narrowRow(_BRec r, int i) {
    return Container(
      color: _band(i),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _or(r.name, 'Missing in source'),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: DepText.body.copyWith(
                    fontWeight: FontWeight.w700,
                    color: r.name.isEmpty ? DepColors.negative : DepColors.text,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'A/C ${_or(r.account, 'Missing in source')}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: DepText.muted,
                ),
                Text(
                  _or(r.contact, 'Contact not available'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: DepText.muted,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            r.diff.format(),
            style: DepText.number.copyWith(
              color: DepColors.negative,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}
