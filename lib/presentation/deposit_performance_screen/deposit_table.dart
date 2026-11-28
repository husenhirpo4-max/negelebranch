import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../services/deposit_performance_service.dart';
import './deposit_charts.dart';
import './deposit_ui.dart';

const String depNA = 'Not available';

/// Fixed column widths so the full table can be laid out at its true width
/// (used both on screen inside a horizontal scroller and in the off-screen
/// full capture).
class DepTable {
  static const double wId = 130;
  static const double wName = 200;
  static const double wMapped = 110;
  static const double wToday = 150;
  static const double wDiffY = 150;
  static const double wJune = 140;
  static const double wDiffJ = 150;
  static const double wMonthEnd = 150;
  static const double wTarget = 130;
  static const double total =
      wId +
      wName +
      wMapped +
      wToday +
      wDiffY +
      wJune +
      wDiffJ +
      wMonthEnd +
      wTarget +
      24;
}

class DepDataTable extends StatelessWidget {
  final List<Map<String, dynamic>> rows;

  /// When true the table is laid out at its full width with no inner scroller
  /// (for the off-screen capture).
  final bool expanded;
  const DepDataTable({super.key, required this.rows, this.expanded = false});

  static TextStyle get _head => GoogleFonts.plusJakartaSans(
    fontSize: 12,
    fontWeight: FontWeight.w800,
    color: Colors.white,
    height: 1.2,
  );

  Widget _hc(String t, double w, {bool right = false}) => SizedBox(
    width: w,
    child: Text(
      t,
      textAlign: right ? TextAlign.right : TextAlign.left,
      style: _head,
    ),
  );

  String _money(dynamic v) {
    final m = Money.fromJson(v);
    return m == null ? depNA : m.format();
  }

  Widget _numCell(dynamic v, double w, {bool signedRed = false}) {
    final m = Money.fromJson(v);
    final neg = signedRed && (m?.isNegative ?? false);
    return SizedBox(
      width: w,
      child: Text(
        m == null ? depNA : m.format(),
        textAlign: TextAlign.right,
        style: m == null
            ? DepText.muted.copyWith(fontSize: 11, fontStyle: FontStyle.italic)
            : DepText.number.copyWith(
                fontSize: 12,
                color: neg ? DepColors.negative : DepColors.text,
                fontWeight: neg ? FontWeight.w700 : FontWeight.w500,
              ),
      ),
    );
  }

  String _target(Map<String, dynamic> r) {
    final m = Money.fromJson(r['target_plan']);
    return m == null ? depNA : m.format();
  }

  @override
  Widget build(BuildContext context) {
    final header = Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      decoration: const BoxDecoration(color: DepColors.tableHeader),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          _hc('Employee ID', DepTable.wId),
          _hc('Employee Name', DepTable.wName),
          _hc('Number Of\nMapped Account', DepTable.wMapped, right: true),
          _hc('Outstanding\nDeposit_Today', DepTable.wToday, right: true),
          _hc(
            'Deposit Difference\nToday_Vs_Yesterday',
            DepTable.wDiffY,
            right: true,
          ),
          _hc('Account\nJunebalance', DepTable.wJune, right: true),
          _hc(
            'Deposit Difference\nToday_vs_June30',
            DepTable.wDiffJ,
            right: true,
          ),
          _hc('Account Balance\nAtMonthEnd', DepTable.wMonthEnd, right: true),
          _hc('Target\nPlanDate', DepTable.wTarget, right: true),
        ],
      ),
    );

    final body = <Widget>[
      for (var i = 0; i < rows.length; i++) _row(rows[i], i),
    ];
    if (rows.isEmpty) {
      body.add(
        Padding(
          padding: const EdgeInsets.all(20),
          child: Text('No employee rows to display.', style: DepText.muted),
        ),
      );
    }

    final table = SizedBox(
      width: DepTable.total,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [header, ...body],
      ),
    );

    if (expanded) return table;
    return LayoutBuilder(
      builder: (context, c) {
        final inner = Scrollbar(
          thumbVisibility: true,
          notificationPredicate: (n) => n.depth == 0,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: table,
          ),
        );
        return inner;
      },
    );
  }

  Widget _row(Map<String, dynamic> r, int i) {
    final mapped = r['mapped_accounts_count'];
    final mappedText = mapped == null || mapped.toString().isEmpty
        ? depNA
        : mapped.toString();
    final id = (r['employee_staff_id'] ?? '').toString();
    final name = (r['employee_name'] ?? r['employee_username'] ?? '')
        .toString();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      decoration: BoxDecoration(
        color: i.isEven ? DepColors.rowAlt : Colors.white,
      ),
      child: Row(
        children: [
          SizedBox(
            width: DepTable.wId,
            child: Text(
              id.isEmpty ? depNA : id,
              overflow: TextOverflow.ellipsis,
              style: DepText.body.copyWith(fontSize: 12),
            ),
          ),
          SizedBox(
            width: DepTable.wName,
            child: Text(
              name.isEmpty ? depNA : name,
              overflow: TextOverflow.ellipsis,
              style: DepText.body.copyWith(fontSize: 12),
            ),
          ),
          SizedBox(
            width: DepTable.wMapped,
            child: Text(
              mappedText,
              textAlign: TextAlign.right,
              style: DepText.number.copyWith(
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          _numCell(r['deposit_balance'], DepTable.wToday),
          _numCell(r['diff_vs_yesterday'], DepTable.wDiffY, signedRed: true),
          _numCell(r['june30_balance'], DepTable.wJune),
          _numCell(r['diff_vs_june30'], DepTable.wDiffJ, signedRed: true),
          _numCell(r['month_end_balance'], DepTable.wMonthEnd),
          SizedBox(
            width: DepTable.wTarget,
            child: Text(
              _target(r),
              textAlign: TextAlign.right,
              style: DepText.number.copyWith(fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }
}

/// Dashboard KPI card (reference style: icon left, caption + big value right,
/// coloured accent corner on the right edge).
class DepKpiCard extends StatelessWidget {
  final String caption;
  final String value;
  final IconData icon;
  final Color accent;
  final Color? valueColor;
  final List<String>? metricOptions;
  final String? metricSelected;
  final ValueChanged<String>? onMetricChanged;
  const DepKpiCard({
    super.key,
    required this.caption,
    required this.value,
    required this.icon,
    required this.accent,
    this.valueColor,
    this.metricOptions,
    this.metricSelected,
    this.onMetricChanged,
  });

  Widget _captionWidget() {
    final style = GoogleFonts.plusJakartaSans(
      fontSize: 13,
      fontWeight: FontWeight.w800,
      color: Colors.white,
      height: 1.2,
    );
    final menuStyle = style.copyWith(color: DepColors.text);
    final opts = metricOptions;
    if (opts == null || opts.isEmpty) {
      return Text(
        caption.replaceFirst(RegExp(r'^\(\d\)\s*'), ''),
        textAlign: TextAlign.center,
        maxLines: 3,
        overflow: TextOverflow.ellipsis,
        style: style,
      );
    }
    return DropdownButtonHideUnderline(
      child: DropdownButton<String>(
        isExpanded: true,
        isDense: true,
        value: opts.contains(metricSelected) ? metricSelected : opts.first,
        icon: const Icon(Icons.arrow_drop_down_rounded, color: Colors.white),
        style: style,
        dropdownColor: Colors.white,
        selectedItemBuilder: (_) => opts
            .map(
              (o) => Align(
                alignment: Alignment.center,
                child: Text(
                  caption.replaceFirst(RegExp(r'^\(\d\)\s*'), ''),
                  textAlign: TextAlign.center,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: style,
                ),
              ),
            )
            .toList(),
        items: opts
            .map(
              (o) => DropdownMenuItem<String>(
                value: o,
                child: Text(
                  o,
                  overflow: TextOverflow.ellipsis,
                  style: menuStyle,
                ),
              ),
            )
            .toList(),
        onChanged: onMetricChanged == null
            ? null
            : (v) {
                if (v != null) onMetricChanged!(v);
              },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14.0),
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
        borderRadius: BorderRadius.circular(14.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              color: accent,
              padding: const EdgeInsets.fromLTRB(10, 12, 10, 10),
              constraints: const BoxConstraints(minHeight: 96),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, color: Colors.white, size: 28),
                  const SizedBox(height: 6),
                  _captionWidget(),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  value,
                  textAlign: TextAlign.center,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    color: valueColor ?? accent,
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

/// Helper kept here so the screen file stays short.
String depChartLabel(Map<String, dynamic> r) {
  final n = (r['employee_name'] ?? r['employee_username'] ?? '')
      .toString()
      .trim();
  if (n.isEmpty) return '—';
  final parts = n.split(RegExp(r'\s+'));
  return parts.length <= 2 ? n : '${parts[0]}\n${parts[1]}';
}

DepChartPoint? depPoint(Map<String, dynamic> r, String key) {
  final m = Money.fromJson(r[key]);
  if (m == null) return null;
  return DepChartPoint(depChartLabel(r), m.approx);
}

Color depAccentFor(bool negative) => negative ? kAibOrange : kAibBlue;
