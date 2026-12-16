import 'dart:convert';
import 'dart:typed_data';
import 'dart:xml' as xml;

import 'package:archive/archive.dart';
import 'package:excel2003/excel2003.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../theme/app_theme.dart';

enum RepaymentFrequency {
  daily,
  weekly,
  biweekly,
  monthly,
  quarterly,
  semiAnnual,
  annual;

  String get label {
    switch (this) {
      case RepaymentFrequency.daily:
        return 'Daily';
      case RepaymentFrequency.weekly:
        return 'Weekly';
      case RepaymentFrequency.biweekly:
        return 'Biweekly';
      case RepaymentFrequency.monthly:
        return 'Monthly';
      case RepaymentFrequency.quarterly:
        return 'Quarterly';
      case RepaymentFrequency.semiAnnual:
        return 'Semi-Annual';
      case RepaymentFrequency.annual:
        return 'Annual';
    }
  }

  static RepaymentFrequency parse(String? raw) {
    final v = (raw ?? '').trim().toLowerCase();
    if (v.contains('daily') || v == 'd' || v == '1d') {
      return RepaymentFrequency.daily;
    }
    if (v.contains('biweek') ||
        v.contains('fortnight') ||
        v == '2w' ||
        v == '14d') {
      return RepaymentFrequency.biweekly;
    }
    if (v.contains('week') || v == 'w' || v == '7d') {
      return RepaymentFrequency.weekly;
    }
    if (v.contains('quarter') || v == 'q' || v == '3m' || v == '90d') {
      return RepaymentFrequency.quarterly;
    }
    if (v.contains('semi') ||
        v.contains('half') ||
        v == '6m' ||
        v == '180d') {
      return RepaymentFrequency.semiAnnual;
    }
    if (v.contains('year') ||
        v.contains('annual') ||
        v == 'y' ||
        v == 'a' ||
        v == '12m') {
      return RepaymentFrequency.annual;
    }
    return RepaymentFrequency.monthly;
  }
}

class LoanFollowupRecord {
  final int serialNo;
  final String borrowerName;
  final double loanAmount;
  final DateTime startingDate;
  final int tenureValue;
  final String tenureUnitLabel;
  final RepaymentFrequency repaymentMode;
  final double repaymentAmount;

  /// Number of installments treated as paid/settled for this loan.
  /// On first upload, defaults to 0 so no double-repayment or phantom
  /// settlement is assumed unless explicitly marked paid.
  int settledInstallments;

  /// Tracks whether the active installment is explicitly marked Paid (Pa)
  /// or Not Paid (Np).
  bool isPaidActivePeriod;

  LoanFollowupRecord({
    required this.serialNo,
    required this.borrowerName,
    required this.loanAmount,
    required this.startingDate,
    required this.tenureValue,
    required this.tenureUnitLabel,
    required this.repaymentMode,
    required this.repaymentAmount,
    this.settledInstallments = 0,
    bool? isPaidActivePeriod,
  }) : isPaidActivePeriod = isPaidActivePeriod ?? false;

  static DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  static DateTime _addMonths(DateTime base, int months) {
    final totalMonths = (base.year * 12 + (base.month - 1)) + months;
    final year = totalMonths ~/ 12;
    final month = (totalMonths % 12) + 1;
    final maxDay = DateTime(year, month + 1, 0).day;
    final day = base.day > maxDay ? maxDay : base.day;
    return DateTime(year, month, day);
  }

  /// Adds [installmentNumber] (1-based) to [startingDate] according to
  /// [repaymentMode] without double-counting.
  DateTime dueDateForInstallment(int installmentNumber) {
    final n = installmentNumber < 1 ? 1 : installmentNumber;
    final start = _dateOnly(startingDate);
    switch (repaymentMode) {
      case RepaymentFrequency.daily:
        return start.add(Duration(days: n));
      case RepaymentFrequency.weekly:
        return start.add(Duration(days: n * 7));
      case RepaymentFrequency.biweekly:
        return start.add(Duration(days: n * 14));
      case RepaymentFrequency.monthly:
        return _addMonths(start, n);
      case RepaymentFrequency.quarterly:
        return _addMonths(start, n * 3);
      case RepaymentFrequency.semiAnnual:
        return _addMonths(start, n * 6);
      case RepaymentFrequency.annual:
        return _addMonths(start, n * 12);
    }
  }

  int get maxInstallments {
    final safeTenure = tenureValue <= 0 ? 12 : tenureValue;
    final unitLower = tenureUnitLabel.toLowerCase();
    final totalMonths = unitLower.startsWith('y') ? safeTenure * 12 : safeTenure;

    switch (repaymentMode) {
      case RepaymentFrequency.daily:
        return (totalMonths * 30).clamp(1, 36500);
      case RepaymentFrequency.weekly:
        return ((totalMonths * 30) / 7).ceil().clamp(1, 5200);
      case RepaymentFrequency.biweekly:
        return ((totalMonths * 30) / 14).ceil().clamp(1, 2600);
      case RepaymentFrequency.monthly:
        return totalMonths.clamp(1, 1200);
      case RepaymentFrequency.quarterly:
        return (totalMonths / 3).ceil().clamp(1, 400);
      case RepaymentFrequency.semiAnnual:
        return (totalMonths / 6).ceil().clamp(1, 200);
      case RepaymentFrequency.annual:
        return (totalMonths / 12).ceil().clamp(1, 100);
    }
  }

  /// Active installment number (1-based) evaluated against [referenceDate].
  /// Advances cleanly across settled installments while respecting tenure.
  int activeInstallmentNumber(DateTime referenceDate) {
    final today = _dateOnly(referenceDate);
    final start = _dateOnly(startingDate);
    final maxInst = maxInstallments;

    if (!today.isAfter(start)) {
      return (settledInstallments + 1).clamp(1, maxInst);
    }

    return (settledInstallments + 1).clamp(1, maxInst);
  }

  DateTime activeRepaymentDueDate(DateTime referenceDate) {
    return dueDateForInstallment(activeInstallmentNumber(referenceDate));
  }

  /// Positive = days AFTER repayment due date (count up).
  /// Negative = days BEFORE repayment due date (count down).
  int daysAfterDueDate(DateTime referenceDate) {
    final today = _dateOnly(referenceDate);
    final due = _dateOnly(activeRepaymentDueDate(today));
    return today.difference(due).inDays;
  }

  /// Status classification:
  /// - `'Normal'` when repayment date is not yet due (`daysAfterDueDate < 0`)
  ///   or when the current period is marked paid (`isPaidActivePeriod`).
  /// - `'Pass'` when due/passed from 0 to 30 days (`0 <= days <= 30`) and unpaid.
  /// - `'SM'` (Special Mention) when passed 31 to 90 days (`31 <= days <= 90`) and unpaid.
  /// - `'NPL'` (Non-Performing Loan) when passed above 90 days (`days > 90`) and unpaid.
  String classificationStatus(DateTime referenceDate) {
    final days = daysAfterDueDate(referenceDate);
    if (days < 0) {
      return 'Normal';
    }
    if (isPaidActivePeriod) {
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

  /// Any loan whose repayment date is due/passed and not paid is in Arrears.
  bool isInArrears(DateTime referenceDate) {
    final days = daysAfterDueDate(referenceDate);
    return days >= 0 && !isPaidActivePeriod;
  }

  /// `Pa` (Paid) tick box:
  /// Checked when counting down before due date (`days < 0`) or when marked paid.
  bool paTicked(DateTime referenceDate) {
    if (daysAfterDueDate(referenceDate) < 0) {
      return true;
    }
    return isPaidActivePeriod;
  }

  /// `Np` (Not Paid) tick box:
  /// Always opposite of `Pa` so ticking `Pa` clears `Np` and vice versa.
  bool npTicked(DateTime referenceDate) => !paTicked(referenceDate);

  /// User ticks `Pa`: clears `Np`, marks current period paid, advances
  /// settled installments within tenure, and recalculates due date/status.
  void onTickPa() {
    final maxInst = maxInstallments;
    if (settledInstallments < maxInst) {
      settledInstallments++;
    }
    isPaidActivePeriod = true;
  }

  /// User ticks `Np`: clears `Pa`, marks current period unpaid, and restores
  /// overdue/arrears tracking on the current repayment date.
  void onTickNp() {
    isPaidActivePeriod = false;
    if (settledInstallments > 0) {
      settledInstallments--;
    }
  }

  String duesDateColumnText(DateTime referenceDate) {
    final dueDate = activeRepaymentDueDate(referenceDate);
    final formattedDate = DateFormat('yyyy-MM-dd').format(dueDate);
    final days = daysAfterDueDate(referenceDate);

    if (days < 0) {
      final remaining = days.abs();
      return '$formattedDate ($remaining ${remaining == 1 ? 'day' : 'days'} left)';
    }
    if (days == 0) {
      return '$formattedDate (Due today / 0 days)';
    }
    return '$formattedDate (+$days ${days == 1 ? 'day' : 'days'} after due)';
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
  final DateFormat _dateFormat = DateFormat('yyyy-MM-dd');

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

      if (ext == 'xls') {
        tableRows = _parseXlsOrFallback(bytes, ext);
      } else if (ext == 'xlsx') {
        tableRows = _parseXlsxOrFallback(bytes, ext);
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

  /// Parses legacy `.xls` (BIFF8 via `excel2003`) with fallback to `.xlsx` ZIP,
  /// XML, or delimited text (since some exported `.xls` files are actually XML/HTML/CSV).
  List<List<String>> _parseXlsOrFallback(Uint8List bytes, String ext) {
    try {
      final dynamic xlsDoc = Excel2003.fromBytes(bytes);
      final dynamic sheets = xlsDoc.sheets;
      if (sheets != null && sheets.isNotEmpty) {
        final dynamic firstSheet = sheets.values.first;
        final List<List<String>> out = [];
        final int maxRows = (firstSheet.maxRows as int?) ?? 0;
        final int maxCols = (firstSheet.maxCols as int?) ?? 0;
        for (int r = 0; r < maxRows; r++) {
          final List<String> rowCells = [];
          for (int c = 0; c < maxCols; c++) {
            final cell = firstSheet.cell(r, c);
            final val = cell?.value;
            rowCells.add(val == null ? '' : val.toString().trim());
          }
          if (rowCells.any((cell) => cell.isNotEmpty)) {
            out.add(rowCells);
          }
        }
        if (out.isNotEmpty) return out;
      }
    } catch (_) {
      // Fall through to xlsx/xml/text fallback
    }

    return _parseXlsxOrFallback(bytes, ext);
  }

  /// Parses `.xlsx` ZIP archives flexibly (any worksheet XML path + sharedStrings),
  /// with fallback to raw XML or CSV/TSV text.
  List<List<String>> _parseXlsxOrFallback(Uint8List bytes, String ext) {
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
          final ssDoc = xml.XmlDocument.parse(ssText);
          for (final si in ssDoc.findAllElements('si')) {
            final texts = si
                .findAllElements('t')
                .map((node) => node.innerText)
                .join();
            sharedStrings.add(texts);
          }
        }

        if (worksheetFiles.isNotEmpty) {
          final sheetXmlText = utf8.decode(
            worksheetFiles.first.content as List<int>,
            allowMalformed: true,
          );
          return _parseWorksheetXml(sheetXmlText, sharedStrings);
        }
      }
    } catch (_) {
      // Fall through to raw XML/CSV fallback
    }

    final decoded = utf8.decode(bytes, allowMalformed: true);
    if (decoded.trimLeft().startsWith('<')) {
      try {
        final parsedXml = _parseWorksheetXml(decoded, const []);
        if (parsedXml.isNotEmpty) return parsedXml;
      } catch (_) {}
    }

    final delimited = _parseDelimitedText(decoded);
    if (delimited.isNotEmpty) return delimited;

    throw Exception(
      'Could not read .$ext workbook. Please export/save the sheet as .xlsx or .csv and try again.',
    );
  }

  List<List<String>> _parseWorksheetXml(
    String xmlContent,
    List<String> sharedStrings,
  ) {
    final doc = xml.XmlDocument.parse(xmlContent);
    final rowsOut = <List<String>>[];

    for (final rowElem in doc.findAllElements('row')) {
      final rowValues = <String>[];
      int expectedColIndex = 0;

      for (final cellElem in rowElem.findAllElements('c')) {
        final ref = cellElem.getAttribute('r') ?? '';
        final colIdx = _excelColumnIndexFromRef(ref);
        if (colIdx != null && colIdx > expectedColIndex) {
          while (expectedColIndex < colIdx) {
            rowValues.add('');
            expectedColIndex++;
          }
        }

        final cellType = cellElem.getAttribute('t') ?? '';
        String valueText = '';

        if (cellType == 'inlineStr') {
          valueText = cellElem
              .findAllElements('t')
              .map((t) => t.innerText)
              .join();
        } else {
          final rawVal = cellElem.getElement('v')?.innerText ?? '';
          if (cellType == 's') {
            final idx = int.tryParse(rawVal.trim());
            if (idx != null && idx >= 0 && idx < sharedStrings.length) {
              valueText = sharedStrings[idx];
            } else {
              valueText = rawVal;
            }
          } else if (cellType == 'b') {
            valueText = rawVal.trim() == '1' ? 'TRUE' : 'FALSE';
          } else {
            valueText = rawVal;
          }
        }

        rowValues.add(valueText.trim());
        expectedColIndex++;
      }

      if (rowValues.any((c) => c.isNotEmpty)) {
        rowsOut.add(rowValues);
      }
    }

    return rowsOut;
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
          // skip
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
      'tenure_months',
      'term',
      'loan_term',
      'period',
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
    final paidCol = colIndex([
      'pa_np',
      'paid_status',
      'payment_status',
      'paid',
      'status',
    ], -1);

    final today = DateTime.now();
    final list = <LoanFollowupRecord>[];

    for (int r = 1; r < rows.length; r++) {
      final row = rows[r];
      String getCell(int idx) => (idx >= 0 && idx < row.length) ? row[idx] : '';

      final borrower = getCell(nameCol).trim();
      if (borrower.isEmpty) continue;

      final sno = int.tryParse(
            getCell(snoCol).replaceAll(RegExp(r'[^0-9]'), ''),
          ) ??
          list.length + 1;

      final loanAmount = _parseNumber(getCell(loanAmtCol));
      final startDate = _parseFlexibleDate(getCell(startDateCol)) ?? today;

      final rawTenure = getCell(tenureCol).trim();
      final isYears = rawTenure.toLowerCase().contains('year') ||
          rawTenure.toLowerCase().contains('yr') ||
          rawTenure.toLowerCase().endsWith('y');
      final tenureNum = int.tryParse(
            rawTenure.replaceAll(RegExp(r'[^0-9]'), ''),
          ) ??
          12;

      final mode = RepaymentFrequency.parse(getCell(modeCol));
      final repaymentAmount = _parseNumber(getCell(repAmtCol));

      final paidRaw = getCell(paidCol).trim().toLowerCase();
      final isPaidFromSheet = paidRaw == 'pa' ||
          paidRaw == 'paid' ||
          paidRaw == 'yes' ||
          paidRaw == 'true' ||
          paidRaw == '1';

      list.add(
        LoanFollowupRecord(
          serialNo: sno,
          borrowerName: borrower,
          loanAmount: loanAmount,
          startingDate: startDate,
          tenureValue: tenureNum,
          tenureUnitLabel: isYears ? 'Y' : 'M',
          repaymentMode: mode,
          repaymentAmount: repaymentAmount,
          settledInstallments: isPaidFromSheet ? 1 : 0,
          isPaidActivePeriod: isPaidFromSheet,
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
      'yyyy-MM-dd',
      'MM/dd/yyyy',
      'dd/MM/yyyy',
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

    final normalCount =
        _records.where((r) => r.classificationStatus(now) == 'Normal').length;
    final arrearsCount = _records.where((r) => r.isInArrears(now)).length;
    final passCount =
        _records.where((r) => r.classificationStatus(now) == 'Pass').length;
    final smCount =
        _records.where((r) => r.classificationStatus(now) == 'SM').length;
    final nplCount =
        _records.where((r) => r.classificationStatus(now) == 'NPL').length;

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
        buildChip('Pass 0-30d', pass, Colors.amber.shade900),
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
              DataColumn(label: Text('Dues Date (Days after repayment date)')),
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
                  DataCell(Text('${rec.tenureValue}${rec.tenureUnitLabel}')),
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
                              rec.onTickPa();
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
