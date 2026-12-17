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

String? normalizeEthiopianMobile(String? raw) {
  if (raw == null) return null;
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return null;

  if (RegExp(r'[A-Za-z]').hasMatch(trimmed)) return null;

  String digits = trimmed.replaceAll(RegExp(r'[^0-9]'), '');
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

/// Calculates loan tenure in years directly from Starting Date to End Date.
/// Example: 27/01/2025 to 27/01/2028 -> 3 Years.
int calculateTenureYearsFromDates(DateTime start, DateTime end) {
  final s = DateTime(start.year, start.month, start.day);
  final e = DateTime(end.year, end.month, end.day);
  if (!e.isAfter(s)) return 1;

  int years = e.year - s.year;
  final anniversary = DateTime(s.year + years, s.month, s.day);
  if (anniversary.isAfter(e)) {
    years--;
  }

  final totalDays = e.difference(s).inDays;
  final exactYears = totalDays / 365.2425;
  final nearest = exactYears.round();
  if ((exactYears - nearest).abs() < 0.08 && nearest >= 1) {
    return nearest.clamp(1, 100);
  }
  final computed = years < 1 ? 1 : years;
  return computed.clamp(1, 100);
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
  final int serialNo;
  final String borrowerName;
  final double loanAmount;
  final DateTime startingDate;
  final DateTime endDate;
  final int tenureYears;
  final RepaymentFrequency repaymentMode;
  final double repaymentAmount;
  final String phoneNumber;

  int paidTermsCount;
  bool forceUnpaidActiveTerm;

  LoanFollowupRecord({
    required this.serialNo,
    required this.borrowerName,
    required this.loanAmount,
    required this.startingDate,
    DateTime? endDate,
    int? fallbackTenureYears,
    required this.repaymentMode,
    required this.repaymentAmount,
    this.phoneNumber = '',
    this.paidTermsCount = 0,
    this.forceUnpaidActiveTerm = false,
  })  : endDate = _dateOnly(
          endDate ??
              _addMonths(
                _dateOnly(startingDate),
                (fallbackTenureYears ?? 1).clamp(1, 100) * 12,
              ),
        ),
        tenureYears = calculateTenureYearsFromDates(
          startingDate,
          _dateOnly(
            endDate ??
                _addMonths(
                  _dateOnly(startingDate),
                  (fallbackTenureYears ?? 1).clamp(1, 100) * 12,
                ),
          ),
        );

  Map<String, dynamic> toJson() => {
        'serialNo': serialNo,
        'borrowerName': borrowerName,
        'loanAmount': loanAmount,
        'startingDate': startingDate.toIso8601String(),
        'endDate': endDate.toIso8601String(),
        'tenureYears': tenureYears,
        'repaymentMode': repaymentMode.name,
        'repaymentAmount': repaymentAmount,
        'phoneNumber': phoneNumber,
        'paidTermsCount': paidTermsCount,
        'forceUnpaidActiveTerm': forceUnpaidActiveTerm,
      };

  factory LoanFollowupRecord.fromJson(Map<String, dynamic> map) {
    final modeName = (map['repaymentMode'] ?? 'monthly').toString();
    final mode = RepaymentFrequency.values.firstWhere(
      (e) => e.name == modeName,
      orElse: () => RepaymentFrequency.monthly,
    );
    final rawPhone = (map['phoneNumber'] ?? '').toString();
    final formattedPhone = normalizeEthiopianMobile(rawPhone) ?? '';
    final start = _dateOnly(
      DateTime.tryParse((map['startingDate'] ?? '').toString()) ??
          DateTime.now(),
    );
    final parsedEnd = DateTime.tryParse((map['endDate'] ?? '').toString());
    final fallbackTenure = (map['tenureYears'] as num?)?.toInt() ?? 1;

    return LoanFollowupRecord(
      serialNo: (map['serialNo'] as num?)?.toInt() ?? 1,
      borrowerName: (map['borrowerName'] ?? '').toString(),
      loanAmount: (map['loanAmount'] as num?)?.toDouble() ?? 0.0,
      startingDate: start,
      endDate: parsedEnd,
      fallbackTenureYears: fallbackTenure,
      repaymentMode: mode,
      repaymentAmount: (map['repaymentAmount'] as num?)?.toDouble() ?? 0.0,
      phoneNumber: formattedPhone,
      paidTermsCount: (map['paidTermsCount'] as num?)?.toInt() ?? 0,
      forceUnpaidActiveTerm: map['forceUnpaidActiveTerm'] == true,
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

  /// Builds scheduled installment dates from Starting Date using Repayment Mode
  /// up to End Date (which also serves as the final Due Date).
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

    if (remaining.isEmpty && forceUnpaidActiveTerm) {
      final nextTerm = (paidTermsCount + 1).clamp(1, totalPeriodsInTenure);
      return [dueDateForTerm(nextTerm)];
    }
    return remaining;
  }

  /// Active date shown in Over/Left Date: earliest unpaid past-or-today
  /// installment date, or next scheduled installment date up to End Date.
  DateTime activeDueDate(DateTime referenceDate) {
    final unpaid = unpaidDueDates(referenceDate);
    if (unpaid.isNotEmpty) {
      return unpaid.first;
    }
    final nextTerm = (paidTermsCount + 1).clamp(1, totalPeriodsInTenure);
    return dueDateForTerm(nextTerm);
  }

  /// Positive = days overdue (after due date); Negative = days left (before due date).
  int daysDeltaFromDueDate(DateTime referenceDate) {
    final today = _dateOnly(referenceDate);
    final due = _dateOnly(activeDueDate(today));
    return today.difference(due).inDays;
  }

  /// Status is calculated directly from Over/Left Date:
  /// - Before/on due date (or all due installments paid): Normal
  /// - 1 to 30 days past Over/Left Date: Pass
  /// - 31 to 90 days past Over/Left Date: SM
  /// - More than 90 days past Over/Left Date: NPL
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

  bool paTicked(DateTime referenceDate) => !isInArrears(referenceDate);

  bool npTicked(DateTime referenceDate) => isInArrears(referenceDate);

  void onTickPa(DateTime referenceDate) {
    forceUnpaidActiveTerm = false;
    final dueUpToToday = _allDueDatesUpTo(referenceDate).length;
    final maxAllowed = dueUpToToday > paidTermsCount
        ? dueUpToToday
        : (paidTermsCount + 1).clamp(1, totalPeriodsInTenure);
    if (paidTermsCount < maxAllowed && paidTermsCount < totalPeriodsInTenure) {
      paidTermsCount++;
    }
  }

  void onTickNp() {
    if (paidTermsCount > 0) {
      paidTermsCount--;
      forceUnpaidActiveTerm = false;
    } else {
      forceUnpaidActiveTerm = true;
    }
  }

  String overLeftDateColumnText(DateTime referenceDate) {
    final due = activeDueDate(referenceDate);
    final formattedDue = DateFormat('dd/MM/yyyy').format(due);
    final delta = daysDeltaFromDueDate(referenceDate);
    final unpaidCount = unpaidDueDates(referenceDate).length;
    final termSuffix = unpaidCount > 1 ? ' · $unpaidCount terms due' : '';

    if (delta < 0) {
      final left = delta.abs();
      return '$formattedDue ($left ${left == 1 ? 'day' : 'days'} left)';
    }
    if (delta == 0) {
      return '$formattedDue (Due today / 0 days over$termSuffix)';
    }
    return '$formattedDue ($delta ${delta == 1 ? 'day' : 'days'} over$termSuffix)';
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
      'records': _records.map((r) => r.toJson()).toList(),
    });
    await _LoanPersistenceStore.write(payload);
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
        final matchesSno = rec.serialNo.toString().contains(q);
        final matchesPhone = rec.phoneNumber.toLowerCase().contains(q);
        final matchesMode = rec.repaymentMode.label.toLowerCase().contains(q);
        final matchesStatus = status.toLowerCase().contains(q);
        if (!matchesName &&
            !matchesSno &&
            !matchesPhone &&
            !matchesMode &&
            !matchesStatus) {
          return false;
        }
      }
      return true;
    }).toList();
  }

  Future<void> _initiateCall(LoanFollowupRecord rec) async {
    final phone = normalizeEthiopianMobile(rec.phoneNumber);
    if (phone == null) return;

    await Clipboard.setData(ClipboardData(text: phone));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: _awashNavy,
        behavior: SnackBarBehavior.floating,
        content: Text(
          'Calling $phone (${rec.borrowerName}) · Number copied to dialer',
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
          'No borrower loan rows could be extracted from "${file.name}". Please ensure your sheet has borrower rows with name, loan/principal amount, start/disbursement date, end/due date or tenure, repayment mode/frequency, and repayment/installment amount.',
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

  static const _snoSynonyms = {
    'sno', 's_no', 's no', 'sn', 'sr', 'sr_no', 'sl', 'sl_no', 'no', 'num',
    'number', 'seq', 'sequence', 'item', 'id',
  };

  static const _borrowerSynonyms = {
    'borrower', 'borrower_name', 'borrower name', 'client', 'client_name',
    'client name', 'customer', 'customer_name', 'customer name', 'member',
    'member_name', 'account_holder', 'account holder', 'holder', 'holder_name',
    'applicant', 'applicant_name', 'debtor', 'full_name', 'full name', 'name',
  };

  static const _loanAmountSynonyms = {
    'loan_amount', 'loan amount', 'loan', 'principal', 'principal_amount',
    'principal amount', 'disbursed_amount', 'disbursed amount',
    'disbursement_amount', 'facility_amount', 'facility amount',
    'sanctioned_amount', 'sanctioned amount', 'advance', 'advance_amount',
    'loan_size', 'amount', 'balance', 'outstanding',
  };

  static const _startDateSynonyms = {
    'starting_date', 'starting date', 'start_date', 'start date',
    'disbursement_date', 'disbursement date', 'disbursed_date',
    'disbursed date', 'value_date', 'value date', 'effective_date',
    'effective date', 'commencement_date', 'commencement date', 'loan_date',
    'loan date', 'grant_date', 'grant date', 'opening_date', 'opening date',
    'date',
  };

  /// Due Date and End Date represent the same date sourced from the uploaded sheet.
  static const _dueOrEndDateSynonyms = {
    'due_date', 'due date', 'end_date', 'end date', 'ending_date',
    'ending date', 'maturity_date', 'maturity date', 'expiry_date',
    'expiry date', 'expiration_date', 'expiration date', 'due_end_date',
    'finish_date', 'finish date', 'completion_date', 'completion date',
    'close_date', 'close date', 'over_left_date', 'over left date',
  };

  static const _tenureSynonyms = {
    'tenure', 'tenure_years', 'tenure years', 'term', 'loan_term',
    'loan term', 'duration', 'loan_duration', 'period', 'loan_period',
    'years', 'year', 'tenor',
  };

  static const _repaymentModeSynonyms = {
    'repayment_mode', 'repayment mode', 'payment_mode', 'payment mode',
    'repayment_frequency', 'repayment frequency', 'payment_frequency',
    'payment frequency', 'frequency', 'installment_mode', 'installment mode',
    'installment_frequency', 'installment frequency', 'schedule',
    'repayment_schedule', 'cycle', 'billing_cycle', 'mode',
  };

  static const _repaymentAmountSynonyms = {
    'repayment_amount', 'repayment amount', 'installment_amount',
    'installment amount', 'installment', 'instalment', 'instalment_amount',
    'emi', 'periodic_payment', 'periodic payment', 'payment_amount',
    'payment amount', 'due_amount', 'due amount', 'monthly_payment',
    'monthly payment', 'repayment',
  };

  static const _phoneSynonyms = {
    'phone', 'phone_number', 'phone number', 'mobile', 'mobile_number',
    'mobile number', 'contact', 'contact_number', 'contact number',
    'tel', 'telephone', 'cell', 'cell_phone', 'whatsapp',
  };

  int _conceptMatchScore(String headerCell, Set<String> synonyms) {
    final norm = _normalizeWords(headerCell);
    if (norm.isEmpty) return 0;

    if (identical(synonyms, _phoneSynonyms) &&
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
          _conceptMatchScore(cell, _borrowerSynonyms),
          _conceptMatchScore(cell, _loanAmountSynonyms),
          _conceptMatchScore(cell, _startDateSynonyms),
          _conceptMatchScore(cell, _dueOrEndDateSynonyms),
          _conceptMatchScore(cell, _tenureSynonyms),
          _conceptMatchScore(cell, _repaymentModeSynonyms),
          _conceptMatchScore(cell, _repaymentAmountSynonyms),
          _conceptMatchScore(cell, _phoneSynonyms),
          _conceptMatchScore(cell, _snoSynonyms),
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

    final snoCol = pickColumn(_snoSynonyms);
    final borrowerCol = pickColumn(
      _borrowerSynonyms,
      fallbackIdx: snoCol == 0 ? 1 : 0,
      contentHint: (v) =>
          RegExp(r'[A-Za-z]').hasMatch(v) &&
          _parseFlexibleDate(v) == null &&
          RepaymentFrequency.tryParse(v) == null,
    );
    final startDateCol = pickColumn(
      _startDateSynonyms,
      contentHint: (v) => _parseFlexibleDate(v) != null,
    );
    final endDateCol = pickColumn(
      _dueOrEndDateSynonyms,
      contentHint: (v) => _parseFlexibleDate(v) != null,
    );
    final tenureCol = pickColumn(
      _tenureSynonyms,
      contentHint: (v) {
        final lower = v.toLowerCase();
        if (lower.contains('year') || lower.contains('yr')) return true;
        final n = double.tryParse(v.replaceAll(RegExp(r'[^0-9.]'), ''));
        return n != null && n > 0 && n <= 50;
      },
    );
    final modeCol = pickColumn(
      _repaymentModeSynonyms,
      contentHint: (v) => RepaymentFrequency.tryParse(v) != null,
    );
    final loanAmtCol = pickColumn(
      _loanAmountSynonyms,
      contentHint: (v) => _parseNumber(v) > 0,
    );
    final repAmtCol = pickColumn(
      _repaymentAmountSynonyms,
      contentHint: (v) => _parseNumber(v) > 0,
    );

    final phoneCol = pickColumn(
      _phoneSynonyms,
      minHeaderScore: 75,
    );

    return _HeaderMapping(
      headerRowIndex: bestRowIdx,
      snoCol: snoCol,
      borrowerCol: borrowerCol,
      loanAmtCol: loanAmtCol,
      startDateCol: startDateCol,
      endDateCol: endDateCol,
      tenureCol: tenureCol,
      modeCol: modeCol,
      repAmtCol: repAmtCol,
      phoneCol: phoneCol,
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
    final int snoCol;
    final int borrowerCol;
    final int loanAmtCol;
    final int startDateCol;
    final int endDateCol;
    final int tenureCol;
    final int modeCol;
    final int repAmtCol;
    final int phoneCol;

    if (mapping != null) {
      startRowIdx = mapping.headerRowIndex + 1;
      snoCol = mapping.snoCol;
      borrowerCol = mapping.borrowerCol;
      loanAmtCol = mapping.loanAmtCol;
      startDateCol = mapping.startDateCol;
      endDateCol = mapping.endDateCol;
      tenureCol = mapping.tenureCol;
      modeCol = mapping.modeCol;
      repAmtCol = mapping.repAmtCol;
      phoneCol = mapping.phoneCol;
    } else {
      startRowIdx = 0;
      snoCol = -1;
      borrowerCol = 0;
      loanAmtCol = 1;
      startDateCol = 2;
      endDateCol = -1;
      tenureCol = 3;
      modeCol = 4;
      repAmtCol = 5;
      phoneCol = -1;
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
          if (normalizeEthiopianMobile(t) != null) continue;
          if (RegExp(r'[A-Za-z]').hasMatch(t)) {
            borrower = t;
            break;
          }
        }
      }

      if (borrower.isEmpty) continue;

      final sno =
          int.tryParse(getCell(snoCol).replaceAll(RegExp(r'[^0-9]'), '')) ??
          list.length + 1;

      final loanAmount = _parseNumber(getCell(loanAmtCol));
      final startDate = _parseFlexibleDate(getCell(startDateCol)) ?? today;
      final parsedEndDate = _parseFlexibleDate(getCell(endDateCol));
      final fallbackTenureYears = _parseTenureYears(getCell(tenureCol));
      final resolvedEndDate = parsedEndDate ??
          LoanFollowupRecord._addMonths(
            LoanFollowupRecord._dateOnly(startDate),
            fallbackTenureYears * 12,
          );
      final mode = RepaymentFrequency.parse(getCell(modeCol));
      final repaymentAmount = _parseNumber(getCell(repAmtCol));

      final phone = phoneCol >= 0
          ? (normalizeEthiopianMobile(getCell(phoneCol)) ?? '')
          : '';

      list.add(
        LoanFollowupRecord(
          serialNo: sno,
          borrowerName: borrower,
          loanAmount: loanAmount,
          startingDate: startDate,
          endDate: resolvedEndDate,
          fallbackTenureYears: fallbackTenureYears,
          repaymentMode: mode,
          repaymentAmount: repaymentAmount,
          phoneNumber: phone,
          paidTermsCount: 0,
        ),
      );
    }

    return list;
  }

  int _parseTenureYears(String raw) {
    final s = raw.trim().toLowerCase();
    if (s.isEmpty) return 1;
    final numVal = double.tryParse(s.replaceAll(RegExp(r'[^0-9.]'), ''));
    if (numVal == null || numVal <= 0) return 1;

    if (s.contains('month') || s.endsWith('m') || s.contains('mos')) {
      final yrs = (numVal / 12).ceil();
      return yrs < 1 ? 1 : yrs;
    }
    if (s.contains('day') || s.endsWith('d')) {
      final yrs = (numVal / 365).ceil();
      return yrs < 1 ? 1 : yrs;
    }
    return numVal.round().clamp(1, 100);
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

  DateTime? _parseFlexibleDate(String raw) {
    final s = raw.trim();
    if (s.isEmpty) return null;

    final numeric = double.tryParse(s);
    if (numeric != null && numeric > 20000 && numeric < 80000) {
      final epoch = DateTime(1899, 12, 30);
      final dt = epoch.add(Duration(days: numeric.floor()));
      return DateTime(dt.year, dt.month, dt.day);
    }

    final iso = DateTime.tryParse(s);
    if (iso != null) return DateTime(iso.year, iso.month, iso.day);

    final patterns = [
      'dd/MM/yyyy',
      'MM/dd/yyyy',
      'yyyy-MM-dd',
      'yyyy/MM/dd',
      'dd-MM-yyyy',
      'MM-dd-yyyy',
      'dd.MM.yyyy',
      'MMM dd, yyyy',
      'dd MMM yyyy',
      'MMMM dd, yyyy',
    ];
    for (final p in patterns) {
      try {
        final d = DateFormat(p).parseStrict(s);
        return DateTime(d.year, d.month, d.day);
      } catch (_) {}
    }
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
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Loan Followup',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
            ),
            Text(
              widget.branchName,
              style: const TextStyle(
                color: Color(0xFFFFB86C),
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: _showDashboardView ? 'Table View' : 'Branch Dashboard',
            onPressed: () =>
                setState(() => _showDashboardView = !_showDashboardView),
            icon: Icon(
              _showDashboardView
                  ? Icons.table_chart_rounded
                  : Icons.dashboard_rounded,
              color: Colors.white,
            ),
          ),
          IconButton(
            tooltip: _showDashboardView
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
                          : 'Awash_${widget.branchName.replaceAll(' ', '_')}_LoanFollowup_Full',
                    ),
            icon: const Icon(
              Icons.photo_camera_back_rounded,
              color: Colors.white,
            ),
          ),
          TextButton.icon(
            onPressed: _isLoadingFile ? null : _handleUploadSheet,
            icon: const Icon(
              Icons.upload_file_rounded,
              color: Color(0xFFFFB86C),
              size: 18,
            ),
            label: const Text(
              'Upload Sheet',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          if (_records.isNotEmpty)
            IconButton(
              tooltip: 'Delete Saved Sheet',
              onPressed: _deleteSavedDocument,
              icon: const Icon(Icons.delete_outline_rounded, color: Colors.white),
            ),
        ],
      ),
      body: SizedBox.expand(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildModeAndPngBar(),
              const SizedBox(height: 8),
              if (_loadedFileName != null || _uploadError != null) ...[
                _buildStatusBanner(),
                const SizedBox(height: 8),
              ],
              if (_showDashboardView)
                Expanded(
                  child: SingleChildScrollView(
                    child: _buildAwashBranchDashboard(
                      now: now,
                      total: _records.length,
                      normal: normalCount,
                      arrears: arrearsCount,
                      pass: passCount,
                      sm: smCount,
                      npl: nplCount,
                    ),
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
                const SizedBox(height: 10),
                _buildSearchAndFilter(),
                const SizedBox(height: 10),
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

  Widget _buildModeAndPngBar() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _awashNavy.withAlpha(35)),
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        runSpacing: 8,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ChoiceChip(
                label: const Text('Loan Followup Table'),
                selected: !_showDashboardView,
                selectedColor: _awashNavy,
                labelStyle: TextStyle(
                  color: !_showDashboardView ? Colors.white : _awashNavy,
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                ),
                onSelected: (_) => setState(() => _showDashboardView = false),
              ),
              const SizedBox(width: 6),
              ChoiceChip(
                label: const Text('Branch Dashboard'),
                selected: _showDashboardView,
                selectedColor: _awashOrange,
                labelStyle: TextStyle(
                  color: _showDashboardView ? Colors.white : _awashNavy,
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                ),
                onSelected: (_) => setState(() => _showDashboardView = true),
              ),
            ],
          ),
          ElevatedButton.icon(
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
            icon: const Icon(Icons.download_for_offline_rounded, size: 18),
            label: Text(
              _isExportingPng
                  ? 'Rendering PNG...'
                  : _showDashboardView
                      ? 'Save Dashboard PNG'
                      : 'Save Full Table PNG',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: _awashOrange,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
          ),
        ],
      ),
    );
  }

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
    final totalInstallment =
        _records.fold<double>(0, (sum, r) => sum + r.repaymentAmount);
    final arrearsPrincipal = _records
        .where((r) => r.isInArrears(now))
        .fold<double>(0, (sum, r) => sum + r.loanAmount);

    return RepaintBoundary(
      key: _dashboardCaptureKey,
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: _awashNavy.withAlpha(45), width: 1.5),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [_awashNavyDark, _awashNavy],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(12),
                border: Border(
                  bottom: BorderSide(color: _awashOrange, width: 4),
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
                          'AWASH BANK',
                          style: TextStyle(
                            color: _awashOrange,
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.4,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          widget.branchName,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Loan Followup Portfolio · ${_dateFormat.format(now)}',
                          style: const TextStyle(
                            color: Color(0xFFD6E2F0),
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: _awashOrange.withAlpha(35),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: _awashOrange),
                    ),
                    child: Text(
                      '$total Loans',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 14,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                _metricCard(
                  title: 'Total Portfolio Amount',
                  value: _moneyFormat.format(totalPrincipal),
                  accent: _awashNavy,
                ),
                _metricCard(
                  title: 'Periodic Repayment Sum',
                  value: _moneyFormat.format(totalInstallment),
                  accent: _awashOrange,
                ),
                _metricCard(
                  title: 'Arrears Exposure',
                  value: _moneyFormat.format(arrearsPrincipal),
                  accent: Colors.red.shade700,
                ),
                _metricCard(
                  title: 'Normal / Arrears Count',
                  value: '$normal Normal · $arrears Arrears',
                  accent: Colors.green.shade700,
                ),
              ],
            ),
            const SizedBox(height: 18),
            const Text(
              'Portfolio Quality Breakdown (Normal · Pass 1–30d · SM 31–90d · NPL >90d)',
              style: TextStyle(
                color: _awashNavy,
                fontWeight: FontWeight.w800,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 10),
            _portfolioBar(
              label: 'Normal (Up to date / countdown)',
              count: normal,
              total: total,
              color: Colors.green.shade700,
            ),
            _portfolioBar(
              label: 'Pass (1–30 days overdue)',
              count: pass,
              total: total,
              color: Colors.amber.shade800,
            ),
            _portfolioBar(
              label: 'SM — Special Mention (31–90 days overdue)',
              count: sm,
              total: total,
              color: _awashOrange,
            ),
            _portfolioBar(
              label: 'NPL — Non-Performing Loan (>90 days overdue)',
              count: npl,
              total: total,
              color: Colors.red.shade700,
            ),
          ],
        ),
      ),
    );
  }

  Widget _metricCard({
    required String title,
    required String value,
    required Color accent,
  }) {
    return Container(
      width: 240,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _awashSurface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: accent.withAlpha(65)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              color: _awashNavy.withAlpha(190),
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            value,
            style: TextStyle(
              color: accent,
              fontSize: 16,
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
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: _awashNavyDark,
                ),
              ),
              Text(
                '$count ($pct%)',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: color,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: ratio,
              minHeight: 10,
              backgroundColor: _awashNavy.withAlpha(18),
              valueColor: AlwaysStoppedAnimation<Color>(color),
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
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: color.withAlpha(20),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: color.withAlpha(90)),
        ),
        child: Text(
          '$label ($count)',
          style: TextStyle(
            color: color,
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
      );
    }

    return Wrap(
      spacing: 6,
      runSpacing: 6,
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
              hintText: 'Search borrower, S.No, phone, mode, or status...',
              prefixIcon: const Icon(Icons.search_rounded, size: 20),
              isDense: true,
              filled: true,
              fillColor: Colors.white,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 10,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide(color: _awashNavy.withAlpha(50)),
              ),
            ),
            onChanged: (value) => setState(() => _searchText = value),
          ),
        ),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: _awashNavy.withAlpha(50)),
          ),
          child: DropdownButton<String>(
            value: _selectedFilter,
            underline: const SizedBox.shrink(),
            items: filterOptions
                .map(
                  (f) => DropdownMenuItem<String>(
                    value: f,
                    child: Text(
                      f,
                      style: const TextStyle(
                        fontSize: 13,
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
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: Colors.red.withAlpha(18),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: Colors.red.withAlpha(90)),
        ),
        child: Text(
          _uploadError!,
          style: TextStyle(
            color: Colors.red.shade800,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: _awashNavy.withAlpha(14),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _awashNavy.withAlpha(50)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(
              'Saved sheet: $_loadedFileName (${_records.length} borrowers · stays saved until replaced or deleted)',
              style: const TextStyle(
                color: _awashNavyDark,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          TextButton(
            onPressed: _deleteSavedDocument,
            child: Text(
              'Delete',
              style: TextStyle(
                color: Colors.red.shade700,
                fontWeight: FontWeight.w700,
                fontSize: 12,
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
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: _awashNavy.withAlpha(35)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.account_balance_wallet_outlined,
              size: 46,
              color: _awashNavy,
            ),
            const SizedBox(height: 12),
            const Text(
              'No loan records match the current view. Tap "Upload Sheet" to import your Excel or CSV file.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
            ),
            const SizedBox(height: 14),
            ElevatedButton.icon(
              onPressed: _isLoadingFile ? null : _handleUploadSheet,
              icon: const Icon(Icons.upload_file_rounded, size: 18),
              label: Text(
                _isLoadingFile
                    ? 'Uploading...'
                    : 'Upload Excel / CSV (Up to 50 MB)',
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: _awashOrange,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 12,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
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
    return Container(
      width: double.infinity,
      clipBehavior: Clip.hardEdge,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _awashNavy.withAlpha(45)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: SingleChildScrollView(
          child: RepaintBoundary(
            key: _fullTableCaptureKey,
            child: Container(
              color: Colors.white,
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: _awashNavy,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text(
                          'AWASH BANK · ',
                          style: TextStyle(
                            color: _awashOrange,
                            fontWeight: FontWeight.w800,
                            fontSize: 12,
                          ),
                        ),
                        Text(
                          '${widget.branchName} — Loan Followup (${rows.length} records · ${_dateFormat.format(now)})',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  DataTable(
                    headingRowColor: WidgetStateProperty.all(
                      _awashNavy.withAlpha(18),
                    ),
                    columnSpacing: 16,
                    columns: const [
                      DataColumn(label: Text('S.No')),
                      DataColumn(label: Text('Borrower Name')),
                      DataColumn(label: Text('Loan Amount')),
                      DataColumn(label: Text('Starting Date')),
                      DataColumn(label: Text('End Date')),
                      DataColumn(label: Text('Tenure')),
                      DataColumn(label: Text('Repayment Mode')),
                      DataColumn(label: Text('Repayment Amount')),
                      DataColumn(label: Text('Status')),
                      DataColumn(label: Text('Over/Left Date')),
                      DataColumn(label: Text('Phone Number')),
                    ],
                    rows: rows.map((rec) {
                      final status = rec.classificationStatus(now);
                      final arrears = rec.isInArrears(now);
                      final color = _badgeColor(status);
                      final pa = rec.paTicked(now);
                      final np = rec.npTicked(now);
                      final deltaDays = rec.daysDeltaFromDueDate(now);
                      final formattedPhone =
                          normalizeEthiopianMobile(rec.phoneNumber);

                      return DataRow(
                        cells: [
                          DataCell(Text(rec.serialNo.toString())),
                          DataCell(
                            Text(
                              rec.borrowerName,
                              style:
                                  const TextStyle(fontWeight: FontWeight.w600),
                            ),
                          ),
                          DataCell(Text(_moneyFormat.format(rec.loanAmount))),
                          DataCell(Text(_dateFormat.format(rec.startingDate))),
                          DataCell(Text(_dateFormat.format(rec.endDate))),
                          DataCell(
                            Text(
                              '${rec.tenureYears} ${rec.tenureYears == 1 ? 'Year' : 'Years'}',
                            ),
                          ),
                          DataCell(Text(rec.repaymentMode.label)),
                          DataCell(
                              Text(_moneyFormat.format(rec.repaymentAmount))),
                          DataCell(
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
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
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                _tickBox(
                                  label: 'Pa',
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
                                  isTicked: np,
                                  color: Colors.red.shade700,
                                  onTap: () async {
                                    setState(() => rec.onTickNp());
                                    await _persistCurrentDocument();
                                  },
                                ),
                              ],
                            ),
                          ),
                          DataCell(
                            Text(
                              rec.overLeftDateColumnText(now),
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                color: deltaDays > 0
                                    ? Colors.red.shade700
                                    : Colors.green.shade800,
                              ),
                            ),
                          ),
                          DataCell(
                            formattedPhone == null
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
                                            size: 15,
                                            color: Colors.green,
                                          ),
                                          const SizedBox(width: 5),
                                          Text(
                                            formattedPhone,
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
            ),
          ),
        ),
      ),
    );
  }

  Widget _tickBox({
    required String label,
    required bool isTicked,
    required Color color,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(5),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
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
              size: 15,
              color: isTicked ? color : Colors.grey.shade600,
            ),
            const SizedBox(width: 2),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: isTicked ? color : Colors.grey.shade700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HeaderMapping {
  final int headerRowIndex;
  final int snoCol;
  final int borrowerCol;
  final int loanAmtCol;
  final int startDateCol;
  final int endDateCol;
  final int tenureCol;
  final int modeCol;
  final int repAmtCol;
  final int phoneCol;

  const _HeaderMapping({
    required this.headerRowIndex,
    required this.snoCol,
    required this.borrowerCol,
    required this.loanAmtCol,
    required this.startDateCol,
    required this.endDateCol,
    required this.tenureCol,
    required this.modeCol,
    required this.repAmtCol,
    required this.phoneCol,
  });
}
