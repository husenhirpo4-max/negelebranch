import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../theme/app_theme.dart';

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

  static RepaymentFrequency parse(String? raw) {
    final v = (raw ?? '')
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]'), '');
    if (v.contains('quarter') || v == 'q' || v == '3m' || v == 'quarterly') {
      return RepaymentFrequency.quarterly;
    }
    if (v.contains('semi') ||
        v.contains('half') ||
        v == '6m' ||
        v == 'semiannually' ||
        v == 'semiannual') {
      return RepaymentFrequency.semiannually;
    }
    if (v.contains('annual') ||
        v.contains('year') ||
        v == 'y' ||
        v == 'a' ||
        v == '12m' ||
        v == 'annually') {
      return RepaymentFrequency.annually;
    }
    return RepaymentFrequency.monthly;
  }
}

class LoanFollowupRecord {
  final int serialNo;
  final String borrowerName;
  final double loanAmount;
  final DateTime startingDate;

  /// Tenure in years (as specified by borrower loan term).
  final int tenureYears;
  final RepaymentFrequency repaymentMode;
  final double repaymentAmount;

  /// Total number of scheduled terms already paid/settled using FIFO.
  int paidTermsCount;

  /// Explicit user toggle when forcing active term to Not Paid (`Np`).
  bool forceUnpaidActiveTerm;

  LoanFollowupRecord({
    required this.serialNo,
    required this.borrowerName,
    required this.loanAmount,
    required this.startingDate,
    required this.tenureYears,
    required this.repaymentMode,
    required this.repaymentAmount,
    this.paidTermsCount = 0,
    this.forceUnpaidActiveTerm = false,
  });

  static DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  static DateTime _addMonths(DateTime base, int months) {
    final totalMonths = (base.year * 12 + (base.month - 1)) + months;
    final year = totalMonths ~/ 12;
    final month = (totalMonths % 12) + 1;
    final maxDay = DateTime(year, month + 1, 0).day;
    final day = base.day > maxDay ? maxDay : base.day;
    return DateTime(year, month, day);
  }

  int get totalPeriodsInTenure {
    final years = tenureYears <= 0 ? 1 : tenureYears;
    final totalMonths = years * 12;
    final count = totalMonths ~/ repaymentMode.monthsPerPeriod;
    return count < 1 ? 1 : count;
  }

  /// Scheduled due date for [termNumber] (1-based) from [startingDate].
  DateTime dueDateForTerm(int termNumber) {
    final t = termNumber.clamp(1, totalPeriodsInTenure);
    return _addMonths(_dateOnly(startingDate), t * repaymentMode.monthsPerPeriod);
  }

  /// All scheduled due dates that have already fallen due on or before
  /// [referenceDate] (up to [totalPeriodsInTenure]).
  List<DateTime> _allDueDatesUpTo(DateTime referenceDate) {
    final today = _dateOnly(referenceDate);
    final dueDates = <DateTime>[];
    for (int t = 1; t <= totalPeriodsInTenure; t++) {
      final d = dueDateForTerm(t);
      if (!d.isAfter(today)) {
        dueDates.add(d);
      } else {
        break;
      }
    }
    return dueDates;
  }

  /// FIFO queue of unpaid due dates (oldest due term first).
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

  /// Active due date shown in the `Due Dates` column:
  /// - If there are unpaid due terms in FIFO order, returns the oldest unpaid
  ///   due term so its days past due count up accurately.
  /// - Otherwise, returns the next upcoming scheduled term so countdown days
  ///   are shown.
  DateTime activeDueDate(DateTime referenceDate) {
    final unpaid = unpaidDueDates(referenceDate);
    if (unpaid.isNotEmpty) {
      return unpaid.first;
    }
    final nextTerm = (paidTermsCount + 1).clamp(1, totalPeriodsInTenure);
    return dueDateForTerm(nextTerm);
  }

  /// Negative = days left until due date (countdown).
  /// Zero or Positive = days after due date (count up).
  int daysAfterDueDate(DateTime referenceDate) {
    final today = _dateOnly(referenceDate);
    final due = _dateOnly(activeDueDate(today));
    return today.difference(due).inDays;
  }

  /// Status classification:
  /// - 'Normal' when no unpaid due terms exist (counting down to next due date)
  /// - 'Pass' when overdue 0 to 30 days
  /// - 'SM' (Special Mention) when overdue 31 to 90 days
  /// - 'NPL' (Non-Performing Loan) when overdue > 90 days
  String classificationStatus(DateTime referenceDate) {
    final unpaid = unpaidDueDates(referenceDate);
    if (unpaid.isEmpty) {
      return 'Normal';
    }
    final days = daysAfterDueDate(referenceDate);
    if (days < 0) {
      return 'Normal';
    }
    if (days <= 30) {
      return 'Pass';
    }
    if (days <= 90) {
      return 'SM';
    }
    return 'NPL';
  }

  /// Any loan with one or more unpaid due terms on/before today is in Arrears.
  bool isInArrears(DateTime referenceDate) {
    final unpaid = unpaidDueDates(referenceDate);
    if (unpaid.isEmpty) return false;
    return daysAfterDueDate(referenceDate) >= 0;
  }

  bool paTicked(DateTime referenceDate) => !isInArrears(referenceDate);

  bool npTicked(DateTime referenceDate) => isInArrears(referenceDate);

  /// User ticks `Pa`:
  /// Settles ONE term using FIFO (the oldest unpaid due term) and clears `Np`.
  /// If another unpaid due term remains (e.g., 2nd monthly term 1 day due),
  /// that next term automatically continues counting its days in arrears.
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

  /// User ticks `Np`:
  /// Clears `Pa` and rolls back one settled term if available so the term
  /// remains unpaid and continues counting days past due.
  void onTickNp() {
    if (paidTermsCount > 0) {
      paidTermsCount--;
      forceUnpaidActiveTerm = false;
    } else {
      forceUnpaidActiveTerm = true;
    }
  }

  String duesDateColumnText(DateTime referenceDate) {
    final due = activeDueDate(referenceDate);
    final formattedDue = DateFormat('dd/MM/yyyy').format(due);
    final days = daysAfterDueDate(referenceDate);
    final unpaidCount = unpaidDueDates(referenceDate).length;
    final termSuffix = unpaidCount > 1 ? ' · $unpaidCount terms due' : '';

    if (days < 0) {
      final left = days.abs();
      return '$formattedDue ($left ${left == 1 ? 'day' : 'days'} left)';
    }
    if (days == 0) {
      return '$formattedDue (Due today / 0 days$termSuffix)';
    }
    return '$formattedDue ($days ${days == 1 ? 'day' : 'days'} after due$termSuffix)';
  }
}

class LoanFollowupScreen extends StatefulWidget {
  const LoanFollowupScreen({super.key});

  @override
  State<LoanFollowupScreen> createState() => _LoanFollowupScreenState();
}

class _LoanFollowupScreenState extends State<LoanFollowupScreen> {
  static const int _maxUploadBytes = 50 * 1024 * 1024; // 50 MB

  final List<LoanFollowupRecord> _records = [];
  String _selectedFilter = 'All';
  String _searchText = '';
  bool _isLoadingFile = false;
  String? _loadedFileName;
  String? _uploadError;

  final NumberFormat _moneyFormat = NumberFormat('#,##0.##');
  final DateFormat _dateFormat = DateFormat('dd/MM/yyyy');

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
        final matchesMode = rec.repaymentMode.label.toLowerCase().contains(q);
        final matchesStatus = status.toLowerCase().contains(q);
        if (!matchesName && !matchesSno && !matchesMode && !matchesStatus) {
          return false;
        }
      }
      return true;
    }).toList();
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
          'No borrower loan rows could be parsed. Ensure your sheet includes Borrower Name, Loan Amount, Starting Date, Tenure, Repayment Mode, and Repayment Amount.',
        );
      }

      setState(() {
        _records
          ..clear()
          ..addAll(mappedLoans);
        _loadedFileName = file.name;
        _isLoadingFile = false;
      });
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

        if (worksheetFiles.isNotEmpty) {
          final sheetXmlText = utf8.decode(
            worksheetFiles.first.content as List<int>,
            allowMalformed: true,
          );
          final parsed = _extractWorksheetRows(sheetXmlText, sharedStrings);
          if (parsed.isNotEmpty) return parsed;
        }
      }
    } catch (_) {}

    final decoded = utf8.decode(bytes, allowMalformed: true);
    final xmlRows = _extractWorksheetRows(decoded, const []);
    if (xmlRows.isNotEmpty) return xmlRows;

    final htmlRows = _extractHtmlTableRows(decoded);
    if (htmlRows.isNotEmpty) return htmlRows;

    final delimited = _parseDelimitedText(decoded);
    if (delimited.isNotEmpty) return delimited;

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

  List<LoanFollowupRecord> _buildRecordsFromRows(List<List<String>> rows) {
    if (rows.length < 2) return [];

    final headers = rows.first.map(_normalizeKey).toList();
    int colIndex(List<String> candidates, int defaultIdx) {
      for (int i = 0; i < headers.length; i++) {
        if (candidates.contains(headers[i])) return i;
      }
      return defaultIdx < headers.length ? defaultIdx : -1;
    }

    final snoCol = colIndex(['sno', 's_no', 'sl_no', 'no', 'serial_no'], 0);
    final nameCol = colIndex([
      'borrower_name',
      'borrower',
      'customer_name',
      'customer',
      'name',
    ], 1);
    final loanAmtCol = colIndex([
      'loan_amount',
      'principal',
      'principal_amount',
      'loan',
      'amount',
    ], 2);
    final startDateCol = colIndex([
      'starting_date',
      'start_date',
      'disbursement_date',
      'disbursed_date',
      'date',
    ], 3);
    final tenureCol = colIndex([
      'tenure',
      'tenure_years',
      'years',
      'term',
      'loan_term',
    ], 4);
    final modeCol = colIndex([
      'repayment_mode',
      'mode',
      'repayment_frequency',
      'frequency',
      'schedule',
    ], 5);
    final repAmtCol = colIndex([
      'repayment_amount',
      'installment_amount',
      'installment',
      'emi',
      'due_amount',
    ], 6);

    final today = DateTime.now();
    final list = <LoanFollowupRecord>[];

    for (int r = 1; r < rows.length; r++) {
      final row = rows[r];
      String getCell(int idx) => (idx >= 0 && idx < row.length) ? row[idx] : '';

      final borrower = getCell(nameCol).trim();
      if (borrower.isEmpty) continue;

      final sno =
          int.tryParse(getCell(snoCol).replaceAll(RegExp(r'[^0-9]'), '')) ??
          list.length + 1;

      final loanAmount = _parseNumber(getCell(loanAmtCol));
      final startDate = _parseFlexibleDate(getCell(startDateCol)) ?? today;
      final tenureYears =
          int.tryParse(getCell(tenureCol).replaceAll(RegExp(r'[^0-9]'), '')) ??
          1;
      final mode = RepaymentFrequency.parse(getCell(modeCol));
      final repaymentAmount = _parseNumber(getCell(repAmtCol));

      list.add(
        LoanFollowupRecord(
          serialNo: sno,
          borrowerName: borrower,
          loanAmount: loanAmount,
          startingDate: startDate,
          tenureYears: tenureYears <= 0 ? 1 : tenureYears,
          repaymentMode: mode,
          repaymentAmount: repaymentAmount,
          paidTermsCount: 0,
        ),
      );
    }

    return list;
  }

  String _normalizeKey(String input) {
    return input
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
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
      'MMM dd, yyyy',
      'dd MMM yyyy',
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
        return AppTheme.primary;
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
    final passCount = _records
        .where((r) => r.classificationStatus(now) == 'Pass')
        .length;
    final smCount = _records
        .where((r) => r.classificationStatus(now) == 'SM')
        .length;
    final nplCount = _records
        .where((r) => r.classificationStatus(now) == 'NPL')
        .length;

    return Scaffold(
      backgroundColor: AppTheme.backgroundLight,
      appBar: AppBar(
        backgroundColor: AppTheme.primary,
        foregroundColor: Colors.white,
        title: const Text(
          'Loan Followup',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        actions: [
          TextButton.icon(
            onPressed: _isLoadingFile ? null : _handleUploadSheet,
            icon: const Icon(
              Icons.upload_file_rounded,
              color: Colors.white,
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
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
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
            if (_loadedFileName != null || _uploadError != null) ...[
              const SizedBox(height: 8),
              _buildStatusBanner(),
            ],
            const SizedBox(height: 10),
            Expanded(
              child: rows.isEmpty
                  ? _buildEmptyCard()
                  : _buildLoanDataTable(rows, now),
            ),
          ],
        ),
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
        buildChip('All', total, AppTheme.primary),
        buildChip('Normal', normal, Colors.green.shade700),
        buildChip('Arrears', arrears, Colors.red.shade700),
        buildChip('Pass 1-30d', pass, Colors.amber.shade900),
        buildChip('SM 31-90d', sm, Colors.deepOrange.shade700),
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
              hintText: 'Search borrower, S.No, mode, or status...',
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
                borderSide: BorderSide(color: AppTheme.primary.withAlpha(50)),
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
            border: Border.all(color: AppTheme.primary.withAlpha(50)),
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
        color: AppTheme.primary.withAlpha(14),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.primary.withAlpha(50)),
      ),
      child: Text(
        'Loaded sheet: $_loadedFileName (${_records.length} borrowers, max 50 MB)',
        style: TextStyle(
          color: AppTheme.primaryDark,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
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
          border: Border.all(color: AppTheme.primary.withAlpha(35)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.account_balance_wallet_outlined,
              size: 46,
              color: AppTheme.primary,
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
                backgroundColor: AppTheme.accent,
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

  Widget _buildLoanDataTable(List<LoanFollowupRecord> rows, DateTime now) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.primary.withAlpha(45)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: SingleChildScrollView(
          child: DataTable(
            headingRowColor: WidgetStateProperty.all(
              AppTheme.primary.withAlpha(18),
            ),
            columnSpacing: 16,
            columns: const [
              DataColumn(label: Text('S.No')),
              DataColumn(label: Text('Borrower Name')),
              DataColumn(label: Text('Loan Amount')),
              DataColumn(label: Text('Starting Date')),
              DataColumn(label: Text('Tenure')),
              DataColumn(label: Text('Repayment Mode')),
              DataColumn(label: Text('Repayment Amount')),
              DataColumn(label: Text('Status')),
              DataColumn(label: Text('Due Dates')),
            ],
            rows: rows.map((rec) {
              final status = rec.classificationStatus(now);
              final arrears = rec.isInArrears(now);
              final color = _badgeColor(status);
              final pa = rec.paTicked(now);
              final np = rec.npTicked(now);
              final daysAfter = rec.daysAfterDueDate(now);

              return DataRow(
                cells: [
                  DataCell(Text(rec.serialNo.toString())),
                  DataCell(
                    Text(
                      rec.borrowerName,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                  DataCell(Text(_moneyFormat.format(rec.loanAmount))),
                  DataCell(Text(_dateFormat.format(rec.startingDate))),
                  DataCell(
                    Text(
                      '${rec.tenureYears} ${rec.tenureYears == 1 ? 'Year' : 'Years'}',
                    ),
                  ),
                  DataCell(Text(rec.repaymentMode.label)),
                  DataCell(Text(_moneyFormat.format(rec.repaymentAmount))),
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
                            border: Border.all(color: color.withAlpha(110)),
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
                          onTap: () {
                            setState(() {
                              rec.onTickPa(now);
                            });
                          },
                        ),
                        const SizedBox(width: 4),
                        _tickBox(
                          label: 'Np',
                          isTicked: np,
                          color: Colors.red.shade700,
                          onTap: () {
                            setState(() {
                              rec.onTickNp();
                            });
                          },
                        ),
                      ],
                    ),
                  ),
                  DataCell(
                    Text(
                      rec.duesDateColumnText(now),
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: daysAfter > 0
                            ? Colors.red.shade700
                            : Colors.green.shade800,
                      ),
                    ),
                  ),
                ],
              );
            }).toList(),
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
