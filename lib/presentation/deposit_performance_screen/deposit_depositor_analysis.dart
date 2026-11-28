import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../services/deposit_performance_service.dart';
import './deposit_ui.dart';

enum _Kpi { netDiff, outstanding, depositAmount }

enum _Dir { positive, negative }

class _Rec {
  final String name;
  final String account;
  final Money value;
  const _Rec(this.name, this.account, this.value);
}

/// Depositor Analysis: ranks the selected employee's real customers by a
/// verified KPI. Uses ONLY the customer rows already loaded under the user's
/// existing authorization (same rows as the customer table), so chart, table
/// and totals always share one data set. Null/invalid values are excluded and
/// never treated as zero.
class DepDepositorAnalysis extends StatefulWidget {
  final List<Map<String, dynamic>> rows;
  final String scopeLabel;
  final String reportLabel;
  final String currency;
  final bool loading;
  final String? error;
  final VoidCallback? onRetry;

  const DepDepositorAnalysis({
    super.key,
    required this.rows,
    this.scopeLabel = '',
    this.reportLabel = '',
    this.currency = 'ETB',
    this.loading = false,
    this.error,
    this.onRetry,
  });

  @override
  State<DepDepositorAnalysis> createState() => _DepDepositorAnalysisState();
}

class _DepDepositorAnalysisState extends State<DepDepositorAnalysis> {
  _Kpi _kpi = _Kpi.netDiff;
  _Dir _dir = _Dir.negative;
  int _count = 3;
  final _hCtl = ScrollController();

  static const _sky = Color(0xFF38BDF8);
  static const _deep = Color(0xFF26399A);
  static const _orange = Color(0xFFEA933E);
  static const _green = Color(0xFF15803D);
  static const _red = Color(0xFFDC2626);
  static const _ink = Color(0xFF1F2937);

  @override
  void dispose() {
    _hCtl.dispose();
    super.dispose();
  }

  static String _t(dynamic v) => (v ?? '').toString().trim();

  String get _kpiLabel {
    switch (_kpi) {
      case _Kpi.netDiff:
        return 'Net Deposit vs June 30';
      case _Kpi.outstanding:
        return 'Total Outstanding Deposit';
      case _Kpi.depositAmount:
        return 'Deposit Amount';
    }
  }

  Money? _valueOf(Map<String, dynamic> r) {
    switch (_kpi) {
      case _Kpi.netDiff:
        final june = Money.fromJson(r['june30_balance']);
        final cur = Money.fromJson(r['deposit_today']);
        if (june != null && cur != null) return cur - june;
        return Money.fromJson(r['diff_vs_june30']);
      case _Kpi.outstanding:
      case _Kpi.depositAmount:
        return Money.fromJson(r['deposit_today']);
    }
  }

  /// Qualifying customers, each counted once (employee + account + name).
  List<_Rec> _qualifying() {
    final seen = <String>{};
    final out = <_Rec>[];
    for (var i = 0; i < widget.rows.length; i++) {
      final r = widget.rows[i];
      final v = _valueOf(r);
      if (v == null) continue;
      final name = _t(r['customer_name']);
      if (name.isEmpty) continue;
      final acc = _t(r['account_number']);
      final eid = _t(r['employee_staff_id']).toUpperCase();
      final key = acc.isEmpty
          ? 'ROW:${r['id'] ?? i}'
          : '$eid|${acc.toUpperCase()}|${name.toUpperCase()}';
      if (!seen.add(key)) continue;
      out.add(_Rec(name, acc, v));
    }
    return out;
  }

  List<_Rec> _ranked(List<_Rec> all) {
    final list = List<_Rec>.from(all);
    final signed = _kpi == _Kpi.netDiff;
    if (signed) {
      if (_dir == _Dir.positive) {
        list.sort((a, b) => b.value.cents.compareTo(a.value.cents));
      } else {
        list.sort((a, b) => a.value.cents.compareTo(b.value.cents));
      }
    } else {
      if (_dir == _Dir.positive) {
        list.sort((a, b) => b.value.cents.compareTo(a.value.cents));
      } else {
        list.sort((a, b) => a.value.cents.compareTo(b.value.cents));
      }
    }
    return list.take(_count).toList();
  }

  Color _barColor(Money v, int index) {
    if (_kpi == _Kpi.netDiff) {
      if (v.isNegative) return _red;
      if (v.isZero) return Colors.blueGrey;
      return _green;
    }
    return index.isEven ? _deep : _orange;
  }

  Color _textColor(Money v) {
    if (_kpi != _Kpi.netDiff) return _ink;
    if (v.isNegative) return _red;
    if (v.isZero) return _ink;
    return _green;
  }

  String _title() {
    final dir = _dir == _Dir.positive
        ? 'Top $_count Positive'
        : 'Top $_count Negatively Affected';
    return '$dir Depositors (by $_kpiLabel)';
  }

  @override
  Widget build(BuildContext context) {
    return DepCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.bar_chart_rounded, color: _deep),
              const SizedBox(width: 8),
              Expanded(child: Text('Depositor Analysis', style: DepText.h2)),
            ],
          ),
          const SizedBox(height: 10),
          _controls(),
          const SizedBox(height: 12),
          _body(),
        ],
      ),
    );
  }

  Widget _controls() {
    final dd = InputDecoration(
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10.0),
        borderSide: const BorderSide(color: _red),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10.0),
        borderSide: const BorderSide(color: DepColors.line),
      ),
    );
    final kpiField = DropdownButtonFormField<_Kpi>(
      initialValue: _kpi,
      isExpanded: true,
      decoration: dd.copyWith(labelText: 'Analysis Column'),
      items: const [
        DropdownMenuItem(
          value: _Kpi.netDiff,
          child: Text(
            'Net Deposit vs June 30',
            overflow: TextOverflow.ellipsis,
          ),
        ),
        DropdownMenuItem(
          value: _Kpi.outstanding,
          child: Text(
            'Total Outstanding Deposit',
            overflow: TextOverflow.ellipsis,
          ),
        ),
        DropdownMenuItem(
          value: _Kpi.depositAmount,
          child: Text('Deposit Amount', overflow: TextOverflow.ellipsis),
        ),
      ],
      onChanged: (v) => setState(() => _kpi = v ?? _kpi),
    );
    final dirField = DropdownButtonFormField<_Dir>(
      initialValue: _dir,
      isExpanded: true,
      decoration: dd.copyWith(labelText: 'Direction'),
      items: const [
        DropdownMenuItem(
          value: _Dir.positive,
          child: Text('Top Positive', overflow: TextOverflow.ellipsis),
        ),
        DropdownMenuItem(
          value: _Dir.negative,
          child: Text(
            'Top Negatively Affected',
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
      onChanged: (v) => setState(() => _dir = v ?? _dir),
    );
    final stepper = Container(
      decoration: BoxDecoration(
        border: Border.all(color: DepColors.line),
        borderRadius: BorderRadius.circular(10.0),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: 'Fewer',
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.remove, size: 18),
            onPressed: _count > 1 ? () => setState(() => _count--) : null,
          ),
          Container(
            constraints: const BoxConstraints(minWidth: 52),
            alignment: Alignment.center,
            child: Text(
              'Count $_count',
              style: GoogleFonts.inter(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: _ink,
              ),
            ),
          ),
          IconButton(
            tooltip: 'More',
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.add, size: 18),
            onPressed: _count < 20 ? () => setState(() => _count++) : null,
          ),
        ],
      ),
    );

    return LayoutBuilder(
      builder: (context, c) {
        if (c.maxWidth >= 720) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(child: kpiField),
              const SizedBox(width: 10),
              Expanded(child: dirField),
              const SizedBox(width: 10),
              stepper,
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            kpiField,
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(child: dirField),
                const SizedBox(width: 8),
                stepper,
              ],
            ),
          ],
        );
      },
    );
  }

  Widget _body() {
    if (widget.loading) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Center(
          child: CircularProgressIndicator(color: DepColors.orange),
        ),
      );
    }
    if (widget.error != null) {
      return Column(
        children: [
          DepEmpty(icon: Icons.error_outline_rounded, message: widget.error!),
          if (widget.onRetry != null)
            OutlinedButton.icon(
              onPressed: widget.onRetry,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Retry'),
            ),
        ],
      );
    }
    if (widget.rows.isEmpty) {
      return const DepEmpty(
        icon: Icons.people_outline_rounded,
        message:
            'No published customer records are available for the selected employee in the active report.',
      );
    }
    final all = _qualifying();
    if (all.isEmpty) {
      return DepEmpty(
        icon: Icons.warning_amber_rounded,
        message:
            'Data quality: no customer has a valid "$_kpiLabel" value in the active report, so no ranking can be shown.',
      );
    }
    final ranked = _ranked(all);
    var net = Money.zero;
    var grossNeg = Money.zero;
    for (final r in ranked) {
      net = net + r.value;
      if (r.value.isNegative) {
        grossNeg = grossNeg + Money.zero - r.value;
      }
    }
    final signed = _kpi == _Kpi.netDiff;
    final netLabel = signed ? 'Net Effect' : 'Total';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          _title(),
          style: GoogleFonts.inter(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: _ink,
          ),
        ),
        const SizedBox(height: 8),
        _chart(ranked),
        const SizedBox(height: 12),
        _table(ranked),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerRight,
          child: Text(
            '$netLabel: ${net.format()} ${widget.currency}',
            style: GoogleFonts.inter(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: _textColor(net),
            ),
          ),
        ),
        if (signed && !grossNeg.isZero)
          Align(
            alignment: Alignment.centerRight,
            child: Text(
              'Gross Negative Impact: ${grossNeg.format()} ${widget.currency}',
              style: GoogleFonts.inter(fontSize: 12, color: _red),
            ),
          ),
        const SizedBox(height: 4),
        Text(
          '${ranked.length} of ${all.length} qualifying customers'
          '${widget.scopeLabel.isEmpty ? '' : ' • ${widget.scopeLabel}'}'
          '${widget.reportLabel.isEmpty ? '' : ' • ${widget.reportLabel}'}',
          style: DepText.muted,
        ),
      ],
    );
  }

  String _short(String s) => s.length > 12 ? '${s.substring(0, 11)}…' : s;

  String _compact(double v) {
    final a = v.abs();
    final sign = v < 0 ? '-' : '';
    if (a >= 1e9) return '$sign${(a / 1e9).toStringAsFixed(1)}B';
    if (a >= 1e6) return '$sign${(a / 1e6).toStringAsFixed(1)}M';
    if (a >= 1e3) return '$sign${(a / 1e3).toStringAsFixed(0)}K';
    return '$sign${a.toStringAsFixed(0)}';
  }

  Widget _chart(List<_Rec> ranked) {
    final values = ranked.map((e) => e.value.approx).toList();
    var maxV = values.fold<double>(0, (p, e) => e > p ? e : p);
    var minV = values.fold<double>(0, (p, e) => e < p ? e : p);
    if (maxV == 0 && minV == 0) maxV = 1;
    final pad = (maxV - minV) * 0.18;
    final top = maxV > 0 ? maxV + pad : 0.0;
    final bottom = minV < 0 ? minV - pad : 0.0;

    final groups = <BarChartGroupData>[];
    for (var i = 0; i < ranked.length; i++) {
      groups.add(
        BarChartGroupData(
          x: i,
          barRods: [
            BarChartRodData(
              toY: values[i],
              color: _barColor(ranked[i].value, i),
              width: ranked.length > 10 ? 12 : 26,
              borderRadius: BorderRadius.zero,
            ),
          ],
        ),
      );
    }
    final w = (ranked.length * 64.0).clamp(280.0, 1400.0);

    return LayoutBuilder(
      builder: (context, c) {
        final chartW = w > c.maxWidth ? w : c.maxWidth;
        final chart = SizedBox(
          width: chartW,
          height: 240,
          child: BarChart(
            BarChartData(
              minY: bottom,
              maxY: top,
              alignment: BarChartAlignment.spaceAround,
              gridData: FlGridData(
                show: true,
                drawVerticalLine: false,
                getDrawingHorizontalLine: (_) =>
                    const FlLine(color: Color(0xFFE5E7EB), strokeWidth: 1),
              ),
              borderData: FlBorderData(show: false),
              titlesData: FlTitlesData(
                topTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                rightTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                leftTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 46,
                    getTitlesWidget: (v, meta) => Text(
                      _compact(v),
                      style: GoogleFonts.inter(fontSize: 10, color: _ink),
                    ),
                  ),
                ),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 52,
                    getTitlesWidget: (v, meta) {
                      final i = v.toInt();
                      if (i < 0 || i >= ranked.length) {
                        return const SizedBox.shrink();
                      }
                      return Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              ranked[i].value.format(),
                              style: GoogleFonts.inter(
                                fontSize: 9,
                                fontWeight: FontWeight.w600,
                                color: _textColor(ranked[i].value),
                              ),
                            ),
                            Text(
                              _short(ranked[i].name),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.inter(
                                fontSize: 10,
                                color: _ink,
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ),
              barTouchData: BarTouchData(
                touchTooltipData: BarTouchTooltipData(
                  getTooltipItem: (group, gi, rod, ri) {
                    final r = ranked[group.x];
                    return BarTooltipItem(
                      '${r.name}\n${r.value.format()} ${widget.currency}',
                      GoogleFonts.inter(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    );
                  },
                ),
              ),
              barGroups: groups,
            ),
          ),
        );
        if (chartW <= c.maxWidth) return chart;
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: chart,
        );
      },
    );
  }

  Widget _table(List<_Rec> ranked) {
    final header = GoogleFonts.inter(
      fontSize: 12,
      fontWeight: FontWeight.w700,
      color: Colors.white,
    );
    return Scrollbar(
      controller: _hCtl,
      thumbVisibility: true,
      child: SingleChildScrollView(
        controller: _hCtl,
        scrollDirection: Axis.horizontal,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 420),
          child: DataTable(
            headingRowHeight: 38,
            dataRowMinHeight: 38,
            dataRowMaxHeight: 52,
            columnSpacing: 20,
            headingRowColor: const WidgetStatePropertyAll(_deep),
            columns: [
              DataColumn(label: Text('Rank', style: header)),
              DataColumn(label: Text('Customer Name', style: header)),
              DataColumn(label: Text(_kpiLabel, style: header)),
              DataColumn(
                label: Text('Amount (${widget.currency})', style: header),
                numeric: true,
              ),
            ],
            rows: [
              for (var i = 0; i < ranked.length; i++)
                DataRow(
                  color: WidgetStatePropertyAll(
                    i.isEven ? Colors.white : const Color(0xFFF5F9FC),
                  ),
                  cells: [
                    DataCell(Text('${i + 1}', style: DepText.body)),
                    DataCell(
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 240),
                        child: Text(
                          ranked[i].name,
                          style: DepText.body,
                          softWrap: true,
                        ),
                      ),
                    ),
                    DataCell(
                      Text(
                        _kpiLabel,
                        style: DepText.muted.copyWith(color: _sky),
                      ),
                    ),
                    DataCell(
                      Text(
                        ranked[i].value.format(),
                        style: DepText.number.copyWith(
                          color: _textColor(ranked[i].value),
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}
