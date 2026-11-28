import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

// Deposit Blue + Orange banking color constants
const Color _kDepositBlue = Color(0xFF1B365D);
const Color _kBankingOrange = Color(0xFFD25A15);
const Color _kLightBlue = Color(0xFF1565C0);
const Color _kSkyBlue = Color(0xFF1976D2);

/// Format a number with thousands separators, no unnecessary decimals.
String _fmtCardNumber(dynamic v) {
  if (v == null) return '0';
  final double d = (v is num)
      ? v.toDouble()
      : double.tryParse(v.toString()) ?? 0.0;
  if (d == 0) return '0';
  final bool hasDec = (d - d.truncateToDouble()).abs() >= 0.005;
  final String raw = hasDec ? d.toStringAsFixed(2) : d.truncate().toString();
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

class HomeSummaryCardWidget extends StatelessWidget {
  final String title;
  final List<Map<String, String>> cards;

  const HomeSummaryCardWidget({
    super.key,
    required this.title,
    required this.cards,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 3,
              height: 16,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [_kDepositBlue, _kBankingOrange],
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                ),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(width: 6),
            Text(
              title,
              style: GoogleFonts.inter(
                fontWeight: FontWeight.w700,
                fontSize: 13,
                color: _kDepositBlue,
                letterSpacing: 0.3,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: cards
              .asMap()
              .entries
              .map(
                (entry) => Expanded(
                  child: Container(
                    margin: EdgeInsets.only(
                      right: entry.key < cards.length - 1 ? 8 : 0,
                    ),
                    child: _BankingKpiCard(
                      card: entry.value,
                      cardIndex: entry.key,
                    ),
                  ),
                ),
              )
              .toList(),
        ),
      ],
    );
  }
}

class _BankingKpiCard extends StatelessWidget {
  final Map<String, String> card;
  final int cardIndex;

  const _BankingKpiCard({required this.card, required this.cardIndex});

  IconData _iconForLabel(String label) {
    final l = label.toLowerCase();
    if (l.contains('deposit')) return Icons.account_balance_rounded;
    if (l.contains('customer') || l.contains('base')) {
      return Icons.people_rounded;
    }
    if (l.contains('a-birr') || l.contains('birr')) {
      return Icons.mobile_friendly_rounded;
    }
    if (l.contains('card')) return Icons.credit_card_rounded;
    if (l.contains('cash')) return Icons.payments_rounded;
    if (l.contains('loan')) return Icons.request_quote_rounded;
    if (l.contains('digital')) return Icons.phone_android_rounded;
    if (l.contains('biller')) return Icons.receipt_long_rounded;
    return Icons.bar_chart_rounded;
  }

  Color _headerColorForIndex(int index) {
    switch (index % 3) {
      case 0:
        return _kDepositBlue;
      case 1:
        return _kSkyBlue;
      default:
        return _kLightBlue;
    }
  }

  @override
  Widget build(BuildContext context) {
    final label = card['label'] ?? '';
    final rawValue = card['value'] ?? '0';
    final unit = card['unit'] ?? '';
    final icon = _iconForLabel(label);

    // Re-format the value with thousands separators
    final double? numVal = double.tryParse(rawValue.replaceAll(',', ''));
    final String displayValue = numVal != null
        ? _fmtCardNumber(numVal)
        : rawValue;

    final Color headerColor = _headerColorForIndex(cardIndex);
    const Color accentColor = _kBankingOrange;

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12.0),
        border: Border.all(color: headerColor.withAlpha(50)),
        boxShadow: [
          BoxShadow(
            color: headerColor.withAlpha(20),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header strip with gradient
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [headerColor, headerColor.withAlpha(210)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(11),
              ),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    color: Colors.white.withAlpha(40),
                    borderRadius: BorderRadius.circular(4.0),
                  ),
                  child: Icon(icon, size: 11, color: Colors.white),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    label,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.inter(
                      fontSize: 8,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                      letterSpacing: 0.2,
                    ),
                  ),
                ),
              ],
            ),
          ),
          // Value area
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    displayValue,
                    style: GoogleFonts.inter(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: accentColor,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                if (unit.isNotEmpty)
                  Text(
                    unit,
                    style: GoogleFonts.inter(
                      fontSize: 9,
                      color: Colors.grey.shade500,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
              ],
            ),
          ),
          // Dual-color bottom accent bar: blue + orange
          Container(
            height: 3,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [headerColor, accentColor],
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
              ),
              borderRadius: const BorderRadius.vertical(
                bottom: Radius.circular(11),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
