import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import './deposit_ui.dart';

const Color kAibOrange = Color(0xFFF26B0F);
const Color kAibBlue = Color(0xFF1E88FF);

/// One chart datum: a short label and the exact numeric value of the source.
class DepChartPoint {
  final String label;
  final double value;
  const DepChartPoint(this.label, this.value);
}

String depCompact(double v) {
  final a = v.abs();
  final s = v < 0 ? '-' : '';
  if (a >= 1e9) return '$s${(a / 1e9).toStringAsFixed(2)}B';
  if (a >= 1e6) return '$s${(a / 1e6).toStringAsFixed(2)}M';
  if (a >= 1e3) return '$s${(a / 1e3).toStringAsFixed(1)}K';
  return '$s${a.toStringAsFixed(a == a.roundToDouble() ? 0 : 2)}';
}

class DepChartCard extends StatelessWidget {
  final String title;
  final Widget child;
  final double height;
  const DepChartCard({
    super.key,
    required this.title,
    required this.child,
    this.height = 300,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16.0),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1A1B2A74),
            blurRadius: 14,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            textAlign: TextAlign.center,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
              color: DepColors.text,
              letterSpacing: 0.2,
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(height: height, child: child),
        ],
      ),
    );
  }
}

/// Bar chart used for both dashboard charts. Bars alternate orange/blue like
/// the reference; the chart is scrollable horizontally when there are many
/// employees, but each bar always keeps a readable width.
class DepBarChart extends StatelessWidget {
  final List<DepChartPoint> points;
  const DepBarChart({super.key, required this.points});

  @override
  Widget build(BuildContext context) {
    if (points.isEmpty) {
      return Center(child: Text('No data available', style: DepText.muted));
    }
    final maxV = points.map((p) => p.value).reduce((a, b) => a > b ? a : b);
    final minV = points.map((p) => p.value).reduce((a, b) => a < b ? a : b);
    final top = maxV <= 0 ? 1.0 : maxV * 1.22;
    final bottom = minV >= 0 ? 0.0 : minV * 1.22;
    final span = (top - bottom).abs();
    final interval = span / 4 == 0 ? 1.0 : span / 4;

    return LayoutBuilder(
      builder: (context, c) {
        const barSlot = 62.0;
        final w = (points.length * barSlot) > c.maxWidth
            ? points.length * barSlot
            : c.maxWidth;
        final chart = SizedBox(
          width: w,
          child: BarChart(
            BarChartData(
              minY: bottom,
              maxY: top,
              alignment: BarChartAlignment.spaceAround,
              gridData: FlGridData(
                show: true,
                drawVerticalLine: false,
                horizontalInterval: interval,
                getDrawingHorizontalLine: (_) =>
                    const FlLine(color: Color(0xFFE6E9F2), strokeWidth: 1),
              ),
              borderData: FlBorderData(show: false),
              barTouchData: BarTouchData(
                touchTooltipData: BarTouchTooltipData(
                  getTooltipItem: (g, gi, rod, ri) => BarTooltipItem(
                    '${points[g.x].label}\n${rod.toY.toStringAsFixed(2)}',
                    const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: 11,
                    ),
                  ),
                ),
              ),
              titlesData: FlTitlesData(
                topTitles: const AxisTitles(),
                rightTitles: const AxisTitles(),
                leftTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 52,
                    interval: interval,
                    getTitlesWidget: (v, m) => Text(
                      depCompact(v),
                      style: DepText.muted.copyWith(fontSize: 10),
                    ),
                  ),
                ),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 54,
                    getTitlesWidget: (v, m) {
                      final i = v.toInt();
                      if (i < 0 || i >= points.length) {
                        return const SizedBox.shrink();
                      }
                      return Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: SizedBox(
                          width: barSlot - 4,
                          child: Text(
                            points[i].label,
                            textAlign: TextAlign.center,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: DepText.body.copyWith(
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
              barGroups: List.generate(points.length, (i) {
                final p = points[i];
                return BarChartGroupData(
                  x: i,
                  showingTooltipIndicators: const [],
                  barRods: [
                    BarChartRodData(
                      toY: p.value,
                      width: 26,
                      color: i.isEven ? kAibOrange : kAibBlue,
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(p.value >= 0 ? 3.0 : 0.0),
                        bottom: Radius.circular(p.value < 0 ? 3.0 : 0.0),
                      ),
                    ),
                  ],
                );
              }),
            ),
          ),
        );
        return Stack(
          children: [
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: chart,
            ),
          ],
        );
      },
    );
  }
}
