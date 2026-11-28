import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:excel2003/excel2003.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import './supabase_service.dart';

/// Exact decimal (scaled integer, 2 dp) money amount — avoids float rounding.
class Money {
  final BigInt cents;
  const Money._(this.cents);

  /// Parses values such as "12,345,678.90", "ETB 1,200", "(1,500.00)", "-300".
  /// Returns null when the text is not a clean number (never coerces to zero).
  static Money? tryParse(String? raw) {
    if (raw == null) return null;
    var s = raw.trim();
    if (s.isEmpty) return null;
    var negative = false;
    if (s.startsWith('(') && s.endsWith(')')) {
      negative = true;
      s = s.substring(1, s.length - 1);
    }
    s = s
        .replaceAll(RegExp(r'etb|birr|br\.?', caseSensitive: false), '')
        .replaceAll(',', '')
        .replaceAll(' ', '');
    if (s.startsWith('-')) {
      negative = !negative;
      s = s.substring(1);
    } else if (s.startsWith('+')) {
      s = s.substring(1);
    }
    if (!RegExp(r'^\d+(\.\d+)?$').hasMatch(s)) return null;
    final parts = s.split('.');
    var frac = parts.length > 1 ? parts[1] : '';
    if (frac.length > 2) {
      // Reject silent precision loss unless the extra digits are all zeros.
      if (frac.substring(2).replaceAll('0', '').isNotEmpty) return null;
      frac = frac.substring(0, 2);
    }
    frac = frac.padRight(2, '0');
    var v = BigInt.parse('${parts[0]}$frac');
    if (negative) v = -v;
    return Money._(v);
  }

  static Money? fromJson(dynamic v) {
    if (v == null) return null;
    return tryParse(v.toString());
  }

  Money operator -(Money o) => Money._(cents - o.cents);
  Money operator +(Money o) => Money._(cents + o.cents);
  static final Money zero = Money._(BigInt.zero);
  bool get isNegative => cents < BigInt.zero;
  bool get isZero => cents == BigInt.zero;
  double get approx => cents.toDouble() / 100.0; // charts only, never stored

  /// Plain decimal string for database transport.
  String toPlain() {
    final neg = cents < BigInt.zero;
    final abs = cents.abs().toString().padLeft(3, '0');
    final intPart = abs.substring(0, abs.length - 2);
    final frac = abs.substring(abs.length - 2);
    return '${neg ? '-' : ''}$intPart.$frac';
  }

  String format({bool signed = false}) {
    final neg = cents < BigInt.zero;
    final abs = cents.abs().toString().padLeft(3, '0');
    final intPart = abs.substring(0, abs.length - 2);
    final frac = abs.substring(abs.length - 2);
    final grouped = intPart.replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (m) => ',',
    );
    final sign = neg ? '-' : (signed && cents > BigInt.zero ? '+' : '');
    return '$sign$grouped.$frac';
  }
}

/// One extracted/editable employee row.
class DepositDraftRow {
  String staffId;
  String name;
  String deposit;
  String june30;
  String position;
  String branch;
  String region;
  String mappedAccounts;
  String yesterdayDeposit;
  String diffYesterday;
  String diffJune30;
  String monthEnd;
  String targetPlan;
  String rowDate;
  String? warning;

  DepositDraftRow({
    this.staffId = '',
    this.name = '',
    this.deposit = '',
    this.june30 = '',
    this.position = '',
    this.branch = '',
    this.region = '',
    this.mappedAccounts = '',
    this.yesterdayDeposit = '',
    this.diffYesterday = '',
    this.diffJune30 = '',
    this.monthEnd = '',
    this.targetPlan = '',
    this.rowDate = '',
    this.warning,
  });

  static String _m(String v) => Money.tryParse(v)?.toPlain() ?? v.trim();

  Map<String, dynamic> toRpc() => {
    'employee_staff_id': staffId.trim(),
    'employee_name': name.trim(),
    'deposit_balance': _m(deposit),
    'june30_balance': _m(june30),
    'position': position.trim(),
    'branch': branch.trim(),
    'region': region.trim(),
    'mapped_accounts': mappedAccounts.trim().replaceAll(',', ''),
    'yesterday_deposit': _m(yesterdayDeposit),
    'diff_vs_yesterday': _m(diffYesterday),
    'diff_vs_june30': _m(diffJune30),
    'month_end_balance': _m(monthEnd),
    'target_plan': _m(targetPlan),
    'row_date': rowDate.trim(),
  };
}

class DepositExtraction {
  final List<DepositDraftRow> rows;
  final List<DepositCustomerRow> customers;
  final DateTime? performanceDate;
  final DateTime? baselineDate;
  final String? financialYear;
  final String? currency;
  final List<String> notes;
  final bool manualEntryRequired;

  DepositExtraction({
    required this.rows,
    this.customers = const [],
    this.performanceDate,
    this.baselineDate,
    this.financialYear,
    this.currency,
    this.notes = const [],
    this.manualEntryRequired = false,
  });
}

/// One customer-level source row of the 15-column report, kept exactly as read
/// (text preserved, so leading zeros in IDs / account numbers survive).
class DepositCustomerRow {
  final int sourceRow;
  final String employeeId;
  final String employeeName;
  final String position;
  final String branch;
  final String accountNumber;
  final String customerName;
  final String customerContact;
  final String yesterdayDeposit;
  final String depositToday;
  final String diffYesterday;
  final String june30;
  final String diffJune30;
  final String monthEnd;
  final String targetPlan;
  final String rowDate;

  const DepositCustomerRow({
    required this.sourceRow,
    this.employeeId = '',
    this.employeeName = '',
    this.position = '',
    this.branch = '',
    this.accountNumber = '',
    this.customerName = '',
    this.customerContact = '',
    this.yesterdayDeposit = '',
    this.depositToday = '',
    this.diffYesterday = '',
    this.june30 = '',
    this.diffJune30 = '',
    this.monthEnd = '',
    this.targetPlan = '',
    this.rowDate = '',
  });

  static String _m(String v) => Money.tryParse(v)?.toPlain() ?? v.trim();

  Map<String, dynamic> toRpc() => {
    'source_row': sourceRow,
    'employee_staff_id': employeeId.trim(),
    'employee_name': employeeName.trim(),
    'position': position.trim(),
    'branch': branch.trim(),
    'account_number': accountNumber.trim(),
    'customer_name': customerName.trim(),
    'customer_contact': customerContact.trim(),
    'yesterday_deposit': _m(yesterdayDeposit),
    'deposit_today': _m(depositToday),
    'diff_vs_yesterday': _m(diffYesterday),
    'june30_balance': _m(june30),
    'diff_vs_june30': _m(diffJune30),
    'month_end_balance': _m(monthEnd),
    'target_plan': _m(targetPlan),
    'row_date': rowDate.trim(),
  };
}

/// File validation (type, signature, 30 MB limit) and an optional best-effort
/// .xlsx reader. Saving a reference document never depends on extraction.
class DepositExtractor {
  static const _supported = ['xlsx', 'xls', 'csv', 'pdf', 'png', 'jpg', 'jpeg'];
  static const maxBytes = 30 * 1024 * 1024; // 30 MB, inclusive

  /// Validates size and the REAL content type. Returns the problem text or
  /// null. Use [detectType] for the type that should drive processing.
  static String? validate(String filename, int size, Uint8List bytes) {
    if (size <= 0 || bytes.isEmpty) return 'The selected file is empty.';
    if (size > maxBytes) return 'File is larger than 30 MB.';
    final detected = detectType(bytes, filename: filename);
    if (detected == null) {
      return 'Unsupported file format. Upload an Excel (.xlsx), CSV, PDF, or a PNG/JPG picture of the report.';
    }
    if (!_supported.contains(detected)) {
      return detected == 'docx'
          ? 'Word documents (.docx) are not supported. Export the table to Excel (.xlsx) or CSV, or upload a PDF/picture.'
          : 'Unsupported file format. Upload an Excel (.xlsx), CSV, PDF, or a PNG/JPG picture of the report.';
    }
    return null;
  }

  static String extensionOf(String filename) {
    final i = filename.lastIndexOf('.');
    return i < 0 ? '' : filename.substring(i + 1).toLowerCase();
  }

  /// Detects the actual file type from its bytes (the filename extension is
  /// only a tiebreaker for plain text). Returns one of: xlsx, docx, xls, pdf,
  /// png, jpg, gif, webp, bmp, csv — or null when unrecognised.
  static String? detectType(Uint8List b, {String filename = ''}) {
    if (b.length < 4) return null;
    if (b[0] == 0x25 && b[1] == 0x50 && b[2] == 0x44 && b[3] == 0x46) {
      return 'pdf';
    }
    if (b[0] == 0x89 && b[1] == 0x50 && b[2] == 0x4E && b[3] == 0x47) {
      return 'png';
    }
    if (b[0] == 0xFF && b[1] == 0xD8) return 'jpg';
    if (b[0] == 0x47 && b[1] == 0x49 && b[2] == 0x46) return 'gif';
    if (b[0] == 0x42 && b[1] == 0x4D) return 'bmp';
    if (b.length > 12 &&
        b[0] == 0x52 &&
        b[1] == 0x49 &&
        b[2] == 0x46 &&
        b[3] == 0x46 &&
        b[8] == 0x57 &&
        b[9] == 0x45 &&
        b[10] == 0x42 &&
        b[11] == 0x50) {
      return 'webp';
    }
    if (b[0] == 0xD0 && b[1] == 0xCF && b[2] == 0x11 && b[3] == 0xE0) {
      return 'xls'; // OLE2 container (legacy .xls / .doc)
    }
    if (b[0] == 0x50 && b[1] == 0x4B) {
      try {
        final a = ZipDecoder().decodeBytes(b);
        if (a.findFile('xl/workbook.xml') != null) return 'xlsx';
        if (a.findFile('word/document.xml') != null) return 'docx';
      } catch (_) {}
      return null;
    }
    // Plain text (CSV): no NUL bytes in the first chunk and mostly printable.
    final n = b.length < 4096 ? b.length : 4096;
    var printable = 0;
    for (var i = 0; i < n; i++) {
      final c = b[i];
      if (c == 0) return null;
      if (c == 9 || c == 10 || c == 13 || (c >= 32 && c < 127) || c >= 128) {
        printable++;
      }
    }
    if (printable / n < 0.95) return null;
    final ext = extensionOf(filename);
    if (ext == 'csv' || ext == 'txt' || ext == 'tsv') return 'csv';
    // Unnamed text with delimiters still reads as CSV.
    final head = utf8.decode(b.sublist(0, n), allowMalformed: true);
    return (head.contains(',') || head.contains(';') || head.contains('\t'))
        ? 'csv'
        : null;
  }

  static bool isImage(String type) =>
      const ['png', 'jpg', 'jpeg', 'gif', 'webp', 'bmp'].contains(type);

  static String sha256Hex(Uint8List bytes) => sha256.convert(bytes).toString();

  /// Optional, best-effort structured read of an .xlsx workbook. Returns null
  /// when nothing reliable can be read (never fabricated data).
  static DepositExtraction? tryExtractXlsx(Uint8List bytes) {
    try {
      final result = _extractXlsx(bytes);
      return result.rows.isEmpty ? null : result;
    } catch (_) {
      return null;
    }
  }

  /// Best-effort structured read of a CSV/TSV file.
  static DepositExtraction? tryExtractCsv(Uint8List bytes) {
    try {
      var text = utf8.decode(bytes, allowMalformed: true);
      if (text.isNotEmpty && text.codeUnitAt(0) == 0xFEFF) {
        text = text.substring(1);
      }
      final result = _extractFromGrid(_parseCsv(text));
      return result.rows.isEmpty ? null : result;
    } catch (_) {
      return null;
    }
  }

  /// Best-effort structured read of a legacy .xls (BIFF8) workbook. Cells are
  /// converted to text; whole-number numerics lose the trailing ".0" so IDs and
  /// account numbers stay exact.
  static DepositExtraction? tryExtractXls(Uint8List bytes) {
    final reader = XlsReader.fromBytes(bytes);
    reader.open();
    DepositExtraction? best;
    var bestScore = -1;
    for (var s = 0; s < reader.sheetCount; s++) {
      final sheet = reader.sheet(s);
      final grid = <List<String>>[];
      for (var r = sheet.firstRow; r < sheet.lastRow; r++) {
        final line = <String>[];
        for (var c = 0; c < sheet.lastCol; c++) {
          final v = c < sheet.firstCol ? null : sheet.cell(r, c);
          line.add(_xlsCellText(v));
        }
        if (line.any((e) => e.isNotEmpty)) grid.add(line);
      }
      final ex = _extractFromGrid(grid);
      final score = ex.rows.length + (ex.rows.isEmpty ? 0 : 1000);
      if (score > bestScore) {
        bestScore = score;
        best = ex;
      }
    }
    return (best == null || best.rows.isEmpty) ? null : best;
  }

  static String _xlsCellText(dynamic v) {
    if (v == null) return '';
    if (v is DateTime) return v.toIso8601String().substring(0, 10);
    if (v is int) return v.toString();
    if (v is double) {
      if (v == v.truncateToDouble() && v.abs() < 1e15) {
        return v.toInt().toString();
      }
      return v.toString();
    }
    return v.toString().trim();
  }

  static List<List<String>> _parseCsv(String text) {
    // Pick the delimiter that appears most on the first non-empty lines.
    final sample = text.split(RegExp(r'\r?\n')).take(10).join('\n');
    var delim = ',';
    var best = -1;
    for (final d in [',', ';', '\t', '|']) {
      final n = d.allMatches(sample).length;
      if (n > best) {
        best = n;
        delim = d;
      }
    }
    final grid = <List<String>>[];
    var row = <String>[];
    final cell = StringBuffer();
    var inQuotes = false;
    void endCell() {
      row.add(cell.toString().trim());
      cell.clear();
    }

    void endRow() {
      endCell();
      if (row.any((c) => c.isNotEmpty)) grid.add(row);
      row = <String>[];
    }

    for (var i = 0; i < text.length; i++) {
      final ch = text[i];
      if (inQuotes) {
        if (ch == '"') {
          if (i + 1 < text.length && text[i + 1] == '"') {
            cell.write('"');
            i++;
          } else {
            inQuotes = false;
          }
        } else {
          cell.write(ch);
        }
      } else if (ch == '"') {
        inQuotes = true;
      } else if (ch == delim) {
        endCell();
      } else if (ch == '\n') {
        endRow();
      } else if (ch == '\r') {
        // handled with \n
      } else {
        cell.write(ch);
      }
    }
    if (cell.isNotEmpty || row.isNotEmpty) endRow();
    return grid;
  }

  // ── xlsx ──────────────────────────────────────────────────────────────────
  static DepositExtraction _extractXlsx(Uint8List bytes) {
    final archive = ZipDecoder().decodeBytes(bytes);
    String? read(String name) {
      final f = archive.findFile(name);
      if (f == null) return null;
      return utf8.decode(f.content as List<int>, allowMalformed: true);
    }

    final shared = <String>[];
    final ssXml = read('xl/sharedStrings.xml');
    if (ssXml != null) {
      for (final m in RegExp(r'<si\b[^>]*>([\s\S]*?)</si>').allMatches(ssXml)) {
        final buf = StringBuffer();
        for (final t in RegExp(
          r'<t\b[^>]*>([\s\S]*?)</t>',
        ).allMatches(m.group(1)!)) {
          buf.write(_unescape(t.group(1)!));
        }
        shared.add(buf.toString());
      }
    }

    final sheetFiles =
        archive.files
            .where(
              (f) => RegExp(r'^xl/worksheets/sheet\d+\.xml$').hasMatch(f.name),
            )
            .toList()
          ..sort((a, b) => a.name.compareTo(b.name));

    DepositExtraction? best;
    var bestScore = -1;
    for (final sf in sheetFiles) {
      final grid = _readSheet(
        utf8.decode(sf.content as List<int>, allowMalformed: true),
        shared,
      );
      final ex = _extractFromGrid(grid);
      final score = ex.rows.length + (ex.rows.isEmpty ? 0 : 1000);
      if (score > bestScore) {
        bestScore = score;
        best = ex;
      }
    }
    return best ??
        DepositExtraction(
          rows: [],
          manualEntryRequired: true,
          notes: const ['The workbook has no readable worksheet.'],
        );
  }

  /// Finds the header (one or several stacked rows), maps columns by meaning
  /// and reads the employee rows below it. Shared by xlsx and CSV.
  static DepositExtraction _extractFromGrid(List<List<String>> grid) {
    final notes = <String>[];
    var bestScore = -1;
    var bestHeaderRow = -1;
    var bestSpan = 1;
    Map<String, int> bestCols = {};

    int scoreOf(Map<String, int> cols) =>
        (cols.containsKey('name') ? 2 : 0) +
        (cols.containsKey('deposit') ? 3 : 0) +
        (cols.containsKey('june30') ? 1 : 0) +
        (cols.containsKey('id') ? 1 : 0) +
        (cols.containsKey('mapped') ? 1 : 0) +
        (cols.containsKey('month_end') ? 1 : 0) +
        (cols.containsKey('target') ? 1 : 0);

    for (var r = 0; r < grid.length && r < 40; r++) {
      // Try a header that spans 1..3 stacked rows (multi-row headings).
      for (var span = 1; span <= 3 && r + span <= grid.length; span++) {
        final cols = _detectColumns(_mergeHeaderRows(grid, r, span));
        if (!(cols.containsKey('name') && cols.containsKey('deposit'))) {
          continue;
        }
        final score = scoreOf(cols);
        if (score > bestScore) {
          bestScore = score;
          bestHeaderRow = r;
          bestSpan = span;
          bestCols = cols;
        }
      }
    }

    if (bestHeaderRow < 0) {
      return DepositExtraction(
        rows: [],
        manualEntryRequired: true,
        notes: const [
          'No table with employee name and deposit balance columns was found. Enter rows manually.',
        ],
      );
    }
    final lastHeaderRow = bestHeaderRow + bestSpan - 1;

    // Dates from the header area (above the table) – only if clearly present.
    DateTime? perfDate;
    DateTime? baseDate;
    String? fy;
    String? currency;
    final head = grid.take(lastHeaderRow + 1).expand((r) => r).join(' | ');
    perfDate = _findDate(
      head,
      preferWords: ['performance', 'as of', 'as at', 'date', 'reporting'],
    );
    final j30 = RegExp(
      r'(?:june\s*30|30\s*june|30/06|06/30|hamle\s*30)[^|]*?(\d{4})?',
      caseSensitive: false,
    ).firstMatch(head);
    if (j30 != null) {
      final y = int.tryParse(j30.group(1) ?? '') ?? perfDate?.year;
      if (y != null) baseDate = DateTime(y, 6, 30);
    }
    final fyM = RegExp(r'(20\d{2})\s*[/\-]\s*(20\d{2}|\d{2})').firstMatch(head);
    if (fyM != null) fy = '${fyM.group(1)}/${fyM.group(2)}';
    if (RegExp(r'\busd\b', caseSensitive: false).hasMatch(head)) {
      currency = 'USD';
    }
    if (RegExp(r'\betb\b|birr', caseSensitive: false).hasMatch(head)) {
      currency = 'ETB';
    }

    final isCustomerLevel =
        bestCols.containsKey('account_number') ||
        bestCols.containsKey('customer_name');

    final rows = <DepositDraftRow>[];
    final customers = <DepositCustomerRow>[];
    final seen = <String>{};
    final seenCustomer = <String>{};
    final empIndex = <String, int>{};
    final empSums = <String, Map<String, Money?>>{};
    var duplicateCustomers = 0;
    for (var r = lastHeaderRow + 1; r < grid.length; r++) {
      final line = grid[r];
      String cell(String k) {
        final i = bestCols[k];
        return (i == null || i >= line.length) ? '' : line[i].trim();
      }

      final name = cell('name');
      final dep = cell('deposit');
      if (name.isEmpty && dep.isEmpty && cell('id').isEmpty) continue;
      // Repeated page headers inside the table.
      if (classifyHeader(name) == 'name') continue;
      // Totals / subtotals are never employee rows.
      if (RegExp(
        r'^\s*(grand\s*|sub\s*)?-?\s*total',
        caseSensitive: false,
      ).hasMatch(name)) {
        continue;
      }
      if (name.isEmpty && cell('id').isEmpty) continue;

      if (isCustomerLevel) {
        final cust = DepositCustomerRow(
          sourceRow: r + 1,
          employeeId: cell('id'),
          employeeName: name,
          position: cell('position'),
          branch: cell('branch'),
          accountNumber: cell('account_number'),
          customerName: cell('customer_name'),
          customerContact: cell('customer_contact'),
          yesterdayDeposit: cell('yesterday'),
          depositToday: dep,
          diffYesterday: cell('diff_yesterday'),
          june30: cell('june30'),
          diffJune30: cell('diff_june30'),
          monthEnd: cell('month_end'),
          targetPlan: cell('target'),
          rowDate: _rowDateIso(cell('date')),
        );
        final ck =
            '${cust.employeeId.toUpperCase()}|${cust.accountNumber}|${cust.customerName.toUpperCase()}';
        if (cust.accountNumber.isNotEmpty && !seenCustomer.add(ck)) {
          duplicateCustomers++;
          continue;
        }
        customers.add(cust);

        // One aggregated employee row per Employee ID (+ Branch).
        final ek =
            '${(cust.employeeId.isEmpty ? cust.employeeName : cust.employeeId).toUpperCase()}|${cust.branch.toUpperCase()}';
        var idx = empIndex[ek];
        if (idx == null) {
          idx = rows.length;
          empIndex[ek] = idx;
          rows.add(
            DepositDraftRow(
              staffId: cust.employeeId,
              name: cust.employeeName,
              position: cust.position,
              branch: cust.branch,
              targetPlan: cust.targetPlan,
              rowDate: cust.rowDate,
            ),
          );
          empSums[ek] = {};
          empSums[ek]!['count'] = Money.zero;
        }
        final sums = empSums[ek]!;
        void add(String key, String raw) {
          final m = Money.tryParse(raw);
          if (m == null) return;
          sums[key] = (sums[key] ?? Money.zero) + m;
        }

        add('deposit', cust.depositToday);
        add('yesterday', cust.yesterdayDeposit);
        add('diff_yesterday', cust.diffYesterday);
        add('june30', cust.june30);
        add('diff_june30', cust.diffJune30);
        add('month_end', cust.monthEnd);
        if (cust.accountNumber.isNotEmpty) {
          sums['count'] = (sums['count'] ?? Money.zero) + Money.tryParse('1')!;
        }
        continue;
      }

      final row = DepositDraftRow(
        staffId: cell('id'),
        name: name,
        deposit: dep,
        june30: cell('june30'),
        position: cell('position'),
        branch: cell('branch'),
        region: cell('region'),
        mappedAccounts: cell('mapped'),
        yesterdayDeposit: cell('yesterday'),
        diffYesterday: cell('diff_yesterday'),
        diffJune30: cell('diff_june30'),
        monthEnd: cell('month_end'),
        targetPlan: cell('target'),
        rowDate: _rowDateIso(cell('date')),
      );
      final warns = <String>[];
      if (Money.tryParse(dep) == null) {
        warns.add('Deposit balance unreadable or missing');
      }
      if (row.june30.isNotEmpty && Money.tryParse(row.june30) == null) {
        warns.add('June 30 balance unreadable');
      }
      final key = '${row.staffId.toUpperCase()}|${name.toUpperCase()}';
      if (!seen.add(key)) warns.add('Duplicate employee row');
      if (warns.isNotEmpty) row.warning = warns.join('; ');
      rows.add(row);
    }

    if (isCustomerLevel) {
      // Fill the aggregated employee rows from their customer records only.
      for (final e in empIndex.entries) {
        final row = rows[e.value];
        final s = empSums[e.key]!;
        String f(String k) => s[k] == null ? '' : s[k]!.toPlain();
        row.deposit = f('deposit');
        row.yesterdayDeposit = f('yesterday');
        row.diffYesterday = f('diff_yesterday');
        row.june30 = f('june30');
        row.diffJune30 = f('diff_june30');
        row.monthEnd = f('month_end');
        final cnt = s['count'];
        row.mappedAccounts = (cnt == null || cnt.isZero)
            ? ''
            : (cnt.cents ~/ BigInt.from(100)).toString();
        if (row.deposit.isEmpty) {
          row.warning = 'No readable Outstanding Deposit_Today values';
        }
      }
      if (duplicateCustomers > 0) {
        notes.add(
          '$duplicateCustomers duplicate customer rows were skipped to avoid double counting.',
        );
      }
      // Required-column check against the exact 15-column schema.
      const required = {
        'id': 'Employee ID',
        'name': 'Employee Name',
        'position': 'Position',
        'branch': 'Branch',
        'account_number': 'Account Number',
        'customer_name': 'Customer_Name',
        'customer_contact': 'Customer_Contact',
        'yesterday': 'Outstanding Deposit-Yesterday',
        'deposit': 'Outstanding Deposit_Today',
        'diff_yesterday': 'Deposit Difference Today_vs_Yesterday',
        'june30': 'Account Junebalance',
        'diff_june30': 'Deposit Difference Today_vs_June30',
        'month_end': 'AccountBalance AtMonthEnd',
        'target': 'Target Plan',
        'date': 'Date',
      };
      final missing = required.entries
          .where((e) => !bestCols.containsKey(e.key))
          .map((e) => e.value)
          .toList();
      if (missing.isNotEmpty) {
        notes.add('Columns not found in the file: ${missing.join(', ')}.');
      }
    }

    if (perfDate == null) {
      for (final row in rows) {
        final d = DateTime.tryParse(row.rowDate);
        if (d != null) {
          perfDate = d;
          break;
        }
      }
    }
    if (perfDate == null) {
      notes.add(
        'Performance date was not found in the report. Please enter it.',
      );
    }
    if (!bestCols.containsKey('june30')) {
      notes.add(
        'No June 30 column found. Differences will be unavailable unless entered.',
      );
    }
    return DepositExtraction(
      rows: rows,
      customers: customers,
      performanceDate: perfDate,
      baselineDate: baseDate,
      financialYear: fy,
      currency: currency,
      notes: notes,
    );
  }

  /// Joins [span] stacked header rows column-wise so multi-row headings such
  /// as "Outstanding Deposit" over "Today" read as one label.
  static List<String> _mergeHeaderRows(
    List<List<String>> grid,
    int start,
    int span,
  ) {
    if (span == 1) return grid[start];
    var width = 0;
    for (var i = start; i < start + span; i++) {
      if (grid[i].length > width) width = grid[i].length;
    }
    return List.generate(width, (c) {
      final parts = <String>[];
      for (var i = start; i < start + span; i++) {
        final v = c < grid[i].length ? grid[i][c].trim() : '';
        if (v.isNotEmpty) parts.add(v);
      }
      return parts.join(' ');
    });
  }

  static Map<String, int> _detectColumns(List<String> row) {
    final cols = <String, int>{};
    for (var i = 0; i < row.length; i++) {
      final k = classifyHeader(row[i]);
      if (k != null) cols.putIfAbsent(k, () => i);
    }
    return cols;
  }

  /// Maps a report column heading to a field key. Tolerant of case, spaces,
  /// underscores, hyphens, line breaks and the report's spelling variants
  /// (e.g. "Outsatanding", "Junebalance", "AtMonthEnd").
  static String? classifyHeader(String raw) {
    final h = raw
        .toLowerCase()
        .replaceAll(RegExp(r"[_\-\n\r']+"), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (h.isEmpty) return null;
    final c = h.replaceAll(' ', '');
    if (RegExp(
      r'^(employeeid|empid|staffid|staffno|employeeno|empno|employeenumber|id)$',
    ).hasMatch(c)) {
      return 'id';
    }
    if (RegExp(
      r'^(employeename|staffname|nameofemployee|nameofstaff|employee|staff|name)$',
    ).hasMatch(c)) {
      return 'name';
    }
    if (c == 'position' || c == 'jobtitle' || c == 'designation') {
      return 'position';
    }
    if (c == 'customername' ||
        c == 'nameofcustomer' ||
        c == 'clientname' ||
        c == 'accountname' ||
        c == 'accountholder' ||
        c == 'customer') {
      return 'customer_name';
    }
    if (c == 'customercontact' ||
        c == 'customerphone' ||
        c == 'customermobile' ||
        c == 'customerphonenumber' ||
        c == 'contact' ||
        c == 'phone' ||
        c == 'phonenumber' ||
        c == 'mobile') {
      return 'customer_contact';
    }
    if (c == 'accountnumber' ||
        c == 'accountno' ||
        c == 'accno' ||
        c == 'acno' ||
        c == 'accountnum' ||
        c == 'accnumber') {
      return 'account_number';
    }
    if (c == 'branch' || c == 'branchname') return 'branch';
    if (c == 'region') return 'region';
    if (c == 'date' || c == 'reportdate' || c == 'performancedate') {
      return 'date';
    }
    final isBalanceHeading =
        c.contains('balance') ||
        c.contains('monthend') ||
        c.contains('june') ||
        c.contains('jun30') ||
        c.contains('deposit');
    if (c.contains('mapped') ||
        (!isBalanceHeading &&
            c.contains('account') &&
            (c.contains('number') ||
                c.contains('count') ||
                c.contains('total') ||
                c.startsWith('no') ||
                c.startsWith('accounts')))) {
      return 'mapped';
    }
    if (c.contains('target')) return 'target';
    final isDiff =
        c.contains('differ') || c.contains('change') || c.startsWith('diff');
    if (isDiff) {
      if (c.contains('june') || c.contains('jun30')) return 'diff_june30';
      if (c.contains('yesterday')) return 'diff_yesterday';
      return null;
    }
    if (c.contains('monthend') || c.contains('closing')) return 'month_end';
    if (c.contains('june') || c.contains('jun30')) return 'june30';
    if (c.contains('yesterday')) return 'yesterday';
    if (c.contains('today') ||
        c.contains('current') ||
        (c.contains('deposit') && !c.contains('diff'))) {
      return 'deposit';
    }
    return null;
  }

  static List<List<String>> _readSheet(String xml, List<String> shared) {
    final cellsByRef = <int, Map<int, String>>{};
    var maxCol = -1;
    var maxRow = -1;
    for (final rm in RegExp(
      r'<row\b([^>]*)>([\s\S]*?)</row>',
    ).allMatches(xml)) {
      final rowAttr = rm.group(1) ?? '';
      final rowNum = int.tryParse(
        RegExp(r'\br="(\d+)"').firstMatch(rowAttr)?.group(1) ?? '',
      );
      for (final cm in RegExp(
        r'<c\b([^>]*?)(?:/>|>([\s\S]*?)</c>)',
      ).allMatches(rm.group(2)!)) {
        final attrs = cm.group(1) ?? '';
        final body = cm.group(2) ?? '';
        final refM = RegExp(r'r="([A-Z]+)(\d+)"').firstMatch(attrs);
        if (refM == null) continue;
        final col = _colIndex(refM.group(1)!);
        final rIdx = (rowNum ?? int.parse(refM.group(2)!)) - 1;
        final type = RegExp(r't="(\w+)"').firstMatch(attrs)?.group(1);
        String value = '';
        if (type == 'inlineStr') {
          value = RegExp(
            r'<t\b[^>]*>([\s\S]*?)</t>',
          ).allMatches(body).map((m) => _unescape(m.group(1)!)).join();
        } else {
          final v = RegExp(r'<v>([\s\S]*?)</v>').firstMatch(body)?.group(1);
          if (v != null) {
            if (type == 's') {
              final idx = int.tryParse(v);
              value = (idx != null && idx < shared.length) ? shared[idx] : '';
            } else {
              value = _plainNumber(_unescape(v));
            }
          }
        }
        cellsByRef.putIfAbsent(rIdx, () => {})[col] = value;
        if (col > maxCol) maxCol = col;
        if (rIdx > maxRow) maxRow = rIdx;
      }
    }

    // Merged cells: copy the top-left value into the merged area so merged
    // headings (and merged labels) are visible on every covered column.
    for (final mm in RegExp(
      r'<mergeCell\b[^>]*ref="([A-Z]+)(\d+):([A-Z]+)(\d+)"',
    ).allMatches(xml)) {
      final c1 = _colIndex(mm.group(1)!);
      final r1 = int.parse(mm.group(2)!) - 1;
      final c2 = _colIndex(mm.group(3)!);
      final r2 = int.parse(mm.group(4)!) - 1;
      final v = cellsByRef[r1]?[c1] ?? '';
      if (v.isEmpty) continue;
      // Only spread horizontally across header-like text cells; never copy
      // numeric values down into data rows.
      final isText = double.tryParse(v.replaceAll(',', '')) == null;
      if (!isText) continue;
      for (var r = r1; r <= r2; r++) {
        for (var c = c1; c <= c2; c++) {
          if ((cellsByRef[r]?[c] ?? '').isEmpty) {
            cellsByRef.putIfAbsent(r, () => {})[c] = v;
            if (c > maxCol) maxCol = c;
            if (r > maxRow) maxRow = r;
          }
        }
      }
    }

    final grid = <List<String>>[];
    for (var r = 0; r <= maxRow; r++) {
      final m = cellsByRef[r];
      if (m == null || m.isEmpty) continue;
      grid.add(List.generate(maxCol + 1, (i) => m[i] ?? ''));
    }
    return grid;
  }

  static int _colIndex(String letters) {
    var n = 0;
    for (final c in letters.codeUnits) {
      n = n * 26 + (c - 64);
    }
    return n - 1;
  }

  static String _unescape(String s) => s
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&apos;', "'")
      .replaceAll('&amp;', '&');

  static DateTime? _findDate(
    String text, {
    List<String> preferWords = const [],
  }) {
    final iso = RegExp(
      r'(20\d{2})[-/.](\d{1,2})[-/.](\d{1,2})',
    ).firstMatch(text);
    if (iso != null) {
      return _safeDate(
        int.parse(iso.group(1)!),
        int.parse(iso.group(2)!),
        int.parse(iso.group(3)!),
      );
    }
    final dmy = RegExp(
      r'\b(\d{1,2})[-/.](\d{1,2})[-/.](20\d{2})\b',
    ).firstMatch(text);
    if (dmy != null) {
      // Day-first (Ethiopian bank convention); month-first only if day-first is invalid.
      final a = int.parse(dmy.group(1)!);
      final b = int.parse(dmy.group(2)!);
      final y = int.parse(dmy.group(3)!);
      return _safeDate(y, b, a) ?? _safeDate(y, a, b);
    }
    const months = {
      'jan': 1,
      'feb': 2,
      'mar': 3,
      'apr': 4,
      'may': 5,
      'jun': 6,
      'jul': 7,
      'aug': 8,
      'sep': 9,
      'oct': 10,
      'nov': 11,
      'dec': 12,
    };
    final named = RegExp(
      r'\b(\d{1,2})\s+([A-Za-z]{3})[a-z]*\.?,?\s+(20\d{2})\b',
      caseSensitive: false,
    ).firstMatch(text);
    if (named != null) {
      final m = months[named.group(2)!.toLowerCase()];
      if (m != null) {
        return _safeDate(
          int.parse(named.group(3)!),
          m,
          int.parse(named.group(1)!),
        );
      }
    }
    return null;
  }

  static DateTime? _safeDate(int y, int m, int d) {
    if (m < 1 || m > 12 || d < 1 || d > 31) return null;
    final dt = DateTime(y, m, d);
    return (dt.month == m && dt.day == d) ? dt : null;
  }

  /// Excel may store long numbers (account numbers, phone numbers) in
  /// scientific notation, e.g. "1.0001234567E+12". Expand those to the exact
  /// digits; any other value is returned untouched.
  static String _plainNumber(String v) {
    final t = v.trim();
    if (!RegExp(r'^-?\d+(\.\d+)?[eE]\+?\d+$').hasMatch(t)) return v;
    final neg = t.startsWith('-');
    final body = neg ? t.substring(1) : t;
    final parts = body.toLowerCase().split('e');
    final exp = int.tryParse(parts[1].replaceAll('+', ''));
    if (exp == null || exp < 0 || exp > 30) return v;
    final mant = parts[0].split('.');
    final intPart = mant[0];
    final frac = mant.length > 1 ? mant[1] : '';
    if (frac.length > exp) {
      return v; // genuine decimal result; keep exactly as stored
    }
    final digits = intPart + frac.padRight(exp, '0');
    return '${neg ? '-' : ''}$digits';
  }

  static String _rowDateIso(String raw) {
    if (raw.trim().isEmpty) return '';
    // Excel stores dates as serial day numbers (e.g. 45988 = 2025-11-27).
    final serial = double.tryParse(raw.trim());
    if (serial != null && serial > 20000 && serial < 80000) {
      final dt = DateTime.utc(1899, 12, 30).add(Duration(days: serial.floor()));
      return dt.toIso8601String().substring(0, 10);
    }
    final d = _findDate(raw);
    if (d != null) return d.toIso8601String().substring(0, 10);
    return raw.trim();
  }
}

/// Server-authorized client for Deposit Performance. Every call passes the
/// caller's verified credentials; the database functions enforce role, branch
/// and own-record rules (see migration 20261014160000).
class DepositPerformanceService {
  DepositPerformanceService._();
  static final DepositPerformanceService instance =
      DepositPerformanceService._();

  static const bucket = 'deposit-reports';

  SupabaseClient get _c => SupabaseService.instance.client;
  String get _u => SupabaseService.instance.currentUser?.username ?? '';
  String? get _p => SupabaseService.instance.verifiedPassword;

  bool get hasCredential => _u.isNotEmpty && (_p?.isNotEmpty ?? false);

  Map<String, dynamic> get _auth => {'p_username': _u, 'p_password': _p ?? ''};

  static String friendly(Object e) {
    final s = e.toString();
    if (s.contains('AUTH_FAILED')) {
      return 'Your session could not be verified. Please re-enter your password.';
    }
    if (s.contains('FORBIDDEN')) {
      return 'You are not authorized to perform this action.';
    }
    if (s.contains('FILE_TOO_LARGE')) return 'File is larger than 30 MB.';
    if (s.contains('UNSUPPORTED_TYPE')) return 'Unsupported file type.';
    if (s.contains('ALREADY_PROCESSED')) {
      return 'This document is already the active reference or was archived.';
    }
    if (s.contains('NOT_FOUND')) return 'Report not found.';
    if (s.contains('NO_ROWS')) return 'There are no rows to save.';
    // Surface the REAL cause instead of a generic message.
    final lower = s.toLowerCase();
    if (lower.contains('row-level security') ||
        lower.contains('violates row level') ||
        lower.contains('unauthorized') && lower.contains('storage')) {
      return 'Storage rejected the file (permission policy). Details: ${_clip(s)}';
    }
    if (lower.contains('mime') || lower.contains('not supported')) {
      return 'Storage rejected the file type. Details: ${_clip(s)}';
    }
    if (lower.contains('payload too large') || lower.contains('exceeded')) {
      return 'File is larger than the allowed size.';
    }
    if (lower.contains('socketexception') ||
        lower.contains('failed host lookup') ||
        lower.contains('clientexception') ||
        lower.contains('connection')) {
      return 'Network problem while contacting the server. Check the connection and retry.';
    }
    if (lower.contains('could not find the function') ||
        lower.contains('pgrst202')) {
      return 'The database update for this feature has not been applied yet (missing function). Details: ${_clip(s)}';
    }
    if (e is PostgrestException) {
      return 'Database error: ${_clip(e.message)}${e.details == null ? '' : ' (${_clip(e.details.toString())})'}';
    }
    if (e is StorageException) {
      return 'Storage error: ${_clip(e.message)}';
    }
    if (e is DepositExtractionException) return e.message;
    return 'Unexpected error: ${_clip(s)}';
  }

  static String _clip(String s) {
    final t = s.replaceAll(RegExp(r'\s+'), ' ').trim();
    return t.length > 220 ? '${t.substring(0, 220)}…' : t;
  }

  static String? conflictId(Object e) => RegExp(
    r'CONFLICT_REPORT:([0-9a-f\-]{36})',
  ).firstMatch(e.toString())?.group(1);

  /// Re-verifies a password typed by the user (for restored sessions).
  Future<bool> verifyPassword(String password) async {
    try {
      await _c.rpc(
        'dep_get_access',
        params: {'p_username': _u, 'p_password': password.trim()},
      );
      SupabaseService.instance.setVerifiedPassword(password.trim());
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<Map<String, dynamic>> access() async {
    final r = await _c.rpc('dep_get_access', params: _auth);
    return Map<String, dynamic>.from(r as Map);
  }

  static String newUuid() {
    final rng = Random.secure();
    final rnd = Uint8List.fromList(
      List<int>.generate(16, (_) => rng.nextInt(256)),
    );
    rnd[6] = (rnd[6] & 0x0F) | 0x40;
    rnd[8] = (rnd[8] & 0x3F) | 0x80;
    String h(int a, int b) => rnd
        .sublist(a, b)
        .map((x) => x.toRadixString(16).padLeft(2, '0'))
        .join();
    return '${h(0, 4)}-${h(4, 6)}-${h(6, 8)}-${h(8, 10)}-${h(10, 16)}';
  }

  /// Uploads the original file to the private bucket and saves it as a Draft
  /// reference document. No extraction or employee rows are involved.
  /// Returns {report_id, duplicate, reference_status}.
  Future<Map<String, dynamic>> uploadReference({
    required String filename,
    required Uint8List bytes,
    DateTime? performanceDate,
    String? financialYear,
  }) async {
    // The REAL type comes from the file contents, not the filename.
    final detected = DepositExtractor.detectType(bytes, filename: filename);
    final ext = detected == 'jpeg' ? 'jpg' : (detected ?? '');
    const storable = ['xlsx', 'xls', 'csv', 'pdf', 'png', 'jpg'];
    if (!storable.contains(ext)) {
      throw DepositExtractionException(
        'Unsupported file format. Upload an Excel (.xlsx), CSV, PDF, or a PNG/JPG picture of the report.',
      );
    }
    final hash = DepositExtractor.sha256Hex(bytes);
    final path = '${newUuid()}/${newUuid()}.$ext';

    final contentType = const {
      'xlsx':
          'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      'xls': 'application/vnd.ms-excel',
      'csv': 'text/csv',
      'pdf': 'application/pdf',
      'png': 'image/png',
      'jpg': 'image/jpeg',
    }[ext]!;

    // Register first: a retry of the same file returns the existing record
    // before any bytes are uploaded, so no duplicate is created.
    final r = await _c.rpc(
      'dep_register_reference',
      params: {
        ..._auth,
        'p_filename': filename,
        'p_file_type': ext,
        'p_file_size': bytes.length,
        'p_file_hash': hash,
        'p_storage_path': path,
        'p_performance_date': performanceDate?.toIso8601String().substring(
          0,
          10,
        ),
        'p_financial_year': (financialYear?.trim().isEmpty ?? true)
            ? null
            : financialYear!.trim(),
      },
    );
    final reg = Map<String, dynamic>.from(r as Map);
    if (reg['duplicate'] == true) return reg;

    try {
      await _c.storage
          .from(bucket)
          .uploadBinary(
            path,
            bytes,
            fileOptions: FileOptions(contentType: contentType, upsert: false),
          );
    } catch (e) {
      // Archive the metadata so a failed upload never leaves a phantom
      // draft that would block a retry of the same file.
      try {
        await _c.rpc(
          'dep_archive_report',
          params: {..._auth, 'p_report_id': reg['report_id']},
        );
      } catch (_) {}
      rethrow;
    }
    return reg;
  }

  /// Confirms a saved draft as the branch's active reference. The previous
  /// active reference in the same scope is kept as "replaced".
  Future<Map<String, dynamic>> setActiveReference(
    String reportId, {
    DateTime? performanceDate,
    String? financialYear,
  }) async {
    final r = await _c.rpc(
      'dep_set_active_reference',
      params: {
        ..._auth,
        'p_report_id': reportId,
        'p_performance_date': performanceDate?.toIso8601String().substring(
          0,
          10,
        ),
        'p_financial_year': (financialYear?.trim().isEmpty ?? true)
            ? null
            : financialYear!.trim(),
      },
    );
    return Map<String, dynamic>.from(r as Map);
  }

  /// Active reference for the caller's branch. Managers receive full metadata;
  /// employees receive a non-sensitive status only (enforced in the database).
  Future<Map<String, dynamic>> activeReference({String? scope}) async {
    final r = await _c.rpc(
      'dep_get_active_reference',
      params: {..._auth, 'p_scope': scope},
    );
    return Map<String, dynamic>.from(r as Map);
  }

  Future<void> archive(String reportId) async {
    await _c.rpc(
      'dep_archive_report',
      params: {..._auth, 'p_report_id': reportId},
    );
  }

  Future<List<Map<String, dynamic>>> listReports() async {
    final r = await _c.rpc('dep_list_reports', params: _auth);
    return (r as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  Future<List<Map<String, dynamic>>> reportRows(String reportId) async {
    final r = await _c.rpc(
      'dep_get_report_rows',
      params: {..._auth, 'p_report_id': reportId},
    );
    return (r as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  Future<List<Map<String, dynamic>>> branchEmployees() async {
    final r = await _c.rpc('dep_branch_employees', params: _auth);
    return (r as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  Future<List<Map<String, dynamic>>> managerPerformance({
    DateTime? from,
    DateTime? to,
    String? employeeUsername,
    String? reportId,
  }) async {
    final r = await _c.rpc(
      'dep_manager_performance',
      params: {
        ..._auth,
        'p_date_from': from?.toIso8601String().substring(0, 10),
        'p_date_to': to?.toIso8601String().substring(0, 10),
        'p_employee_username': employeeUsername,
        'p_report_id': reportId,
      },
    );
    return (r as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  Future<List<Map<String, dynamic>>> myPerformance({
    DateTime? from,
    DateTime? to,
  }) async {
    final r = await _c.rpc(
      'dep_employee_performance',
      params: {
        ..._auth,
        'p_date_from': from?.toIso8601String().substring(0, 10),
        'p_date_to': to?.toIso8601String().substring(0, 10),
      },
    );
    return (r as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  /// Overview rows of the LATEST ACTIVE report only (managers). No date
  /// parameters: the active report determines the data source.
  Future<List<Map<String, dynamic>>> activeReportOverview() async {
    final r = await _c.rpc('dep_active_report_overview', params: _auth);
    return (r as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  /// Full-column rows of the LATEST ACTIVE published report (managers only).
  Future<List<Map<String, dynamic>>> activeReportOverviewFull() async {
    final r = await _c.rpc('dep_active_report_overview_full', params: _auth);
    return (r as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  /// Employees found in the active report's customer file but absent from the
  /// published overview (read-only, branch-restricted, real values only).
  Future<List<Map<String, dynamic>>> overviewMissingEmployees() async {
    final r = await _c.rpc('dep_overview_missing_employees', params: _auth);
    return (r as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  /// Profile of one employee read ONLY from that employee's row in the latest
  /// confirmed active report of their branch (matched by Employee ID). Values
  /// the report does not contain come back null and are shown as
  /// "Not available". [employeeUsername] is ignored by the server for
  /// non-managers.
  Future<Map<String, dynamic>> employeeProfile(String? employeeUsername) async {
    final r = await _c.rpc(
      'dep_active_report_employee',
      params: {..._auth, 'p_employee_username': employeeUsername},
    );
    return Map<String, dynamic>.from(r as Map);
  }

  /// Short-lived (5 min) signed URL, issued only after the branch check passes.
  Future<String> signedUrl(String reportId) async {
    final path = await _c.rpc(
      'dep_get_report_path',
      params: {..._auth, 'p_report_id': reportId},
    );
    return _c.storage.from(bucket).createSignedUrl(path as String, 300);
  }

  /// Reads the manager's ALREADY SAVED document (no re-upload) and extracts
  /// employee rows. Images and PDFs are read by a vision model through the
  /// existing AI gateway; .xlsx is read locally. Nothing is invented: values
  /// the model cannot read are returned empty and flagged for manager review.
  /// Throws [DepositExtractionException] with a specific, actionable reason.
  Future<DepositExtraction> extractFromReport({
    required String reportId,
    required String fileType,
  }) async {
    final ext = fileType.toLowerCase();
    final String url;
    try {
      url = await signedUrl(reportId);
    } catch (e) {
      throw DepositExtractionException(
        'The saved document could not be authorized for reading (${friendly(e)}).',
      );
    }

    final Uint8List bytes;
    try {
      final res = await Dio().get<List<int>>(
        url,
        options: Options(responseType: ResponseType.bytes),
      );
      bytes = Uint8List.fromList(res.data ?? const <int>[]);
    } catch (_) {
      throw DepositExtractionException(
        'The saved document file could not be downloaded from private storage.',
      );
    }
    if (bytes.isEmpty) {
      throw DepositExtractionException(
        'The saved document file is empty in storage.',
      );
    }

    // Route by the REAL content type, never by the stored extension, so a
    // screenshot or photo can never be pushed through the Excel reader.
    final type =
        DepositExtractor.detectType(bytes, filename: 'x.$ext') ?? 'unknown';

    if (type == 'xlsx') {
      final x = DepositExtractor.tryExtractXlsx(bytes);
      if (x == null) {
        throw DepositExtractionException(
          'The Excel file was opened, but no employee table with name and deposit columns was found in any worksheet.',
        );
      }
      return x;
    }
    if (type == 'csv') {
      final x = DepositExtractor.tryExtractCsv(bytes);
      if (x == null) {
        throw DepositExtractionException(
          'The CSV file was read, but no employee table with name and deposit columns was found.',
        );
      }
      return x;
    }
    if (type == 'xls') {
      DepositExtraction? x;
      try {
        x = DepositExtractor.tryExtractXls(bytes);
      } catch (e) {
        throw DepositExtractionException(
          'The .xls file could not be opened (${_clip(e.toString())}). If it is password-protected or very old, open it in Excel and Save As .xlsx.',
        );
      }
      if (x == null) {
        throw DepositExtractionException(
          'The .xls file was opened, but no employee table with Employee Name and Outstanding Deposit_Today columns was found in any sheet.',
        );
      }
      return x;
    }
    if (type == 'docx') {
      throw DepositExtractionException(
        'Word documents are not supported. Export the table to Excel (.xlsx) or CSV.',
      );
    }
    if (type == 'unknown') {
      throw DepositExtractionException(
        'The saved file format is not recognised. Upload an Excel (.xlsx), CSV, PDF, or PNG/JPG picture.',
      );
    }
    // Pictures / PDFs cannot be machine-read without an AI key. Do NOT pretend
    // extraction succeeded: hand the manager an empty review sheet to key in
    // the rows from the saved document (authorized manual review workflow).
    final label = type == 'pdf' ? 'PDF' : 'picture';
    return DepositExtraction(
      rows: [DepositDraftRow()],
      manualEntryRequired: true,
      notes: [
        'This $label was saved securely and was not read as an Excel workbook. Automatic reading of a $label is not available, so enter each employee row exactly as shown in the document.',
      ],
    );
  }

  /// Saves the customer-level source rows against the active report.
  Future<Map<String, dynamic>> saveCustomerRows({
    required String reportId,
    required List<DepositCustomerRow> rows,
  }) async {
    final r = await _c.rpc(
      'dep_save_customer_rows',
      params: {
        ..._auth,
        'p_report_id': reportId,
        'p_rows': rows.map((e) => e.toRpc()).toList(),
      },
    );
    return Map<String, dynamic>.from(r as Map);
  }

  /// Customer rows of the LATEST active report of the manager's branch,
  /// optionally for ONE employee by Employee ID. Returns {report, rows}.
  Future<Map<String, dynamic>> activeCustomerRows({
    String? employeeStaffId,
  }) async {
    final r = await _c.rpc(
      'dep_active_customer_rows',
      params: {..._auth, 'p_employee_staff_id': employeeStaffId},
    );
    return Map<String, dynamic>.from(r as Map);
  }

  /// Every customer mapped to ONE employee in the latest active report of the
  /// manager's branch. Matched by normalized Employee ID, falling back to the
  /// normalized employee name. Returns {report, rows, matched_by}.
  Future<Map<String, dynamic>> employeeCustomers({
    String? employeeStaffId,
    String? employeeName,
  }) async {
    final r = await _c.rpc(
      'dep_employee_customers',
      params: {
        ..._auth,
        'p_employee_staff_id': employeeStaffId,
        'p_employee_name': employeeName,
      },
    );
    return Map<String, dynamic>.from(r as Map);
  }

  /// Saves reviewed rows against the existing ACTIVE report. Employees are
  /// matched server-side inside the manager's own branch.
  Future<Map<String, dynamic>> saveActiveRows({
    required String reportId,
    required List<DepositDraftRow> rows,
    DateTime? performanceDate,
  }) async {
    final r = await _c.rpc(
      'dep_save_active_rows',
      params: {
        ..._auth,
        'p_report_id': reportId,
        'p_performance_date': performanceDate?.toIso8601String().substring(
          0,
          10,
        ),
        'p_baseline_date': null,
        'p_rows': rows.map((e) => e.toRpc()).toList(),
      },
    );
    return Map<String, dynamic>.from(r as Map);
  }
}

class DepositExtractionException implements Exception {
  final String message;
  DepositExtractionException(this.message);
  @override
  String toString() => message;
}
