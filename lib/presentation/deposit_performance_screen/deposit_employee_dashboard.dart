import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../services/deposit_performance_service.dart';
import '../../services/supabase_service.dart';
import './deposit_ui.dart';

/// Personal view. Data comes from dep_employee_performance, which derives the
/// employee from verified credentials on the server – no employee id is ever
/// sent from the client.
class DepositEmployeeDashboard extends StatefulWidget {
  const DepositEmployeeDashboard({super.key});

  @override
  State<DepositEmployeeDashboard> createState() =>
      _DepositEmployeeDashboardState();
}

class _DepositEmployeeDashboardState extends State<DepositEmployeeDashboard> {
  final _svc = DepositPerformanceService.instance;
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _rows = [];
  Map<String, dynamic> _ref = {};
  DateTime? _from;
  DateTime? _to;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        _svc.myPerformance(from: _from, to: _to),
        _svc.activeReference(),
      ]);
      if (!mounted) return;
      setState(() {
        _rows = results[0] as List<Map<String, dynamic>>;
        _ref = results[1] as Map<String, dynamic>;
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

  Future<void> _pick(bool from) async {
    final d = await showDatePicker(
      context: context,
      initialDate: (from ? _from : _to) ?? DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (d == null) return;
    setState(() => from ? _from = d : _to = d);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final name = SupabaseService.instance.currentUser?.fullName ?? '';
    final latest = _rows.isEmpty ? null : _rows.first;
    final diff = latest == null
        ? null
        : depDifference(latest['deposit_balance'], latest['june30_balance']);
    final neg = diff?.isNegative ?? false;
    final cur = (latest?['currency'] ?? 'ETB').toString();
    final dep = Money.fromJson(latest?['deposit_balance']);
    final base = Money.fromJson(latest?['june30_balance']);

    return Scaffold(
      backgroundColor: DepColors.bg,
      body: Column(
        children: [
          DepHeader(
            title: 'Deposit Performance',
            subtitle: latest == null
                ? 'My deposit performance'
                : 'As of ${depFormatDate(latest['performance_date'])}',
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
                      padding: const EdgeInsets.all(14),
                      children: [
                        _referenceStatus(),
                        const SizedBox(height: 12),
                        _filters(),
                        const SizedBox(height: 12),
                        if (_rows.isEmpty)
                          const DepCard(
                            child: DepEmpty(
                              icon: Icons.account_balance_wallet_outlined,
                              message:
                                  'Your personal deposit figures are not available yet. They appear here once verified records exist for your account.',
                            ),
                          )
                        else ...[
                          DepCard(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'LATEST DEPOSIT BALANCE',
                                  style: DepText.label,
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  name,
                                  style: DepText.body.copyWith(
                                    fontWeight: FontWeight.w700,
                                    color: neg
                                        ? DepColors.negative
                                        : DepColors.text,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    dep == null
                                        ? 'Unavailable'
                                        : '${dep.format()} $cur',
                                    style: const TextStyle(
                                      fontSize: 26,
                                      fontWeight: FontWeight.w800,
                                      color: DepColors.navy,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: DepStat(
                                  label: 'June 30 reference',
                                  value: base == null
                                      ? 'Unavailable'
                                      : base.format(),
                                  icon: Icons.flag_rounded,
                                  accent: DepColors.orange,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: DepStat(
                                  label: 'Difference',
                                  value: diff == null
                                      ? 'Unavailable'
                                      : diff.format(signed: true),
                                  icon: neg
                                      ? Icons.trending_down_rounded
                                      : Icons.trending_up_rounded,
                                  accent: neg
                                      ? DepColors.negative
                                      : DepColors.positive,
                                  valueColor: neg ? DepColors.negative : null,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          _explain(diff),
                          const SizedBox(height: 12),
                          if (_rows.length >= 2) _chart(),
                          const SizedBox(height: 12),
                          Text('My history', style: DepText.h2),
                          const SizedBox(height: 8),
                          ..._rows.map(_historyTile),
                        ],
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _referenceStatus() {
    final exists = _ref['exists'] == true;
    final fy = (_ref['financial_year'] ?? '').toString();
    return DepCard(
      color: DepColors.navySoft,
      child: Row(
        children: [
          Icon(
            exists ? Icons.verified_rounded : Icons.info_outline_rounded,
            color: exists ? DepColors.positive : DepColors.muted,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              exists
                  ? 'A deposit performance reference is active for your branch${fy.isEmpty ? '' : ' ($fy)'}${_ref['performance_date'] == null ? '' : ', dated ${depFormatDate(_ref['performance_date'])}'}.'
                  : 'No deposit performance reference has been set for your branch yet.',
              style: DepText.body,
            ),
          ),
        ],
      ),
    );
  }

  Widget _filters() {
    return DepCard(
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          OutlinedButton.icon(
            style: depSecondaryButton(),
            onPressed: () => _pick(true),
            icon: const Icon(Icons.event_rounded, size: 18),
            label: Text(
              _from == null
                  ? 'From date'
                  : depFormatDate(_from!.toIso8601String()),
            ),
          ),
          OutlinedButton.icon(
            style: depSecondaryButton(),
            onPressed: () => _pick(false),
            icon: const Icon(Icons.event_available_rounded, size: 18),
            label: Text(
              _to == null ? 'To date' : depFormatDate(_to!.toIso8601String()),
            ),
          ),
          if (_from != null || _to != null)
            TextButton(
              onPressed: () {
                setState(() {
                  _from = null;
                  _to = null;
                });
                _load();
              },
              child: const Text(
                'Clear',
                style: TextStyle(color: DepColors.orange),
              ),
            ),
        ],
      ),
    );
  }

  Widget _explain(Money? diff) {
    String msg;
    IconData icon;
    Color color;
    if (diff == null) {
      msg =
          'A June 30 reference balance is not available, so the comparison cannot be shown.';
      icon = Icons.info_outline_rounded;
      color = DepColors.muted;
    } else if (diff.isNegative) {
      msg = 'Your balance is below the June 30 reference.';
      icon = Icons.south_east_rounded;
      color = DepColors.negative;
    } else if (diff.isZero) {
      msg = 'Your balance is unchanged from the June 30 reference.';
      icon = Icons.horizontal_rule_rounded;
      color = DepColors.navy;
    } else {
      msg = 'Your balance is above the June 30 reference.';
      icon = Icons.north_east_rounded;
      color = DepColors.positive;
    }
    return DepCard(
      color: DepColors.navySoft,
      child: Row(
        children: [
          Icon(icon, color: color),
          const SizedBox(width: 10),
          Expanded(child: Text(msg, style: DepText.body)),
        ],
      ),
    );
  }

  Widget _chart() {
    final pts = _rows.reversed.toList();
    final spots = <FlSpot>[];
    for (var i = 0; i < pts.length; i++) {
      final m = Money.fromJson(pts[i]['deposit_balance']);
      if (m != null) spots.add(FlSpot(i.toDouble(), m.approx));
    }
    if (spots.length < 2) return const SizedBox.shrink();
    return DepCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Balance over time', style: DepText.h2),
          const SizedBox(height: 12),
          SizedBox(
            height: 180,
            child: LineChart(
              LineChartData(
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: false,
                  getDrawingHorizontalLine: (_) =>
                      const FlLine(color: DepColors.line, strokeWidth: 1),
                ),
                borderData: FlBorderData(show: false),
                titlesData: const FlTitlesData(show: false),
                lineTouchData: LineTouchData(
                  touchTooltipData: LineTouchTooltipData(
                    getTooltipItems: (touched) => touched.map((t) {
                      final p = pts[t.x.toInt()];
                      final m = Money.fromJson(p['deposit_balance']);
                      return LineTooltipItem(
                        '${depFormatDate(p['performance_date'])}\n${m?.format() ?? ''}',
                        const TextStyle(color: Colors.white, fontSize: 11),
                      );
                    }).toList(),
                  ),
                ),
                lineBarsData: [
                  LineChartBarData(
                    spots: spots,
                    isCurved: true,
                    color: DepColors.orange,
                    barWidth: 3,
                    dotData: const FlDotData(show: true),
                    belowBarData: BarAreaData(
                      show: true,
                      color: DepColors.orange.withValues(alpha: 0.12),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _historyTile(Map<String, dynamic> r) {
    final diff = depDifference(r['deposit_balance'], r['june30_balance']);
    final neg = diff?.isNegative ?? false;
    final cur = (r['currency'] ?? 'ETB').toString();
    final dep = Money.fromJson(r['deposit_balance']);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: DepCard(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    depFormatDate(r['performance_date']),
                    style: DepText.muted,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    dep == null ? 'Unavailable' : '${dep.format()} $cur',
                    style: DepText.number.copyWith(
                      color: neg ? DepColors.negative : DepColors.text,
                    ),
                  ),
                ],
              ),
            ),
            DepDifferenceText(diff: diff, currency: cur),
          ],
        ),
      ),
    );
  }
}
