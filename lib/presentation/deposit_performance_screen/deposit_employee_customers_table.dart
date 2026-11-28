import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../services/deposit_performance_service.dart';
import './deposit_ui.dart';

enum DepJuneStatus { above, below, equal, unavailable }

class _CustRec {
  final String id;
  final String name;
  final String account;
  final Money? june30;
  final Money? current;
  final Money? diff;
  final DepJuneStatus status;
  const _CustRec({
    required this.id,
    required this.name,
    required this.account,
    required this.june30,
    required this.current,
    required this.diff,
    required this.status,
  });
}

enum _Sort { name, account, june30, current, diff, status }

/// Every customer mapped to the selected employee with June 30 classification
/// computed from the ACTUAL balances (current vs June 30). Searchable,
/// sortable, filterable by status, with row selection for follow-up.
class DepEmployeeCustomersTable extends StatefulWidget {
  final List<Map<String, dynamic>> rows;
  final String employeeLabel;
  final String currency;
  final String matchedBy;

  const DepEmployeeCustomersTable({
    super.key,
    required this.rows,
    this.employeeLabel = '',
    this.currency = 'ETB',
    this.matchedBy = '',
  });

  @override
  State<DepEmployeeCustomersTable> createState() =>
      _DepEmployeeCustomersTableState();
}

class _DepEmployeeCustomersTableState extends State<DepEmployeeCustomersTable> {
  final _search = TextEditingController();
  final _hCtl = ScrollController();
  _Sort _sort = _Sort.name;
  bool _asc = true;
  DepJuneStatus? _filter;
  final Set<String> _selected = {};
  List<_CustRec> _all = const [];

  @override
  void initState() {
    super.initState();
    _all = _build(widget.rows);
  }

  @override
  void didUpdateWidget(covariant DepEmployeeCustomersTable old) {
    super.didUpdateWidget(old);
    if (!identical(old.rows, widget.rows)) {
      _all = _build(widget.rows);
      _selected.clear();
    }
  }

  @override
  void dispose() {
    _search.dispose();
    _hCtl.dispose();
    super.dispose();
  }

  static String _t(dynamic v) => (v ?? '').toString().trim();

  static List<_CustRec> _build(List<Map<String, dynamic>> rows) {
    final out = <_CustRec>[];
    for (var i = 0; i < rows.length; i++) {
      final r = rows[i];
      final june = Money.fromJson(r['june30_balance']);
      final cur = Money.fromJson(r['deposit_today']);
      Money? diff;
      if (june != null && cur != null) {
        diff = cur - june;
      } else {
        diff = Money.fromJson(r['diff_vs_june30']);
      }
      final st = diff == null
          ? DepJuneStatus.unavailable
          : diff.isZero
          ? DepJuneStatus.equal
          : diff.isNegative
          ? DepJuneStatus.below
          : DepJuneStatus.above;
      out.add(
        _CustRec(
          id: _t(r['id']).isEmpty ? 'row-$i' : _t(r['id']),
          name: _t(r['customer_name']),
          account: _t(r['account_number']),
          june30: june,
          current: cur,
          diff: diff,
          status: st,
        ),
      );
    }
    return out;
  }

  int _count(DepJuneStatus s) => _all.where((e) => e.status == s).length;

  List<_CustRec> get _view {
    final q = _search.text.trim().toLowerCase();
    var list = _all.where((r) {
      if (_filter != null && r.status != _filter) return false;
      if (q.isEmpty) return true;
      return r.name.toLowerCase().contains(q) ||
          r.account.toLowerCase().contains(q);
    }).toList();
    int cmpText(String a, String b) {
      if (a.isEmpty && b.isEmpty) return 0;
      if (a.isEmpty) return 1;
      if (b.isEmpty) return -1;
      final r = a.toLowerCase().compareTo(b.toLowerCase());
      return _asc ? r : -r;
    }

    int cmpMoney(Money? a, Money? b) {
      if (a == null && b == null) return 0;
      if (a == null) return 1;
      if (b == null) return -1;
      final r = a.cents.compareTo(b.cents);
      return _asc ? r : -r;
    }

    list.sort((x, y) {
      switch (_sort) {
        case _Sort.name:
          return cmpText(x.name, y.name);
        case _Sort.account:
          return cmpText(x.account, y.account);
        case _Sort.june30:
          return cmpMoney(x.june30, y.june30);
        case _Sort.current:
          return cmpMoney(x.current, y.current);
        case _Sort.diff:
          return cmpMoney(x.diff, y.diff);
        case _Sort.status:
          final r = x.status.index.compareTo(y.status.index);
          return _asc ? r : -r;
      }
    });
    return list;
  }

  void _setSort(_Sort s) {
    setState(() {
      if (_sort == s) {
        _asc = !_asc;
      } else {
        _sort = s;
        _asc = true;
      }
    });
  }

  static String _statusLabel(DepJuneStatus s) {
    switch (s) {
      case DepJuneStatus.above:
        return 'Above June 30';
      case DepJuneStatus.below:
        return 'Below June 30';
      case DepJuneStatus.equal:
        return 'Equal to June 30';
      case DepJuneStatus.unavailable:
        return 'Unavailable';
    }
  }

  static Color _statusColor(DepJuneStatus s) {
    switch (s) {
      case DepJuneStatus.above:
        return DepColors.positive;
      case DepJuneStatus.below:
        return DepColors.negative;
      case DepJuneStatus.equal:
        return DepColors.navy;
      case DepJuneStatus.unavailable:
        return DepColors.muted;
    }
  }

  String _money(Money? m) => m == null ? 'Unavailable' : m.format();

  void _followUp(List<_CustRec> chosen) {
    if (chosen.isEmpty) return;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18.0)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(ctx).size.height * 0.75,
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Follow-up list (${chosen.length})', style: DepText.h2),
                  if (widget.employeeLabel.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(widget.employeeLabel, style: DepText.muted),
                    ),
                  const SizedBox(height: 10),
                  Flexible(
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: chosen.length,
                      separatorBuilder: (_, __) =>
                          const Divider(height: 1, color: DepColors.line),
                      itemBuilder: (_, i) {
                        final r = chosen[i];
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      r.name.isEmpty
                                          ? 'Missing in source'
                                          : r.name,
                                      style: DepText.body.copyWith(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    Text(
                                      r.account.isEmpty
                                          ? 'Missing in source'
                                          : r.account,
                                      style: DepText.number,
                                    ),
                                  ],
                                ),
                              ),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  DepDifferenceText(
                                    diff: r.diff,
                                    currency: widget.currency,
                                  ),
                                  Text(
                                    _statusLabel(r.status),
                                    style: DepText.muted.copyWith(
                                      color: _statusColor(r.status),
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      style: depPrimaryButton(),
                      onPressed: () => Navigator.of(ctx).pop(),
                      child: const Text('Close'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _chip(String label, DepJuneStatus? value, int count, Color color) {
    final sel = _filter == value;
    return Padding(
      padding: const EdgeInsets.only(right: 6, bottom: 6),
      child: ChoiceChip(
        label: Text('$label ($count)'),
        selected: sel,
        selectedColor: color.withValues(alpha: 0.18),
        backgroundColor: Colors.white,
        side: BorderSide(color: sel ? color : DepColors.line),
        labelStyle: GoogleFonts.plusJakartaSans(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: sel ? color : DepColors.text,
        ),
        onSelected: (_) => setState(() => _filter = sel ? null : value),
      ),
    );
  }

  Widget _hCell(String t, _Sort s, double w, {bool right = false}) {
    final active = _sort == s;
    return InkWell(
      onTap: () => _setSort(s),
      child: SizedBox(
        width: w,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
          child: Row(
            mainAxisAlignment: right
                ? MainAxisAlignment.end
                : MainAxisAlignment.start,
            children: [
              Flexible(
                child: Text(
                  t,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ),
              if (active)
                Icon(
                  _asc
                      ? Icons.arrow_upward_rounded
                      : Icons.arrow_downward_rounded,
                  size: 14,
                  color: DepColors.orange,
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final view = _view;
    final chosen = _all.where((r) => _selected.contains(r.id)).toList();
    final allSelected =
        view.isNotEmpty && view.every((r) => _selected.contains(r.id));

    const wCheck = 48.0;
    const wName = 210.0;
    const wAcc = 160.0;
    const wJune = 150.0;
    const wCur = 150.0;
    const wDiff = 160.0;
    const wStatus = 160.0;
    const wAct = 110.0;
    const total = wCheck + wName + wAcc + wJune + wCur + wDiff + wStatus + wAct;

    return DepCard(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Customers Mapped to Employee', style: DepText.h2),
          if (widget.employeeLabel.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(widget.employeeLabel, style: DepText.muted),
            ),
          const SizedBox(height: 10),
          Wrap(
            children: [
              _chip('All', null, _all.length, DepColors.navy),
              _chip(
                'Above June 30',
                DepJuneStatus.above,
                _count(DepJuneStatus.above),
                DepColors.positive,
              ),
              _chip(
                'Below June 30',
                DepJuneStatus.below,
                _count(DepJuneStatus.below),
                DepColors.negative,
              ),
              _chip(
                'Equal to June 30',
                DepJuneStatus.equal,
                _count(DepJuneStatus.equal),
                DepColors.navy,
              ),
              if (_count(DepJuneStatus.unavailable) > 0)
                _chip(
                  'Unavailable',
                  DepJuneStatus.unavailable,
                  _count(DepJuneStatus.unavailable),
                  DepColors.muted,
                ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _search,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: 'Search customer name or account number',
                    prefixIcon: const Icon(Icons.search_rounded, size: 20),
                    filled: true,
                    fillColor: Colors.white,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 12,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10.0),
                      borderSide: const BorderSide(color: DepColors.line),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10.0),
                      borderSide: const BorderSide(color: DepColors.line),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10.0),
                      borderSide: const BorderSide(
                        color: DepColors.orange,
                        width: 2,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              ElevatedButton.icon(
                style: depPrimaryButton(),
                onPressed: chosen.isEmpty ? null : () => _followUp(chosen),
                icon: const Icon(Icons.flag_rounded, size: 18),
                label: Text('Follow up (${chosen.length})'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Showing ${view.length} of ${_all.length} customers'
            '${_selected.isEmpty ? '' : ' • ${_selected.length} selected'}',
            style: DepText.muted,
          ),
          const SizedBox(height: 8),
          _all.isEmpty
              ? const DepEmpty(
                  icon: Icons.people_outline_rounded,
                  message:
                      'No customer records for this employee were found in the latest published report.',
                )
              : view.isEmpty
              ? const DepEmpty(
                  icon: Icons.search_off_rounded,
                  message: 'No customers match the current search or filter.',
                )
              : ClipRRect(
                  borderRadius: BorderRadius.circular(10.0),
                  child: Scrollbar(
                    controller: _hCtl,
                    thumbVisibility: true,
                    child: SingleChildScrollView(
                      controller: _hCtl,
                      scrollDirection: Axis.horizontal,
                      child: SizedBox(
                        width: total,
                        child: Column(
                          children: [
                            Container(
                              color: DepColors.tableHeader,
                              child: Row(
                                children: [
                                  SizedBox(
                                    width: wCheck,
                                    child: Checkbox(
                                      value: allSelected,
                                      activeColor: DepColors.orange,
                                      checkColor: Colors.white,
                                      side: const BorderSide(
                                        color: Colors.white,
                                        width: 1.5,
                                      ),
                                      onChanged: (v) => setState(() {
                                        if (v == true) {
                                          _selected.addAll(
                                            view.map((e) => e.id),
                                          );
                                        } else {
                                          _selected.removeAll(
                                            view.map((e) => e.id),
                                          );
                                        }
                                      }),
                                    ),
                                  ),
                                  _hCell('Customer Name', _Sort.name, wName),
                                  _hCell('Account Number', _Sort.account, wAcc),
                                  _hCell(
                                    'June 30 Balance',
                                    _Sort.june30,
                                    wJune,
                                    right: true,
                                  ),
                                  _hCell(
                                    'Current Balance',
                                    _Sort.current,
                                    wCur,
                                    right: true,
                                  ),
                                  _hCell(
                                    'Balance Difference',
                                    _Sort.diff,
                                    wDiff,
                                    right: true,
                                  ),
                                  _hCell('Status', _Sort.status, wStatus),
                                  const SizedBox(width: wAct),
                                ],
                              ),
                            ),
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxHeight: 460),
                              child: ListView.builder(
                                shrinkWrap: true,
                                itemCount: view.length,
                                itemBuilder: (_, i) {
                                  final r = view[i];
                                  final sel = _selected.contains(r.id);
                                  return Container(
                                    color: sel
                                        ? DepColors.orangeSoft
                                        : (i.isEven
                                              ? Colors.white
                                              : DepColors.rowAlt.withValues(
                                                  alpha: 0.45,
                                                )),
                                    child: Row(
                                      children: [
                                        SizedBox(
                                          width: wCheck,
                                          child: Checkbox(
                                            value: sel,
                                            activeColor: DepColors.orange,
                                            onChanged: (v) => setState(() {
                                              if (v == true) {
                                                _selected.add(r.id);
                                              } else {
                                                _selected.remove(r.id);
                                              }
                                            }),
                                          ),
                                        ),
                                        SizedBox(
                                          width: wName,
                                          child: Padding(
                                            padding: const EdgeInsets.all(8),
                                            child: Text(
                                              r.name.isEmpty
                                                  ? 'Missing in source'
                                                  : r.name,
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                              style: DepText.body.copyWith(
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ),
                                        ),
                                        SizedBox(
                                          width: wAcc,
                                          child: Padding(
                                            padding: const EdgeInsets.all(8),
                                            child: Text(
                                              r.account.isEmpty
                                                  ? 'Missing in source'
                                                  : r.account,
                                              overflow: TextOverflow.ellipsis,
                                              style: DepText.number,
                                            ),
                                          ),
                                        ),
                                        SizedBox(
                                          width: wJune,
                                          child: Padding(
                                            padding: const EdgeInsets.all(8),
                                            child: Text(
                                              _money(r.june30),
                                              textAlign: TextAlign.right,
                                              style: DepText.number,
                                            ),
                                          ),
                                        ),
                                        SizedBox(
                                          width: wCur,
                                          child: Padding(
                                            padding: const EdgeInsets.all(8),
                                            child: Text(
                                              _money(r.current),
                                              textAlign: TextAlign.right,
                                              style: DepText.number,
                                            ),
                                          ),
                                        ),
                                        SizedBox(
                                          width: wDiff,
                                          child: Padding(
                                            padding: const EdgeInsets.all(8),
                                            child: Align(
                                              alignment: Alignment.centerRight,
                                              child: DepDifferenceText(
                                                diff: r.diff,
                                                currency: '',
                                              ),
                                            ),
                                          ),
                                        ),
                                        SizedBox(
                                          width: wStatus,
                                          child: Padding(
                                            padding: const EdgeInsets.all(8),
                                            child: Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 8,
                                                    vertical: 4,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: _statusColor(
                                                  r.status,
                                                ).withValues(alpha: 0.12),
                                                borderRadius:
                                                    BorderRadius.circular(20.0),
                                              ),
                                              child: Text(
                                                _statusLabel(r.status),
                                                textAlign: TextAlign.center,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style:
                                                    GoogleFonts.plusJakartaSans(
                                                      fontSize: 11.5,
                                                      fontWeight:
                                                          FontWeight.w800,
                                                      color: _statusColor(
                                                        r.status,
                                                      ),
                                                    ),
                                              ),
                                            ),
                                          ),
                                        ),
                                        SizedBox(
                                          width: wAct,
                                          child: TextButton(
                                            onPressed: () => _followUp([r]),
                                            child: Text(
                                              'Follow up',
                                              style:
                                                  GoogleFonts.plusJakartaSans(
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.w700,
                                                    color: DepColors.orange,
                                                  ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  );
                                },
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
        ],
      ),
    );
  }
}
