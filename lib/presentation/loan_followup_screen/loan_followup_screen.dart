import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:syncfusion_flutter_xlsio/xlsio.dart' as xlsio;

enum RepaymentMode {
  monthly('Monthly', 1),
  quarterly('Quarterly', 3),
  semiAnnual('Semi-Annual', 6),
  annual('Annual', 12);

  const RepaymentMode(this.label, this.months);
  final String label;
  final int months;

  static RepaymentMode fromString(String? raw) {
    final v = (raw ?? '').trim().toLowerCase();
    if (v.contains('quart') || v == '3m' || v == 'q') {
      return RepaymentMode.quarterly;
    }
    if (v.contains('semi') || v.contains('half') || v == '6m') {
      return RepaymentMode.semiAnnual;
    }
    if (v.contains('year') || v.contains('ann') || v == '12m' || v == 'y') {
      return RepaymentMode.annual;
    }
    return RepaymentMode.monthly;
  }
}

enum LoanBucket {
  normal('Normal'),
  pass('Pass'),
  specialMention('Special Mention'),
  npl('NPL');

  const LoanBucket(this.label);
  final String label;
}

class LoanFollowupRecord {
  LoanFollowupRecord({
    required this.id,
    required this.customerName,
    required this.accountNumber,
    required this.disbursementDate,
    required this.repaymentMode,
    this.repaidCount = 0,
    this.outstandingAmount = 0,
    this.officerName = '',
    this.lastRepaidDate,
  });

  final String id;
  final String customerName;
  final String accountNumber;
  final DateTime disbursementDate;
  final RepaymentMode repaymentMode;
  int repaidCount;
  double outstandingAmount;
  final String officerName;
  DateTime? lastRepaidDate;

  /// Advances from the original disbursement date by (repaidCount + 1) periods.
  DateTime nextDueDate() {
    final totalMonths = repaymentMode.months * (repaidCount + 1);
    return _addMonthsClamped(disbursementDate, totalMonths);
  }

  /// Positive = days until due; 0 = due today; negative = days overdue.
  int daysUntilDue(DateTime today) {
    final d0 = DateTime(today.year, today.month, today.day);
    final due = nextDueDate();
    final dDue = DateTime(due.year, due.month, due.day);
    return dDue.difference(d0).inDays;
  }

  LoanBucket bucket(DateTime today) {
    final delta = daysUntilDue(today);
    if (delta > 0) {
      return LoanBucket.normal;
    }
    final overdueDays = delta.abs();
    if (overdueDays <= 30) {
      return LoanBucket.pass;
    }
    if (overdueDays <= 89) {
      return LoanBucket.specialMention;
    }
    return LoanBucket.npl;
  }

  void markRepaid(DateTime today) {
    repaidCount += 1;
    lastRepaidDate = today;
  }

  static DateTime _addMonthsClamped(DateTime anchor, int monthsToAdd) {
    final yearOffset = (anchor.month - 1 + monthsToAdd) ~/ 12;
    final targetYear = anchor.year + yearOffset;
    final targetMonth = ((anchor.month - 1 + monthsToAdd) % 12) + 1;
    final lastDayOfTargetMonth = DateTime(targetYear, targetMonth + 1, 0).day;
    final clampedDay =
        anchor.day > lastDayOfTargetMonth ? lastDayOfTargetMonth : anchor.day;
    return DateTime(targetYear, targetMonth, clampedDay);
  }
}

class LoanFollowupScreen extends StatefulWidget {
  const LoanFollowupScreen({super.key});

  @override
  State<LoanFollowupScreen> createState() => _LoanFollowupScreenState();
}

class _LoanFollowupScreenState extends State<LoanFollowupScreen> {
  static const Color _navy = Color(0xFF1B2A74);
  static const Color _orange = Color(0xFFF37021);
  static const Color _bg = Color(0xFFEEF1F8);

  final List<LoanFollowupRecord> _loans = [];
  LoanBucket? _selectedFilter;
  String _searchQuery = '';
  String _statusMessage =
      'Upload an Excel (.xlsx) or CSV file with disbursement date and repayment mode.';

  DateTime get _today {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }

  List<LoanFollowupRecord> get _filteredLoans {
    final q = _searchQuery.trim().toLowerCase();
    return _loans.where((loan) {
      final matchesBucket =
          _selectedFilter == null || loan.bucket(_today) == _selectedFilter;
      final matchesQuery = q.isEmpty ||
          loan.customerName.toLowerCase().contains(q) ||
          loan.accountNumber.toLowerCase().contains(q) ||
          loan.officerName.toLowerCase().contains(q);
      return matchesBucket && matchesQuery;
    }).toList();
  }

  int _countFor(LoanBucket b) =>
      _loans.where((loan) => loan.bucket(_today) == b).length;

  Future<void> _importSpreadsheet() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['xlsx', 'csv', 'txt'],
      withData: true,
    );
    if (result == null || result.files.isEmpty) return;

    final file = result.files.first;
    final bytes = file.bytes;
    if (bytes == null) return;

    try {
      List<List<String>> rows;
      if (file.extension?.toLowerCase() == 'xlsx') {
        rows = _parseXlsxRows(bytes);
      } else {
        rows = _parseCsvRows(utf8.decode(bytes, allowMalformed: true));
      }

      if (rows.length < 2) {
        setState(() {
          _statusMessage = 'No data rows found in ${file.name}.';
        });
        return;
      }

      final parsed = _mapRowsToLoans(rows);
      setState(() {
        _loans
          ..clear()
          ..addAll(parsed);
        _statusMessage =
            'Loaded ${parsed.length} loans from ${file.name}.';
      });
    } catch (e) {
      setState(() {
        _statusMessage = 'Could not read ${file.name}: $e';
      });
    }
  }

  List<List<String>> _parseXlsxRows(Uint8List bytes) {
    final workbook = xlsio.Workbook();
    // Syncfusion Workbook opens from bytes via import/open when needed;
    // for broad compatibility across versions, parse XML sheet entries from zip.
    workbook.dispose();
    return _parseXlsxZip(bytes);
  }

  /// Lightweight XLSX parser reading sharedStrings + worksheet1 rows without extra packages.
  List<List<String>> _parseXlsxZip(Uint8List bytes) {
    // Locate ZIP local file headers ("PK\x03\x04")
    final entries = <String, Uint8List>{};
    var offset = 0;
    while (offset + 30 <= bytes.length) {
      if (bytes[offset] != 0x50 ||
          bytes[offset + 1] != 0x4B ||
          bytes[offset + 2] != 0x03 ||
          bytes[offset + 3] != 0x04) {
        break;
      }
      final compression = bytes[offset + 8] | (bytes[offset + 9] << 8);
      final compSize = bytes[offset + 18] |
          (bytes[offset + 19] << 8) |
          (bytes[offset + 20] << 16) |
          (bytes[offset + 21] << 24);
      final nameLen = bytes[offset + 26] | (bytes[offset + 27] << 8);
      final extraLen = bytes[offset + 28] | (bytes[offset + 29] << 8);
      final nameStart = offset + 30;
      final nameEnd = nameStart + nameLen;
      if (nameEnd + compSize > bytes.length) break;
      final name = utf8.decode(bytes.sublist(nameStart, nameEnd), allowMalformed: true);
      final dataStart = nameEnd + extraLen;
      final dataEnd = dataStart + compSize;
      if (compression == 0 && dataEnd <= bytes.length) {
        entries[name] = bytes.sublist(dataStart, dataEnd);
      }
      offset = dataEnd;
    }

    final sharedStrings = <String>[];
    final ssBytes = entries['xl/sharedStrings.xml'];
    if (ssBytes != null) {
      final ssXml = utf8.decode(ssBytes, allowMalformed: true);
      final tMatches = RegExp(r'<t[^>]*>([\s\S]*?)</t>').allMatches(ssXml);
      for (final m in tMatches) {
        sharedStrings.add(_unescapeXml(m.group(1) ?? ''));
      }
    }

    final sheetBytes =
        entries['xl/worksheets/sheet1.xml'] ??
        entries.entries
            .firstWhere(
              (e) => e.key.startsWith('xl/worksheets/sheet') && e.key.endsWith('.xml'),
              orElse: () => MapEntry('', Uint8List(0)),
            )
            .value;

    if (sheetBytes.isEmpty) {
      throw const FormatException(
        'Worksheet XML not found (save .xlsx uncompressed or export as .csv).',
      );
    }

    final sheetXml = utf8.decode(sheetBytes, allowMalformed: true);
    final rowMatches = RegExp(r'<row[^>]*>([\s\S]*?)</row>').allMatches(sheetXml);
    final out = <List<String>>[];

    for (final rowMatch in rowMatches) {
      final rowXml = rowMatch.group(1) ?? '';
      final cellMatches = RegExp(r'<c([^>]*)>([\s\S]*?)</c>').allMatches(rowXml);
      final cells = <String>[];
      for (final cellMatch in cellMatches) {
        final attrs = cellMatch.group(1) ?? '';
        final body = cellMatch.group(2) ?? '';
        final isShared = RegExp(r'''t=["']s["']''').hasMatch(attrs);
        final vMatch = RegExp(r'<v[^>]*>([\s\S]*?)</v>').firstMatch(body);
        var val = _unescapeXml(vMatch?.group(1) ?? '');
        if (isShared) {
          final idx = int.tryParse(val);
          if (idx != null && idx >= 0 && idx < sharedStrings.length) {
            val = sharedStrings[idx];
          }
        }
        cells.add(val.trim());
      }
      if (cells.any((c) => c.isNotEmpty)) {
        out.add(cells);
      }
    }
    return out;
  }

  static String _unescapeXml(String input) => input
      .replaceAll('&amp;', '&')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&apos;', "'");

  List<List<String>> _parseCsvRows(String content) {
    final lines = const LineSplitter().convert(content);
    return lines
        .where((line) => line.trim().isNotEmpty)
        .map((line) => line.split(',').map((cell) => cell.trim()).toList())
        .toList();
  }

  List<LoanFollowupRecord> _mapRowsToLoans(List<List<String>> rows) {
    final headers = rows.first.map((h) => h.toLowerCase().trim()).toList();
    int findCol(List<String> candidates, int fallback) {
      for (var i = 0; i < headers.length; i++) {
        for (final c in candidates) {
          if (headers[i].contains(c)) return i;
        }
      }
      return fallback;
    }

    final colCustomer = findCol(['customer', 'borrower', 'name'], 0);
    final colAccount = findCol(['account', 'loan', 'id', 'acct'], 1);
    final colDisbursed = findCol(['disburs', 'start', 'date'], 2);
    final colMode = findCol(['mode', 'repay', 'freq', 'period'], 3);
    final colRepaid = findCol(['repaid', 'paid', 'installment'], 4);
    final colAmount = findCol(['balance', 'amount', 'outstand', 'principal'], 5);
    final colOfficer = findCol(['officer', 'staff', 'employee', 'rm'], 6);

    final out = <LoanFollowupRecord>[];
    for (var i = 1; i < rows.length; i++) {
      final r = rows[i];
      String cellAt(int idx) => (idx >= 0 && idx < r.length) ? r[idx] : '';

      final customer = cellAt(colCustomer);
      final account = cellAt(colAccount);
      final rawDate = cellAt(colDisbursed);
      final disbDate = _parseFlexibleDate(rawDate) ?? _today;
      final mode = RepaymentMode.fromString(cellAt(colMode));
      final repaid = int.tryParse(cellAt(colRepaid)) ?? 0;
      final amount = double.tryParse(
            cellAt(colAmount).replaceAll(RegExp(r'[^0-9.-]'), ''),
          ) ??
          0;
      final officer = cellAt(colOfficer);

      if (customer.isEmpty && account.isEmpty) continue;

      out.add(
        LoanFollowupRecord(
          id: 'loan-$i-${account.isEmpty ? customer : account}',
          customerName: customer.isEmpty ? 'Unknown Customer' : customer,
          accountNumber: account.isEmpty ? 'LN-$i' : account,
          disbursementDate: disbDate,
          repaymentMode: mode,
          repaidCount: repaid < 0 ? 0 : repaid,
          outstandingAmount: amount,
          officerName: officer,
        ),
      );
    }
    return out;
  }

  DateTime? _parseFlexibleDate(String raw) {
    final s = raw.trim();
    if (s.isEmpty) return null;

    // Excel serial date number (days since 1899-12-30)
    final serial = double.tryParse(s);
    if (serial != null && serial > 20000 && serial < 90000) {
      return DateTime(1899, 12, 30).add(Duration(days: serial.round()));
    }

    final iso = DateTime.tryParse(s);
    if (iso != null) return DateTime(iso.year, iso.month, iso.day);

    final parts = s.split(RegExp(r'[/\-.]'));
    if (parts.length == 3) {
      final a = int.tryParse(parts[0]);
      final b = int.tryParse(parts[1]);
      final c = int.tryParse(parts[2]);
      if (a != null && b != null && c != null) {
        if (parts[0].length == 4) {
          return DateTime(a, b, c);
        }
        final year = c < 100 ? 2000 + c : c;
        // Support DD/MM/YYYY and MM/DD/YYYY
        if (b > 12 && a <= 12) return DateTime(year, a, b);
        return DateTime(year, b, a);
      }
    }
    return null;
  }

  String _formatDate(DateTime d) {
    final mm = d.month.toString().padLeft(2, '0');
    final dd = d.day.toString().padLeft(2, '0');
    return '${d.year}-$mm-$dd';
  }

  Color _bucketColor(LoanBucket b) {
    switch (b) {
      case LoanBucket.normal:
        return const Color(0xFF1B7A43);
      case LoanBucket.pass:
        return const Color(0xFF1E6BB8);
      case LoanBucket.specialMention:
        return _orange;
      case LoanBucket.npl:
        return const Color(0xFFC62828);
    }
  }

  String _countdownText(LoanFollowupRecord loan) {
    final delta = loan.daysUntilDue(_today);
    if (delta > 0) {
      return '$delta day${delta == 1 ? '' : 's'} until repayment';
    }
    if (delta == 0) {
      return 'Repayment due today';
    }
    return '${delta.abs()} day${delta.abs() == 1 ? '' : 's'} overdue';
  }

  @override
  Widget build(BuildContext context) {
    final today = _today;
    final visible = _filteredLoans;

    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: _navy,
        foregroundColor: Colors.white,
        title: Text(
          'Loan Followup',
          style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w800),
        ),
        actions: [
          TextButton.icon(
            onPressed: _importSpreadsheet,
            icon: const Icon(Icons.upload_file_rounded, color: Colors.white),
            label: const Text(
              'Upload Sheet',
              style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  _statusMessage,
                  style: const TextStyle(fontSize: 12.5, color: Colors.black87),
                ),
                const SizedBox(height: 10),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _filterChip(null, 'All (${_loans.length})'),
                      const SizedBox(width: 8),
                      _filterChip(
                        LoanBucket.normal,
                        'Normal (${_countFor(LoanBucket.normal)})',
                      ),
                      const SizedBox(width: 8),
                      _filterChip(
                        LoanBucket.pass,
                        'Pass 0-30d (${_countFor(LoanBucket.pass)})',
                      ),
                      const SizedBox(width: 8),
                      _filterChip(
                        LoanBucket.specialMention,
                        'Special Mention 31-89d (${_countFor(LoanBucket.specialMention)})',
                      ),
                      const SizedBox(width: 8),
                      _filterChip(
                        LoanBucket.npl,
                        'NPL 90d+ (${_countFor(LoanBucket.npl)})',
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  onChanged: (v) => setState(() => _searchQuery = v),
                  decoration: InputDecoration(
                    hintText: 'Search customer, loan/account ID, or officer...',
                    prefixIcon: const Icon(Icons.search_rounded),
                    isDense: true,
                    filled: true,
                    fillColor: _bg,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: visible.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.account_balance_wallet_outlined,
                            size: 48,
                            color: _navy,
                          ),
                          const SizedBox(height: 12),
                          const Text(
                            'No loan records match the current view. Tap "Upload Sheet" to import your Excel or CSV file.',
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 14),
                          ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: _orange,
                              foregroundColor: Colors.white,
                            ),
                            onPressed: _importSpreadsheet,
                            icon: const Icon(Icons.upload_file_rounded),
                            label: const Text('Upload Excel / CSV'),
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.all(12),
                    itemCount: visible.length,
                    itemBuilder: (context, index) {
                      final loan = visible[index];
                      final b = loan.bucket(today);
                      final due = loan.nextDueDate();
                      final badgeColor = _bucketColor(b);

                      return Card(
                        margin: const EdgeInsets.only(bottom: 10),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      '${loan.customerName} (${loan.accountNumber})',
                                      style: GoogleFonts.plusJakartaSans(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w800,
                                        color: _navy,
                                      ),
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: badgeColor.withValues(alpha: 0.14),
                                      borderRadius: BorderRadius.circular(20),
                                      border: Border.all(color: badgeColor),
                                    ),
                                    child: Text(
                                      b.label,
                                      style: TextStyle(
                                        color: badgeColor,
                                        fontWeight: FontWeight.w800,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'Disbursed: ${_formatDate(loan.disbursementDate)}  •  Mode: ${loan.repaymentMode.label}  •  Paid cycles: ${loan.repaidCount}',
                                style: const TextStyle(fontSize: 12.5),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Next Due: ${_formatDate(due)}  •  ${_countdownText(loan)}',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: badgeColor,
                                ),
                              ),
                              const Divider(height: 18),
                              Row(
                                children: [
                                  Checkbox(
                                    value: false,
                                    activeColor: _orange,
                                    onChanged: (_) {
                                      setState(() {
                                        loan.markRepaid(today);
                                        _statusMessage =
                                            'Marked repayment #${loan.repaidCount} for ${loan.customerName}. Next due: ${_formatDate(loan.nextDueDate())}.';
                                      });
                                    },
                                  ),
                                  Expanded(
                                    child: GestureDetector(
                                      onTap: () {
                                        setState(() {
                                          loan.markRepaid(today);
                                          _statusMessage =
                                              'Marked repayment #${loan.repaidCount} for ${loan.customerName}. Next due: ${_formatDate(loan.nextDueDate())}.';
                                        });
                                      },
                                      child: const Text(
                                        'Tick as Repaid (advances to next cycle from disbursement date)',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w600,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _filterChip(LoanBucket? bucket, String label) {
    final active = _selectedFilter == bucket;
    return ChoiceChip(
      label: Text(label),
      selected: active,
      selectedColor: _navy,
      labelStyle: TextStyle(
        color: active ? Colors.white : Colors.black87,
        fontWeight: FontWeight.w700,
        fontSize: 12,
      ),
      onSelected: (_) => setState(() => _selectedFilter = bucket),
    );
  }
}
