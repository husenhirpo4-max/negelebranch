import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' show Rect, Size;

import 'package:archive/archive.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as sfpdf;
import 'package:syncfusion_flutter_xlsio/xlsio.dart' as xlsio;

/// The exact 15 source columns, in source order. [numeric] columns are written
/// as real numbers in Excel; every value keeps its source text and sign.
class DepExportColumn {
  final String title;
  final String key;
  final bool numeric;
  const DepExportColumn(this.title, this.key, {this.numeric = false});
}

const List<DepExportColumn> kDepExportColumns = [
  DepExportColumn('Employee ID', 'employee_staff_id'),
  DepExportColumn('Employee Name', 'employee_name'),
  DepExportColumn('Position', 'position_raw'),
  DepExportColumn('Branch', 'branch_raw'),
  DepExportColumn('Account Number', 'account_number'),
  DepExportColumn('Customer_Name', 'customer_name'),
  DepExportColumn('Customer_Contact', 'customer_contact'),
  DepExportColumn(
    'Outstanding Deposit-Yesterday',
    'yesterday_deposit',
    numeric: true,
  ),
  DepExportColumn('Outstanding Deposit_Today', 'deposit_today', numeric: true),
  DepExportColumn(
    'Deposit Difference Today_vs_Yesterday',
    'diff_vs_yesterday',
    numeric: true,
  ),
  DepExportColumn('Account Junebalance', 'june30_balance', numeric: true),
  DepExportColumn(
    'Deposit Difference Today_vs_June30',
    'diff_vs_june30',
    numeric: true,
  ),
  DepExportColumn(
    'AccountBalance AtMonthEnd',
    'month_end_balance',
    numeric: true,
  ),
  DepExportColumn('Target Plan', 'target_plan', numeric: true),
  DepExportColumn('Date', 'row_date'),
];

/// Builds xlsx / pdf / docx files from already-formatted string cells.
/// [rows] are lists of 15 strings (display text, source values preserved).
class DepositExport {
  static const xlsxMime =
      'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
  static const docxMime =
      'application/vnd.openxmlformats-officedocument.wordprocessingml.document';
  static const pdfMime = 'application/pdf';

  static double? _num(String s) {
    final t = s.replaceAll(',', '').trim();
    if (t.isEmpty) return null;
    return double.tryParse(t);
  }

  // ── Excel ────────────────────────────────────────────────────────────────
  static Uint8List buildXlsx({
    required List<List<String>> rows,
    required String title,
    required List<String> infoLines,
    List<DepExportColumn>? columns,
    String sheetName = 'Deposit Performance',
  }) {
    final cols = columns ?? kDepExportColumns;
    final wb = xlsio.Workbook();
    final sheet = wb.worksheets[0];
    sheet.name = sheetName;
    var r = 1;
    sheet.getRangeByIndex(r, 1).setText(title);
    sheet.getRangeByIndex(r, 1).cellStyle.bold = true;
    sheet.getRangeByIndex(r, 1).cellStyle.fontSize = 14;
    r++;
    for (final l in infoLines) {
      sheet.getRangeByIndex(r, 1).setText(l);
      r++;
    }
    r++;
    for (var c = 0; c < cols.length; c++) {
      final cell = sheet.getRangeByIndex(r, c + 1);
      cell.setText(cols[c].title);
      cell.cellStyle.bold = true;
      cell.cellStyle.backColor = '#26399A';
      cell.cellStyle.fontColor = '#FFFFFF';
      cell.cellStyle.wrapText = true;
    }
    r++;
    for (final row in rows) {
      for (var c = 0; c < cols.length; c++) {
        final cell = sheet.getRangeByIndex(r, c + 1);
        final v = c < row.length ? row[c] : '';
        final col = cols[c];
        final n = col.numeric ? _num(v) : null;
        if (n != null) {
          cell.setNumber(n);
          cell.numberFormat = '#,##0.00;[Red]-#,##0.00';
        } else {
          // Text keeps leading zeros of IDs / account numbers exactly.
          cell.setText(v);
        }
      }
      r++;
    }
    for (var c = 1; c <= cols.length; c++) {
      sheet.autoFitColumn(c);
    }
    final bytes = Uint8List.fromList(wb.saveAsStream());
    wb.dispose();
    return bytes;
  }

  // ── PDF ──────────────────────────────────────────────────────────────────
  static Future<Uint8List> buildPdf({
    required List<List<String>> rows,
    required String title,
    required List<String> infoLines,
    List<DepExportColumn>? columns,
    List<double>? columnWidths,
  }) async {
    final cols = columns ?? kDepExportColumns;
    final custom = columns != null;
    final doc = sfpdf.PdfDocument();
    doc.pageSettings.orientation = sfpdf.PdfPageOrientation.landscape;
    doc.pageSettings.size = custom
        ? const Size(842, 595) // A4 landscape for the compact summary
        : const Size(1587, 1122); // A2 landscape
    doc.pageSettings.margins.all = 24;

    final page = doc.pages.add();
    final titleFont = sfpdf.PdfStandardFont(
      sfpdf.PdfFontFamily.helvetica,
      16,
      style: sfpdf.PdfFontStyle.bold,
    );
    final infoFont = sfpdf.PdfStandardFont(sfpdf.PdfFontFamily.helvetica, 9);
    final clientW = page.getClientSize().width;
    var y = 0.0;
    page.graphics.drawString(
      title,
      titleFont,
      bounds: Rect.fromLTWH(0, y, clientW, 22),
    );
    y += 24;
    for (final l in infoLines) {
      page.graphics.drawString(
        l,
        infoFont,
        bounds: Rect.fromLTWH(0, y, clientW, 14),
      );
      y += 13;
    }
    y += 8;

    final grid = sfpdf.PdfGrid();
    grid.columns.add(count: cols.length);
    grid.style.cellPadding = sfpdf.PdfPaddings(
      left: 3,
      right: 3,
      top: 3,
      bottom: 3,
    );
    grid.style.font = sfpdf.PdfStandardFont(sfpdf.PdfFontFamily.helvetica, 7.5);
    grid.repeatHeader = true;

    const defaultWidths = <double>[
      70,
      110,
      110,
      70,
      100,
      130,
      90,
      110,
      110,
      120,
      100,
      120,
      110,
      90,
      70,
    ];
    final widths = columnWidths ?? defaultWidths;
    final total = widths.fold<double>(0, (a, b) => a + b);
    for (var i = 0; i < widths.length; i++) {
      grid.columns[i].width = widths[i] / total * clientW;
    }

    grid.headers.add(1);
    final header = grid.headers[0];
    for (var c = 0; c < cols.length; c++) {
      header.cells[c].value = cols[c].title;
      header.cells[c].style.backgroundBrush = sfpdf.PdfSolidBrush(
        sfpdf.PdfColor(38, 57, 154),
      );
      header.cells[c].style.textBrush = sfpdf.PdfBrushes.white;
      header.cells[c].style.font = sfpdf.PdfStandardFont(
        sfpdf.PdfFontFamily.helvetica,
        7.5,
        style: sfpdf.PdfFontStyle.bold,
      );
    }

    for (final row in rows) {
      final gr = grid.rows.add();
      for (var c = 0; c < cols.length; c++) {
        final v = c < row.length ? row[c] : '';
        gr.cells[c].value = v;
        if (cols[c].numeric) {
          gr.cells[c].stringFormat = sfpdf.PdfStringFormat(
            alignment: sfpdf.PdfTextAlignment.right,
          );
          if (v.trim().startsWith('-')) {
            gr.cells[c].style.textBrush = sfpdf.PdfSolidBrush(
              sfpdf.PdfColor(211, 47, 47),
            );
          }
        }
      }
    }

    grid.draw(
      page: page,
      bounds: Rect.fromLTWH(0, y, 0, 0),
      format: sfpdf.PdfLayoutFormat(
        layoutType: sfpdf.PdfLayoutType.paginate,
        breakType: sfpdf.PdfLayoutBreakType.fitElement,
      ),
    );

    // Page numbers on every page.
    final numFont = sfpdf.PdfStandardFont(sfpdf.PdfFontFamily.helvetica, 8);
    final count = doc.pages.count;
    for (var i = 0; i < count; i++) {
      final p = doc.pages[i];
      p.graphics.drawString(
        'Page ${i + 1} of $count',
        numFont,
        bounds: Rect.fromLTWH(
          0,
          p.getClientSize().height - 12,
          p.getClientSize().width,
          12,
        ),
        format: sfpdf.PdfStringFormat(alignment: sfpdf.PdfTextAlignment.right),
      );
    }

    final bytes = Uint8List.fromList(await doc.save());
    doc.dispose();
    return bytes;
  }

  // ── Word (.docx) ─────────────────────────────────────────────────────────
  static String _esc(String s) => s
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;')
      // Strip characters that are illegal in XML 1.0.
      .replaceAll(RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F]'), '');

  static String _cell(
    String text,
    int width, {
    bool header = false,
    bool right = false,
    bool negative = false,
  }) {
    final shade = header
        ? '<w:shd w:val="clear" w:color="auto" w:fill="26399A"/>'
        : '';
    final color = header
        ? '<w:color w:val="FFFFFF"/>'
        : (negative ? '<w:color w:val="D32F2F"/>' : '');
    final bold = header ? '<w:b/>' : '';
    final jc = right ? '<w:jc w:val="right"/>' : '';
    return '<w:tc><w:tcPr><w:tcW w:w="$width" w:type="dxa"/>$shade</w:tcPr>'
        '<w:p><w:pPr><w:spacing w:before="20" w:after="20"/>$jc</w:pPr>'
        '<w:r><w:rPr>$bold$color<w:sz w:val="14"/></w:rPr>'
        '<w:t xml:space="preserve">${_esc(text)}</w:t></w:r></w:p></w:tc>';
  }

  static Uint8List buildDocx({
    required List<List<String>> rows,
    required String title,
    required List<String> infoLines,
    List<DepExportColumn>? columns,
    List<int>? columnWidths,
  }) {
    final cols = columns ?? kDepExportColumns;
    // A3 landscape: 23811 x 16838 twips, 700 margins -> 22411 usable width.
    const defaultWidths = <int>[
      1100,
      1800,
      1800,
      1100,
      1600,
      2100,
      1400,
      1700,
      1700,
      1900,
      1600,
      1900,
      1700,
      1400,
      1000,
    ];
    final widths = columnWidths ?? defaultWidths;
    final sb = StringBuffer();
    sb.write(
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:body>',
    );
    sb.write(
      '<w:p><w:r><w:rPr><w:b/><w:sz w:val="32"/></w:rPr>'
      '<w:t xml:space="preserve">${_esc(title)}</w:t></w:r></w:p>',
    );
    for (final l in infoLines) {
      sb.write(
        '<w:p><w:r><w:rPr><w:sz w:val="18"/></w:rPr>'
        '<w:t xml:space="preserve">${_esc(l)}</w:t></w:r></w:p>',
      );
    }
    sb.write(
      '<w:tbl><w:tblPr><w:tblW w:w="0" w:type="auto"/>'
      '<w:tblBorders>'
      '<w:top w:val="single" w:sz="4" w:space="0" w:color="BFC5D9"/>'
      '<w:left w:val="single" w:sz="4" w:space="0" w:color="BFC5D9"/>'
      '<w:bottom w:val="single" w:sz="4" w:space="0" w:color="BFC5D9"/>'
      '<w:right w:val="single" w:sz="4" w:space="0" w:color="BFC5D9"/>'
      '<w:insideH w:val="single" w:sz="4" w:space="0" w:color="BFC5D9"/>'
      '<w:insideV w:val="single" w:sz="4" w:space="0" w:color="BFC5D9"/>'
      '</w:tblBorders><w:tblLayout w:type="fixed"/></w:tblPr><w:tblGrid>',
    );
    for (final w in widths) {
      sb.write('<w:gridCol w:w="$w"/>');
    }
    sb.write('</w:tblGrid>');
    // Header row repeats on every page.
    sb.write('<w:tr><w:trPr><w:cantSplit/><w:tblHeader/></w:trPr>');
    for (var c = 0; c < cols.length; c++) {
      sb.write(_cell(cols[c].title, widths[c], header: true));
    }
    sb.write('</w:tr>');
    for (final row in rows) {
      sb.write('<w:tr><w:trPr><w:cantSplit/></w:trPr>');
      for (var c = 0; c < cols.length; c++) {
        final v = c < row.length ? row[c] : '';
        final num = cols[c].numeric;
        sb.write(
          _cell(
            v,
            widths[c],
            right: num,
            negative: num && v.trim().startsWith('-'),
          ),
        );
      }
      sb.write('</w:tr>');
    }
    sb.write('</w:tbl>');
    sb.write(
      '<w:sectPr><w:pgSz w:w="23811" w:h="16838" w:orient="landscape"/>'
      '<w:pgMar w:top="700" w:right="700" w:bottom="700" w:left="700" '
      'w:header="400" w:footer="400" w:gutter="0"/></w:sectPr>',
    );
    sb.write('</w:body></w:document>');

    const contentTypes =
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
        '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
        '<Default Extension="xml" ContentType="application/xml"/>'
        '<Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>'
        '</Types>';
    const rels =
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>'
        '</Relationships>';

    final archive = Archive();
    void add(String name, String content) {
      final data = utf8.encode(content);
      archive.addFile(ArchiveFile(name, data.length, data));
    }

    add('[Content_Types].xml', contentTypes);
    add('_rels/.rels', rels);
    add('word/document.xml', sb.toString());
    final out = ZipEncoder().encode(archive);
    return Uint8List.fromList(out);
  }
}
