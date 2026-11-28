import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../services/deposit_performance_service.dart';

/// Orange-and-blue palette scoped to Deposit Performance only.
class DepColors {
  static const orange = Color(0xFFE87C1E);
  static const orangeSoft = Color(0xFFFDEBD7);
  static const navy = Color(0xFF1B2A74);
  static const navyDeep = Color(0xFF14205C);
  static const navySoft = Color(0xFFE3E8F6);
  static const bg = Color(0xFFF2F5FB);
  static const surface = Colors.white;
  static const line = Color(0xFFD9DEEC);
  static const text = Color(0xFF1A1F36);
  static const muted = Color(0xFF5E6580);
  static const negative = Color(0xFFD32F2F);
  static const positive = Color(0xFF1B7F4B);
  static const tableHeader = Color(0xFF1B2A74);
  static const rowAlt = Color(0xFFD6E4F5);
}

class DepText {
  static TextStyle h1 = GoogleFonts.plusJakartaSans(
    fontSize: 20,
    fontWeight: FontWeight.w800,
    color: Colors.white,
  );
  static TextStyle h2 = GoogleFonts.plusJakartaSans(
    fontSize: 15,
    fontWeight: FontWeight.w700,
    color: DepColors.navy,
  );
  static TextStyle body = GoogleFonts.plusJakartaSans(
    fontSize: 13,
    color: DepColors.text,
  );
  static TextStyle muted = GoogleFonts.plusJakartaSans(
    fontSize: 12,
    color: DepColors.muted,
  );
  static TextStyle label = GoogleFonts.plusJakartaSans(
    fontSize: 11,
    fontWeight: FontWeight.w700,
    letterSpacing: 0.3,
    color: DepColors.muted,
  );
  static TextStyle number = GoogleFonts.jetBrainsMono(
    fontSize: 12.5,
    color: DepColors.text,
    fontWeight: FontWeight.w500,
  );
}

/// Difference of two nullable amounts; null when either is missing. When the
/// report supplies its own difference column [reported], that value wins.
Money? depDifference(dynamic deposit, dynamic baseline, [dynamic reported]) {
  final rep = Money.fromJson(reported);
  if (rep != null) return rep;
  final d = Money.fromJson(deposit);
  final b = Money.fromJson(baseline);
  if (d == null || b == null) return null;
  return d - b;
}

String depFormatDate(dynamic v) {
  if (v == null) return '—';
  final dt = DateTime.tryParse(v.toString());
  if (dt == null) return v.toString();
  const m = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  return '${dt.day.toString().padLeft(2, '0')} ${m[dt.month - 1]} ${dt.year}';
}

/// Date and time (local) for upload / confirmation timestamps.
String depFormatDateTime(dynamic v) {
  if (v == null) return '—';
  final parsed = DateTime.tryParse(v.toString());
  if (parsed == null) return v.toString();
  final dt = parsed.toLocal();
  final hh = dt.hour.toString().padLeft(2, '0');
  final mm = dt.minute.toString().padLeft(2, '0');
  return '${depFormatDate(dt.toIso8601String())}, $hh:$mm';
}

/// Difference cell: red when numerically negative, "Unavailable" when missing.
class DepDifferenceText extends StatelessWidget {
  final Money? diff;
  final String currency;
  final bool bold;
  const DepDifferenceText({
    super.key,
    required this.diff,
    this.currency = 'ETB',
    this.bold = true,
  });

  @override
  Widget build(BuildContext context) {
    if (diff == null) {
      return Text(
        'Unavailable',
        style: DepText.muted.copyWith(fontStyle: FontStyle.italic),
      );
    }
    final neg = diff!.isNegative; // numeric comparison, not string matching
    return Text(
      '${diff!.format(signed: true)} $currency',
      style: DepText.number.copyWith(
        color: neg ? DepColors.negative : DepColors.text,
        fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
      ),
    );
  }
}

class DepCard extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  final Color? color;
  const DepCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(14),
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: color ?? DepColors.surface,
        borderRadius: BorderRadius.circular(14.0),
        border: Border.all(color: DepColors.line),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0F26399A),
            blurRadius: 14,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: child,
    );
  }
}

class DepHeader extends StatelessWidget {
  final String title;
  final String subtitle;
  final List<Widget> actions;
  const DepHeader({
    super.key,
    required this.title,
    required this.subtitle,
    this.actions = const [],
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [DepColors.navyDeep, DepColors.navy, Color(0xFF3A4FB5)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          stops: [0.0, 0.6, 1.0],
        ),
      ),
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 18),
      child: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                IconButton(
                  icon: const Icon(
                    Icons.arrow_back_rounded,
                    color: Colors.white,
                  ),
                  onPressed: () => Navigator.of(context).maybePop(),
                ),
                Expanded(child: Text(title, style: DepText.h1)),
                ...actions,
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(left: 16, right: 16),
              child: Row(
                children: [
                  Container(
                    width: 6,
                    height: 6,
                    decoration: const BoxDecoration(
                      color: DepColors.orange,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 12,
                        color: const Color(0xFFD7DCF3),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class DepStat extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color accent;
  final Color? valueColor;
  const DepStat({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    this.accent = DepColors.navy,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    return DepCard(
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10.0),
            ),
            child: Icon(icon, color: accent, size: 20),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label.toUpperCase(),
                  style: DepText.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    value,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: valueColor ?? DepColors.text,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class DepEmpty extends StatelessWidget {
  final IconData icon;
  final String message;
  const DepEmpty({super.key, required this.icon, required this.message});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 20),
      child: Column(
        children: [
          Icon(icon, size: 40, color: DepColors.orange),
          const SizedBox(height: 10),
          Text(
            message,
            textAlign: TextAlign.center,
            style: DepText.muted.copyWith(fontSize: 13),
          ),
        ],
      ),
    );
  }
}

ButtonStyle depPrimaryButton() => ElevatedButton.styleFrom(
  backgroundColor: DepColors.orange,
  foregroundColor: Colors.white,
  minimumSize: const Size(48, 46),
  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10.0)),
  textStyle: GoogleFonts.plusJakartaSans(
    fontWeight: FontWeight.w700,
    fontSize: 13,
  ),
);

ButtonStyle depSecondaryButton() => OutlinedButton.styleFrom(
  foregroundColor: DepColors.navy,
  side: const BorderSide(color: DepColors.navy),
  minimumSize: const Size(48, 46),
  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10.0)),
  textStyle: GoogleFonts.plusJakartaSans(
    fontWeight: FontWeight.w700,
    fontSize: 13,
  ),
);

void depSnack(BuildContext context, String msg, {bool error = false}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: error ? DepColors.negative : DepColors.navy,
        behavior: SnackBarBehavior.floating,
      ),
    );
}

/// Asks for the password when the session was restored without a credential.
Future<bool> depEnsureCredential(BuildContext context) async {
  final svc = DepositPerformanceService.instance;
  if (svc.hasCredential) return true;
  final ctrl = TextEditingController();
  String? err;
  final ok = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setS) => AlertDialog(
        backgroundColor: Colors.white,
        title: Text('Confirm your password', style: DepText.h2),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Deposit data is protected. Re-enter your password to continue.',
              style: DepText.muted,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              obscureText: true,
              decoration: InputDecoration(
                labelText: 'Password',
                errorText: err,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10.0),
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: depPrimaryButton(),
            onPressed: () async {
              final good = await svc.verifyPassword(ctrl.text);
              if (good) {
                if (ctx.mounted) Navigator.pop(ctx, true);
              } else {
                setS(() => err = 'Incorrect password');
              }
            },
            child: const Text('Continue'),
          ),
        ],
      ),
    ),
  );
  return ok == true;
}
