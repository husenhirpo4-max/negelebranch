import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:math' as math;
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

typedef BranchUpdatePayload = Map<String, dynamic>;
typedef BranchUpdateSubscriber = Stream<BranchUpdatePayload> Function(
  String branchKey,
);
typedef BranchRecordPublisher = Future<void> Function(
  String branchKey,
  LoanFollowupRecord record,
);

enum BranchStaffRole {
  branchManager,
  relationshipOfficer;

  String get label {
    switch (this) {
      case BranchStaffRole.branchManager:
        return 'Branch Manager';
      case BranchStaffRole.relationshipOfficer:
        return 'Relationship Officer (RO)';
    }
  }

  bool get canManageBranchSheet =>
      this == BranchStaffRole.branchManager ||
      this == BranchStaffRole.relationshipOfficer;

  bool get canAmendStatus =>
      this == BranchStaffRole.branchManager ||
      this == BranchStaffRole.relationshipOfficer;

  static BranchStaffRole parse(String? raw) {
    final s = (raw ?? '').trim().toLowerCase();
    if (s == 'ro' ||
        s == 'relationship_officer' ||
        s == 'relationship officer' ||
        s.contains('relationship') ||
        s == 'busked') {
      return BranchStaffRole.relationshipOfficer;
    }
    return BranchStaffRole.branchManager;
  }
}

String normalizeBranchKey(String? raw) {
  return (raw ?? '')
      .trim()
      .toLowerCase()
      .replaceAll(RegExp(r'\b(branch|bra)\b'), '')
      .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
      .replaceAll(RegExp(r'^_+|_+$'), '');
}

class _LoanPersistenceStore {
  static const String _dbName = 'AwashLoanFollowupDB';
  static const String _storeName = 'loanSheetsByBranch';
  static final Map<String, String> _memoryFallbackByBranch = {};

  static String _recordKeyForBranch(String branchKey) =>
      'loan_sheet_${branchKey.isEmpty ? "default" : branchKey}';

  static String _legacyKeyForBranch(String branchKey) =>
      'awash_loan_followup_sheet_v2_${branchKey.isEmpty ? "default" : branchKey}';

  static Future<web.IDBDatabase?> _openDb() async {
    if (!kIsWeb) return null;
    final completer = Completer<web.IDBDatabase?>();
    try {
      final request = web.window.indexedDB.open(_dbName, 2);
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

  static Future<String?> readForBranch(String branchKey) async {
    final safeKey = branchKey.isEmpty ? 'default' : branchKey;
    final recordKey = _recordKeyForBranch(safeKey);
    final legacyKey = _legacyKeyForBranch(safeKey);

    if (kIsWeb) {
      final db = await _openDb();
      if (db != null) {
        try {
          final completer = Completer<String?>();
          final tx = db.transaction(_storeName.toJS, 'readonly');
          final store = tx.objectStore(_storeName);
          final req = store.get(recordKey.toJS);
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
            _memoryFallbackByBranch[safeKey] = fromIdb;
            return fromIdb;
          }
        } catch (_) {
          try {
            db.close();
          } catch (_) {}
        }
      }

      try {
        final legacy = web.window.localStorage.getItem(legacyKey);
        if (legacy != null && legacy.isNotEmpty) {
          _memoryFallbackByBranch[safeKey] = legacy;
          await writeForBranch(safeKey, legacy);
          return legacy;
        }
      } catch (_) {}
    }
    return _memoryFallbackByBranch[safeKey];
  }

  static Future<bool> writeForBranch(String branchKey, String? jsonString) async {
    final safeKey = branchKey.isEmpty ? 'default' : branchKey;
    final recordKey = _recordKeyForBranch(safeKey);
    final legacyKey = _legacyKeyForBranch(safeKey);

    if (jsonString == null || jsonString.isEmpty) {
      await clearForBranch(safeKey);
      return true;
    }

    _memoryFallbackByBranch[safeKey] = jsonString;
    if (!kIsWeb) return true;

    bool saved = false;
    final db = await _openDb();
    if (db != null) {
      try {
        final completer = Completer<bool>();
        final tx = db.transaction(_storeName.toJS, 'readwrite');
        final store = tx.objectStore(_storeName);
        final req = store.put(jsonString.toJS, recordKey.toJS);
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
      web.window.localStorage.setItem(legacyKey, jsonString);
      saved = true;
    } catch (_) {}

    return saved;
  }

  static Future<void> clearForBranch(String branchKey) async {
    final safeKey = branchKey.isEmpty ? 'default' : branchKey;
    final recordKey = _recordKeyForBranch(safeKey);
    final legacyKey = _legacyKeyForBranch(safeKey);

    _memoryFallbackByBranch.remove(safeKey);
    if (!kIsWeb) return;

    final db = await _openDb();
    if (db != null) {
      try {
        final completer = Completer<void>();
        final tx = db.transaction(_storeName.toJS, 'readwrite');
        final store = tx.objectStore(_storeName);
        final req = store.delete(recordKey.toJS);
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
      web.window.localStorage.removeItem(legacyKey);
    } catch (_) {}
  }
}

String preserveLeadingZeros(String? raw) {
  if (raw == null) return '';
  final trimmed = raw.trim();
  if (trimmed.isEmpty ||
      trimmed == '—' ||
      trimmed == '-' ||
      trimmed.toLowerCase() == 'nan' ||
      trimmed.toLowerCase() == 'none' ||
      trimmed.toLowerCase() == 'null') {
    return '';
  }
  final scientific = RegExp(r'^[+-]?[0-9]+(?:\.[0-9]+)?[eE][+-]?[0-9]+$');
  if (scientific.hasMatch(trimmed)) {
    final parsed = double.tryParse(trimmed);
    if (parsed != null && parsed.isFinite) {
      if (parsed == parsed.truncateToDouble()) {
        return parsed.toInt().toString();
      }
      return parsed.toString();
    }
  }
  final plainDecimalInt = RegExp(r'^([0-9]+)\.0+$').firstMatch(trimmed);
  if (plainDecimalInt != null) {
    return plainDecimalInt.group(1)!;
  }
  return trimmed;
}

String? normalizeEthiopianMobile(String? raw) {
  final preserved = preserveLeadingZeros(raw);
  if (preserved.isEmpty || RegExp(r'[A-Za-z]').hasMatch(preserved)) {
    return null;
  }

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

String formatContactForDisplay(String? raw) {
  final preserved = preserveLeadingZeros(raw);
  if (preserved.isEmpty) return '';
  return normalizeEthiopianMobile(preserved) ?? preserved;
}

double? parseAnnualInterestRateFraction(String? raw) {
  if (raw == null) return null;
  final s = raw.trim();
  if (s.isEmpty ||
      s == '—' ||
      s == '-' ||
      s.toLowerCase() == 'ifb' ||
      s.toLowerCase() == 'n/a' ||
      s.toLowerCase() == 'na') {
    return null;
  }

  final cleaned = s.replaceAll('%', '').replaceAll(',', '').trim();
  final numVal = double.tryParse(cleaned);
  if (numVal == null || !numVal.isFinite || numVal < 0) return null;

  if (s.contains('%')) return numVal / 100.0;
  if (numVal > 0 && numVal < 1.0) return numVal;
  return numVal / 100.0;
}

String formatInterestForDisplay(String? raw) {
  final s = (raw ?? '').trim();
  if (s.isEmpty ||
      s == '—' ||
      s == '-' ||
      s.toLowerCase() == 'nan' ||
      s.toLowerCase() == 'null' ||
      s.toLowerCase() == 'none') {
    return '—';
  }
  if (s.toUpperCase() == 'IFB') return 'IFB';

  final cleaned = s.replaceAll('%', '').replaceAll(',', '').trim();
  final numVal = double.tryParse(cleaned);
  if (numVal != null && numVal.isFinite) {
    final pctValue = (!s.contains('%') && numVal > 0 && numVal < 1.0)
        ? numVal * 100.0
        : numVal;
    final formatted = pctValue
        .toStringAsFixed(2)
        .replaceFirst(RegExp(r'\.?0+$'), '');
    return '$formatted%';
  }
  return s;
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
  if (years > 0) parts.add('$years ${years == 1 ? 'Year' : 'Years'}');
  if (months > 0) parts.add('$months ${months == 1 ? 'Month' : 'Months'}');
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

  int get periodsPerYear => (12 ~/ monthsPerPeriod).clamp(1, 12);

  static RepaymentFrequency? tryParse(String? raw) {
    final cleaned = (raw ?? '').trim().toLowerCase();
    if (cleaned.isEmpty) return null;
    final compact = cleaned.replaceAll(RegExp(r'[^a-z0-9]'), '');
    if (compact.contains('quarter') ||
        compact == 'q' ||
        compact == '3m' ||
        compact == '90d') {
      return RepaymentFrequency.quarterly;
    }
    if (compact.contains('semi') ||
        compact.contains('half') ||
        compact == '6m' ||
        compact == '180d' ||
        compact.contains('biannual')) {
      return RepaymentFrequency.semiannually;
    }
    if (compact.contains('annual') ||
        compact.contains('year') ||
        compact == 'y' ||
        compact == 'a' ||
        compact == '12m' ||
        compact == '365d') {
      return RepaymentFrequency.annually;
    }
    if (compact.contains('month') ||
        compact == 'm' ||
        compact == '1m' ||
        compact == '30d') {
      return RepaymentFrequency.monthly;
    }
    return null;
  }

  static RepaymentFrequency parse(String? raw) =>
      tryParse(raw) ?? RepaymentFrequency.monthly;
}

class LoanFollowupRecord {
  final String recordId;
  final String branchName;
  final String accountNumber;
  final String borrowerName;
  double loanAmount;
  final DateTime startingDate;
  final DateTime endDate;
  final RepaymentFrequency repaymentMode;
  String interestText;
  double outstandingBalance;
  double arrearsAmount;
  final String contactText;

  int paidTermsCount;
  bool noPaymentRecorded;
  String? statusOverride;
  String? updatedByRole;
  DateTime? updatedAt;

  LoanFollowupRecord({
    String? recordId,
    required this.branchName,
    required String accountNumber,
    required this.borrowerName,
    required this.loanAmount,
    required this.startingDate,
    DateTime? endDate,
    required this.repaymentMode,
    String interestText = '',
    required this.outstandingBalance,
    required this.arrearsAmount,
    required this.contactText,
    this.paidTermsCount = 0,
    this.noPaymentRecorded = false,
    this.statusOverride,
    this.updatedByRole,
    this.updatedAt,
  })  : recordId = (recordId != null && recordId.isNotEmpty)
            ? recordId
            : '${normalizeBranchKey(branchName)}_${preserveLeadingZeros(accountNumber)}_${borrowerName.trim().toLowerCase()}',
        accountNumber = preserveLeadingZeros(accountNumber),
        endDate = _dateOnly(
          endDate ?? _addMonths(_dateOnly(startingDate), 12),
        ),
        interestText = formatInterestForDisplay(interestText);

  String get formattedContact => formatContactForDisplay(contactText);

  TenureDifference get tenure => calculateTenureMinusDates(startingDate, endDate);
  String get tenureLabel => tenure.label;
  double? get annualRateFraction => parseAnnualInterestRateFraction(interestText);

  /// Total repayments based on tenure and repayment mode
  /// (e.g., 3 Years + Quarterly -> 12; 5 Years + Semiannually -> 10).
  int get totalRepaymentsCount {
    final t = tenure;
    final totalMonths = (t.years * 12 + t.months + (t.days >= 15 ? 1 : 0))
        .clamp(1, 14400);
    final step = repaymentMode.monthsPerPeriod;
    return ((totalMonths + step - 1) ~/ step).clamp(1, 1200);
  }

  /// Remaining repayments left to pay (decrements when Pa is ticked).
  int get remainingRepaymentsCount {
    final total = totalRepaymentsCount;
    final paid = paidTermsCount.clamp(0, total);
    return (total - paid).clamp(0, total);
  }

  /// Amortized periodic installment (PMT) based on principal, interest, mode, and tenure.
  double amortizedPeriodicInstallment() {
    final n = totalRepaymentsCount;
    if (n <= 0 || loanAmount <= 0) return 0.0;
    final rate = annualRateFraction ?? 0.0;
    if (rate <= 0) return loanAmount / n;

    final r = rate / repaymentMode.periodsPerYear;
    final factor = math.pow(1.0 + r, n).toDouble();
    if (factor <= 1.0) return loanAmount / n;
    return loanAmount * (r * factor) / (factor - 1.0);
  }

  /// Scheduled elapsed installments as of Today() (`referenceDate`).
  int elapsedScheduledTermsAsOf(DateTime referenceDate) {
    final today = _dateOnly(referenceDate);
    final start = _dateOnly(startingDate);
    if (!today.isAfter(start)) return 0;

    int count = 0;
    for (final d in scheduledInstallmentDates) {
      if (!d.isAfter(today)) {
        count++;
      } else {
        break;
      }
    }
    return count.clamp(0, totalRepaymentsCount);
  }

  /// Expected amortized principal balance as of Today() (`referenceDate`).
  double expectedAmortizedBalanceAsOf(DateTime referenceDate) {
    final n = totalRepaymentsCount;
    final k = elapsedScheduledTermsAsOf(referenceDate);
    if (k >= n) return 0.0;
    if (loanAmount <= 0) return 0.0;

    final rate = annualRateFraction ?? 0.0;
    if (rate <= 0) {
      return (loanAmount * (n - k) / n).clamp(0.0, loanAmount);
    }

    final r = rate / repaymentMode.periodsPerYear;
    final factorN = math.pow(1.0 + r, n).toDouble();
    final factorK = math.pow(1.0 + r, k).toDouble();
    if (factorN <= 1.0) return 0.0;
    final rem = loanAmount * (factorN - factorK) / (factorN - 1.0);
    return rem.clamp(0.0, loanAmount);
  }

  /// Excess unpaid principal above expected amortization schedule as of Today().
  double amortizationShortfallAsOf(DateTime referenceDate) {
    final expected = expectedAmortizedBalanceAsOf(referenceDate);
    final diff = outstandingBalance - expected;
    return diff > 0 ? diff : 0.0;
  }

  double calculatedInterestOnOutstanding(DateTime referenceDate) {
    final rate = annualRateFraction;
    if (rate == null || rate <= 0 || outstandingBalance <= 0) return 0.0;

    final start = _dateOnly(startingDate);
    final end = _dateOnly(endDate);
    final ref = _dateOnly(referenceDate);
    final effectiveEnd = ref.isAfter(end) ? end : ref;

    if (!effectiveEnd.isAfter(start)) return 0.0;
    final elapsedDays = effectiveEnd.difference(start).inDays;
    return outstandingBalance * rate * (elapsedDays / 365.0);
  }

  double annualizedInterestOnOutstanding() {
    final rate = annualRateFraction;
    if (rate == null || rate <= 0 || outstandingBalance <= 0) return 0.0;
    return outstandingBalance * rate;
  }

  String interestCalculationSummary(DateTime referenceDate) {
    if (interestText.toUpperCase() == 'IFB') {
      return 'Interest-Free Banking (IFB)';
    }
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
        'recordId': recordId,
        'branchName': branchName,
        'accountNumber': accountNumber,
        'borrowerName': borrowerName,
        'loanAmount': loanAmount,
        'startingDate': startingDate.toIso8601String(),
        'endDate': endDate.toIso8601String(),
        'repaymentMode': repaymentMode.name,
        'interestText': interestText,
        'outstandingBalance': outstandingBalance,
        'arrearsAmount': arrearsAmount,
        'contactText': formattedContact,
        'paidTermsCount': paidTermsCount,
        'noPaymentRecorded': noPaymentRecorded,
        'statusOverride': statusOverride,
        'updatedByRole': updatedByRole,
        'updatedAt': updatedAt?.toIso8601String(),
      };

  factory LoanFollowupRecord.fromJson(
    Map<String, dynamic> map, {
    required String enforcedBranchName,
  }) {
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
      (map['contactText'] ?? map['phoneNumber'] ?? map['contact'] ?? '')
          .toString(),
    );
    final rawInterest = formatInterestForDisplay(
      (map['interestText'] ?? map['interest'] ?? '').toString(),
    );
    final overrideStr = (map['statusOverride'] ?? '').toString().trim();

    return LoanFollowupRecord(
      recordId: map['recordId']?.toString(),
      branchName: enforcedBranchName,
      accountNumber: preserveLeadingZeros(map['accountNumber']?.toString()),
      borrowerName: (map['borrowerName'] ?? '').toString(),
      loanAmount: (map['loanAmount'] as num?)?.toDouble() ?? 0.0,
      startingDate: start,
      endDate: parsedEnd,
      repaymentMode: mode,
      interestText: rawInterest,
      outstandingBalance:
          (map['outstandingBalance'] as num?)?.toDouble() ?? 0.0,
      arrearsAmount: (map['arrearsAmount'] as num?)?.toDouble() ??
          (map['repaymentAmount'] as num?)?.toDouble() ??
          0.0,
      contactText: rawContact,
      paidTermsCount: (map['paidTermsCount'] as num?)?.toInt() ?? 0,
      noPaymentRecorded: map['noPaymentRecorded'] == true ||
          map['forceUnpaidActiveTerm'] == true,
      statusOverride: overrideStr.isEmpty ? null : overrideStr,
      updatedByRole: map['updatedByRole']?.toString(),
      updatedAt: DateTime.tryParse((map['updatedAt'] ?? '').toString()),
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
      if (!candidate.isBefore(end)) break;
      dates.add(candidate);
      step++;
    }

    if (dates.isEmpty || dates.last != end) {
      dates.add(end);
    }
    return dates;
  }

  DateTime activeDueDate(DateTime referenceDate) {
    final schedule = scheduledInstallmentDates;
    if (schedule.isEmpty) return _dateOnly(endDate);
    final paid = paidTermsCount.clamp(0, schedule.length);
    final idx = paid.clamp(0, schedule.length - 1);
    return schedule[idx];
  }

  int daysDeltaFromDueDate(DateTime referenceDate) {
    final today = _dateOnly(referenceDate);
    final due = _dateOnly(activeDueDate(today));
    return today.difference(due).inDays;
  }

  /// Relates scheduled due date, repayment count, and amortized balance vs.
  /// actual outstandingBalance as of Today() (`referenceDate`).
  String computedClassificationStatus(DateTime referenceDate) {
    if (remainingRepaymentsCount == 0 || outstandingBalance <= 0) {
      return 'Normal';
    }
    final deltaDays = daysDeltaFromDueDate(referenceDate);
    final shortfall = amortizationShortfallAsOf(referenceDate);
    final expectedBal = expectedAmortizedBalanceAsOf(referenceDate);
    final hasBalanceLag =
        expectedBal > 0 && shortfall > (expectedBal * 0.02) && shortfall > 1.0;

    if (deltaDays <= 0 && !hasBalanceLag) return 'Normal';

    final effectiveDays =
        deltaDays > 0 ? deltaDays : (hasBalanceLag ? 15 : 0);
    if (effectiveDays <= 30) return 'Pass';
    if (effectiveDays <= 90) return 'SM';
    return 'NPL';
  }

  String classificationStatus(DateTime referenceDate) {
    final ov = statusOverride?.trim();
    if (ov != null && ov.isNotEmpty) return ov;
    return computedClassificationStatus(referenceDate);
  }

  bool isInArrears(DateTime referenceDate) {
    final st = classificationStatus(referenceDate);
    if (st == 'Normal') return false;
    if (st == 'Pass' || st == 'SM' || st == 'NPL') return true;
    return daysDeltaFromDueDate(referenceDate) > 0;
  }

  bool paTicked(DateTime referenceDate) {
    return (remainingRepaymentsCount == 0 || outstandingBalance <= 0) &&
        !noPaymentRecorded;
  }

  bool npTicked(DateTime referenceDate) {
    return noPaymentRecorded ||
        (remainingRepaymentsCount > 0 && outstandingBalance > 0);
  }

  /// Customer came and paid: tap Pa -> decrements remaining repayments by 1
  /// (12 -> 11, 10 -> 9...) and reduces outstanding balance toward amortization.
  void onTickPa(DateTime referenceDate, {required String actorRoleLabel}) {
    final maxTerms = totalRepaymentsCount;
    if (paidTermsCount < maxTerms) {
      paidTermsCount++;
    }
    final pmt = amortizedPeriodicInstallment();
    if (pmt > 0 && outstandingBalance > 0) {
      outstandingBalance = math.max(0.0, outstandingBalance - pmt);
    }
    if (arrearsAmount > 0) {
      arrearsAmount = math.max(0.0, arrearsAmount - pmt);
    }
    noPaymentRecorded = remainingRepaymentsCount > 0;
    statusOverride = null;
    updatedByRole = actorRoleLabel;
    updatedAt = DateTime.now();
  }

  /// Customer did not pay / revert one paid repayment back to unpaid (Np).
  void onTickNp(DateTime referenceDate, {required String actorRoleLabel}) {
    if (paidTermsCount > 0) {
      paidTermsCount--;
    }
    final pmt = amortizedPeriodicInstallment();
    if (pmt > 0 && loanAmount > 0) {
      outstandingBalance =
          math.min(loanAmount, outstandingBalance + pmt);
    }
    noPaymentRecorded = true;
    statusOverride = null;
    updatedByRole = actorRoleLabel;
    updatedAt = DateTime.now();
  }

  void amendRecord({
    required String newStatus,
    required int newRemainingRepayments,
    required double newOutstandingBalance,
    required double newArrearsAmount,
    required DateTime referenceDate,
    required String actorRoleLabel,
  }) {
    final total = totalRepaymentsCount;
    final clampedRem = newRemainingRepayments.clamp(0, total);
    paidTermsCount = (total - clampedRem).clamp(0, total);
    outstandingBalance = math.max(0.0, newOutstandingBalance);
    arrearsAmount = math.max(0.0, newArrearsAmount);

    final clean = newStatus.trim();
    if (clean == 'Auto') {
      statusOverride = null;
      noPaymentRecorded = clampedRem > 0 && outstandingBalance > 0;
    } else {
      statusOverride = clean;
      noPaymentRecorded = clean != 'Normal';
    }

    updatedByRole = actorRoleLabel;
    updatedAt = DateTime.now();
  }

  String overLeftDateColumnText(DateTime referenceDate) {
    if (remainingRepaymentsCount == 0 || outstandingBalance <= 0) {
      return 'Settled (0 left)';
    }
    final delta = daysDeltaFromDueDate(referenceDate);
    if (delta > 0) {
      return '$delta ${delta == 1 ? 'day' : 'days'} over';
    }
    final left = delta.abs();
    return '$left ${left == 1 ? 'day' : 'days'} left';
  }
}

class BranchFollowupSyncBridge {
  final BranchUpdateSubscriber? subscribeBranchUpdates;
  final BranchRecordPublisher? publishRecordUpdate;

  const BranchFollowupSyncBridge({
    this.subscribeBranchUpdates,
    this.publishRecordUpdate,
  });
}

class LoanFollowupScreen extends StatefulWidget {
  final String branchName;
  final String? sessionBranchName;
  final String? username;
  final BranchStaffRole staffRole;
  final BranchFollowupSyncBridge? syncBridge;

  const LoanFollowupScreen({
    super.key,
    this.branchName = 'Arsi Negele Branch',
    this.sessionBranchName,
    this.username,
    this.staffRole = BranchStaffRole.branchManager,
    this.syncBridge,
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
  StreamSubscription<BranchUpdatePayload>? _remoteSub;

  String _selectedFilter = 'All';
  String _searchText = '';
  bool _showDashboardView = false;
  bool _showCalculatedInterest = false;
  bool _isLoadingFile = false;
  bool _isExportingPng = false;
  bool _isRestoring = true;
  bool _crossBranchBlocked = false;
  String? _loadedFileName;
  String? _uploadError;

  final NumberFormat _moneyFormat = NumberFormat('#,##0.##');
  final DateFormat _dateFormat = DateFormat('dd/MM/yyyy');

  BranchStaffRole get _resolvedRole {
    final uname = (widget.username ?? '').trim().toLowerCase();
    if (uname == 'busked') {
      return BranchStaffRole.relationshipOfficer;
    }
    return widget.staffRole;
  }

  String get _effectiveBranchName {
    final sessionBranch = (widget.sessionBranchName ?? '').trim();
    if (sessionBranch.isNotEmpty) return sessionBranch;
    return widget.branchName.trim();
  }

  String get _effectiveBranchKey => normalizeBranchKey(_effectiveBranchName);

  bool get _hasCrossBranchMismatch {
    final requested = normalizeBranchKey(widget.branchName);
    final session = normalizeBranchKey(widget.sessionBranchName);
    if (requested.isNotEmpty && session.isNotEmpty && requested != session) {
      return true;
    }
    return false;
  }

  @override
  void initState() {
    super.initState();
    _enforceBranchScopeAndLoad();
    _attachLiveBranchSync();
  }

  @override
  void didUpdateWidget(covariant LoanFollowupScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldKey = normalizeBranchKey(
      (oldWidget.sessionBranchName ?? '').trim().isNotEmpty
          ? oldWidget.sessionBranchName
          : oldWidget.branchName,
    );
    if (oldKey != _effectiveBranchKey ||
        oldWidget.staffRole != widget.staffRole ||
        oldWidget.username != widget.username ||
        normalizeBranchKey(oldWidget.branchName) !=
            normalizeBranchKey(widget.branchName)) {
      _remoteSub?.cancel();
      _enforceBranchScopeAndLoad();
      _attachLiveBranchSync();
    }
  }

  @override
  void dispose() {
    _remoteSub?.cancel();
    super.dispose();
  }

  void _attachLiveBranchSync() {
    if (_crossBranchBlocked) return;
    final streamFn = widget.syncBridge?.subscribeBranchUpdates;
    if (streamFn == null) return;

    _remoteSub = streamFn(_effectiveBranchKey).listen((payload) {
      if (!mounted || _crossBranchBlocked) return;
      final incomingBranchKey = normalizeBranchKey(
        (payload['branchName'] ?? payload['branch_name'] ?? '').toString(),
      );
      if (incomingBranchKey != _effectiveBranchKey) return;

      final recordMap = payload['record'] is Map
          ? Map<String, dynamic>.from(payload['record'] as Map)
          : payload;
      final updated = LoanFollowupRecord.fromJson(
        recordMap,
        enforcedBranchName: _effectiveBranchName,
      );

      setState(() {
        final idx = _records.indexWhere(
          (r) =>
              r.recordId == updated.recordId ||
              (r.accountNumber.isNotEmpty &&
                  r.accountNumber == updated.accountNumber),
        );
        if (idx >= 0) {
          _records[idx] = updated;
        } else {
          _records.add(updated);
        }
      });
      _persistCurrentDocument();
    });
  }

  Future<void> _enforceBranchScopeAndLoad() async {
    if (_hasCrossBranchMismatch) {
      setState(() {
        _crossBranchBlocked = true;
        _records.clear();
        _isRestoring = false;
      });
      return;
    }

    final allowedKey = _effectiveBranchKey;
    setState(() {
      _crossBranchBlocked = false;
      _isRestoring = true;
    });

    await _restoreSavedDocumentForBranch(allowedKey);
  }

  Future<void> _restoreSavedDocumentForBranch(String branchKey) async {
    final raw = await _LoanPersistenceStore.readForBranch(branchKey);
    if (raw == null || raw.trim().isEmpty) {
      if (mounted) {
        setState(() {
          _records.clear();
          _loadedFileName = null;
          _isRestoring = false;
        });
      }
      return;
    }
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final savedBranchKey = normalizeBranchKey(
        (decoded['branchKey'] ?? decoded['branchName'] ?? branchKey).toString(),
      );
      if (savedBranchKey.isNotEmpty && savedBranchKey != branchKey) {
        if (mounted) {
          setState(() {
            _records.clear();
            _loadedFileName = null;
            _isRestoring = false;
          });
        }
        return;
      }

      final listRaw = decoded['records'];
      final restored = <LoanFollowupRecord>[];
      if (listRaw is List) {
        for (final item in listRaw) {
          final map = item is Map<String, dynamic>
              ? item
              : (item is Map ? Map<String, dynamic>.from(item) : null);
          if (map == null) continue;
          final itemBranchKey = normalizeBranchKey(
            (map['branchName'] ?? _effectiveBranchName).toString(),
          );
          if (itemBranchKey.isNotEmpty && itemBranchKey != branchKey) {
            continue;
          }
          restored.add(
            LoanFollowupRecord.fromJson(
              map,
              enforcedBranchName: _effectiveBranchName,
            ),
          );
        }
      }
      if (mounted) {
        setState(() {
          _records
            ..clear()
            ..addAll(restored);
          _loadedFileName =
              restored.isEmpty ? null : decoded['fileName']?.toString();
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

  Future<void> _persistCurrentDocument({LoanFollowupRecord? changedRecord}) async {
    if (_crossBranchBlocked) return;
    final branchKey = _effectiveBranchKey;
    if (_records.isEmpty) {
      await _LoanPersistenceStore.clearForBranch(branchKey);
      return;
    }
    final payload = jsonEncode({
      'branchKey': branchKey,
      'branchName': _effectiveBranchName,
      'fileName': _loadedFileName ?? 'Uploaded Loan Sheet',
      'savedAt': DateTime.now().toIso8601String(),
      'showCalculatedInterest': _showCalculatedInterest,
      'records': _records.map((r) => r.toJson()).toList(),
    });
    await _LoanPersistenceStore.writeForBranch(branchKey, payload);

    if (changedRecord != null && widget.syncBridge?.publishRecordUpdate != null) {
      try {
        await widget.syncBridge!.publishRecordUpdate!(branchKey, changedRecord);
      } catch (_) {}
    }
  }

  Future<void> _toggleCalculatedInterestView() async {
    setState(() => _showCalculatedInterest = !_showCalculatedInterest);
    await _persistCurrentDocument();
  }

  void _showInterestDetailsDialog(LoanFollowupRecord rec, DateTime now) {
    final accrued = rec.calculatedInterestOnOutstanding(now);
    final annual = rec.annualizedInterestOnOutstanding();
    final pmt = rec.amortizedPeriodicInstallment();
    final expectedBal = rec.expectedAmortizedBalanceAsOf(now);
    final shortfall = rec.amortizationShortfallAsOf(now);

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
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Branch: ${rec.branchName}'),
              Text(
                'Account: ${rec.accountNumber.isEmpty ? "—" : rec.accountNumber}',
              ),
              Text(
                'Tenure & Mode: ${rec.tenureLabel} · ${rec.repaymentMode.label} (${rec.remainingRepaymentsCount}/${rec.totalRepaymentsCount} left)',
              ),
              const SizedBox(height: 6),
              Text('Loan Amount: ${_moneyFormat.format(rec.loanAmount)}'),
              Text(
                'Amortized ${rec.repaymentMode.label} Installment: ${_moneyFormat.format(pmt)}',
              ),
              Text(
                'Expected Amortized Balance (${_dateFormat.format(now)}): ${_moneyFormat.format(expectedBal)}',
              ),
              Text(
                'Actual Outstanding Balance: ${_moneyFormat.format(rec.outstandingBalance)}',
              ),
              if (shortfall > 0)
                Text(
                  'Amortization Lag vs. Today: ${_moneyFormat.format(shortfall)}',
                  style: TextStyle(
                    color: Colors.red.shade700,
                    fontWeight: FontWeight.w700,
                  ),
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

  Future<void> _openAmendStatusDialog(LoanFollowupRecord rec, DateTime now) async {
    if (!_resolvedRole.canAmendStatus || _crossBranchBlocked) return;

    const choices = ['Auto', 'Normal', 'Pass', 'SM', 'NPL'];
    String selected = rec.statusOverride ?? 'Auto';
    final remController =
        TextEditingController(text: rec.remainingRepaymentsCount.toString());
    final outController =
        TextEditingController(text: rec.outstandingBalance.toStringAsFixed(2));
    final arrController =
        TextEditingController(text: rec.arrearsAmount.toStringAsFixed(2));

    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text(
            'Update / Amend Loan Follow-Up',
            style: TextStyle(
              color: _awashNavy,
              fontWeight: FontWeight.w800,
              fontSize: 15,
            ),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${rec.borrowerName} · ${rec.branchName}',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                Text(
                  'Today (${_dateFormat.format(now)}) Amortized Exp.: ${_moneyFormat.format(rec.expectedAmortizedBalanceAsOf(now))} · Auto: ${rec.computedClassificationStatus(now)}',
                  style: TextStyle(fontSize: 11, color: Colors.grey.shade700),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: choices.map((opt) {
                    final active = selected == opt;
                    return ChoiceChip(
                      label: Text(opt),
                      selected: active,
                      selectedColor: _awashOrange,
                      labelStyle: TextStyle(
                        color: active ? Colors.white : _awashNavyDark,
                        fontWeight: FontWeight.w700,
                        fontSize: 11.5,
                      ),
                      onSelected: (_) => setDialogState(() => selected = opt),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: remController,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: 'Remaining Repayments (of ${rec.totalRepaymentsCount})',
                    isDense: true,
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: outController,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'Outstanding Balance',
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: arrController,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'Arrears Amount',
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: _awashNavy,
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Save & Sync'),
            ),
          ],
        ),
      ),
    );

    if (result != true || !mounted) return;

    final parsedRem =
        int.tryParse(remController.text.trim()) ?? rec.remainingRepaymentsCount;
    final parsedOut = double.tryParse(
            outController.text.replaceAll(',', '').trim()) ??
        rec.outstandingBalance;
    final parsedArr = double.tryParse(
            arrController.text.replaceAll(',', '').trim()) ??
        rec.arrearsAmount;

    setState(() {
      rec.amendRecord(
        newStatus: selected,
        newRemainingRepayments: parsedRem,
        newOutstandingBalance: parsedOut,
        newArrearsAmount: parsedArr,
        referenceDate: now,
        actorRoleLabel: _resolvedRole.label,
      );
    });
    await _persistCurrentDocument(changedRecord: rec);

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: _awashNavy,
        behavior: SnackBarBehavior.floating,
        content: Text(
          'Updated ${rec.borrowerName}: ${rec.classificationStatus(now)} · ${rec.remainingRepaymentsCount} left.',
          style: const TextStyle(color: Colors.white),
        ),
      ),
    );
  }

  Future<void> _deleteSavedDocument() async {
    if (!_resolvedRole.canManageBranchSheet || _crossBranchBlocked) return;
    setState(() {
      _records.clear();
      _loadedFileName = null;
      _uploadError = null;
      _selectedFilter = 'All';
      _searchText = '';
    });
    await _LoanPersistenceStore.clearForBranch(_effectiveBranchKey);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Saved loan sheet deleted for $_effectiveBranchName.'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  List<LoanFollowupRecord> get _visibleRecords {
    if (_crossBranchBlocked) return const [];
    final now = DateTime.now();
    final allowedBranch = _effectiveBranchKey;

    return _records.where((rec) {
      if (normalizeBranchKey(rec.branchName) != allowedBranch) {
        return false;
      }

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
        final matchesContact = rec.formattedContact.toLowerCase().contains(q);
        final matchesInterest = rec.interestText.toLowerCase().contains(q);
        final matchesMode = rec.repaymentMode.label.toLowerCase().contains(q);
        final matchesStatus = status.toLowerCase().contains(q);
        if (!matchesName &&
            !matchesAcct &&
            !matchesContact &&
            !matchesInterest &&
            !matchesMode &&
            !matchesStatus) {
          return false;
        }
      }
      return true;
    }).toList();
  }

  Future<void> _initiateCall(LoanFollowupRecord rec) async {
    final phone = rec.formattedContact;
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

      Future<void>.delayed(const Duration(seconds: 5), () {
        try {
          web.URL.revokeObjectURL(url);
        } catch (_) {}
      });
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _exportFullOffscreenPng({
    required bool isDashboard,
    required String baseFileName,
  }) async {
    if (_isExportingPng || _crossBranchBlocked) return;
    final rows = List<LoanFollowupRecord>.from(_visibleRecords);
    if (rows.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Upload a loan sheet first before exporting PNG.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    setState(() => _isExportingPng = true);
    OverlayEntry? entry;

    try {
      final overlay = Overlay.maybeOf(context);
      if (overlay == null) {
        throw Exception('Overlay is not available for PNG export.');
      }

      final captureKey = GlobalKey();
      final now = DateTime.now();
      final safePixelRatio =
          isDashboard ? 2.0 : (rows.length > 40 ? 1.25 : 1.5);

      entry = OverlayEntry(
        builder: (_) => Positioned(
          left: -30000,
          top: -30000,
          child: Material(
            color: Colors.white,
            child: RepaintBoundary(
              key: captureKey,
              child: isDashboard
                  ? SizedBox(
                      width: 960,
                      height: 640,
                      child: _buildDashboardContent(
                        now: now,
                        total: rows.length,
                        normal: rows
                            .where((r) => r.classificationStatus(now) == 'Normal')
                            .length,
                        arrears: rows.where((r) => r.isInArrears(now)).length,
                        pass: rows
                            .where((r) => r.classificationStatus(now) == 'Pass')
                            .length,
                        sm: rows
                            .where((r) => r.classificationStatus(now) == 'SM')
                            .length,
                        npl: rows
                            .where((r) => r.classificationStatus(now) == 'NPL')
                            .length,
                      ),
                    )
                  : _buildFullTableCaptureBody(rows: rows, now: now),
            ),
          ),
        ),
      );

      overlay.insert(entry);
      await Future<void>.delayed(const Duration(milliseconds: 80));
      await WidgetsBinding.instance.endOfFrame;

      final boundary = captureKey.currentContext?.findRenderObject()
          as RenderRepaintBoundary?;
      if (boundary == null) {
        throw Exception('Could not render view for PNG export.');
      }

      final ui.Image image = await boundary.toImage(pixelRatio: safePixelRatio);
      final ByteData? byteData =
          await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();

      if (byteData == null) {
        throw Exception('Could not encode PNG image.');
      }

      final Uint8List pngBytes = byteData.buffer.asUint8List();
      final stampedName =
          '${baseFileName}_${DateFormat('yyyyMMdd_HHmm').format(now)}.png';
      final downloaded = _triggerWebPngDownload(pngBytes, stampedName);

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: _awashNavy,
          behavior: SnackBarBehavior.floating,
          content: Text(
            downloaded
                ? 'Saved $stampedName (${(pngBytes.lengthInBytes / 1024).toStringAsFixed(0)} KB).'
                : 'Prepared $stampedName (${(pngBytes.lengthInBytes / 1024).toStringAsFixed(0)} KB).',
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
            'PNG export skipped safely: ${e.toString().replaceFirst('Exception: ', '')}',
            style: const TextStyle(color: Colors.white),
          ),
        ),
      );
    } finally {
      try {
        entry?.remove();
      } catch (_) {}
      if (mounted) {
        setState(() => _isExportingPng = false);
      }
    }
  }

  Future<void> _handleUploadSheet() async {
    if (!_resolvedRole.canManageBranchSheet || _crossBranchBlocked) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Only the Branch Manager or Relationship Officer of this branch can upload or replace the branch loan sheet.',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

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
        throw Exception('Unable to read file content.');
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
          'No borrower loan rows could be extracted from "${file.name}".',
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

    throw Exception('Could not read .$ext file.');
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
      if (cells.any((c) => c.isNotEmpty)) rowsOut.add(cells);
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

  static const _branchSynonyms = {
    'branch name',
    'branch',
    'office',
    'sub branch',
    'subbranch',
  };

  static const _accountNumberSynonyms = {
    'account number',
    'account no',
    'acct number',
    'acct no',
    'loan account',
    'account',
    'acct',
    'acc no',
  };

  static const _borrowerSynonyms = {
    'borrower name',
    'borrower',
    'client name',
    'client',
    'customer name',
    'customer',
    'member name',
    'member',
    'account holder',
    'holder',
    'applicant name',
    'applicant',
    'debtor',
    'full name',
    'name',
  };

  static const _loanAmountSynonyms = {
    'loan amount',
    'loan',
    'principal amount',
    'principal',
    'disbursed amount',
    'disbursement amount',
    'facility amount',
    'sanctioned amount',
    'advance amount',
    'advance',
    'amount',
  };

  static const _startDateSynonyms = {
    'starting date',
    'start date',
    'disbursement date',
    'disbursed date',
    'value date',
    'effective date',
    'commencement date',
    'loan date',
    'grant date',
    'opening date',
  };

  static const _endDateSynonyms = {
    'end date',
    'ending date',
    'due date',
    'maturity date',
    'expiry date',
    'expiration date',
    'finish date',
    'completion date',
    'close date',
    'end',
    'maturity',
    'expiry',
  };

  static const _repaymentModeSynonyms = {
    'mode of repayment',
    'repayment mode',
    'payment mode',
    'repayment frequency',
    'payment frequency',
    'frequency',
    'installment mode',
    'installment frequency',
    'schedule',
    'repayment schedule',
    'cycle',
    'mode',
  };

  static const _interestSynonyms = {
    'interest',
    'interest rate',
    'int rate',
    'int',
    'rate',
    'apr',
    'roi',
  };

  static const _outstandingBalanceSynonyms = {
    'outstanding balance',
    'outstanding',
    'remaining balance',
    'loan balance',
    'current balance',
    'balance',
  };

  static const _arrearsAmountSynonyms = {
    'arrears amount',
    'arrears',
    'repayment amount',
    'repayment',
    'installment amount',
    'installment',
    'instalment amount',
    'instalment',
    'emi',
    'periodic payment',
    'payment amount',
    'due amount',
  };

  static const _contactSynonyms = {
    'contact',
    'contact number',
    'contact no',
    'phone number',
    'phone no',
    'phone',
    'mobile number',
    'mobile no',
    'mobile',
    'telephone',
    'tel',
    'cell',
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
    return 0;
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
          _conceptMatchScore(cell, _branchSynonyms),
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
        if (scores.last >= 75) rowScore += scores.last;
      }
      if (rowScore > bestTotalScore) {
        bestTotalScore = rowScore;
        bestRowIdx = r;
      }
    }

    if (bestTotalScore < 75) return null;

    final headerRow = rows[bestRowIdx];
    final usedCols = <int>{};

    int pickExactOrNamedColumn(Set<String> synonyms, {int? fallbackIdx}) {
      int bestCol = -1;
      int bestScore = 0;

      for (int c = 0; c < headerRow.length; c++) {
        if (usedCols.contains(c)) continue;
        final score = _conceptMatchScore(headerRow[c], synonyms);
        if (score > bestScore) {
          bestScore = score;
          bestCol = c;
        }
      }

      if (bestCol >= 0 && bestScore >= 75) {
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

    final branchCol = pickExactOrNamedColumn(_branchSynonyms);
    final accountCol = pickExactOrNamedColumn(_accountNumberSynonyms);
    final borrowerCol = pickExactOrNamedColumn(_borrowerSynonyms);
    final loanAmtCol = pickExactOrNamedColumn(_loanAmountSynonyms);
    final startDateCol = pickExactOrNamedColumn(_startDateSynonyms);
    final endDateCol = pickExactOrNamedColumn(_endDateSynonyms);
    final modeCol = pickExactOrNamedColumn(_repaymentModeSynonyms);
    final interestCol = pickExactOrNamedColumn(
      _interestSynonyms,
      fallbackIdx: headerRow.length > 7 ? 7 : null,
    );
    final outstandingCol = pickExactOrNamedColumn(_outstandingBalanceSynonyms);
    final arrearsCol = pickExactOrNamedColumn(_arrearsAmountSynonyms);
    final contactCol = pickExactOrNamedColumn(
      _contactSynonyms,
      fallbackIdx: headerRow.length > 11 ? 11 : null,
    );

    return _HeaderMapping(
      headerRowIndex: bestRowIdx,
      branchCol: branchCol,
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
    final int branchCol;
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
      branchCol = mapping.branchCol;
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
      branchCol = -1;
      accountCol = 0;
      borrowerCol = 1;
      loanAmtCol = 2;
      startDateCol = 3;
      endDateCol = 4;
      modeCol = 5;
      interestCol = 7;
      outstandingCol = 8;
      arrearsCol = 9;
      contactCol = 11;
    }

    final today = DateTime.now();
    final activeBranchKey = _effectiveBranchKey;
    final list = <LoanFollowupRecord>[];

    for (int r = startRowIdx; r < rows.length; r++) {
      final row = rows[r];
      if (_isSummaryOrTotalRow(row)) continue;

      String getCell(int idx) => (idx >= 0 && idx < row.length) ? row[idx] : '';

      final rawRowBranch = getCell(branchCol).trim();
      if (rawRowBranch.isNotEmpty &&
          activeBranchKey.isNotEmpty &&
          normalizeBranchKey(rawRowBranch) != activeBranchKey) {
        continue;
      }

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

      String rawInterestCell = getCell(interestCol).trim();
      if (formatInterestForDisplay(rawInterestCell) == '—') {
        for (int c = 0; c < row.length; c++) {
          if (c == branchCol ||
              c == accountCol ||
              c == borrowerCol ||
              c == loanAmtCol ||
              c == startDateCol ||
              c == endDateCol ||
              c == modeCol ||
              c == outstandingCol ||
              c == arrearsCol ||
              c == contactCol) {
            continue;
          }
          final cand = row[c].trim();
          if (cand.toUpperCase() == 'IFB' ||
              parseAnnualInterestRateFraction(cand) != null) {
            rawInterestCell = cand;
            break;
          }
        }
      }
      final interestFormatted = formatInterestForDisplay(rawInterestCell);

      final outstandingBalance = _parseNumber(getCell(outstandingCol));
      final arrearsAmount = _parseNumber(getCell(arrearsCol));

      String rawContactCell = getCell(contactCol);
      if (normalizeEthiopianMobile(rawContactCell) == null &&
          preserveLeadingZeros(rawContactCell).isEmpty) {
        for (int c = row.length - 1; c >= 0; c--) {
          if (c == accountCol) continue;
          if (normalizeEthiopianMobile(row[c]) != null) {
            rawContactCell = row[c];
            break;
          }
        }
      }
      final contactDisplay = formatContactForDisplay(rawContactCell);

      list.add(
        LoanFollowupRecord(
          branchName: _effectiveBranchName,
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
    final s = raw.trim();
    if (s.isEmpty || s == '—' || s == '-') return 0.0;
    final sci = RegExp(r'^[+-]?[0-9]+(?:\.[0-9]+)?[eE][+-]?[0-9]+$');
    if (sci.hasMatch(s)) {
      return double.tryParse(s) ?? 0.0;
    }
    final cleaned = s.replaceAll(RegExp(r'[^0-9.\-]'), '');
    return double.tryParse(cleaned) ?? 0.0;
  }

  DateTime? _parseFlexibleDate(String raw) {
    final s = raw.trim();
    if (s.isEmpty) return null;

    final numeric = double.tryParse(s);
    if (numeric != null && numeric >= 20000 && numeric <= 80000) {
      final epoch = DateTime(1899, 12, 30);
      final dt = epoch.add(Duration(days: numeric.floor()));
      return DateTime(dt.year, dt.month, dt.day);
    }

    final slashMatch =
        RegExp(r'^(\d{1,2})\s*/\s*(\d{1,2})\s*/\s*(\d{4})$').firstMatch(s);
    if (slashMatch != null) {
      final first = int.tryParse(slashMatch.group(1)!);
      final second = int.tryParse(slashMatch.group(2)!);
      final year = int.tryParse(slashMatch.group(3)!);

      if (first != null && second != null && year != null) {
        int? month;
        int? day;

        if (first >= 1 && first <= 12 && second >= 1 && second <= 12) {
          month = first;
          day = second;
        } else if (first >= 1 && first <= 12 && second > 12) {
          month = first;
          day = second;
        } else if (first > 12 && second >= 1 && second <= 12) {
          day = first;
          month = second;
        }

        if (month != null && day != null) {
          final maxDay = DateTime(year, month + 1, 0).day;
          if (day >= 1 && day <= maxDay) {
            return DateTime(year, month, day);
          }
        }
      }
    }

    final patterns = [
      'yyyy-MM-dd',
      'yyyy/MM/dd',
      'MM-dd-yyyy',
      'M-d-yyyy',
      'dd-MM-yyyy',
      'd-M-yyyy',
      'dd.MM.yyyy',
      'd.M.yyyy',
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
    final screenWidth = MediaQuery.of(context).size.width;
    final screenHeight = MediaQuery.of(context).size.height;

    if (_crossBranchBlocked) {
      return SizedBox(
        width: screenWidth,
        height: screenHeight,
        child: Scaffold(
          backgroundColor: _awashSurface,
          appBar: AppBar(
            backgroundColor: _awashNavy,
            foregroundColor: Colors.white,
            toolbarHeight: 46,
            title: const Text(
              'Access Restricted',
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
            ),
          ),
          body: Center(
            child: Container(
              margin: const EdgeInsets.all(14),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.red.shade300),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.lock_rounded, color: Colors.red.shade700, size: 36),
                  const SizedBox(height: 8),
                  Text(
                    'You are assigned to $_effectiveBranchName (${_resolvedRole.label}). Users of other branches cannot view or access this branch\'s information.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final now = DateTime.now();
    final rows = _visibleRecords;

    final normalCount =
        rows.where((r) => r.classificationStatus(now) == 'Normal').length;
    final arrearsCount = rows.where((r) => r.isInArrears(now)).length;
    final passCount =
        rows.where((r) => r.classificationStatus(now) == 'Pass').length;
    final smCount =
        rows.where((r) => r.classificationStatus(now) == 'SM').length;
    final nplCount =
        rows.where((r) => r.classificationStatus(now) == 'NPL').length;

    return SizedBox(
      width: screenWidth,
      height: screenHeight,
      child: Scaffold(
        backgroundColor: _awashSurface,
        appBar: AppBar(
          backgroundColor: _awashNavy,
          foregroundColor: Colors.white,
          toolbarHeight: 46,
          title: Row(
            children: [
              const Text(
                'Loan Followup',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5),
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  '$_effectiveBranchName · ${_resolvedRole.label}',
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFFFFB86C),
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          actions: [
            if (_resolvedRole.canManageBranchSheet) ...[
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
                  tooltip: 'Delete Saved Branch Sheet',
                  visualDensity: VisualDensity.compact,
                  onPressed: _deleteSavedDocument,
                  icon: const Icon(
                    Icons.delete_outline_rounded,
                    color: Colors.white,
                    size: 18,
                  ),
                ),
            ],
          ],
        ),
        body: SizedBox(
          width: screenWidth,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(6, 4, 6, 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildCompactTopRow(),
                if (_loadedFileName != null || _uploadError != null) ...[
                  const SizedBox(height: 4),
                  _buildStatusBanner(),
                ],
                const SizedBox(height: 4),
                if (_showDashboardView)
                  Expanded(
                    child: _buildDashboardContent(
                      now: now,
                      total: rows.length,
                      normal: normalCount,
                      arrears: arrearsCount,
                      pass: passCount,
                      sm: smCount,
                      npl: nplCount,
                    ),
                  )
                else ...[
                  _buildSummaryChips(
                    total: rows.length,
                    normal: normalCount,
                    arrears: arrearsCount,
                    pass: passCount,
                    sm: smCount,
                    npl: nplCount,
                  ),
                  const SizedBox(height: 4),
                  _buildSearchAndFilter(),
                  const SizedBox(height: 4),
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
      ),
    );
  }

  Widget _buildCompactTopRow() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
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
                  ? 'Exporting...'
                  : _showDashboardView
                      ? 'Save Dashboard PNG'
                      : 'Save Full Table PNG',
              onPressed: _isExportingPng
                  ? null
                  : () => _exportFullOffscreenPng(
                        isDashboard: _showDashboardView,
                        baseFileName: _showDashboardView
                            ? 'Awash_${_effectiveBranchName.replaceAll(' ', '_')}_Dashboard'
                            : 'Awash_${_effectiveBranchName.replaceAll(' ', '_')}_FullTable',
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
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
        decoration: BoxDecoration(
          color: selected ? activeColor : _awashSurface,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: selected ? activeColor : _awashNavy.withAlpha(30),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (selected) ...[
              const Icon(Icons.check, size: 11, color: Colors.white),
              const SizedBox(width: 2),
            ],
            Text(
              label,
              style: TextStyle(
                color: selected ? Colors.white : _awashNavy,
                fontWeight: FontWeight.w700,
                fontSize: 10.5,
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
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
        decoration: BoxDecoration(
          color: active ? _awashNavy.withAlpha(22) : _awashSurface,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: active ? _awashNavy : _awashNavy.withAlpha(35),
          ),
        ),
        child: Text(
          label,
          style: const TextStyle(
            color: _awashNavy,
            fontWeight: FontWeight.w700,
            fontSize: 10.5,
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
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
        decoration: BoxDecoration(
          color: _awashOrange,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.download_rounded, size: 12, color: Colors.white),
            const SizedBox(width: 3),
            Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
                fontSize: 10.5,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDashboardContent({
    required DateTime now,
    required int total,
    required int normal,
    required int arrears,
    required int pass,
    required int sm,
    required int npl,
  }) {
    final branchRows = _visibleRecords;
    final totalPrincipal =
        branchRows.fold<double>(0, (sum, r) => sum + r.loanAmount);
    final totalOutstanding =
        branchRows.fold<double>(0, (sum, r) => sum + r.outstandingBalance);
    final totalExpectedAmortized = branchRows.fold<double>(
      0,
      (sum, r) => sum + r.expectedAmortizedBalanceAsOf(now),
    );
    final totalArrears =
        branchRows.fold<double>(0, (sum, r) => sum + r.arrearsAmount);
    final totalAccruedInterest = branchRows.fold<double>(
      0,
      (sum, r) => sum + r.calculatedInterestOnOutstanding(now),
    );

    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _awashNavy.withAlpha(45), width: 1.2),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [_awashNavyDark, _awashNavy],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(8),
              border: Border(bottom: BorderSide(color: _awashOrange, width: 2.5)),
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
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: _awashOrange,
                          fontSize: 9.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.9,
                        ),
                      ),
                      Text(
                        '$_effectiveBranchName · Today ${_dateFormat.format(now)}',
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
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
                      fontSize: 11.5,
                    ),
                  ),
                ),
              ],
            ),
          ),
          LayoutBuilder(
            builder: (context, constraints) {
              final cols = constraints.maxWidth >= 560 ? 3 : 2;
              const spacing = 5.0;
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
                    title: 'Actual Outstanding',
                    value: _moneyFormat.format(totalOutstanding),
                    accent: _awashOrange,
                  ),
                  _metricCard(
                    width: cardWidth,
                    title: 'Amortized Exp. Balance',
                    value: _moneyFormat.format(totalExpectedAmortized),
                    accent: _awashNavyDark,
                  ),
                  _metricCard(
                    width: cardWidth,
                    title: 'System Calc. Interest',
                    value: _moneyFormat.format(totalAccruedInterest),
                    accent: Colors.teal.shade700,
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
                    value: '$normal Normal · $arrears Arrears ($pass P · $sm SM · $npl NPL)',
                    accent: Colors.green.shade700,
                  ),
                ],
              );
            },
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            decoration: BoxDecoration(
              color: _awashSurface,
              borderRadius: BorderRadius.circular(8),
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
                    fontSize: 10.5,
                  ),
                ),
                const SizedBox(height: 4),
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
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: _awashSurface,
        borderRadius: BorderRadius.circular(7),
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
              fontSize: 9.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 1),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: accent,
              fontSize: 11.5,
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
      padding: const EdgeInsets.only(bottom: 3),
      child: Row(
        children: [
          SizedBox(
            width: 78,
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 10,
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
                minHeight: 6,
                backgroundColor: _awashNavy.withAlpha(18),
                valueColor: AlwaysStoppedAnimation<Color>(color),
              ),
            ),
          ),
          const SizedBox(width: 6),
          SizedBox(
            width: 68,
            child: Text(
              '$count ($pct%)',
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: 10,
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
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: color.withAlpha(20),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: color.withAlpha(90)),
        ),
        child: Text(
          '$label ($count)',
          style: TextStyle(
            color: color,
            fontSize: 10,
            fontWeight: FontWeight.w700,
          ),
        ),
      );
    }

    return Wrap(
      spacing: 4,
      runSpacing: 3,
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
              prefixIcon: const Icon(Icons.search_rounded, size: 17),
              isDense: true,
              filled: true,
              fillColor: Colors.white,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 8,
                vertical: 6,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: BorderSide(color: _awashNavy.withAlpha(50)),
              ),
            ),
            style: const TextStyle(fontSize: 11.5),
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
                        fontSize: 11.5,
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
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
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
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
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
              '$_effectiveBranchName · $_loadedFileName (${_visibleRecords.length} loans · # = Rem. Repayments)',
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: _awashNavyDark,
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          if (_resolvedRole.canManageBranchSheet)
            InkWell(
              onTap: _deleteSavedDocument,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                child: Text(
                  'Delete',
                  style: TextStyle(
                    color: Colors.red.shade700,
                    fontWeight: FontWeight.w700,
                    fontSize: 10.5,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildEmptyCard() {
    final canUpload = _resolvedRole.canManageBranchSheet;
    return Center(
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _awashNavy.withAlpha(35)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.account_balance_wallet_outlined,
              size: 40,
              color: _awashNavy,
            ),
            const SizedBox(height: 8),
            Text(
              canUpload
                  ? 'No loan records loaded for $_effectiveBranchName. Tap "Upload" to import your branch Excel or CSV file.'
                  : 'No loan records have been uploaded yet for $_effectiveBranchName.',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500),
            ),
            if (canUpload) ...[
              const SizedBox(height: 10),
              ElevatedButton.icon(
                onPressed: _isLoadingFile ? null : _handleUploadSheet,
                icon: const Icon(Icons.upload_file_rounded, size: 16),
                label: Text(
                  _isLoadingFile ? 'Uploading...' : 'Upload Excel / CSV',
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _awashOrange,
                  foregroundColor: Colors.white,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildFullTableCaptureBody({
    required List<LoanFollowupRecord> rows,
    required DateTime now,
  }) {
    final canAmend = _resolvedRole.canAmendStatus && !_crossBranchBlocked;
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
      color: Colors.white,
      padding: const EdgeInsets.all(8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DataTable(
            headingRowHeight: 38,
            dataRowMinHeight: 38,
            dataRowMaxHeight: 46,
            headingRowColor: WidgetStateProperty.all(_awashNavy.withAlpha(18)),
            columnSpacing: 14,
            columns: columns,
            rows: rows.map((rec) {
              final status = rec.classificationStatus(now);
              final arrears = rec.isInArrears(now);
              final color = _badgeColor(status);
              final pa = rec.paTicked(now);
              final np = rec.npTicked(now);
              final remCount = rec.remainingRepaymentsCount;
              final totalCount = rec.totalRepaymentsCount;
              final isOverdue =
                  remCount > 0 && rec.daysDeltaFromDueDate(now) > 0;
              final displayContact = rec.formattedContact;
              final calcInterest = rec.calculatedInterestOnOutstanding(now);

              return DataRow(
                cells: [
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
                      formatInterestForDisplay(rec.interestText),
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                  DataCell(Text(_moneyFormat.format(rec.outstandingBalance))),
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
                        InkWell(
                          onTap: canAmend
                              ? () => _openAmendStatusDialog(rec, now)
                              : null,
                          borderRadius: BorderRadius.circular(6),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: color.withAlpha(22),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: color.withAlpha(110)),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  arrears ? '$status · Arrears' : status,
                                  style: TextStyle(
                                    color: color,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 11.5,
                                  ),
                                ),
                                if (canAmend) ...[
                                  const SizedBox(width: 3),
                                  Icon(
                                    Icons.edit_rounded,
                                    size: 11,
                                    color: color,
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        _tickBox(
                          label: 'Pa',
                          tooltip: canAmend
                              ? 'Customer paid: decrease remaining repayments ($remCount of $totalCount left)'
                              : 'Read-only view',
                          isTicked: pa,
                          color: Colors.green.shade700,
                          onTap: canAmend
                              ? () async {
                                  setState(
                                    () => rec.onTickPa(
                                      now,
                                      actorRoleLabel: _resolvedRole.label,
                                    ),
                                  );
                                  await _persistCurrentDocument(
                                    changedRecord: rec,
                                  );
                                }
                              : null,
                        ),
                        const SizedBox(width: 4),
                        _tickBox(
                          label: 'Np',
                          tooltip: canAmend
                              ? 'Not paid / step back unpaid ($remCount of $totalCount left)'
                              : 'Read-only view',
                          isTicked: np,
                          color: Colors.red.shade700,
                          onTap: canAmend
                              ? () async {
                                  setState(
                                    () => rec.onTickNp(
                                      now,
                                      actorRoleLabel: _resolvedRole.label,
                                    ),
                                  );
                                  await _persistCurrentDocument(
                                    changedRecord: rec,
                                  );
                                }
                              : null,
                        ),
                        const SizedBox(width: 5),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: _awashNavy.withAlpha(14),
                            borderRadius: BorderRadius.circular(5),
                            border: Border.all(
                              color: _awashNavy.withAlpha(65),
                            ),
                          ),
                          child: Text(
                            '$remCount',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: _awashNavyDark,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  DataCell(
                    displayContact.isEmpty
                        ? const Text('—', style: TextStyle(color: Colors.grey))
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
                ],
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildScrollableLoanDataTable(
    List<LoanFollowupRecord> rows,
    DateTime now,
  ) {
    return Container(
      width: double.infinity,
      clipBehavior: Clip.hardEdge,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _awashNavy.withAlpha(45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            color: _awashNavy,
            child: Row(
              children: [
                const Text(
                  'AWASH BANK · ',
                  style: TextStyle(
                    color: _awashOrange,
                    fontWeight: FontWeight.w800,
                    fontSize: 11,
                  ),
                ),
                Expanded(
                  child: Text(
                    '$_effectiveBranchName — Loan Followup (${rows.length} · ${_dateFormat.format(now)})',
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: 11,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: SingleChildScrollView(
                child: _buildFullTableCaptureBody(rows: rows, now: now),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _tickBox({
    required String label,
    required String tooltip,
    required bool isTicked,
    required Color color,
    required VoidCallback? onTap,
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
  final int branchCol;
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
    required this.branchCol,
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
