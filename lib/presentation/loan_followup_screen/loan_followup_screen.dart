import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:web/web.dart' as web;

class _LoanPersistenceStore {
  static const String _dbName = 'AwashLoanFollowupDB';
  static const String _storeName = 'loanSheets';
  static const String _recordKey = 'latest_loan_sheet';
  static const String _legacyLocalKey = 'awash_loan_followup_sheet_v1';
  static String? _memoryFallback;

  static Future<web.IDBDatabase?> _openDb() async {
    if (!kIsWeb) return null;
    final completer = Completer<web.IDBDatabase?>();
    try {
      final request = web.window.indexedDB.open(_dbName, 1);
      request.onupgradeneeded = ((web.IDBVersionChangeEvent event) {
        final db = request.result as web.IDBDatabase;
        if (!db.objectStoreNames.contains(_storeName)) {
          db.createObjectStore(_storeName);
        }
      }).toJS;
      request.onsuccess = ((web.Event event) {
        completer.complete(request.result as web.IDBDatabase);
      }).toJS;
      request.onerror = ((web.Event event) {
        completer.complete(null);
      }).toJS;
    } catch (_) {
      completer.complete(null);
    }
    return completer.future;
  }

  static Future<String?> read() async {
    if (kIsWeb) {
      final db = await _openDb();
      if (db != null) {
        try {
          final completer = Completer<String?>();
          final tx = db.transaction(_storeName.toJS, 'readonly');
          final store = tx.objectStore(_storeName);
          final req = store.get(_recordKey.toJS);
          req.onsuccess = ((web.Event event) {
            final res = req.result;
            if (res != null && res.isA<JSString>()) {
              completer.complete((res as JSString).toDart);
            } else {
              completer.complete(null);
            }
          }).toJS;
          req.onerror = ((web.Event event) {
            completer.complete(null);
          }).toJS;
          final fromIdb = await completer.future;
          db.close();
          if (fromIdb != null && fromIdb.isNotEmpty) {
            _memoryFallback = fromIdb;
            return fromIdb;
          }
        } catch (_) {
          try {
            db.close();
          } catch (_) {}
        }
      }

      try {
        final legacy = web.window.localStorage.getItem(_legacyLocalKey);
        if (legacy != null && legacy.isNotEmpty) {
          _memoryFallback = legacy;
          await write(legacy);
          return legacy;
        }
      } catch (_) {}
    }
    return _memoryFallback;
  }

  static Future<bool> write(String? jsonString) async {
    _memoryFallback = jsonString;
    if (!kIsWeb) return true;

    if (jsonString == null || jsonString.isEmpty) {
      await clear();
      return true;
    }

    bool saved = false;
    final db = await _openDb();
    if (db != null) {
      try {
        final completer = Completer<bool>();
        final tx = db.transaction(_storeName.toJS, 'readwrite');
        final store = tx.objectStore(_storeName);
        final req = store.put(jsonString.toJS, _recordKey.toJS);
        req.onsuccess = ((web.Event event) {
          completer.complete(true);
        }).toJS;
        req.onerror = ((web.Event event) {
          completer.complete(false);
        }).toJS;
        saved = await completer.future;
        db.close();
      } catch (_) {
        try {
          db.close();
        } catch (_) {}
      }
    }

    try {
      web.window.localStorage.setItem(_legacyLocalKey, jsonString);
      saved = true;
    } catch (_) {}

    return saved;
  }

  static Future<void> clear() async {
    _memoryFallback = null;
    if (!kIsWeb) return;

    final db = await _openDb();
    if (db != null) {
      try {
        final completer = Completer<void>();
        final tx = db.transaction(_storeName.toJS, 'readwrite');
        final store = tx.objectStore(_storeName);
        final req = store.delete(_recordKey.toJS);
        req.onsuccess = ((web.Event event) {
          completer.complete();
        }).toJS;
        req.onerror = ((web.Event event) {
          completer.complete();
        }).toJS;
        await completer.future;
        db.close();
      } catch (_) {
        try {
          db.close();
        } catch (_) {}
      }
    }

    try {
      web.window.localStorage.removeItem(_legacyLocalKey);
    } catch (_) {}
  }
}

/// Preserves exact string formatting from the uploaded document, including
/// leading zeros (e.g., "011770113021600" or "0911223344").
String preserveLeadingZeros(String? raw) {
  if (raw == null) return '';
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return '';
  final scientific = RegExp(r'^[0-9]+(?:\.[0-9]+)?[eE][+-]?[0-9]+$');
  if (scientific.hasMatch(trimmed)) {
    final parsed = double.tryParse(trimmed);
    if (parsed != null && parsed == parsed.truncateToDouble()) {
      return parsed.toInt().toString();
    }
  }
  return trimmed;
}

/// Normalizes Ethiopian mobile numbers to +2519XXXXXXXX / +2517XXXXXXXX,
/// or returns null if the value is not a standard 9-digit ET mobile.
String? normalizeEthiopianMobile(String? raw) {
  if (raw == null) return null;
  final preserved = preserveLeadingZeros(raw);
  if (preserved.isEmpty) return null;
  if (RegExp(r'[A-Za-z]').hasMatch(preserved)) return null;

  String digits = preserved.replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.isEmpty) return null;

  if (digits.startsWith('00251') && digits.length == 14) {
    digits = digits.substring(5);
  } else if (digits.startsWith('251') && digits.length == 12) {
    digits = digits.substring(3);
  } else if (digits.startsWith('0') && digits.length == 10) {
    digits = digits.substring(1);
  }

  if (digits.length == 9 && (digits.startsWith('9') || digits.startsWith('7'))) {
    return '+251$digits';
  }
  return null;
}

/// Returns a display-safe contact string: normalized +251 mobile if matched,
/// otherwise the original leading-zero-preserved string.
String formatContactForDisplay(String? raw) {
  final preserved = preserveLeadingZeros(raw);
  if (preserved.isEmpty) return '';
  return normalizeEthiopianMobile(preserved) ?? preserved;
}

bool _looksLikePhoneNumber(String raw) {
  final s = preserveLeadingZeros(raw);
  if (s.isEmpty || RegExp(r'[A-Za-z]').hasMatch(s)) return false;
  if (normalizeEthiopianMobile(s) != null) return true;
  final digitsOnly = s.replaceAll(RegExp(r'[^0-9]'), '');
  if (digitsOnly.length >= 7 && digitsOnly.length <= 15) {
    final hasPhonePunctuation = s.startsWith('+') ||
        s.startsWith('0') ||
        s.contains('-') ||
        s.contains(' ');
    if (hasPhonePunctuation ||
        digitsOnly.length == 9 ||
        digitsOnly.length == 10 ||
        digitsOnly.length == 12) {
      return true;
    }
  }
  return false;
}

/// Parses an annual interest rate from strings like "14%", "20.75", "8", or "0.14".
double? parseAnnualInterestRateFraction(String? raw) {
  if (raw == null) return null;
  final s = raw.trim();
  if (s.isEmpty || s == '—' || s == '-') return null;

  final numVal = double.tryParse(s.replaceAll(RegExp(r'[^0-9.\-]'), ''));
  if (numVal == null || numVal < 0) return null;

  if (s.contains('%')) {
    return numVal / 100.0;
  }
  if (numVal > 0 && numVal < 1.0) {
    return numVal;
  }
  return numVal / 100.0;
}

class TenureDifference {
  final int years;
  final int months;
  final int days;
  final String label;

  const TenureDifference({
    required this.years,
    required this.months,
    required this.days,
    required this.label,
  });
}

TenureDifference calculateTenureMinusDates(DateTime start, DateTime end) {
  final s = DateTime(start.year, start.month, start.day);
  final e = DateTime(end.year, end.month, end.day);

  if (!e.isAfter(s)) {
    return const TenureDifference(
      years: 0,
      months: 0,
      days: 0,
      label: '0 Days',
    );
  }

  int years = e.year - s.year;
  int months = e.month - s.month;
  int days = e.day - s.day;

  if (days < 0) {
    months -= 1;
    final prevMonthDays = DateTime(e.year, e.month, 0).day;
    days += prevMonthDays;
  }
  if (months < 0) {
    years -= 1;
    months += 12;
  }

  final exactYears = e.difference(s).inDays / 365.2425;
  final nearestYear = exactYears.round();
  if (nearestYear >= 1 && (exactYears - nearestYear).abs() < 0.015) {
    return TenureDifference(
      years: nearestYear,
      months: 0,
      days: 0,
      label: '$nearestYear ${nearestYear == 1 ? 'Year' : 'Years'}',
    );
  }

  final parts = <String>[];
  if (years > 0) {
    parts.add('$years ${years == 1 ? 'Year' : 'Years'}');
  }
  if (months > 0) {
    parts.add('$months ${months == 1 ? 'Month' : 'Months'}');
  }
  if (days > 0 || parts.isEmpty) {
    parts.add('$days ${days == 1 ? 'Day' : 'Days'}');
  }

  return TenureDifference(
    years: years,
    months: months,
    days: days,
    label: parts.join(' '),
  );
}

enum RepaymentFrequency {
  monthly,
  quarterly,
  semiannually,
  annually;

  String get label {
    switch (this) {
      case RepaymentFrequency.monthly:
        return 'Monthly';
      case RepaymentFrequency.quarterly:
        return 'Quarterly';
      case RepaymentFrequency.semiannually:
        return 'Semiannually';
      case RepaymentFrequency.annually:
        return 'Annually';
    }
  }

  int get monthsPerPeriod {
    switch (this) {
      case RepaymentFrequency.monthly:
        return 1;
      case RepaymentFrequency.quarterly:
        return 3;
      case RepaymentFrequency.semiannually:
        return 6;
      case RepaymentFrequency.annually:
        return 12;
    }
  }

  static RepaymentFrequency? tryParse(String? raw) {
    final cleaned = (raw ?? '').trim().toLowerCase();
    if (cleaned.isEmpty) return null;

    final compact = cleaned.replaceAll(RegExp(r'[^a-z0-9]'), '');
    if (compact.contains('quarter') ||
        compact == 'q' ||
        compact == '3m' ||
        compact == '90d' ||
        compact == 'quarterly') {
      return RepaymentFrequency.quarterly;
    }
    if (compact.contains('semi') ||
        compact.contains('half') ||
        compact == '6m' ||
        compact == '180d' ||
        compact == 'semiannually' ||
        compact == 'semiannual' ||
        compact == 'biannual' ||
        compact == 'biannually') {
      return RepaymentFrequency.semiannually;
    }
    if (compact.contains('annual') ||
        compact.contains('year') ||
        compact == 'y' ||
        compact == 'a' ||
        compact == '12m' ||
        compact == '365d' ||
        compact == 'annually' ||
        compact == 'yearly') {
      return RepaymentFrequency.annually;
    }
    if (compact.contains('month') ||
        compact == 'm' ||
        compact == '1m' ||
        compact == '30d' ||
        compact == 'monthly') {
      return RepaymentFrequency.monthly;
    }
    return null;
  }

  static RepaymentFrequency parse(String? raw) {
    return tryParse(raw) ?? RepaymentFrequency.monthly;
  }
}

class LoanFollowupRecord {
  final String accountNumber;
  final String borrowerName;
  final double loanAmount;
  final DateTime startingDate;
  final DateTime endDate;
  final RepaymentFrequency repaymentMode;
  final String interestText;
  final double outstandingBalance;
  final double arrearsAmount;
  final String contactText;

  int paidTermsCount;
  bool noPaymentRecorded;

  LoanFollowupRecord({
    required String accountNumber,
    required this.borrowerName,
    required this.loanAmount,
    required this.startingDate,
    DateTime? endDate,
    required this.repaymentMode,
    this.interestText = '',
    required this.outstandingBalance,
    required this.arrearsAmount,
    required String contactText,
    this.paidTermsCount = 0,
    this.noPaymentRecorded = false,
  })  : accountNumber = preserveLeadingZeros(accountNumber),
        endDate = _dateOnly(
          endDate ?? _addMonths(_dateOnly(startingDate), 12),
        ),
        contactText = formatContactForDisplay(contactText);

  TenureDifference get tenure => calculateTenureMinusDates(startingDate, endDate);

  String get tenureLabel => tenure.label;

  double? get annualRateFraction => parseAnnualInterestRateFraction(interestText);

  double calculatedInterestOnOutstanding(DateTime referenceDate) {
    final rate = annualRateFraction;
    if (rate == null || rate <= 0 || outstandingBalance <= 0) return 0.0;

    final start = _dateOnly(startingDate);
    final end = _dateOnly(endDate);
    final ref = _dateOnly(referenceDate);
    final effectiveEnd = ref.isAfter(end) ? end : ref;

    if (!effectiveEnd.isAfter(start)) return 0.0;
    final elapsedDays = effectiveEnd.difference(start).inDays;
    final yearFraction = elapsedDays / 365.0;
    return outstandingBalance * rate * yearFraction;
  }

  double annualizedInterestOnOutstanding() {
    final rate = annualRateFraction;
    if (rate == null || rate <= 0 || outstandingBalance <= 0) return 0.0;
    return outstandingBalance * rate;
  }

  String interestCalculationSummary(DateTime referenceDate) {
    final rate = annualRateFraction;
    if (rate == null || rate <= 0) {
      return 'No numeric interest rate in Interest column';
    }
    final pct =
        (rate * 100).toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');
    final start = _dateOnly(startingDate);
    final end = _dateOnly(endDate);
    final ref = _dateOnly(referenceDate);
    final effectiveEnd = ref.isAfter(end) ? end : ref;
    final days =
        effectiveEnd.isAfter(start) ? effectiveEnd.difference(start).inDays : 0;
    return '$pct% p.a. on Outstanding Balance ($days days elapsed)';
  }

  Map<String, dynamic> toJson() => {
        'accountNumber': accountNumber,
        'borrowerName': borrowerName,
        'loanAmount': loanAmount,
        'startingDate': startingDate.toIso8601String(),
        'endDate': endDate.toIso8601String(),
        'repaymentMode': repaymentMode.name,
        'interestText': interestText,
        'outstandingBalance': outstandingBalance,
        'arrearsAmount': arrearsAmount,
        'contactText': contactText,
        'paidTermsCount': paidTermsCount,
        'noPaymentRecorded': noPaymentRecorded,
      };

  factory LoanFollowupRecord.fromJson(Map<String, dynamic> map) {
    final modeName = (map['repaymentMode'] ?? 'monthly').toString();
    final mode = RepaymentFrequency.values.firstWhere(
      (e) => e.name == modeName,
      orElse: () => RepaymentFrequency.monthly,
    );
    final start = _dateOnly(
      DateTime.tryParse((map['startingDate'] ?? '').toString()) ??
          DateTime.now(),
    );
    final parsedEnd = DateTime.tryParse((map['endDate'] ?? '').toString());
    final rawContact = formatContactForDisplay(
      (map['contactText'] ?? map['phoneNumber'] ?? '').toString(),
    );

    return LoanFollowupRecord(
      accountNumber: preserveLeadingZeros(map['accountNumber']?.toString()),
      borrowerName: (map['borrowerName'] ?? '').toString(),
      loanAmount: (map['loanAmount'] as num?)?.toDouble() ?? 0.0,
      startingDate: start,
      endDate: parsedEnd,
      repaymentMode: mode,
      interestText: (map['interestText'] ?? '').toString(),
      outstandingBalance:
          (map['outstandingBalance'] as num?)?.toDouble() ?? 0.0,
      arrearsAmount: (map['arrearsAmount'] as num?)?.toDouble() ??
          (map['repaymentAmount'] as num?)?.toDouble() ??
          0.0,
      contactText: rawContact,
      paidTermsCount: (map['paidTermsCount'] as num?)?.toInt() ?? 0,
      noPaymentRecorded: map['noPaymentRecorded'] == true ||
          map['forceUnpaidActiveTerm'] == true,
    );
  }

  static DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  static DateTime _addMonths(DateTime base, int months) {
    final totalMonths = (base.year * 12 + (base.month - 1)) + months;
    final year = totalMonths ~/ 12;
    final month = (totalMonths % 12) + 1;
    final maxDay = DateTime(year, month + 1, 0).day;
    final day = base.day > maxDay ? maxDay : base.day;
    return DateTime(year, month, day);
  }

  List<DateTime> get scheduledInstallmentDates {
    final start = _dateOnly(startingDate);
    final end = _dateOnly(endDate);
    if (!end.isAfter(start)) return [end];

    final dates = <DateTime>[];
    final stepMonths = repaymentMode.monthsPerPeriod;
    int step = 1;

    while (step <= 1200) {
      final candidate = _addMonths(start, step * stepMonths);
      if (!candidate.isBefore(end)) {
        break;
      }
      dates.add(candidate);
      step++;
    }

    if (dates.isEmpty || dates.last != end) {
      dates.add(end);
    }
    return dates;
  }

  int get totalPeriodsInTenure => scheduledInstallmentDates.length;

  DateTime dueDateForTerm(int termNumber) {
    final schedule = scheduledInstallmentDates;
    if (schedule.isEmpty) return _dateOnly(endDate);
    final idx = (termNumber - 1).clamp(0, schedule.length - 1);
    return schedule[idx];
  }

  List<DateTime> _allDueDatesUpTo(DateTime referenceDate) {
    final today = _dateOnly(referenceDate);
    final dueDates = <DateTime>[];
    for (final d in scheduledInstallmentDates) {
      if (!d.isAfter(today)) {
        dueDates.add(d);
      } else {
        break;
      }
    }
    return dueDates;
  }

  List<DateTime> unpaidDueDates(DateTime referenceDate) {
    final allDue = _allDueDatesUpTo(referenceDate);
    final skip = paidTermsCount.clamp(0, allDue.length);
    final remaining = allDue.sublist(skip);

    if (remaining.isEmpty && noPaymentRecorded) {
      final termIdx = paidTermsCount.clamp(0, totalPeriodsInTenure - 1);
      return [scheduledInstallmentDates[termIdx]];
    }
    return remaining;
  }

  DateTime activeDueDate(DateTime referenceDate) {
    final unpaid = unpaidDueDates(referenceDate);
    if (unpaid.isNotEmpty) {
      return unpaid.first;
    }
    final nextTerm = (paidTermsCount + 1).clamp(1, totalPeriodsInTenure);
    return dueDateForTerm(nextTerm);
  }

  int daysDeltaFromDueDate(DateTime referenceDate) {
    final today = _dateOnly(referenceDate);
    final due = _dateOnly(activeDueDate(today));
    return today.difference(due).inDays;
  }

  String classificationStatus(DateTime referenceDate) {
    final unpaid = unpaidDueDates(referenceDate);
    if (unpaid.isEmpty) {
      return 'Normal';
    }
    final deltaDays = daysDeltaFromDueDate(referenceDate);
    if (deltaDays <= 0) {
      return 'Normal';
    }
    if (deltaDays <= 30) {
      return 'Pass';
    }
    if (deltaDays <= 90) {
      return 'SM';
    }
    return 'NPL';
  }

  bool isInArrears(DateTime referenceDate) {
    final unpaid = unpaidDueDates(referenceDate);
    if (unpaid.isEmpty) return false;
    return daysDeltaFromDueDate(referenceDate) > 0;
  }

  bool paTicked(DateTime referenceDate) {
    if (noPaymentRecorded) return false;
    final dueUpToToday = _allDueDatesUpTo(referenceDate).length;
    if (dueUpToToday > 0) {
      return paidTermsCount >= dueUpToToday;
    }
    return paidTermsCount > 0;
  }

  bool npTicked(DateTime referenceDate) {
    if (noPaymentRecorded) return true;
    final dueUpToToday = _allDueDatesUpTo(referenceDate).length;
    if (dueUpToToday > 0) {
      return paidTermsCount < dueUpToToday;
    }
    return false;
  }

  void onTickPa(DateTime referenceDate) {
    noPaymentRecorded = false;
    final dueUpToToday = _allDueDatesUpTo(referenceDate).length;
    if (dueUpToToday > paidTermsCount) {
      paidTermsCount = dueUpToToday;
    } else if (paidTermsCount < totalPeriodsInTenure) {
      paidTermsCount++;
    }
  }

  void onTickNp(DateTime referenceDate) {
    final dueUpToToday = _allDueDatesUpTo(referenceDate).length;
    if (paidTermsCount > 0 && paidTermsCount >= dueUpToToday) {
      paidTermsCount--;
    }
    noPaymentRecorded = true;
  }

  /// Shows only the number of days (no year):
  /// - Passed / overdue schedule date -> red text ("X days over")
  /// - Upcoming / in-front schedule date -> green text ("X days left")
  String overLeftDateColumnText(DateTime referenceDate) {
    final delta = daysDeltaFromDueDate(referenceDate);
    if (delta > 0) {
      return '$delta ${delta == 1 ? 'day' : 'days'} over';
    }
    final left = delta.abs();
    return '$left ${left == 1 ? 'day' : 'days'} left';
  }
}

class LoanFollowupScreen extends StatefulWidget {
  final String branchName;

  const LoanFollowupScreen({
    super.key,
    this.branchName = 'Arsi Negele Branch',
  });

  @override
  State<LoanFollowupScreen> createState() => _LoanFollowupScreenState();
}

class _LoanFollowupScreenState extends State<LoanFollowupScreen> {
  static const int _maxUploadBytes = 50 * 1024 * 1024;
  static const Color _awashNavy = Color(0xFF002B5C);
  static const Color _awashNavyDark = Color(0xFF001B3B);
  static const Color _awashOrange = Color(0xFFF37021);
  static const Color _awashSurface = Color(0xFFF4F7FB);

  final List<LoanFollowupRecord> _records = [];
  final GlobalKey _fullTableCaptureKey = GlobalKey();
  final GlobalKey _dashboardCaptureKey = GlobalKey();

  String _selectedFilter = 'All';
  String _searchText = '';
  bool _showDashboardView = false;
  bool _showCalculatedInterest = false;
  bool _isLoadingFile = false;
  bool _isExportingPng = false;
  bool _isRestoring = true;
  String? _loadedFileName;
  String? _uploadError;

  final NumberFormat _moneyFormat = NumberFormat('#,##0.##');
  final DateFormat _dateFormat = DateFormat('dd/MM/yyyy');

  @override
  void initState() {
    super.initState();
    _restoreSavedDocument();
  }

  Future<void> _restoreSavedDocument() async {
    final raw = await _LoanPersistenceStore.read();
    if (raw == null || raw.trim().isEmpty) {
      if (mounted) setState(() => _isRestoring = false);
      return;
    }
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final listRaw = decoded['records'];
      final restored = <LoanFollowupRecord>[];
      if (listRaw is List) {
        for (final item in listRaw) {
          if (item is Map<String, dynamic>) {
            restored.add(LoanFollowupRecord.fromJson(item));
          } else if (item is Map) {
            restored.add(
              LoanFollowupRecord.fromJson(Map<String, dynamic>.from(item)),
            );
          }
        }
      }
      if (mounted) {
        setState(() {
          if (restored.isNotEmpty) {
            _records
              ..clear()
              ..addAll(restored);
            _loadedFileName = decoded['fileName']?.toString();
          }
          if (decoded['showCalculatedInterest'] is bool) {
            _showCalculatedInterest = decoded['showCalculatedInterest'] as bool;
          }
          _isRestoring = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isRestoring = false);
    }
  }

  Future<void> _persistCurrentDocument() async {
    if (_records.isEmpty) {
      await _LoanPersistenceStore.clear();
      return;
    }
    final payload = jsonEncode({
      'fileName': _loadedFileName ?? 'Uploaded Loan Sheet',
      'savedAt': DateTime.now().toIso8601String(),
      'showCalculatedInterest': _showCalculatedInterest,
      'records': _records.map((r) => r.toJson()).toList(),
    });
    await _LoanPersistenceStore.write(payload);
  }

  Future<void> _toggleCalculatedInterestView() async {
    setState(() => _showCalculatedInterest = !_showCalculatedInterest);
    await _persistCurrentDocument();
  }

  void _showInterestDetailsDialog(LoanFollowupRecord rec, DateTime now) {
    final accrued = rec.calculatedInterestOnOutstanding(now);
    final annual = rec.annualizedInterestOnOutstanding();
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          rec.borrowerName,
          style: const TextStyle(
            color: _awashNavy,
            fontWeight: FontWeight.w800,
            fontSize: 16,
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Account: ${rec.accountNumber.isEmpty ? "—" : rec.accountNumber}',
            ),
            const SizedBox(height: 6),
            Text(
              'Outstanding Balance: ${_moneyFormat.format(rec.outstandingBalance)}',
            ),
            Text(
              'Sheet Interest: ${rec.interestText.isEmpty ? "—" : rec.interestText}',
            ),
            const Divider(height: 16),
            Text(
              'Accrued Interest (to ${_dateFormat.format(now)}): ${_moneyFormat.format(accrued)}',
              style: const TextStyle(
                fontWeight: FontWeight.w800,
                color: _awashNavyDark,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Annualized Interest on Outstanding: ${_moneyFormat.format(annual)} / yr',
              style: const TextStyle(fontSize: 12, color: Colors.black87),
            ),
            const SizedBox(height: 6),
            Text(
              rec.interestCalculationSummary(now),
              style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Future<void> _deleteSavedDocument() async {
    setState(() {
      _records.clear();
      _loadedFileName = null;
      _uploadError = null;
      _selectedFilter = 'All';
      _searchText = '';
    });
    await _LoanPersistenceStore.clear();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Saved loan sheet deleted.'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  List<LoanFollowupRecord> get _visibleRecords {
    final now = DateTime.now();
    return _records.where((rec) {
      final status = rec.classificationStatus(now);
      if (_selectedFilter == 'Arrears') {
        if (!rec.isInArrears(now)) return false;
      } else if (_selectedFilter != 'All' && status != _selectedFilter) {
        return false;
      }

      if (_searchText.trim().isNotEmpty) {
        final q = _searchText.trim().toLowerCase();
        final matchesName = rec.borrowerName.toLowerCase().contains(q);
        final matchesAcct = rec.accountNumber.toLowerCase().contains(q);
        final matchesContact = rec.contactText.toLowerCase().contains(q);
        final matchesMode = rec.repaymentMode.label.toLowerCase().contains(q);
        final matchesStatus = status.toLowerCase().contains(q);
        if (!matchesName &&
            !matchesAcct &&
            !matchesContact &&
            !matchesMode &&
            !matchesStatus) {
          return false;
        }
      }
      return true;
    }).toList();
  }

  Future<void> _initiateCall(LoanFollowupRecord rec) async {
    final phone = formatContactForDisplay(rec.contactText);
    if (phone.trim().isEmpty) return;

    await Clipboard.setData(ClipboardData(text: phone));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: _awashNavy,
        behavior: SnackBarBehavior.floating,
        content: Text(
          'Calling $phone (${rec.borrowerName}) · Contact copied',
          style: const TextStyle(color: Colors.white),
        ),
      ),
    );
  }

  bool _triggerWebPngDownload(Uint8List bytes, String fileName) {
    if (!kIsWeb) return false;
    try {
      final jsArray = bytes.toJS;
      final parts = <JSAny>[jsArray].toJS;
      final options = web.BlobPropertyBag(type: 'image/png');
      final blob = web.Blob(parts, options);
      final url = web.URL.createObjectURL(blob);

      final anchor =
          web.document.createElement('a') as web.HTMLAnchorElement;
      anchor.href = url;
      anchor.download = fileName;
      anchor.style.display = 'none';

      web.document.body?.appendChild(anchor);
      anchor.click();
      anchor.remove();
      web.URL.revokeObjectURL(url);
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _captureWidgetAsPng(
    GlobalKey boundaryKey, {
    required String baseFileName,
  }) async {
    if (_isExportingPng) return;
    setState(() => _isExportingPng = true);

    try {
      await WidgetsBinding.instance.endOfFrame;
      final boundary = boundaryKey.currentContext?.findRenderObject()
          as RenderRepaintBoundary?;
      if (boundary == null) {
        throw Exception('Unable to capture view for PNG export.');
      }

      final ui.Image image = await boundary.toImage(pixelRatio: 3.0);
      final ByteData? byteData =
          await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();

      if (byteData == null) {
        throw Exception('Failed to encode high-quality PNG image.');
      }

      final Uint8List pngBytes = byteData.buffer.asUint8List();
      final stampedName =
          '${baseFileName}_${DateFormat('yyyyMMdd_HHmm').format(DateTime.now())}.png';

      final downloaded = _triggerWebPngDownload(pngBytes, stampedName);
      if (!downloaded) {
        await Clipboard.setData(ClipboardData(text: stampedName));
      }

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: _awashNavy,
          behavior: SnackBarBehavior.floating,
          content: Text(
            downloaded
                ? 'Downloaded $stampedName (${pngBytes.lengthInBytes ~/ 1024} KB) to your device Downloads folder.'
                : 'PNG ready (${pngBytes.lengthInBytes ~/ 1024} KB): $stampedName',
            style: const TextStyle(color: Colors.white),
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: Colors.red.shade700,
          behavior: SnackBarBehavior.floating,
          content: Text(
            e.toString().replaceFirst('Exception: ', ''),
            style: const TextStyle(color: Colors.white),
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isExportingPng = false);
      }
    }
  }

  Future<void> _handleUploadSheet() async {
    setState(() {
      _uploadError = null;
      _isLoadingFile = true;
    });

    try {
      final pickResult = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['xlsx', 'xls', 'csv', 'tsv', 'txt'],
        withData: true,
        withReadStream: true,
      );

      if (pickResult == null || pickResult.files.isEmpty) {
        setState(() => _isLoadingFile = false);
        return;
      }

      final file = pickResult.files.single;
      Uint8List? bytes = file.bytes;

      if (bytes == null && file.readStream != null) {
        final buffer = <int>[];
        await for (final chunk in file.readStream!) {
          buffer.addAll(chunk);
          if (buffer.length > _maxUploadBytes) {
            throw Exception('File exceeds the 50 MB size limit.');
          }
        }
        bytes = Uint8List.fromList(buffer);
      }

      if (bytes == null || bytes.isEmpty) {
        throw Exception(
          'Unable to read file content. Please verify the file and try again.',
        );
      }

      if (bytes.length > _maxUploadBytes) {
        final mb = (bytes.length / (1024 * 1024)).toStringAsFixed(2);
        throw Exception('File size is $mb MB, which exceeds the 50 MB limit.');
      }

      final ext = (file.extension ?? '').toLowerCase();
      final List<List<String>> tableRows;

      if (ext == 'xlsx' || ext == 'xls') {
        tableRows = _parseSpreadsheetBytes(bytes, ext);
      } else {
        tableRows = _parseDelimitedText(utf8.decode(bytes, allowMalformed: true));
      }

      final mappedLoans = _buildRecordsFromRows(tableRows);
      if (mappedLoans.isEmpty) {
        throw Exception(
          'No borrower loan rows could be extracted from "${file.name}". Please ensure your sheet includes Account Number, Borrower Name, Loan Amount, Starting Date, End Date, Mode of Repayment, Interest, Outstanding Balance, Arrears/Repayment Amount, and Contact.',
        );
      }

      setState(() {
        _records
          ..clear()
          ..addAll(mappedLoans);
        _loadedFileName = file.name;
        _isLoadingFile = false;
      });
      await _persistCurrentDocument();
    } catch (e) {
      setState(() {
        _uploadError = e.toString().replaceFirst('Exception: ', '');
        _isLoadingFile = false;
      });
    }
  }

  List<List<String>> _parseSpreadsheetBytes(Uint8List bytes, String ext) {
    try {
      final archive = ZipDecoder().decodeBytes(bytes, verify: false);
      if (archive.isNotEmpty) {
        final sharedStrings = <String>[];
        ArchiveFile? sharedStringsFile;
        final worksheetFiles = <ArchiveFile>[];

        for (final entry in archive.files) {
          if (!entry.isFile) continue;
          final lowerName = entry.name.toLowerCase().replaceAll('\\', '/');
          if (lowerName.endsWith('sharedstrings.xml')) {
            sharedStringsFile = entry;
          } else if (lowerName.endsWith('.xml') &&
              (lowerName.contains('worksheet') ||
                  RegExp(r'sheet\d*\.xml$').hasMatch(lowerName))) {
            worksheetFiles.add(entry);
          }
        }

        worksheetFiles.sort(
          (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
        );

        if (sharedStringsFile != null) {
          final ssText = utf8.decode(
            sharedStringsFile.content as List<int>,
            allowMalformed: true,
          );
          sharedStrings.addAll(_extractSharedStrings(ssText));
        }

        for (final ws in worksheetFiles) {
          final sheetXmlText = utf8.decode(
            ws.content as List<int>,
            allowMalformed: true,
          );
          final parsed = _extractWorksheetRows(sheetXmlText, sharedStrings);
          if (parsed.length >= 2) return parsed;
        }
      }
    } catch (_) {}

    final decoded = utf8.decode(bytes, allowMalformed: true);
    final xmlRows = _extractWorksheetRows(decoded, const []);
    if (xmlRows.length >= 2) return xmlRows;

    final htmlRows = _extractHtmlTableRows(decoded);
    if (htmlRows.length >= 2) return htmlRows;

    final delimited = _parseDelimitedText(decoded);
    if (delimited.length >= 2) return delimited;

    throw Exception(
      'Could not read .$ext file. Please export or save your sheet as .xlsx or .csv and try again.',
    );
  }

  List<String> _extractSharedStrings(String xmlText) {
    final results = <String>[];
    final siRegex = RegExp(r'<si\b[^>]*>([\s\S]*?)</si>', caseSensitive: false);
    final tRegex = RegExp(r'<t\b[^>]*>([\s\S]*?)</t>', caseSensitive: false);

    for (final siMatch in siRegex.allMatches(xmlText)) {
      final body = siMatch.group(1) ?? '';
      final buf = StringBuffer();
      for (final tMatch in tRegex.allMatches(body)) {
        buf.write(_decodeXmlEntities(tMatch.group(1) ?? ''));
      }
      results.add(buf.toString());
    }
    return results;
  }

  List<List<String>> _extractWorksheetRows(
    String xmlText,
    List<String> sharedStrings,
  ) {
    final rowsOut = <List<String>>[];
    final rowRegex = RegExp(
      r'<(?:[a-zA-Z0-9_]+:)?row\b[^>]*>([\s\S]*?)</(?:[a-zA-Z0-9_]+:)?row>',
      caseSensitive: false,
    );
    final cellRegex = RegExp(
      r'<(?:[a-zA-Z0-9_]+:)?c\b([^>]*)>([\s\S]*?)</(?:[a-zA-Z0-9_]+:)?c>',
      caseSensitive: false,
    );
    final attrRegex = RegExp(r'''([a-zA-Z0-9_:]+)\s*=\s*["']([^"']*)["']''');
    final vRegex = RegExp(
      r'<(?:[a-zA-Z0-9_]+:)?v\b[^>]*>([\s\S]*?)</(?:[a-zA-Z0-9_]+:)?v>',
      caseSensitive: false,
    );
    final tRegex = RegExp(
      r'<(?:[a-zA-Z0-9_]+:)?t\b[^>]*>([\s\S]*?)</(?:[a-zA-Z0-9_]+:)?t>',
      caseSensitive: false,
    );

    for (final rowMatch in rowRegex.allMatches(xmlText)) {
      final rowBody = rowMatch.group(1) ?? '';
      final rowValues = <String>[];
      int expectedColIndex = 0;

      for (final cellMatch in cellRegex.allMatches(rowBody)) {
        final attrsStr = cellMatch.group(1) ?? '';
        final cellBody = cellMatch.group(2) ?? '';

        final attrs = <String, String>{};
        for (final m in attrRegex.allMatches(attrsStr)) {
          attrs[m.group(1)!.toLowerCase()] = m.group(2)!;
        }

        final colIdx = _excelColumnIndexFromRef(attrs['r'] ?? '');
        if (colIdx != null && colIdx > expectedColIndex) {
          while (expectedColIndex < colIdx) {
            rowValues.add('');
            expectedColIndex++;
          }
        }

        final cellType = (attrs['t'] ?? '').toLowerCase();
        String val = '';

        if (cellType == 'inlinestr') {
          final buf = StringBuffer();
          for (final tm in tRegex.allMatches(cellBody)) {
            buf.write(_decodeXmlEntities(tm.group(1) ?? ''));
          }
          val = buf.toString();
        } else {
          final rawV = vRegex.firstMatch(cellBody)?.group(1) ?? '';
          final decodedV = _decodeXmlEntities(rawV).trim();
          if (cellType == 's') {
            final idx = int.tryParse(decodedV);
            val = (idx != null && idx >= 0 && idx < sharedStrings.length)
                ? sharedStrings[idx]
                : decodedV;
          } else if (cellType == 'b') {
            val = decodedV == '1' ? 'TRUE' : 'FALSE';
          } else {
            val = decodedV;
          }
        }

        rowValues.add(val.trim());
        expectedColIndex++;
      }

      if (rowValues.any((c) => c.isNotEmpty)) {
        rowsOut.add(rowValues);
      }
    }

    return rowsOut;
  }

  List<List<String>> _extractHtmlTableRows(String htmlText) {
    final rowsOut = <List<String>>[];
    final trRegex = RegExp(r'<tr\b[^>]*>([\s\S]*?)</tr>', caseSensitive: false);
    final tdRegex = RegExp(
      r'<(?:td|th)\b[^>]*>([\s\S]*?)</(?:td|th)>',
      caseSensitive: false,
    );
    final tagStrip = RegExp(r'<[^>]+>');

    for (final tr in trRegex.allMatches(htmlText)) {
      final rowBody = tr.group(1) ?? '';
      final cells = <String>[];
      for (final td in tdRegex.allMatches(rowBody)) {
        final text = _decodeXmlEntities(
          (td.group(1) ?? '').replaceAll(tagStrip, ' '),
        ).trim();
        cells.add(text);
      }
      if (cells.any((c) => c.isNotEmpty)) {
        rowsOut.add(cells);
      }
    }
    return rowsOut;
  }

  String _decodeXmlEntities(String input) {
    return input
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&apos;', "'")
        .replaceAllMapped(RegExp(r'&#(\d+);'), (m) {
          final code = int.tryParse(m.group(1) ?? '');
          return code != null ? String.fromCharCode(code) : m.group(0)!;
        });
  }

  int? _excelColumnIndexFromRef(String cellRef) {
    final lettersMatch = RegExp(r'^([A-Za-z]+)').firstMatch(cellRef.trim());
    if (lettersMatch == null) return null;
    final letters = lettersMatch.group(1)!.toUpperCase();
    int index = 0;
    for (int i = 0; i < letters.length; i++) {
      index = index * 26 + (letters.codeUnitAt(i) - 64);
    }
    return index - 1;
  }

  List<List<String>> _parseDelimitedText(String rawText) {
    final lines = rawText.split(RegExp(r'\r?\n'));
    String delimiter = ',';
    for (final line in lines) {
      if (line.trim().isEmpty) continue;
      if (line.contains('\t')) {
        delimiter = '\t';
      } else if (line.contains(';') && !line.contains(',')) {
        delimiter = ';';
      } else {
        delimiter = ',';
      }
      break;
    }

    final rows = <List<String>>[];
    final currentRow = <String>[];
    final buf = StringBuffer();
    bool inQuotes = false;

    for (int i = 0; i < rawText.length; i++) {
      final ch = rawText[i];
      if (inQuotes) {
        if (ch == '"') {
          if (i + 1 < rawText.length && rawText[i + 1] == '"') {
            buf.write('"');
            i++;
          } else {
            inQuotes = false;
          }
        } else {
          buf.write(ch);
        }
      } else {
        if (ch == '"') {
          inQuotes = true;
        } else if (ch == delimiter) {
          currentRow.add(buf.toString().trim());
          buf.clear();
        } else if (ch == '\r') {
        } else if (ch == '\n') {
          currentRow.add(buf.toString().trim());
          buf.clear();
          if (currentRow.any((c) => c.isNotEmpty)) {
            rows.add(List<String>.from(currentRow));
          }
          currentRow.clear();
        } else {
          buf.write(ch);
        }
      }
    }

    if (buf.isNotEmpty || currentRow.isNotEmpty) {
      currentRow.add(buf.toString().trim());
      if (currentRow.any((c) => c.isNotEmpty)) {
        rows.add(List<String>.from(currentRow));
      }
    }

    return rows;
  }

  static const _accountNumberSynonyms = {
    'account_number',
    'account number',
    'account_no',
    'account no',
    'acct_number',
    'acct number',
    'acct_no',
    'acct no',
    'loan_account',
    'loan account',
    'account',
    'acct',
    'acc_no',
    'acc no',
  };

  static const _borrowerSynonyms = {
    'borrower',
    'borrower_name',
    'borrower name',
    'client',
    'client_name',
    'client name',
    'customer',
    'customer_name',
    'customer name',
    'member',
    'member_name',
    'account_holder',
    'account holder',
    'holder',
    'holder_name',
    'applicant',
    'applicant_name',
    'debtor',
    'full_name',
    'full name',
    'name',
  };

  static const _loanAmountSynonyms = {
    'loan_amount',
    'loan amount',
    'loan',
    'principal',
    'principal_amount',
    'principal amount',
    'disbursed_amount',
    'disbursed amount',
    'disbursement_amount',
    'facility_amount',
    'facility amount',
    'sanctioned_amount',
    'sanctioned amount',
    'advance',
    'advance_amount',
    'loan_size',
    'amount',
  };

  static const _startDateSynonyms = {
    'starting_date',
    'starting date',
    'start_date',
    'start date',
    'disbursement_date',
    'disbursement date',
    'disbursed_date',
    'disbursed date',
    'value_date',
    'value date',
    'effective_date',
    'effective date',
    'commencement_date',
    'commencement date',
    'loan_date',
    'loan date',
    'grant_date',
    'grant date',
    'opening_date',
    'opening date',
    'date',
  };

  static const _endDateSynonyms = {
    'end_date',
    'end date',
    'ending_date',
    'ending date',
    'due_date',
    'due date',
    'maturity_date',
    'maturity date',
    'expiry_date',
    'expiry date',
    'expiration_date',
    'expiration date',
    'finish_date',
    'finish date',
    'completion_date',
    'completion date',
    'close_date',
    'close date',
    'end',
    'maturity',
    'expiry',
  };

  static const _repaymentModeSynonyms = {
    'mode_of_repayment',
    'mode of repayment',
    'repayment_mode',
    'repayment mode',
    'payment_mode',
    'payment mode',
    'repayment_frequency',
    'repayment frequency',
    'payment_frequency',
    'payment frequency',
    'frequency',
    'installment_mode',
    'installment mode',
    'installment_frequency',
    'installment frequency',
    'schedule',
    'repayment_schedule',
    'cycle',
    'billing_cycle',
    'mode',
  };

  static const _interestSynonyms = {
    'interest',
    'interest_rate',
    'interest rate',
    'interest_pct',
    'interest (%)',
    'int_rate',
    'int rate',
    'int',
    'rate',
    'apr',
    'roi',
  };

  static const _outstandingBalanceSynonyms = {
    'outstanding_balance',
    'outstanding balance',
    'outstanding',
    'balance',
    'remaining_balance',
    'remaining balance',
    'loan_balance',
    'loan balance',
    'current_balance',
    'current balance',
  };

  static const _arrearsAmountSynonyms = {
    'arrears_amount',
    'arrears amount',
    'arrears',
    'repayment_amount',
    'repayment amount',
    'repayment',
    'installment_amount',
    'installment amount',
    'installment',
    'instalment',
    'instalment_amount',
    'emi',
    'periodic_payment',
    'periodic payment',
    'payment_amount',
    'payment amount',
    'due_amount',
    'due amount',
  };

  static const _contactSynonyms = {
    'contact',
    'contact_number',
    'contact number',
    'contact_no',
    'contact no',
    'phone',
    'phone_number',
    'phone number',
    'phone_no',
    'phone no',
    'mobile',
    'mobile_number',
    'mobile number',
    'mobile_no',
    'mobile no',
    'tel',
    'telephone',
    'cell',
    'cell_phone',
    'whatsapp',
  };

  int _conceptMatchScore(String headerCell, Set<String> synonyms) {
    final norm = _normalizeWords(headerCell);
    if (norm.isEmpty) return 0;

    if (identical(synonyms, _contactSynonyms) &&
        (norm.contains('account') ||
            norm.contains('acct') ||
            norm.contains('loan'))) {
      return 0;
    }

    if (synonyms.contains(norm)) return 100;

    final compactNorm = norm.replaceAll(' ', '');
    for (final syn in synonyms) {
      final compactSyn = syn.replaceAll(' ', '');
      if (compactNorm == compactSyn) return 95;
      if (syn.length >= 4 && norm.contains(syn)) return 75;
    }

    final words = norm.split(' ').toSet();
    int overlap = 0;
    for (final syn in synonyms) {
      for (final sw in syn.split(' ')) {
        if (sw.length >= 3 && words.contains(sw)) overlap++;
      }
    }
    return overlap * 20;
  }

  _HeaderMapping? _detectHeaderAndMapping(List<List<String>> rows) {
    final scanLimit = rows.length < 15 ? rows.length : 15;
    int bestRowIdx = 0;
    int bestTotalScore = -1;

    for (int r = 0; r < scanLimit; r++) {
      final row = rows[r];
      int rowScore = 0;
      for (final cell in row) {
        final scores = [
          _conceptMatchScore(cell, _accountNumberSynonyms),
          _conceptMatchScore(cell, _borrowerSynonyms),
          _conceptMatchScore(cell, _loanAmountSynonyms),
          _conceptMatchScore(cell, _startDateSynonyms),
          _conceptMatchScore(cell, _endDateSynonyms),
          _conceptMatchScore(cell, _repaymentModeSynonyms),
          _conceptMatchScore(cell, _interestSynonyms),
          _conceptMatchScore(cell, _outstandingBalanceSynonyms),
          _conceptMatchScore(cell, _arrearsAmountSynonyms),
          _conceptMatchScore(cell, _contactSynonyms),
        ]..sort();
        if (scores.last >= 75) {
          rowScore += scores.last;
        }
      }
      if (rowScore > bestTotalScore) {
        bestTotalScore = rowScore;
        bestRowIdx = r;
      }
    }

    if (bestTotalScore < 75) {
      return null;
    }

    final headerRow = rows[bestRowIdx];
    final dataRows = rows.sublist(bestRowIdx + 1);
    final usedCols = <int>{};

    int pickColumn(
      Set<String> synonyms, {
      int? fallbackIdx,
      bool Function(String val)? contentHint,
      int minHeaderScore = 20,
    }) {
      int bestCol = -1;
      int bestScore = 0;

      for (int c = 0; c < headerRow.length; c++) {
        if (usedCols.contains(c)) continue;
        int score = _conceptMatchScore(headerRow[c], synonyms);

        if (score == 0 && contentHint != null && dataRows.isNotEmpty) {
          int matches = 0;
          int nonEmpty = 0;
          for (final dr in dataRows.take(10)) {
            if (c < dr.length && dr[c].trim().isNotEmpty) {
              nonEmpty++;
              if (contentHint(dr[c].trim())) matches++;
            }
          }
          if (nonEmpty > 0 && matches / nonEmpty >= 0.6) {
            score = 35;
          }
        }

        if (score > bestScore) {
          bestScore = score;
          bestCol = c;
        }
      }

      if (bestCol >= 0 && bestScore >= minHeaderScore) {
        usedCols.add(bestCol);
        return bestCol;
      }

      if (fallbackIdx != null &&
          fallbackIdx >= 0 &&
          fallbackIdx < headerRow.length &&
          !usedCols.contains(fallbackIdx)) {
        usedCols.add(fallbackIdx);
        return fallbackIdx;
      }

      return -1;
    }

    final accountCol = pickColumn(
      _accountNumberSynonyms,
      contentHint: (v) =>
          RegExp(r'^[0-9]{4,}$').hasMatch(v.replaceAll(RegExp(r'[\s\-]'), '')) &&
          _parseFlexibleDate(v) == null &&
          !_looksLikePhoneNumber(v),
    );
    final borrowerCol = pickColumn(
      _borrowerSynonyms,
      contentHint: (v) =>
          RegExp(r'[A-Za-z]').hasMatch(v) &&
          _parseFlexibleDate(v) == null &&
          RepaymentFrequency.tryParse(v) == null,
    );
    final loanAmtCol = pickColumn(
      _loanAmountSynonyms,
      contentHint: (v) => _parseNumber(v) > 0,
    );
    final startDateCol = pickColumn(
      _startDateSynonyms,
      contentHint: (v) => _parseFlexibleDate(v) != null,
    );
    final endDateCol = pickColumn(
      _endDateSynonyms,
      contentHint: (v) => _parseFlexibleDate(v) != null,
    );
    final modeCol = pickColumn(
      _repaymentModeSynonyms,
      contentHint: (v) => RepaymentFrequency.tryParse(v) != null,
    );
    final interestCol = pickColumn(_interestSynonyms);
    final outstandingCol = pickColumn(
      _outstandingBalanceSynonyms,
      contentHint: (v) => _parseNumber(v) > 0,
    );
    final arrearsCol = pickColumn(
      _arrearsAmountSynonyms,
      contentHint: (v) => _parseNumber(v) > 0,
    );
    final contactCol = pickColumn(
      _contactSynonyms,
      contentHint: _looksLikePhoneNumber,
      minHeaderScore: 20,
    );

    return _HeaderMapping(
      headerRowIndex: bestRowIdx,
      accountCol: accountCol,
      borrowerCol: borrowerCol,
      loanAmtCol: loanAmtCol,
      startDateCol: startDateCol,
      endDateCol: endDateCol,
      modeCol: modeCol,
      interestCol: interestCol,
      outstandingCol: outstandingCol,
      arrearsCol: arrearsCol,
      contactCol: contactCol,
    );
  }

  bool _isSummaryOrTotalRow(List<String> row) {
    final joined = row.join(' ').trim().toLowerCase();
    if (joined.isEmpty) return true;
    final firstCell = row
        .firstWhere((c) => c.trim().isNotEmpty, orElse: () => '')
        .trim()
        .toLowerCase();
    return firstCell.startsWith('total') ||
        firstCell.startsWith('grand total') ||
        firstCell.startsWith('sub total') ||
        firstCell.startsWith('subtotal') ||
        firstCell == 'sum';
  }

  List<LoanFollowupRecord> _buildRecordsFromRows(List<List<String>> rows) {
    if (rows.length < 2) return [];

    final mapping = _detectHeaderAndMapping(rows);
    final int startRowIdx;
    final int accountCol;
    final int borrowerCol;
    final int loanAmtCol;
    final int startDateCol;
    final int endDateCol;
    final int modeCol;
    final int interestCol;
    final int outstandingCol;
    final int arrearsCol;
    final int contactCol;

    if (mapping != null) {
      startRowIdx = mapping.headerRowIndex + 1;
      accountCol = mapping.accountCol;
      borrowerCol = mapping.borrowerCol;
      loanAmtCol = mapping.loanAmtCol;
      startDateCol = mapping.startDateCol;
      endDateCol = mapping.endDateCol;
      modeCol = mapping.modeCol;
      interestCol = mapping.interestCol;
      outstandingCol = mapping.outstandingCol;
      arrearsCol = mapping.arrearsCol;
      contactCol = mapping.contactCol;
    } else {
      startRowIdx = 0;
      accountCol = 0;
      borrowerCol = 1;
      loanAmtCol = 2;
      startDateCol = 3;
      endDateCol = 4;
      modeCol = 5;
      interestCol = 6;
      outstandingCol = 7;
      arrearsCol = 8;
      contactCol = 9;
    }

    final today = DateTime.now();
    final list = <LoanFollowupRecord>[];

    for (int r = startRowIdx; r < rows.length; r++) {
      final row = rows[r];
      if (_isSummaryOrTotalRow(row)) continue;

      String getCell(int idx) => (idx >= 0 && idx < row.length) ? row[idx] : '';

      String borrower = getCell(borrowerCol).trim();
      if (borrower.isEmpty) {
        for (final cell in row) {
          final t = cell.trim();
          if (t.isEmpty) continue;
          if (double.tryParse(t.replaceAll(RegExp(r'[,$\s]'), '')) != null) {
            continue;
          }
          if (_parseFlexibleDate(t) != null) continue;
          if (RepaymentFrequency.tryParse(t) != null) continue;
          if (_looksLikePhoneNumber(t)) continue;
          if (RegExp(r'[A-Za-z]').hasMatch(t)) {
            borrower = t;
            break;
          }
        }
      }

      if (borrower.isEmpty) continue;

      final accountNo = preserveLeadingZeros(getCell(accountCol));
      final loanAmount = _parseNumber(getCell(loanAmtCol));
      final startDate = _parseFlexibleDate(getCell(startDateCol)) ?? today;
      final parsedEndDate = _parseFlexibleDate(getCell(endDateCol));
      final resolvedEndDate = parsedEndDate ??
          LoanFollowupRecord._addMonths(
            LoanFollowupRecord._dateOnly(startDate),
            12,
          );
      final mode = RepaymentFrequency.parse(getCell(modeCol));
      final interestRaw = getCell(interestCol).trim();
      final rateFraction = parseAnnualInterestRateFraction(interestRaw);
      final interestFormatted = interestRaw.isEmpty
          ? '—'
          : (rateFraction != null && !interestRaw.contains('%')
              ? '${_moneyFormat.format(rateFraction * 100)}%'
              : interestRaw);

      final outstandingBalance = _parseNumber(getCell(outstandingCol));
      final arrearsAmount = _parseNumber(getCell(arrearsCol));
      final contactDisplay = formatContactForDisplay(getCell(contactCol));

      list.add(
        LoanFollowupRecord(
          accountNumber: accountNo,
          borrowerName: borrower,
          loanAmount: loanAmount,
          startingDate: startDate,
          endDate: resolvedEndDate,
          repaymentMode: mode,
          interestText: interestFormatted,
          outstandingBalance: outstandingBalance,
          arrearsAmount: arrearsAmount,
          contactText: contactDisplay,
          paidTermsCount: 0,
        ),
      );
    }

    return list;
  }

  String _normalizeWords(String input) {
    return input
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
        .trim()
        .replaceAll(RegExp(r'\s+'), ' ');
  }

  double _parseNumber(String raw) {
    final cleaned = raw.replaceAll(RegExp(r'[^0-9.\-]'), '');
    return double.tryParse(cleaned) ?? 0.0;
  }

  /// Parses dd/MM/yyyy first (and common variants + Excel serial numbers).
  DateTime? _parseFlexibleDate(String raw) {
    final s = raw.trim();
    if (s.isEmpty) return null;

    final numeric = double.tryParse(s);
    if (numeric != null && numeric > 20000 && numeric < 80000) {
      final epoch = DateTime(1899, 12, 30);
      final dt = epoch.add(Duration(days: numeric.floor()));
      return DateTime(dt.year, dt.month, dt.day);
    }

    final patterns = [
      'dd/MM/yyyy',
      'd/M/yyyy',
      'd/MM/yyyy',
      'dd/M/yyyy',
      'dd-MM-yyyy',
      'd-M-yyyy',
      'dd.MM.yyyy',
      'd.M.yyyy',
      'yyyy-MM-dd',
      'yyyy/MM/dd',
      'MM/dd/yyyy',
      'M/d/yyyy',
      'M/dd/yyyy',
      'MM/d/yyyy',
      'MM-dd-yyyy',
      'M-d-yyyy',
      'dd-MMM-yyyy',
      'd-MMM-yyyy',
      'MMM dd, yyyy',
      'dd MMM yyyy',
      'd MMM yyyy',
      'MMMM dd, yyyy',
    ];
    for (final p in patterns) {
      try {
        final d = DateFormat(p).parseStrict(s);
        return DateTime(d.year, d.month, d.day);
      } catch (_) {}
    }

    final iso = DateTime.tryParse(s);
    if (iso != null) return DateTime(iso.year, iso.month, iso.day);
    return null;
  }

  Color _badgeColor(String status) {
    switch (status) {
      case 'Normal':
        return Colors.green.shade700;
      case 'Pass':
        return Colors.amber.shade900;
      case 'SM':
        return Colors.deepOrange.shade700;
      case 'NPL':
        return Colors.red.shade700;
      default:
        return _awashNavy;
    }
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final rows = _visibleRecords;

    final normalCount = _records
        .where((r) => r.classificationStatus(now) == 'Normal')
        .length;
    final arrearsCount = _records.where((r) => r.isInArrears(now)).length;
    final passCount =
        _records.where((r) => r.classificationStatus(now) == 'Pass').length;
    final smCount =
        _records.where((r) => r.classificationStatus(now) == 'SM').length;
    final nplCount =
        _records.where((r) => r.classificationStatus(now) == 'NPL').length;

    return Scaffold(
      backgroundColor: _awashSurface,
      appBar: AppBar(
        backgroundColor: _awashNavy,
        foregroundColor: Colors.white,
        toolbarHeight: 48,
        title: Row(
          children: [
            const Text(
              'Loan Followup',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                widget.branchName,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Color(0xFFFFB86C),
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton.icon(
            onPressed: _isLoadingFile ? null : _handleUploadSheet,
            icon: const Icon(
              Icons.upload_file_rounded,
              color: Color(0xFFFFB86C),
              size: 16,
            ),
            label: const Text(
              'Upload',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
                fontSize: 12,
              ),
            ),
          ),
          if (_records.isNotEmpty)
            IconButton(
              tooltip: 'Delete Saved Sheet',
              visualDensity: VisualDensity.compact,
              onPressed: _deleteSavedDocument,
              icon: const Icon(
                Icons.delete_outline_rounded,
                color: Colors.white,
                size: 18,
              ),
            ),
        ],
      ),
      body: SizedBox.expand(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildCompactTopRow(),
              if (_loadedFileName != null || _uploadError != null) ...[
                const SizedBox(height: 5),
                _buildStatusBanner(),
              ],
              const SizedBox(height: 5),
              if (_showDashboardView)
                Expanded(
                  child: _buildAwashBranchDashboard(
                    now: now,
                    total: _records.length,
                    normal: normalCount,
                    arrears: arrearsCount,
                    pass: passCount,
                    sm: smCount,
                    npl: nplCount,
                  ),
                )
              else ...[
                _buildSummaryChips(
                  total: _records.length,
                  normal: normalCount,
                  arrears: arrearsCount,
                  pass: passCount,
                  sm: smCount,
                  npl: nplCount,
                ),
                const SizedBox(height: 6),
                _buildSearchAndFilter(),
                const SizedBox(height: 6),
                Expanded(
                  child: _isRestoring
                      ? const Center(child: CircularProgressIndicator())
                      : rows.isEmpty
                          ? _buildEmptyCard()
                          : _buildScrollableLoanDataTable(rows, now),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// Single-row compact control strip pulled tight to the top edge:
  /// [Loan Followup Table] [Branch Dashboard] [Calc. Interest: OFF/ON] [Save Full/Dashboard PNG]
  Widget _buildCompactTopRow() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _awashNavy.withAlpha(35)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _miniTabButton(
              label: 'Loan Followup Table',
              selected: !_showDashboardView,
              activeColor: _awashNavy,
              onTap: () => setState(() => _showDashboardView = false),
            ),
            const SizedBox(width: 4),
            _miniTabButton(
              label: 'Branch Dashboard',
              selected: _showDashboardView,
              activeColor: _awashOrange,
              onTap: () => setState(() => _showDashboardView = true),
            ),
            const SizedBox(width: 4),
            _miniToggleButton(
              label: _showCalculatedInterest
                  ? 'Calc. Interest: ON'
                  : 'Calc. Interest: OFF',
              active: _showCalculatedInterest,
              onTap: _toggleCalculatedInterestView,
            ),
            const SizedBox(width: 4),
            _miniPngButton(
              label: _isExportingPng
                  ? 'Saving...'
                  : _showDashboardView
                      ? 'Save Dashboard PNG'
                      : 'Save Full Table PNG',
              onPressed: _isExportingPng
                  ? null
                  : () => _captureWidgetAsPng(
                        _showDashboardView
                            ? _dashboardCaptureKey
                            : _fullTableCaptureKey,
                        baseFileName: _showDashboardView
                            ? 'Awash_${widget.branchName.replaceAll(' ', '_')}_Dashboard'
                            : 'Awash_${widget.branchName.replaceAll(' ', '_')}_FullTable',
                      ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _miniTabButton({
    required String label,
    required bool selected,
    required Color activeColor,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(7),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        decoration: BoxDecoration(
          color: selected ? activeColor : _awashSurface,
          borderRadius: BorderRadius.circular(7),
          border: Border.all(
            color: selected ? activeColor : _awashNavy.withAlpha(30),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (selected) ...[
              const Icon(Icons.check, size: 12, color: Colors.white),
              const SizedBox(width: 3),
            ],
            Text(
              label,
              style: TextStyle(
                color: selected ? Colors.white : _awashNavy,
                fontWeight: FontWeight.w700,
                fontSize: 11,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _miniToggleButton({
    required String label,
    required bool active,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(7),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        decoration: BoxDecoration(
          color: active ? _awashNavy.withAlpha(22) : _awashSurface,
          borderRadius: BorderRadius.circular(7),
          border: Border.all(
            color: active ? _awashNavy : _awashNavy.withAlpha(35),
          ),
        ),
        child: Text(
          label,
          style: const TextStyle(
            color: _awashNavy,
            fontWeight: FontWeight.w700,
            fontSize: 11,
          ),
        ),
      ),
    );
  }

  Widget _miniPngButton({
    required String label,
    required VoidCallback? onPressed,
  }) {
    return InkWell(
      onTap: onPressed,
      borderRadius: BorderRadius.circular(7),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        decoration: BoxDecoration(
          color: _awashOrange,
          borderRadius: BorderRadius.circular(7),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.download_rounded, size: 13, color: Colors.white),
            const SizedBox(width: 3),
            Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
                fontSize: 11,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Single-screen Branch Dashboard with no scrolling needed.
  Widget _buildAwashBranchDashboard({
    required DateTime now,
    required int total,
    required int normal,
    required int arrears,
    required int pass,
    required int sm,
    required int npl,
  }) {
    final totalPrincipal =
        _records.fold<double>(0, (sum, r) => sum + r.loanAmount);
    final totalOutstanding =
        _records.fold<double>(0, (sum, r) => sum + r.outstandingBalance);
    final totalArrears =
        _records.fold<double>(0, (sum, r) => sum + r.arrearsAmount);
    final totalAccruedInterest = _records.fold<double>(
      0,
      (sum, r) => sum + r.calculatedInterestOnOutstanding(now),
    );

    return RepaintBoundary(
      key: _dashboardCaptureKey,
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _awashNavy.withAlpha(45), width: 1.2),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [_awashNavyDark, _awashNavy],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(9),
                border: Border(
                  bottom: BorderSide(color: _awashOrange, width: 3),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'AWASH BANK · BRANCH PORTFOLIO DASHBOARD',
                          style: TextStyle(
                            color: _awashOrange,
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.1,
                          ),
                        ),
                        Text(
                          '${widget.branchName} · ${_dateFormat.format(now)}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: _awashOrange.withAlpha(40),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: _awashOrange),
                    ),
                    child: Text(
                      '$total Loans',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            LayoutBuilder(
              builder: (context, constraints) {
                final cols = constraints.maxWidth >= 600 ? 3 : 2;
                const spacing = 6.0;
                final cardWidth =
                    (constraints.maxWidth - (cols - 1) * spacing) / cols;
                return Wrap(
                  spacing: spacing,
                  runSpacing: spacing,
                  children: [
                    _metricCard(
                      width: cardWidth,
                      title: 'Total Loan Amount',
                      value: _moneyFormat.format(totalPrincipal),
                      accent: _awashNavy,
                    ),
                    _metricCard(
                      width: cardWidth,
                      title: 'Total Outstanding Balance',
                      value: _moneyFormat.format(totalOutstanding),
                      accent: _awashOrange,
                    ),
                    _metricCard(
                      width: cardWidth,
                      title: 'System Calc. Interest',
                      value: _moneyFormat.format(totalAccruedInterest),
                      accent: _awashNavyDark,
                    ),
                    _metricCard(
                      width: cardWidth,
                      title: 'Total Arrears Amount',
                      value: _moneyFormat.format(totalArrears),
                      accent: Colors.red.shade700,
                    ),
                    _metricCard(
                      width: cardWidth,
                      title: 'Normal / Arrears',
                      value: '$normal Normal · $arrears Arrears',
                      accent: Colors.green.shade700,
                    ),
                    _metricCard(
                      width: cardWidth,
                      title: 'Pass / SM / NPL',
                      value: '$pass Pass · $sm SM · $npl NPL',
                      accent: Colors.deepOrange.shade800,
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: _awashSurface,
                borderRadius: BorderRadius.circular(9),
                border: Border.all(color: _awashNavy.withAlpha(25)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Portfolio Classification Breakdown',
                    style: TextStyle(
                      color: _awashNavy,
                      fontWeight: FontWeight.w800,
                      fontSize: 11,
                    ),
                  ),
                  const SizedBox(height: 5),
                  _portfolioBar(
                    label: 'Normal',
                    count: normal,
                    total: total,
                    color: Colors.green.shade700,
                  ),
                  _portfolioBar(
                    label: 'Pass (1–30d)',
                    count: pass,
                    total: total,
                    color: Colors.amber.shade800,
                  ),
                  _portfolioBar(
                    label: 'SM (31–90d)',
                    count: sm,
                    total: total,
                    color: _awashOrange,
                  ),
                  _portfolioBar(
                    label: 'NPL (>90d)',
                    count: npl,
                    total: total,
                    color: Colors.red.shade700,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _metricCard({
    required double width,
    required String title,
    required String value,
    required Color accent,
  }) {
    return Container(
      width: width,
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
      decoration: BoxDecoration(
        color: _awashSurface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: accent.withAlpha(65)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: _awashNavy.withAlpha(195),
              fontSize: 10,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: accent,
              fontSize: 13,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }

  Widget _portfolioBar({
    required String label,
    required int count,
    required int total,
    required Color color,
  }) {
    final ratio = total <= 0 ? 0.0 : (count / total).clamp(0.0, 1.0);
    final pct = (ratio * 100).toStringAsFixed(1);

    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          SizedBox(
            width: 82,
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                color: _awashNavyDark,
              ),
            ),
          ),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: ratio,
                minHeight: 7,
                backgroundColor: _awashNavy.withAlpha(18),
                valueColor: AlwaysStoppedAnimation<Color>(color),
              ),
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 72,
            child: Text(
              '$count ($pct%)',
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryChips({
    required int total,
    required int normal,
    required int arrears,
    required int pass,
    required int sm,
    required int npl,
  }) {
    Widget buildChip(String label, int count, Color color) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(
          color: color.withAlpha(20),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withAlpha(90)),
        ),
        child: Text(
          '$label ($count)',
          style: TextStyle(
            color: color,
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
          ),
        ),
      );
    }

    return Wrap(
      spacing: 4,
      runSpacing: 4,
      children: [
        buildChip('All', total, _awashNavy),
        buildChip('Normal', normal, Colors.green.shade700),
        buildChip('Arrears', arrears, Colors.red.shade700),
        buildChip('Pass 1-30d', pass, Colors.amber.shade900),
        buildChip('SM 31-90d', sm, _awashOrange),
        buildChip('NPL >90d', npl, Colors.red.shade800),
      ],
    );
  }

  Widget _buildSearchAndFilter() {
    const filterOptions = ['All', 'Normal', 'Arrears', 'Pass', 'SM', 'NPL'];
    return Row(
      children: [
        Expanded(
          child: TextField(
            decoration: InputDecoration(
              hintText: 'Search account, borrower, contact, mode...',
              prefixIcon: const Icon(Icons.search_rounded, size: 18),
              isDense: true,
              filled: true,
              fillColor: Colors.white,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 10,
                vertical: 7,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: BorderSide(color: _awashNavy.withAlpha(50)),
              ),
            ),
            style: const TextStyle(fontSize: 12),
            onChanged: (value) => setState(() => _searchText = value),
          ),
        ),
        const SizedBox(width: 6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: _awashNavy.withAlpha(50)),
          ),
          child: DropdownButton<String>(
            value: _selectedFilter,
            isDense: true,
            underline: const SizedBox.shrink(),
            items: filterOptions
                .map(
                  (f) => DropdownMenuItem<String>(
                    value: f,
                    child: Text(
                      f,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                )
                .toList(),
            onChanged: (val) {
              if (val != null) setState(() => _selectedFilter = val);
            },
          ),
        ),
      ],
    );
  }

  Widget _buildStatusBanner() {
    if (_uploadError != null) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.red.withAlpha(18),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: Colors.red.withAlpha(90)),
        ),
        child: Text(
          _uploadError!,
          style: TextStyle(
            color: Colors.red.shade800,
            fontSize: 11,
            fontWeight: FontWeight.w600,
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: _awashNavy.withAlpha(14),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: _awashNavy.withAlpha(50)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(
              '$_loadedFileName (${_records.length} loans · Pa = Paid · Np = Not Paid)',
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: _awashNavyDark,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          InkWell(
            onTap: _deleteSavedDocument,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
              child: Text(
                'Delete',
                style: TextStyle(
                  color: Colors.red.shade700,
                  fontWeight: FontWeight.w700,
                  fontSize: 11,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyCard() {
    return Center(
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _awashNavy.withAlpha(35)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.account_balance_wallet_outlined,
              size: 42,
              color: _awashNavy,
            ),
            const SizedBox(height: 10),
            const Text(
              'No loan records match the current view. Tap "Upload" to import your Excel or CSV file.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
            ),
            const SizedBox(height: 12),
            ElevatedButton.icon(
              onPressed: _isLoadingFile ? null : _handleUploadSheet,
              icon: const Icon(Icons.upload_file_rounded, size: 16),
              label: Text(
                _isLoadingFile
                    ? 'Uploading...'
                    : 'Upload Excel / CSV (Up to 50 MB)',
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: _awashOrange,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildScrollableLoanDataTable(
    List<LoanFollowupRecord> rows,
    DateTime now,
  ) {
    final columns = <DataColumn>[
      const DataColumn(label: Text('Account Number')),
      const DataColumn(label: Text('Borrower Name')),
      const DataColumn(label: Text('Loan Amount')),
      const DataColumn(label: Text('Starting Date')),
      const DataColumn(label: Text('End Date')),
      const DataColumn(label: Text('Mode of Repayment')),
      const DataColumn(label: Text('Tenure')),
      const DataColumn(label: Text('Interest')),
      const DataColumn(label: Text('Outstanding Balance')),
      if (_showCalculatedInterest)
        const DataColumn(label: Text('System Calc. Interest')),
      const DataColumn(label: Text('Arrears Amount')),
      const DataColumn(label: Text('Over/Left Date')),
      const DataColumn(label: Text('Status')),
      const DataColumn(label: Text('Contact')),
    ];

    return Container(
      width: double.infinity,
      clipBehavior: Clip.hardEdge,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _awashNavy.withAlpha(45)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: SingleChildScrollView(
          child: RepaintBoundary(
            key: _fullTableCaptureKey,
            child: Container(
              color: Colors.white,
              padding: const EdgeInsets.all(8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: _awashNavy,
                      borderRadius: BorderRadius.circular(7),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text(
                          'AWASH BANK · ',
                          style: TextStyle(
                            color: _awashOrange,
                            fontWeight: FontWeight.w800,
                            fontSize: 11,
                          ),
                        ),
                        Text(
                          '${widget.branchName} — Loan Followup (${rows.length} records · ${_dateFormat.format(now)})',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 6),
                  DataTable(
                    headingRowHeight: 38,
                    dataRowMinHeight: 38,
                    dataRowMaxHeight: 46,
                    headingRowColor: WidgetStateProperty.all(
                      _awashNavy.withAlpha(18),
                    ),
                    columnSpacing: 14,
                    columns: columns,
                    rows: rows.map((rec) {
                      final status = rec.classificationStatus(now);
                      final arrears = rec.isInArrears(now);
                      final color = _badgeColor(status);
                      final pa = rec.paTicked(now);
                      final np = rec.npTicked(now);
                      final isOverdue = rec.daysDeltaFromDueDate(now) > 0;
                      final displayContact =
                          formatContactForDisplay(rec.contactText);
                      final calcInterest =
                          rec.calculatedInterestOnOutstanding(now);

                      final cells = <DataCell>[
                        DataCell(
                          Text(
                            rec.accountNumber.isEmpty ? '—' : rec.accountNumber,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                        DataCell(
                          Text(
                            rec.borrowerName,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                        DataCell(Text(_moneyFormat.format(rec.loanAmount))),
                        DataCell(Text(_dateFormat.format(rec.startingDate))),
                        DataCell(Text(_dateFormat.format(rec.endDate))),
                        DataCell(Text(rec.repaymentMode.label)),
                        DataCell(
                          Text(
                            rec.tenureLabel,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                        DataCell(
                          Text(
                            rec.interestText.isEmpty ? '—' : rec.interestText,
                          ),
                        ),
                        DataCell(
                          Text(_moneyFormat.format(rec.outstandingBalance)),
                        ),
                        if (_showCalculatedInterest)
                          DataCell(
                            InkWell(
                              onTap: () => _showInterestDetailsDialog(rec, now),
                              borderRadius: BorderRadius.circular(6),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 4,
                                ),
                                child: Text(
                                  _moneyFormat.format(calcInterest),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: _awashNavy,
                                    decoration: TextDecoration.underline,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        DataCell(
                          Text(
                            _moneyFormat.format(rec.arrearsAmount),
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: rec.arrearsAmount > 0
                                  ? Colors.red.shade700
                                  : _awashNavyDark,
                            ),
                          ),
                        ),
                        DataCell(
                          Text(
                            rec.overLeftDateColumnText(now),
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: isOverdue
                                  ? Colors.red.shade700
                                  : Colors.green.shade800,
                            ),
                          ),
                        ),
                        DataCell(
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: color.withAlpha(22),
                                  borderRadius: BorderRadius.circular(6),
                                  border:
                                      Border.all(color: color.withAlpha(110)),
                                ),
                                child: Text(
                                  arrears ? '$status · Arrears' : status,
                                  style: TextStyle(
                                    color: color,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 11.5,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              _tickBox(
                                label: 'Pa',
                                tooltip: 'Term payment paid',
                                isTicked: pa,
                                color: Colors.green.shade700,
                                onTap: () async {
                                  setState(() => rec.onTickPa(now));
                                  await _persistCurrentDocument();
                                },
                              ),
                              const SizedBox(width: 4),
                              _tickBox(
                                label: 'Np',
                                tooltip: 'No term payment paid / unpaid',
                                isTicked: np,
                                color: Colors.red.shade700,
                                onTap: () async {
                                  setState(() => rec.onTickNp(now));
                                  await _persistCurrentDocument();
                                },
                              ),
                            ],
                          ),
                        ),
                        DataCell(
                          displayContact.isEmpty
                              ? const Text(
                                  '—',
                                  style: TextStyle(color: Colors.grey),
                                )
                              : InkWell(
                                  onTap: () => _initiateCall(rec),
                                  borderRadius: BorderRadius.circular(6),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 4,
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(
                                          Icons.call_rounded,
                                          size: 14,
                                          color: Colors.green,
                                        ),
                                        const SizedBox(width: 4),
                                        Text(
                                          displayContact,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w700,
                                            color: _awashNavy,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                        ),
                      ];

                      return DataRow(cells: cells);
                    }).toList(),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _tickBox({
    required String label,
    required String tooltip,
    required bool isTicked,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(5),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
          decoration: BoxDecoration(
            color: isTicked ? color.withAlpha(25) : Colors.grey.shade100,
            borderRadius: BorderRadius.circular(5),
            border: Border.all(
              color: isTicked ? color : Colors.grey.shade400,
              width: isTicked ? 1.5 : 1,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                isTicked
                    ? Icons.check_box_rounded
                    : Icons.check_box_outline_blank_rounded,
                size: 14,
                color: isTicked ? color : Colors.grey.shade600,
              ),
              const SizedBox(width: 2),
              Text(
                label,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: isTicked ? color : Colors.grey.shade700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HeaderMapping {
  final int headerRowIndex;
  final int accountCol;
  final int borrowerCol;
  final int loanAmtCol;
  final int startDateCol;
  final int endDateCol;
  final int modeCol;
  final int interestCol;
  final int outstandingCol;
  final int arrearsCol;
  final int contactCol;

  const _HeaderMapping({
    required this.headerRowIndex,
    required this.accountCol,
    required this.borrowerCol,
    required this.loanAmtCol,
    required this.startDateCol,
    required this.endDateCol,
    required this.modeCol,
    required this.interestCol,
    required this.outstandingCol,
    required this.arrearsCol,
    required this.contactCol,
  });
}
