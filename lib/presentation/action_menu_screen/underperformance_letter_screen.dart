import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';

import '../../services/supabase_service.dart';
import '../../theme/app_theme.dart';
import './widgets/letter_card_widget.dart';
import './signature_capture_screen.dart';
import './signature_utils.dart';
import 'letter_io_stub.dart' if (dart.library.io) 'letter_io_helper.dart';
import 'letter_web_download_stub.dart'
    if (dart.library.js_interop) 'letter_web_download.dart';

class UnderperformanceLetterScreen extends StatefulWidget {
  /// The letter type to issue. Defaults to 'underperformance_reminder'.
  final String letterType;
  const UnderperformanceLetterScreen({
    super.key,
    this.letterType = 'underperformance_reminder',
  });

  @override
  State<UnderperformanceLetterScreen> createState() =>
      _UnderperformanceLetterScreenState();
}

class _UnderperformanceLetterScreenState
    extends State<UnderperformanceLetterScreen> {
  bool _showPreview = false;
  bool _isSubmitting = false;
  bool _submitted = false;

  bool _isExporting = false;

  DateTime _selectedDate = DateTime.now();
  DateTime? _fromDate;
  DateTime? _toDate;

  List<Map<String, dynamic>> _employees = [];
  bool _loadingEmployees = true;

  Map<String, dynamic>? _selectedToEmployee;

  Uint8List? _signatureBytes;
  String? _persistedSignatureUrl;
  String? _submittedLetterId;
  int _reminderNumber = 1;

  /// Branch manager contact info loaded from Supabase
  Map<String, String> _managerContact = {};

  final _user = SupabaseService.instance.currentUser;
  final GlobalKey _letterKey = GlobalKey();

  String get _letterType => widget.letterType;

  String get _screenTitle {
    switch (_letterType) {
      case 'failure_to_submit_report':
        return 'Failure to Submit Report';
      case 'false_reports':
        return 'False Reports Reminder';
      case 'low_engagement':
        return 'Low Engagement Reminder';
      default:
        return 'Underperformance Reminder';
    }
  }

  String get _subjectBase {
    switch (_letterType) {
      case 'failure_to_submit_report':
        return 'Reminder on Failure to Submit Report on Time';
      case 'false_reports':
        return 'Reminder on Repeated Submission of Inaccurate or False Reports';
      case 'low_engagement':
        return 'Reminder on Low Daily Activity and Engagement';
      default:
        return 'Reminder on Underperformance During the Current Month';
    }
  }

  String get _subjectWithNumber {
    final prefix = LetterCard.reminderPrefix(_reminderNumber);
    return '${prefix}Reminder on ${_subjectBase.replaceFirst('Reminder on ', '')}';
  }

  bool get _needsDateRange => _letterType == 'underperformance_reminder';

  @override
  void initState() {
    super.initState();
    _loadEmployees();
    _loadDefaultSignatureIfHussienh();
    _loadManagerContact();
  }

  /// Load branch manager contact info for the current branch.
  Future<void> _loadManagerContact() async {
    final branch = _user?.branch ?? '';
    if (branch.isEmpty) return;
    try {
      final contact = await SupabaseService.instance.getBranchManagerContact(
        branch,
      );
      if (mounted) setState(() => _managerContact = contact);
    } catch (e) {
      debugPrint('_loadManagerContact error: $e');
    }
  }

  /// Auto-load hussienh's default signature when the user is hussienh.
  /// This pre-fills the signature field so hussienh doesn't need to sign manually.
  /// hussienh can still replace it by tapping the signature field and re-signing.
  Future<void> _loadDefaultSignatureIfHussienh() async {
    final user = _user;
    if (user == null) return;
    if (!user.isSuperAdmin) return; // Only for hussienh (super_admin)
    try {
      final bytes = await SignatureUtils.loadHussienHDefaultSignature();
      if (bytes != null && mounted) {
        setState(() => _signatureBytes = bytes);
      }
    } catch (e) {
      debugPrint('_loadDefaultSignatureIfHussienh error: $e');
    }
  }

  Future<void> _loadEmployees() async {
    final emps = await SupabaseService.instance.getBranchEmployeesForLetters();
    if (mounted) {
      setState(() {
        _employees = emps;
        _loadingEmployees = false;
      });
    }
  }

  Future<void> _updateReminderNumber() async {
    if (_selectedToEmployee == null) return;
    final empId = _selectedToEmployee!['id']?.toString() ?? '';
    if (empId.isEmpty) return;
    final num = await SupabaseService.instance.getReminderNumber(
      toEmployeeId: empId,
      letterType: _letterType,
      branch: _branch,
    );
    if (mounted) setState(() => _reminderNumber = num);
  }

  String get _branch => _user?.branch ?? '';
  String get _managerName => _user?.fullName ?? '';

  List<String> get _ccList {
    if (_selectedToEmployee == null) return [];
    final toId = _selectedToEmployee!['id']?.toString() ?? '';
    return _employees
        .where((e) => e['id']?.toString() != toId)
        .map((e) => e['full_name']?.toString() ?? '')
        .where((n) => n.isNotEmpty)
        .toList();
  }

  String _formatDate(DateTime d) {
    const months = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];
    return '${d.day} ${months[d.month - 1]} ${d.year}';
  }

  String _formatDateKey(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  void _onPreview() {
    if (_selectedToEmployee == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please select the recipient (To) employee.'),
          backgroundColor: Color(0xFFE65100),
        ),
      );
      return;
    }
    if (_needsDateRange && _fromDate == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please select the From Date.'),
          backgroundColor: Color(0xFFE65100),
        ),
      );
      return;
    }
    if (_needsDateRange && _toDate == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please select the To Date.'),
          backgroundColor: Color(0xFFE65100),
        ),
      );
      return;
    }
    if (_needsDateRange && _fromDate!.isAfter(_toDate!)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('From Date cannot be later than To Date.'),
          backgroundColor: Color(0xFFE65100),
        ),
      );
      return;
    }
    if (_signatureBytes == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Please add your signature before previewing the letter.',
          ),
          backgroundColor: Color(0xFFE65100),
        ),
      );
      return;
    }
    setState(() => _showPreview = true);
  }

  Future<void> _onSubmit() async {
    if (_isSubmitting || _submitted) return;
    if (_selectedToEmployee == null) return;
    if (_signatureBytes == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Signature is required before submission.'),
          backgroundColor: Color(0xFFE65100),
        ),
      );
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      // Step 1: Upload signature to Supabase Storage
      String? signatureUrl;
      String? signaturePath;
      try {
        final result = await SupabaseService.instance.uploadLetterSignature(
          signatureBytes: _signatureBytes!,
          letterType: _letterType,
          managerUsername: _user?.username ?? 'manager',
        );
        signatureUrl = result['url'];
        signaturePath = result['path'];
      } catch (e) {
        debugPrint('Signature upload error: $e');
        if (mounted) {
          setState(() => _isSubmitting = false);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Signature could not be saved. Please sign again and retry.',
              ),
              backgroundColor: Color(0xFFE65100),
            ),
          );
        }
        return;
      }

      // Step 2: Submit letter with signature reference
      final letterId = await SupabaseService.instance.submitBranchLetterV2(
        letterType: _letterType,
        letterDate: _formatDateKey(_selectedDate),
        branch: _branch,
        letterContent: _buildLetterContent(),
        toEmployeeId: _selectedToEmployee!['id']?.toString(),
        toEmployeeName: _selectedToEmployee!['full_name']?.toString(),
        signatureUrl: signatureUrl,
        signatureStoragePath: signaturePath,
        fromDate: _fromDate != null ? _formatDateKey(_fromDate!) : null,
        toDate: _toDate != null ? _formatDateKey(_toDate!) : null,
      );

      if (mounted) {
        setState(() {
          _submitted = true;
          _isSubmitting = false;
          _submittedLetterId = letterId;
          _persistedSignatureUrl = signatureUrl;
        });
        _showSuccessDialog();
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSubmitting = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Error: ${e.toString().replaceAll('Exception: ', '')}',
            ),
            backgroundColor: AppTheme.error,
          ),
        );
      }
    }
  }

  String _buildLetterContent() {
    final toName = _selectedToEmployee?['full_name']?.toString() ?? '';
    final fromStr = _fromDate != null ? _formatDate(_fromDate!) : '';
    final toStr = _toDate != null ? _formatDate(_toDate!) : '';
    return 'Date: ${_formatDate(_selectedDate)}\nTo: $toName\nBranch: $_branch\nFrom: $fromStr\nTo Date: $toStr\n\nSubject: $_subjectWithNumber\n\n$_letterType';
  }

  void _showSuccessDialog() {
    final toName = _selectedToEmployee?['full_name']?.toString() ?? '';
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            const Icon(
              Icons.check_circle_rounded,
              color: Color(0xFF2E7D32),
              size: 28,
            ),
            const SizedBox(width: 8),
            Text(
              'Letter Sent',
              style: GoogleFonts.notoSerif(fontWeight: FontWeight.w700),
            ),
          ],
        ),
        content: Text(
          '$_screenTitle has been successfully submitted.\n\nTo: $toName\nCC: ${_ccList.length} other employee(s) + Area Manager',
          style: GoogleFonts.notoSerif(fontSize: 14),
        ),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF2E7D32),
            ),
            child: Text(
              'Done',
              style: GoogleFonts.notoSerif(color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }

  /// Get the effective signature bytes for export.
  Future<Uint8List?> _getSignatureBytesForExport() async {
    if (_persistedSignatureUrl != null && _persistedSignatureUrl!.isNotEmpty) {
      try {
        final bytes = await SupabaseService.instance.downloadSignatureBytes(
          _persistedSignatureUrl!,
        );
        if (bytes != null && bytes.isNotEmpty) return bytes;
      } catch (e) {
        debugPrint('Failed to load persisted signature: $e');
      }
    }
    return _signatureBytes;
  }

  Future<Uint8List?> _generatePng() async {
    try {
      return await Future.any([
        _doPngGeneration(),
        Future.delayed(const Duration(seconds: 45), () => null),
      ]);
    } catch (e) {
      debugPrint('PNG generation error: $e');
      return null;
    }
  }

  Future<Uint8List?> _doPngGeneration() async {
    const double scale = 3.0; // High-resolution A4 for iOS/Android
    const double pageW = 595.0 * scale;
    const double pageH = 842.0 * scale;
    const double marginL = 56.0 * scale;
    const double marginR = 56.0 * scale;
    const double marginT = 24.0 * scale;
    final double contentWidth = pageW - marginL - marginR;

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder, Rect.fromLTWH(0, 0, pageW, pageH));

    canvas.drawRect(
      Rect.fromLTWH(0, 0, pageW, pageH),
      Paint()..color = Colors.white,
    );

    double y = marginT;

    // ── Logo — top-right corner, correct aspect ratio ─────────────────────
    try {
      final logoData = await rootBundle.load(
        'assets/images/FBA53F37-6FC6-4BFB-AD5B-8C1E7017227C-1786557022560.jpg',
      );
      final codec = await ui.instantiateImageCodec(
        logoData.buffer.asUint8List(),
      );
      final frame = await codec.getNextFrame();
      final logoImg = frame.image;
      // Maintain aspect ratio: target width 234pt (30% larger than 180pt), scale to 3x
      const double logoTargetW = 234.0 * scale;
      final double aspectRatio = logoImg.width / logoImg.height;
      final double logoTargetH = logoTargetW / aspectRatio;
      // Position at top-right with right margin
      final double logoX = pageW - marginR - logoTargetW;
      canvas.drawImageRect(
        logoImg,
        Rect.fromLTWH(
          0,
          0,
          logoImg.width.toDouble(),
          logoImg.height.toDouble(),
        ),
        Rect.fromLTWH(logoX, y, logoTargetW, logoTargetH),
        Paint()..filterQuality = FilterQuality.high,
      );
      y += logoTargetH + (4 * scale);
    } catch (e) {
      debugPrint('Logo load error: $e');
      y += (76 * scale);
    }

    // ── INTER OFFICE MEMO ─────────────────────────────────────────────────
    final memoParagraph = _buildParagraph(
      'INTER OFFICE MEMO',
      fontSize: 13 * scale,
      bold: true,
      width: contentWidth,
      align: TextAlign.center,
    );
    canvas.drawParagraph(memoParagraph, Offset(marginL, y));
    y += memoParagraph.height + (12 * scale);

    // ── Field rows ────────────────────────────────────────────────────────
    final toName = _selectedToEmployee?['full_name']?.toString() ?? '';
    y = _drawFieldRow(
      canvas,
      marginL,
      y,
      contentWidth,
      scale,
      'Date:',
      _formatDate(_selectedDate),
    );
    y += 8 * scale;
    y = _drawFieldRow(canvas, marginL, y, contentWidth, scale, 'To:', toName);
    y += 8 * scale;
    y = _drawFieldRow(
      canvas,
      marginL,
      y,
      contentWidth,
      scale,
      'Branch:',
      _branch,
    );
    y += 18 * scale;

    // ── Subject ───────────────────────────────────────────────────────────
    y = _drawSubject(
      canvas,
      marginL,
      y,
      contentWidth,
      scale,
      'Subject: $_subjectWithNumber',
    );
    y += 14 * scale;

    // ── Body paragraphs ───────────────────────────────────────────────────
    final fromDisplay = _fromDate != null
        ? _formatDate(_fromDate!)
        : '_____________';
    final toDisplay = _toDate != null ? _formatDate(_toDate!) : '_____________';

    y = _drawBodyText(
      canvas,
      marginL,
      y,
      contentWidth,
      scale,
      'This letter is issued to formally bring to your attention the underperformance observed from date $fromDisplay to $toDisplay in relation to your assigned responsibilities and expected performance targets.',
    );
    y += 8 * scale;

    y = _drawBodyText(
      canvas,
      marginL,
      y,
      contentWidth,
      scale,
      'Based on the performance results recorded during this period, your achievement in the assigned key performance areas has remained below the expected level. This requires your immediate attention, particularly considering the remaining working days of the month and the importance of achieving the Branch\'s monthly objectives.',
    );
    y += 8 * scale;

    y = _drawBodyText(
      canvas,
      marginL,
      y,
      contentWidth,
      scale,
      'You are therefore advised to take immediate corrective measures, strengthen your daily activities, and give particular attention to the areas where performance gaps have been identified. You are expected to make every reasonable effort to improve your performance and demonstrate measurable progress before the end of the month.',
    );
    y += 8 * scale;

    y = _drawBodyText(
      canvas,
      marginL,
      y,
      contentWidth,
      scale,
      'Particular attention should be given to:',
    );
    y += 8 * scale;

    final listItems = [
      'Strengthening deposit and resource mobilization efforts;',
      'Following up existing customers and identifying new business opportunities;',
      'Actively working on Digital Channel (DC) acquisition, activation, and utilization;',
      'Maintaining consistent and productive daily activities and reporting; and',
      'Taking timely corrective action to address the identified performance gaps.',
    ];
    for (int i = 0; i < listItems.length; i++) {
      y = _drawNumberedItem(
        canvas,
        marginL,
        y,
        contentWidth,
        scale,
        i + 1,
        listItems[i],
      );
      y += 4 * scale;
    }
    y += 4 * scale;

    y = _drawBodyText(
      canvas,
      marginL,
      y,
      contentWidth,
      scale,
      'Your performance will be closely monitored during the remaining days of the month. You are expected to demonstrate immediate and sustained improvement and make every effort to achieve your assigned targets.',
    );
    y += 8 * scale;

    y = _drawBodyText(
      canvas,
      marginL,
      y,
      contentWidth,
      scale,
      'We believe that through increased commitment, proper customer follow-up, focused business development activities, active engagement in Digital Channel activities, and effective utilization of the remaining working days, the identified performance gap can be substantially improved.',
    );
    y += 8 * scale;

    y = _drawBodyText(
      canvas,
      marginL,
      y,
      contentWidth,
      scale,
      'Your immediate attention, commitment, and cooperation are highly expected.',
      bold: true,
    );
    y += 20 * scale;

    // ── Stamp + Signature ─────────────────────────────────────────────────
    const double stampSize = 100.0 * scale;
    const double sigW = 140.0 * scale;
    const double sigH = 65.0 * scale;
    const double overlapPt = 28.0 * scale;

    try {
      final stampData = await rootBundle.load(
        'assets/images/804E5BE2-C11C-4951-A960-378171D8FBA3-1786560276235.jpg',
      );
      final codec = await ui.instantiateImageCodec(
        stampData.buffer.asUint8List(),
        targetWidth: stampSize.toInt(),
        targetHeight: stampSize.toInt(),
      );
      final frame = await codec.getNextFrame();
      canvas.drawImageRect(
        frame.image,
        Rect.fromLTWH(
          0,
          0,
          frame.image.width.toDouble(),
          frame.image.height.toDouble(),
        ),
        Rect.fromLTWH(marginL, y, stampSize, stampSize),
        Paint()..filterQuality = FilterQuality.high,
      );
    } catch (e) {
      debugPrint('Stamp load error: $e');
    }

    // Draw signature — use persisted signature if available
    final sigBytes = await _getSignatureBytesForExport();
    if (sigBytes != null) {
      try {
        final codec = await ui.instantiateImageCodec(sigBytes);
        final frame = await codec.getNextFrame();
        final sigX = marginL + stampSize - overlapPt;
        final sigY = y + stampSize * 0.35;
        canvas.drawImageRect(
          frame.image,
          Rect.fromLTWH(
            0,
            0,
            frame.image.width.toDouble(),
            frame.image.height.toDouble(),
          ),
          Rect.fromLTWH(sigX, sigY, sigW, sigH),
          Paint()
            ..filterQuality = FilterQuality.high
            ..isAntiAlias = true,
        );
      } catch (e) {
        debugPrint('Signature load error: $e');
      }
    }

    y += stampSize + (6 * scale);

    final branchShort = _branch.replaceAll(' Branch', '');
    final namePara = _buildParagraph(
      _managerName.isNotEmpty ? _managerName : 'Branch Manager',
      fontSize: 12 * scale,
      bold: true,
      width: contentWidth,
    );
    canvas.drawParagraph(namePara, Offset(marginL, y));
    y += namePara.height + (2 * scale);

    final desPara = _buildParagraph(
      'Manager, ${branchShort.isNotEmpty ? branchShort : 'Branch'} Branch',
      fontSize: 11.5 * scale,
      width: contentWidth,
    );
    canvas.drawParagraph(desPara, Offset(marginL, y));
    y += desPara.height + (2 * scale);

    final bankPara = _buildParagraph(
      'Awash Bank',
      fontSize: 11.5 * scale,
      width: contentWidth,
    );
    canvas.drawParagraph(bankPara, Offset(marginL, y));
    y += bankPara.height + (8 * scale);

    // ── Manager Contact Footer ────────────────────────────────────────────
    final addr = _managerContact['manager_address'] ?? '';
    final phone = _managerContact['manager_phone'] ?? '';
    final email = _managerContact['manager_email'] ?? '';
    if (addr.isNotEmpty || phone.isNotEmpty || email.isNotEmpty) {
      // Separator line
      canvas.drawLine(
        Offset(marginL, y),
        Offset(pageW - marginR, y),
        Paint()
          ..color = const Color(0xFF1A1A1A)
          ..strokeWidth = 0.8 * scale,
      );
      y += 4 * scale;
      final contactColor = const Color(0xFF555555);
      if (addr.isNotEmpty) {
        final p = _buildParagraph(
          '📍 $addr',
          fontSize: 10 * scale,
          width: contentWidth,
          color: contactColor,
        );
        canvas.drawParagraph(p, Offset(marginL, y));
        y += p.height + 2 * scale;
      }
      if (phone.isNotEmpty) {
        final p = _buildParagraph(
          '📞 $phone',
          fontSize: 10 * scale,
          width: contentWidth,
          color: contactColor,
        );
        canvas.drawParagraph(p, Offset(marginL, y));
        y += p.height + 2 * scale;
      }
      if (email.isNotEmpty) {
        final p = _buildParagraph(
          '✉ $email',
          fontSize: 10 * scale,
          width: contentWidth,
          color: contactColor,
        );
        canvas.drawParagraph(p, Offset(marginL, y));
      }
    }

    final picture = recorder.endRecording();
    final img = await picture.toImage(pageW.toInt(), pageH.toInt());
    final byteData = await img.toByteData(format: ui.ImageByteFormat.png);
    if (byteData == null) return null;
    return byteData.buffer.asUint8List();
  }

  // ── Canvas drawing helpers ──────────────────────────────────────────────

  ui.Paragraph _buildParagraph(
    String text, {
    required double fontSize,
    required double width,
    bool bold = false,
    TextAlign align = TextAlign.left,
    Color color = const Color(0xFF1A1A1A),
  }) {
    final builder =
        ui.ParagraphBuilder(
            ui.ParagraphStyle(
              textAlign: align,
              fontFamily: 'serif',
              fontSize: fontSize,
              fontWeight: bold ? FontWeight.bold : FontWeight.normal,
            ),
          )
          ..pushStyle(ui.TextStyle(color: color))
          ..addText(text);
    return builder.build()..layout(ui.ParagraphConstraints(width: width));
  }

  double _drawFieldRow(
    Canvas canvas,
    double x,
    double y,
    double contentWidth,
    double scale,
    String label,
    String value,
  ) {
    final labelPara = _buildParagraph(
      label,
      fontSize: 12 * scale,
      bold: true,
      width: contentWidth,
    );
    canvas.drawParagraph(labelPara, Offset(x, y));
    final labelW = labelPara.maxIntrinsicWidth + 6 * scale;
    final valuePara = _buildParagraph(
      value.isNotEmpty ? value : ' ',
      fontSize: 12 * scale,
      width: contentWidth - labelW,
    );
    canvas.drawParagraph(valuePara, Offset(x + labelW, y));
    final underlineY = y + valuePara.height + 1 * scale;
    final underlineW = valuePara.maxIntrinsicWidth + 4 * scale;
    canvas.drawLine(
      Offset(x + labelW, underlineY),
      Offset(x + labelW + underlineW, underlineY),
      Paint()
        ..color = const Color(0xFF1A1A1A)
        ..strokeWidth = 0.8 * scale,
    );
    return y + labelPara.height;
  }

  double _drawSubject(
    Canvas canvas,
    double x,
    double y,
    double contentWidth,
    double scale,
    String text,
  ) {
    final colonIdx = text.indexOf(': ');
    final prefix = colonIdx >= 0 ? text.substring(0, colonIdx + 2) : '';
    final rest = colonIdx >= 0 ? text.substring(colonIdx + 2) : text;
    final prefixPara = _buildParagraph(
      prefix,
      fontSize: 12 * scale,
      bold: true,
      width: contentWidth,
    );
    canvas.drawParagraph(prefixPara, Offset(x, y));
    final prefixW = prefixPara.maxIntrinsicWidth;
    final restPara = _buildParagraph(
      rest,
      fontSize: 12 * scale,
      bold: true,
      width: contentWidth - prefixW,
    );
    canvas.drawParagraph(restPara, Offset(x + prefixW, y));
    final underlineY = y + restPara.height + 1 * scale;
    canvas.drawLine(
      Offset(x + prefixW, underlineY),
      Offset(x + prefixW + restPara.maxIntrinsicWidth, underlineY),
      Paint()
        ..color = const Color(0xFF1A1A1A)
        ..strokeWidth = 0.8 * scale,
    );
    return y + restPara.height;
  }

  double _drawBodyText(
    Canvas canvas,
    double x,
    double y,
    double contentWidth,
    double scale,
    String text, {
    bool bold = false,
  }) {
    final para = _buildParagraph(
      text,
      fontSize: 11.5 * scale,
      bold: bold,
      width: contentWidth,
    );
    canvas.drawParagraph(para, Offset(x, y));
    return y + para.height;
  }

  double _drawNumberedItem(
    Canvas canvas,
    double x,
    double y,
    double contentWidth,
    double scale,
    int number,
    String text,
  ) {
    final numText = '$number.  ';
    final numPara = _buildParagraph(
      numText,
      fontSize: 11.5 * scale,
      bold: true,
      width: 30 * scale,
    );
    canvas.drawParagraph(numPara, Offset(x + 12 * scale, y));
    final numW = numPara.maxIntrinsicWidth;
    final textPara = _buildParagraph(
      text,
      fontSize: 11.5 * scale,
      bold: true,
      width: contentWidth - numW - 12 * scale,
    );
    canvas.drawParagraph(textPara, Offset(x + 12 * scale + numW, y));
    return y + textPara.height;
  }

  // ── PDF generation ─────────────────────────────────────────────────────

  Future<Uint8List> _generatePdf() async {
    final document = PdfDocument();
    document.pageSettings.size = PdfPageSize.a4;
    document.pageSettings.margins.all = 0;
    final page = document.pages.add();
    final graphics = page.graphics;
    final pageWidth = page.getClientSize().width;
    final pageHeight = page.getClientSize().height;

    final marginL = 56.0;
    final marginR = 56.0;
    final marginT = 24.0;
    final contentWidth = pageWidth - marginL - marginR;

    final black = PdfColor(26, 26, 26);

    graphics.drawRectangle(
      brush: PdfSolidBrush(PdfColor(255, 255, 255)),
      bounds: Rect.fromLTWH(0, 0, pageWidth, pageHeight),
    );

    const double logoTargetW = 234.0; // 30% larger than original 180pt
    double y = marginT;
    try {
      final ByteData logoData = await rootBundle.load(
        'assets/images/FBA53F37-6FC6-4BFB-AD5B-8C1E7017227C-1786557022560.jpg',
      );
      final Uint8List logoBytes = logoData.buffer.asUint8List();
      final PdfBitmap logoBitmap = PdfBitmap(logoBytes);
      // Maintain aspect ratio
      final double aspectRatio = logoBitmap.width / logoBitmap.height;
      final double logoH = logoTargetW / aspectRatio;
      // Position at top-right with right margin
      final double logoX = pageWidth - marginR - logoTargetW;
      graphics.drawImage(
        logoBitmap,
        Rect.fromLTWH(logoX, y, logoTargetW, logoH),
      );
      y = marginT + logoH + 4;
    } catch (e) {
      debugPrint('Failed to load logo image for PDF: $e');
      y = marginT + 76;
    }

    final memoFont = PdfStandardFont(
      PdfFontFamily.timesRoman,
      13,
      style: PdfFontStyle.bold,
    );
    graphics.drawString(
      'INTER OFFICE MEMO',
      memoFont,
      brush: PdfSolidBrush(black),
      bounds: Rect.fromLTWH(marginL, y, contentWidth, 22),
      format: PdfStringFormat(alignment: PdfTextAlignment.center),
    );
    y += 26;

    final boldFont = PdfStandardFont(
      PdfFontFamily.timesRoman,
      12,
      style: PdfFontStyle.bold,
    );
    final regularFont = PdfStandardFont(PdfFontFamily.timesRoman, 12);
    final toName = _selectedToEmployee?['full_name']?.toString() ?? '';

    _drawFieldLine(
      graphics,
      marginL,
      y,
      contentWidth,
      'Date:',
      _formatDate(_selectedDate),
      boldFont,
      regularFont,
      black,
    );
    y += 20;
    _drawFieldLine(
      graphics,
      marginL,
      y,
      contentWidth,
      'To:',
      toName,
      boldFont,
      regularFont,
      black,
    );
    y += 20;
    _drawFieldLine(
      graphics,
      marginL,
      y,
      contentWidth,
      'Branch:',
      _branch,
      boldFont,
      regularFont,
      black,
    );
    y += 26;

    final subjectFont = PdfStandardFont(
      PdfFontFamily.timesRoman,
      12,
      style: PdfFontStyle.bold,
      multiStyle: [PdfFontStyle.underline],
    );
    final subjectLabel = PdfStandardFont(
      PdfFontFamily.timesRoman,
      12,
      style: PdfFontStyle.bold,
    );
    graphics.drawString(
      'Subject: ',
      subjectLabel,
      brush: PdfSolidBrush(black),
      bounds: Rect.fromLTWH(marginL, y, 60, 16),
    );
    graphics.drawString(
      _subjectWithNumber
              .replaceFirst('Subject: ', '')
              .replaceFirst('Reminder on ', '')
              .isEmpty
          ? _subjectWithNumber
          : _subjectWithNumber.replaceFirst('Subject: ', ''),
      subjectFont,
      brush: PdfSolidBrush(black),
      bounds: Rect.fromLTWH(marginL + 58, y, contentWidth - 58, 16),
    );
    y += 22;

    final bodyFont = PdfStandardFont(PdfFontFamily.timesRoman, 11);
    final bodyBold = PdfStandardFont(
      PdfFontFamily.timesRoman,
      11,
      style: PdfFontStyle.bold,
    );
    final bodyFormat = PdfStringFormat(
      alignment: PdfTextAlignment.justify,
      lineSpacing: 3,
    );

    final fromDisplay = _fromDate != null
        ? _formatDate(_fromDate!)
        : '_____________';
    final toDisplay = _toDate != null ? _formatDate(_toDate!) : '_____________';

    y = _drawBodyParagraph(
      graphics,
      marginL,
      y,
      contentWidth,
      pageHeight,
      'This letter is issued to formally bring to your attention the underperformance observed from date $fromDisplay to $toDisplay in relation to your assigned responsibilities and expected performance targets.',
      bodyFont,
      black,
      bodyFormat,
    );
    y += 8;

    y = _drawBodyParagraph(
      graphics,
      marginL,
      y,
      contentWidth,
      pageHeight,
      'Based on the performance results recorded during this period, your achievement in the assigned key performance areas has remained below the expected level. This requires your immediate attention, particularly considering the remaining working days of the month and the importance of achieving the Branch\'s monthly objectives.',
      bodyFont,
      black,
      bodyFormat,
    );
    y += 8;

    y = _drawBodyParagraph(
      graphics,
      marginL,
      y,
      contentWidth,
      pageHeight,
      'You are therefore advised to take immediate corrective measures, strengthen your daily activities, and give particular attention to the areas where performance gaps have been identified. You are expected to make every reasonable effort to improve your performance and demonstrate measurable progress before the end of the month.',
      bodyFont,
      black,
      bodyFormat,
    );
    y += 8;

    y = _drawBodyParagraph(
      graphics,
      marginL,
      y,
      contentWidth,
      pageHeight,
      'Particular attention should be given to:',
      bodyFont,
      black,
      bodyFormat,
    );
    y += 8;

    final listItems = [
      'Strengthening deposit and resource mobilization efforts;',
      'Following up existing customers and identifying new business opportunities;',
      'Actively working on Digital Channel (DC) acquisition, activation, and utilization;',
      'Maintaining consistent and productive daily activities and reporting; and',
      'Taking timely corrective action to address the identified performance gaps.',
    ];
    for (int i = 0; i < listItems.length; i++) {
      final numSize = bodyBold.measureString('${i + 1}.  ');
      graphics.drawString(
        '${i + 1}.  ',
        bodyBold,
        brush: PdfSolidBrush(black),
        bounds: Rect.fromLTWH(marginL + 12, y, numSize.width, 16),
      );
      final itemSize = bodyBold.measureString(
        listItems[i],
        layoutArea: Size(contentWidth - 28, 100),
      );
      graphics.drawString(
        listItems[i],
        bodyBold,
        brush: PdfSolidBrush(black),
        bounds: Rect.fromLTWH(
          marginL + 28,
          y,
          contentWidth - 28,
          itemSize.height + 4,
        ),
        format: bodyFormat,
      );
      y += itemSize.height + 8;
    }
    y += 4;

    y = _drawBodyParagraph(
      graphics,
      marginL,
      y,
      contentWidth,
      pageHeight,
      'Your performance will be closely monitored during the remaining days of the month. You are expected to demonstrate immediate and sustained improvement and make every effort to achieve your assigned targets.',
      bodyFont,
      black,
      bodyFormat,
    );
    y += 8;

    y = _drawBodyParagraph(
      graphics,
      marginL,
      y,
      contentWidth,
      pageHeight,
      'We believe that through increased commitment, proper customer follow-up, focused business development activities, active engagement in Digital Channel activities, and effective utilization of the remaining working days, the identified performance gap can be substantially improved.',
      bodyFont,
      black,
      bodyFormat,
    );
    y += 8;

    y = _drawBodyParagraph(
      graphics,
      marginL,
      y,
      contentWidth,
      pageHeight,
      'Your immediate attention, commitment, and cooperation are highly expected.',
      bodyBold,
      black,
      bodyFormat,
    );
    y += 20;

    final sigFont = PdfStandardFont(
      PdfFontFamily.timesRoman,
      12,
      style: PdfFontStyle.bold,
    );
    final sigRegular = PdfStandardFont(PdfFontFamily.timesRoman, 11);
    final branchShort = _branch.replaceAll(' Branch', '');

    double stampX = marginL;
    double stampY = y;
    const double stampSize = 100.0;
    const double sigW = 140.0;
    const double sigH = 65.0;
    const double overlapPt = 28.0;

    try {
      final ByteData stampData = await rootBundle.load(
        'assets/images/804E5BE2-C11C-4951-A960-378171D8FBA3-1786560276235.jpg',
      );
      final Uint8List stampBytes = stampData.buffer.asUint8List();
      final PdfBitmap stampBitmap = PdfBitmap(stampBytes);
      graphics.drawImage(
        stampBitmap,
        Rect.fromLTWH(stampX, stampY, stampSize, stampSize),
      );
    } catch (e) {
      debugPrint('Failed to load stamp image for PDF: $e');
      _drawStampPdf(graphics, stampX, stampY, stampSize);
    }

    // Use persisted signature for PDF export
    final sigBytes = await _getSignatureBytesForExport();
    if (sigBytes != null) {
      try {
        final PdfBitmap sigBitmap = PdfBitmap(sigBytes);
        final double sigX = stampX + stampSize - overlapPt;
        final double sigY = stampY + stampSize * 0.35;
        graphics.drawImage(sigBitmap, Rect.fromLTWH(sigX, sigY, sigW, sigH));
      } catch (e) {
        debugPrint('Failed to embed signature in PDF: $e');
      }
    }

    y += stampSize + 6;

    graphics.drawString(
      _managerName.isNotEmpty ? _managerName : 'Branch Manager',
      sigFont,
      brush: PdfSolidBrush(black),
      bounds: Rect.fromLTWH(marginL, y, contentWidth, 16),
    );
    y += 18;
    graphics.drawString(
      'Manager, $branchShort Branch',
      sigRegular,
      brush: PdfSolidBrush(black),
      bounds: Rect.fromLTWH(marginL, y, contentWidth, 14),
    );
    y += 16;
    graphics.drawString(
      'Awash Bank',
      sigRegular,
      brush: PdfSolidBrush(black),
      bounds: Rect.fromLTWH(marginL, y, contentWidth, 14),
    );
    y += 20;

    // ── Manager Contact Footer ────────────────────────────────────────────
    final addr = _managerContact['manager_address'] ?? '';
    final phone = _managerContact['manager_phone'] ?? '';
    final email = _managerContact['manager_email'] ?? '';
    if (addr.isNotEmpty || phone.isNotEmpty || email.isNotEmpty) {
      final contactFont = PdfStandardFont(PdfFontFamily.timesRoman, 9);
      final contactColor = PdfColor(85, 85, 85);
      graphics.drawLine(
        PdfPen(black, width: 0.5),
        Offset(marginL, y),
        Offset(pageWidth - marginR, y),
      );
      y += 4;
      if (addr.isNotEmpty) {
        graphics.drawString(
          addr,
          contactFont,
          brush: PdfSolidBrush(contactColor),
          bounds: Rect.fromLTWH(marginL, y, contentWidth, 12),
        );
        y += 12;
      }
      if (phone.isNotEmpty) {
        graphics.drawString(
          phone,
          contactFont,
          brush: PdfSolidBrush(contactColor),
          bounds: Rect.fromLTWH(marginL, y, contentWidth, 12),
        );
        y += 12;
      }
      if (email.isNotEmpty) {
        graphics.drawString(
          email,
          contactFont,
          brush: PdfSolidBrush(contactColor),
          bounds: Rect.fromLTWH(marginL, y, contentWidth, 12),
        );
      }
    }

    final bytes = Uint8List.fromList(await document.save());
    document.dispose();
    return bytes;
  }

  void _drawFieldLine(
    PdfGraphics g,
    double x,
    double y,
    double w,
    String label,
    String value,
    PdfFont boldFont,
    PdfFont regularFont,
    PdfColor color,
  ) {
    final labelSize = boldFont.measureString(label);
    g.drawString(
      label,
      boldFont,
      brush: PdfSolidBrush(color),
      bounds: Rect.fromLTWH(x, y, labelSize.width + 2, 16),
    );
    final valueX = x + labelSize.width + 6;
    final valueSize = regularFont.measureString(value.isNotEmpty ? value : ' ');
    final valueW = valueSize.width + 4;
    g.drawString(
      value,
      regularFont,
      brush: PdfSolidBrush(color),
      bounds: Rect.fromLTWH(valueX, y, valueW, 16),
    );
    g.drawLine(
      PdfPen(color, width: 0.6),
      Offset(valueX, y + 15),
      Offset(valueX + valueW, y + 15),
    );
  }

  double _drawBodyParagraph(
    PdfGraphics g,
    double x,
    double y,
    double w,
    double pageH,
    String text,
    PdfFont font,
    PdfColor color,
    PdfStringFormat fmt,
  ) {
    final size = font.measureString(text, layoutArea: Size(w, 400));
    g.drawString(
      text,
      font,
      brush: PdfSolidBrush(color),
      bounds: Rect.fromLTWH(x, y, w, size.height + 6),
      format: fmt,
    );
    return y + size.height + 6;
  }

  void _drawStampPdf(PdfGraphics g, double x, double y, double size) {
    final blue = PdfColor(26, 74, 138);
    final lightBlue = PdfColor(232, 240, 250);
    final center = Offset(x + size / 2, y + size / 2);
    final r = size / 2 - 1;

    g.drawEllipse(
      Rect.fromLTWH(x + 1, y + 1, size - 2, size - 2),
      brush: PdfSolidBrush(lightBlue),
    );
    g.drawEllipse(
      Rect.fromLTWH(x, y, size, size),
      pen: PdfPen(blue, width: 2.0),
    );
    g.drawEllipse(
      Rect.fromLTWH(x + 5, y + 5, size - 10, size - 10),
      pen: PdfPen(blue, width: 1.0),
    );

    final arcFont = PdfStandardFont(
      PdfFontFamily.helvetica,
      6,
      style: PdfFontStyle.bold,
    );
    const arcText = 'AWASH BANK S.C.';
    final arcR = r - 8;
    for (int i = 0; i < arcText.length; i++) {
      final angle = -math.pi / 2 - (arcText.length - 1) * 0.18 / 2 + i * 0.18;
      final cx = center.dx + arcR * math.cos(angle);
      final cy = center.dy + arcR * math.sin(angle);
      g.save();
      g.translateTransform(cx, cy);
      g.rotateTransform((angle + math.pi / 2) * 180 / math.pi);
      g.drawString(
        arcText[i],
        arcFont,
        brush: PdfSolidBrush(blue),
        bounds: Rect.fromLTWH(-3, -4, 8, 10),
      );
      g.restore();
    }

    final centerFont = PdfStandardFont(
      PdfFontFamily.helvetica,
      7,
      style: PdfFontStyle.bold,
    );
    g.drawString(
      'AwashBank',
      centerFont,
      brush: PdfSolidBrush(blue),
      bounds: Rect.fromLTWH(x + 4, center.dy + 4, size - 8, 10),
      format: PdfStringFormat(alignment: PdfTextAlignment.center),
    );

    final numFont = PdfStandardFont(
      PdfFontFamily.helvetica,
      8,
      style: PdfFontStyle.bold,
    );
    g.drawString(
      '76',
      numFont,
      brush: PdfSolidBrush(blue),
      bounds: Rect.fromLTWH(x + 4, center.dy + 14, size - 8, 12),
      format: PdfStringFormat(alignment: PdfTextAlignment.center),
    );
  }

  // ── Export actions ──────────────────────────────────────────────────────

  Future<void> _onDownloadPng() async {
    if (_isExporting) return;
    setState(() => _isExporting = true);
    try {
      final bytes = await _generatePng();
      if (bytes == null || bytes.isEmpty) {
        if (mounted) {
          _showExportError('Unable to generate PNG. Please try again.');
        }
        return;
      }
      final filename =
          'Underperformance_Reminder_${_branch.replaceAll(' ', '_')}_${_formatDateKey(_selectedDate)}.png';
      if (kIsWeb) {
        downloadBytesWeb(bytes, filename);
      } else {
        final dir = await getApplicationDocumentsDirectory();
        await saveFileIo('${dir.path}/$filename', bytes);
        if (mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text('PNG saved: $filename')));
        }
      }
    } catch (e) {
      debugPrint('PNG download error: $e');
      if (mounted) {
        _showExportError('Unable to generate the PNG. Please try again.');
      }
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  Future<void> _onSharePng() async {
    if (_isExporting) return;
    setState(() => _isExporting = true);
    try {
      final bytes = await _generatePng();
      if (bytes == null || bytes.isEmpty) {
        if (mounted) {
          _showExportError('Unable to generate PNG. Please try again.');
        }
        return;
      }
      final ts = DateTime.now().millisecondsSinceEpoch;
      final filename =
          'Underperformance_Reminder_${_branch.replaceAll(' ', '_')}_${_formatDateKey(_selectedDate)}_$ts.png';
      if (kIsWeb) {
        downloadBytesWeb(bytes, filename);
      } else {
        final dir = await getTemporaryDirectory();
        final path = '${dir.path}/$filename';
        await saveFileIo(path, bytes);
        // Ensure file is fully flushed/synced before invoking share sheet (critical on iOS)
        await Future.delayed(const Duration(milliseconds: 500));
        // Use XFile.fromData for maximum iOS reliability — bypasses file-path caching issues
        await Share.shareXFiles([
          XFile.fromData(bytes, name: filename, mimeType: 'image/png'),
        ], text: 'Underperformance Reminder - $_branch');
      }
    } catch (e) {
      debugPrint('PNG share error: $e');
      if (mounted) _showExportError('Unable to share PNG. Please try again.');
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  Future<void> _onDownloadPdf() async {
    if (_isExporting) return;
    setState(() => _isExporting = true);
    try {
      final pdfBytes = await _generatePdf();
      final filename =
          'Underperformance_Reminder_${_branch.replaceAll(' ', '_')}_${_formatDateKey(_selectedDate)}.pdf';
      if (kIsWeb) {
        downloadBytesWeb(pdfBytes, filename);
      } else {
        final dir = await getApplicationDocumentsDirectory();
        await saveFileIo('${dir.path}/$filename', pdfBytes);
        if (mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text('PDF saved: $filename')));
        }
      }
    } catch (e) {
      debugPrint('PDF download error: $e');
      if (mounted) {
        _showExportError('Unable to generate the PDF. Please try again.');
      }
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  Future<void> _onSharePdf() async {
    if (_isExporting) return;
    setState(() => _isExporting = true);
    try {
      final pdfBytes = await _generatePdf();
      final ts = DateTime.now().millisecondsSinceEpoch;
      final filename =
          'Underperformance_Reminder_${_branch.replaceAll(' ', '_')}_${_formatDateKey(_selectedDate)}_$ts.pdf';
      if (kIsWeb) {
        downloadBytesWeb(pdfBytes, filename);
      } else {
        final dir = await getTemporaryDirectory();
        final path = '${dir.path}/$filename';
        await saveFileIo(path, pdfBytes);
        // Ensure file is fully flushed/synced before invoking share sheet (critical on iOS)
        await Future.delayed(const Duration(milliseconds: 500));
        // Use XFile.fromData for maximum iOS reliability — bypasses file-path caching issues
        await Share.shareXFiles([
          XFile.fromData(pdfBytes, name: filename, mimeType: 'application/pdf'),
        ], text: 'Underperformance Reminder - $_branch');
      }
    } catch (e) {
      debugPrint('PDF share error: $e');
      if (mounted) _showExportError('Unable to share PDF. Please try again.');
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  void _showExportError(String message) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            const Icon(
              Icons.error_outline_rounded,
              color: Colors.red,
              size: 24,
            ),
            const SizedBox(width: 8),
            Text(
              'Export Failed',
              style: GoogleFonts.notoSerif(fontWeight: FontWeight.w700),
            ),
          ],
        ),
        content: Text(message, style: GoogleFonts.notoSerif(fontSize: 14)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(
              'OK',
              style: GoogleFonts.notoSerif(color: const Color(0xFFE65100)),
            ),
          ),
        ],
      ),
    );
  }

  bool get _isArsiNegele {
    final b = _branch.toLowerCase();
    return b.contains('arsi negele') ||
        b.contains('arsi-negele') ||
        b.contains('a/negele') ||
        b.contains('a.negele') ||
        b.contains('negele');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F5),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0A1628),
        title: Text(
          _showPreview ? 'Letter Preview' : _screenTitle,
          style: GoogleFonts.notoSerif(
            color: Colors.white,
            fontWeight: FontWeight.w700,
            fontSize: 18,
          ),
        ),
        iconTheme: const IconThemeData(color: Colors.white),
        leading: _showPreview
            ? IconButton(
                icon: const Icon(Icons.arrow_back),
                onPressed: () => setState(() => _showPreview = false),
              )
            : null,
      ),
      body: _showPreview ? _buildPreview() : _buildForm(),
    );
  }

  Widget _buildForm() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFFFF3E0),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFFFFCC80)),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.warning_amber_rounded,
                  color: Color(0xFFE65100),
                  size: 20,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    '$_screenTitle — Select one recipient (To). CC will be automatically set to all other branch employees + Area Manager.',
                    style: GoogleFonts.notoSerif(
                      fontSize: 12,
                      color: const Color(0xFFBF360C),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          _SectionLabel(label: 'Date'),
          const SizedBox(height: 8),
          InkWell(
            onTap: () async {
              final picked = await showDatePicker(
                context: context,
                initialDate: _selectedDate,
                firstDate: DateTime(2020),
                lastDate: DateTime(2030),
                builder: (ctx, child) => Theme(
                  data: Theme.of(ctx).copyWith(
                    colorScheme: const ColorScheme.light(
                      primary: Color(0xFFFF8C00),
                    ),
                  ),
                  child: child!,
                ),
              );
              if (picked != null) setState(() => _selectedDate = picked);
            },
            borderRadius: BorderRadius.circular(12),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFFFD699)),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.calendar_today_rounded,
                    color: Color(0xFFFF8C00),
                    size: 20,
                  ),
                  const SizedBox(width: 12),
                  Text(
                    _formatDate(_selectedDate),
                    style: GoogleFonts.notoSerif(
                      fontSize: 14,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  const Spacer(),
                  const Icon(
                    Icons.edit_rounded,
                    color: Color(0xFF9CA3AF),
                    size: 16,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          if (_needsDateRange) ...[
            _SectionLabel(label: 'From Date (Performance Period)'),
            const SizedBox(height: 8),
            InkWell(
              onTap: () async {
                final picked = await showDatePicker(
                  context: context,
                  initialDate: _fromDate ?? DateTime.now(),
                  firstDate: DateTime(2020),
                  lastDate: DateTime(2030),
                  builder: (ctx, child) => Theme(
                    data: Theme.of(ctx).copyWith(
                      colorScheme: const ColorScheme.light(
                        primary: Color(0xFFE65100),
                      ),
                    ),
                    child: child!,
                  ),
                );
                if (picked != null) {
                  setState(() {
                    _fromDate = picked;
                    if (_toDate != null && _toDate!.isBefore(picked)) {
                      _toDate = null;
                    }
                  });
                }
              },
              borderRadius: BorderRadius.circular(12),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: _fromDate != null
                        ? const Color(0xFFE65100)
                        : const Color(0xFFD1D5DB),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.date_range_rounded,
                      color: _fromDate != null
                          ? const Color(0xFFE65100)
                          : const Color(0xFF9CA3AF),
                      size: 20,
                    ),
                    const SizedBox(width: 12),
                    Text(
                      _fromDate != null
                          ? _formatDate(_fromDate!)
                          : 'Select From Date...',
                      style: GoogleFonts.notoSerif(
                        fontSize: 14,
                        color: _fromDate != null
                            ? AppTheme.textPrimary
                            : const Color(0xFF9CA3AF),
                      ),
                    ),
                    const Spacer(),
                    const Icon(
                      Icons.arrow_drop_down_rounded,
                      color: Color(0xFF9CA3AF),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            _SectionLabel(label: 'To Date (Performance Period)'),
            const SizedBox(height: 8),
            InkWell(
              onTap: () async {
                final picked = await showDatePicker(
                  context: context,
                  initialDate: _toDate ?? (_fromDate ?? DateTime.now()),
                  firstDate: _fromDate ?? DateTime(2020),
                  lastDate: DateTime(2030),
                  builder: (ctx, child) => Theme(
                    data: Theme.of(ctx).copyWith(
                      colorScheme: const ColorScheme.light(
                        primary: Color(0xFFE65100),
                      ),
                    ),
                    child: child!,
                  ),
                );
                if (picked != null) setState(() => _toDate = picked);
              },
              borderRadius: BorderRadius.circular(12),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: _toDate != null
                        ? const Color(0xFFE65100)
                        : const Color(0xFFD1D5DB),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.date_range_rounded,
                      color: _toDate != null
                          ? const Color(0xFFE65100)
                          : const Color(0xFF9CA3AF),
                      size: 20,
                    ),
                    const SizedBox(width: 12),
                    Text(
                      _toDate != null
                          ? _formatDate(_toDate!)
                          : 'Select To Date...',
                      style: GoogleFonts.notoSerif(
                        fontSize: 14,
                        color: _toDate != null
                            ? AppTheme.textPrimary
                            : const Color(0xFF9CA3AF),
                      ),
                    ),
                    const Spacer(),
                    const Icon(
                      Icons.arrow_drop_down_rounded,
                      color: Color(0xFF9CA3AF),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
          ], // end if (_needsDateRange)

          _SectionLabel(label: 'Branch'),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              color: const Color(0xFFF3F4F6),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFE5E7EB)),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.business_rounded,
                  color: Color(0xFF6B7280),
                  size: 20,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    _branch.isEmpty ? 'Branch not set' : _branch,
                    style: GoogleFonts.notoSerif(
                      fontSize: 14,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                ),
                const Icon(
                  Icons.lock_rounded,
                  color: Color(0xFF9CA3AF),
                  size: 16,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          _SectionLabel(label: 'To (Recipient)'),
          const SizedBox(height: 8),
          _loadingEmployees
              ? const Center(
                  child: CircularProgressIndicator(color: Color(0xFFFF8C00)),
                )
              : _employees.isEmpty
              ? Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF3E0),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFFFCC80)),
                  ),
                  child: Text(
                    'No employees found in $_branch.',
                    style: GoogleFonts.notoSerif(
                      fontSize: 13,
                      color: const Color(0xFFE65100),
                    ),
                  ),
                )
              : InkWell(
                  onTap: _showEmployeeSelector,
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: _selectedToEmployee != null
                            ? const Color(0xFFE65100)
                            : const Color(0xFFD1D5DB),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          _selectedToEmployee != null
                              ? Icons.person_rounded
                              : Icons.person_add_rounded,
                          color: _selectedToEmployee != null
                              ? const Color(0xFFE65100)
                              : const Color(0xFF9CA3AF),
                          size: 20,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            _selectedToEmployee != null
                                ? _selectedToEmployee!['full_name']
                                          ?.toString() ??
                                      ''
                                : 'Select recipient employee...',
                            style: GoogleFonts.notoSerif(
                              fontSize: 14,
                              color: _selectedToEmployee != null
                                  ? AppTheme.textPrimary
                                  : const Color(0xFF9CA3AF),
                            ),
                          ),
                        ),
                        const Icon(
                          Icons.arrow_drop_down_rounded,
                          color: Color(0xFF9CA3AF),
                        ),
                      ],
                    ),
                  ),
                ),
          const SizedBox(height: 16),

          if (_selectedToEmployee != null) ...[
            _SectionLabel(label: 'CC (Auto-generated)'),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFF0F4FF),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFBBCCEE)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.groups_rounded,
                        color: Color(0xFF1565C0),
                        size: 18,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '${_ccList.length} employee(s) + Area Manager',
                        style: GoogleFonts.notoSerif(
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                          color: const Color(0xFF1565C0),
                        ),
                      ),
                    ],
                  ),
                  if (_ccList.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    ..._ccList
                        .take(4)
                        .map(
                          (name) => Padding(
                            padding: const EdgeInsets.only(bottom: 3),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.person_outline_rounded,
                                  size: 13,
                                  color: Color(0xFF6B7280),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  name,
                                  style: GoogleFonts.notoSerif(
                                    fontSize: 12,
                                    color: AppTheme.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    if (_ccList.length > 4)
                      Text(
                        '+ ${_ccList.length - 4} more + Area Manager',
                        style: GoogleFonts.notoSerif(
                          fontSize: 11,
                          color: AppTheme.textMuted,
                        ),
                      ),
                    if (_ccList.length <= 4)
                      Text(
                        '+ Area Manager',
                        style: GoogleFonts.notoSerif(
                          fontSize: 11,
                          color: AppTheme.textMuted,
                        ),
                      ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 16),
          ],

          _SectionLabel(label: 'Manager Signature (Required)'),
          const SizedBox(height: 8),
          InkWell(
            onTap: _openSignaturePad,
            borderRadius: BorderRadius.circular(12),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: _signatureBytes != null
                      ? const Color(0xFF2E7D32)
                      : const Color(0xFFE65100),
                  width: _signatureBytes == null ? 1.5 : 1.0,
                ),
              ),
              child: _signatureBytes != null
                  ? Row(
                      children: [
                        Container(
                          width: 120,
                          height: 50,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            border: Border.all(color: const Color(0xFFE5E7EB)),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(6),
                            child: Image.memory(
                              _signatureBytes!,
                              fit: BoxFit.contain,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Signature captured ✓',
                                style: GoogleFonts.notoSerif(
                                  fontSize: 13,
                                  color: const Color(0xFF2E7D32),
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Tap to re-sign',
                                style: GoogleFonts.notoSerif(
                                  fontSize: 11,
                                  color: const Color(0xFF9CA3AF),
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const Icon(
                            Icons.refresh_rounded,
                            color: Color(0xFFFF8C00),
                          ),
                          onPressed: () =>
                              setState(() => _signatureBytes = null),
                          tooltip: 'Clear signature',
                        ),
                      ],
                    )
                  : Row(
                      children: [
                        const Icon(
                          Icons.draw_rounded,
                          color: Color(0xFFE65100),
                          size: 22,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'Tap to sign (required before preview)',
                            style: GoogleFonts.notoSerif(
                              fontSize: 14,
                              color: const Color(0xFFE65100),
                            ),
                          ),
                        ),
                        const Icon(
                          Icons.arrow_forward_ios_rounded,
                          color: Color(0xFF9CA3AF),
                          size: 14,
                        ),
                      ],
                    ),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: _onPreview,
              icon: const Icon(Icons.visibility_rounded, size: 18),
              label: Text(
                'Preview Letter',
                style: GoogleFonts.notoSerif(
                  fontWeight: FontWeight.w700,
                  fontSize: 15,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFE65100),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _openSignaturePad() async {
    final result = await Navigator.of(context).push<Uint8List>(
      MaterialPageRoute(
        builder: (_) => const SignatureCaptureScreen(),
        fullscreenDialog: true,
      ),
    );
    if (result != null && mounted) {
      // Apply quality enhancement to the newly captured signature
      final enhanced = await SignatureUtils.processSignatureImage(result);
      setState(() => _signatureBytes = enhanced ?? result);
    }
  }

  void _showEmployeeSelector() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => DraggableScrollableSheet(
        initialChildSize: 0.6,
        maxChildSize: 0.9,
        minChildSize: 0.4,
        expand: false,
        builder: (_, scrollCtrl) => Column(
          children: [
            Container(
              margin: const EdgeInsets.only(top: 12, bottom: 8),
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: const Color(0xFFD1D5DB),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
              child: Text(
                'Select Recipient (To)',
                style: GoogleFonts.notoSerif(
                  fontWeight: FontWeight.w700,
                  fontSize: 16,
                ),
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: ListView.builder(
                controller: scrollCtrl,
                itemCount: _employees.length,
                itemBuilder: (_, i) {
                  final emp = _employees[i];
                  final name = emp['full_name']?.toString() ?? '';
                  final isSelected =
                      _selectedToEmployee?['id']?.toString() ==
                      emp['id']?.toString();
                  return ListTile(
                    leading: CircleAvatar(
                      backgroundColor: isSelected
                          ? const Color(0xFFE65100)
                          : const Color(0xFFE5E7EB),
                      child: Text(
                        name.isNotEmpty ? name[0].toUpperCase() : '?',
                        style: TextStyle(
                          color: isSelected
                              ? Colors.white
                              : const Color(0xFF374151),
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    title: Text(
                      name,
                      style: GoogleFonts.notoSerif(fontSize: 14),
                    ),
                    subtitle: Text(
                      emp['team']?.toString() ?? '',
                      style: GoogleFonts.notoSerif(
                        fontSize: 12,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                    trailing: isSelected
                        ? const Icon(
                            Icons.check_circle_rounded,
                            color: Color(0xFFE65100),
                          )
                        : null,
                    onTap: () {
                      setState(() => _selectedToEmployee = emp);
                      Navigator.of(ctx).pop();
                      _updateReminderNumber();
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPreview() {
    final toName = _selectedToEmployee?['full_name']?.toString() ?? '';
    final fromStr = _fromDate != null ? _formatDate(_fromDate!) : '';
    final toStr = _toDate != null ? _formatDate(_toDate!) : '';
    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(12),
            child: RepaintBoundary(
              key: _letterKey,
              child: Container(
                color: Colors.white,
                child: LetterCard(
                  letterType: _letterType,
                  date: _formatDate(_selectedDate),
                  branch: _branch,
                  managerName: _managerName,
                  toEmployee: toName,
                  ccList: _ccList,
                  employees: _employees,
                  fromDate: fromStr,
                  toDate: toStr,
                  signatureBytes: _signatureBytes,
                  reminderNumber: _reminderNumber,
                  managerAddress: _managerContact['manager_address'] ?? '',
                  managerPhone: _managerContact['manager_phone'] ?? '',
                  managerEmail: _managerContact['manager_email'] ?? '',
                ),
              ),
            ),
          ),
        ),
        _buildActionBar(),
      ],
    );
  }

  Widget _buildActionBar() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(20),
            blurRadius: 8,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: Column(
        children: [
          if (!_submitted) ...[
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: (_isSubmitting || _isExporting)
                        ? null
                        : () => setState(() => _showPreview = false),
                    icon: const Icon(Icons.arrow_back_rounded, size: 18),
                    label: Text(
                      'Edit',
                      style: GoogleFonts.notoSerif(fontWeight: FontWeight.w700),
                    ),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      side: const BorderSide(color: Color(0xFFFF8C00)),
                      foregroundColor: const Color(0xFFFF8C00),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: ElevatedButton.icon(
                    onPressed: (_isSubmitting || _isExporting)
                        ? null
                        : _onSubmit,
                    icon: _isSubmitting
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.send_rounded, size: 18),
                    label: Text(
                      _isSubmitting ? 'Submitting...' : 'Submit & Send',
                      style: GoogleFonts.notoSerif(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFE65100),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
          ] else ...[
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFD4EDDA),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(
                    Icons.check_circle_rounded,
                    color: Color(0xFF2E7D32),
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Letter submitted successfully',
                    style: GoogleFonts.notoSerif(
                      color: const Color(0xFF2E7D32),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
          ],
          if (_isExporting)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Color(0xFFE65100),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    'Generating file...',
                    style: GoogleFonts.notoSerif(
                      fontSize: 13,
                      color: const Color(0xFF6B7280),
                    ),
                  ),
                ],
              ),
            )
          else ...[
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _onDownloadPng,
                    icon: const Icon(Icons.image_rounded, size: 16),
                    label: Text(
                      'PNG',
                      style: GoogleFonts.notoSerif(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF0A1628),
                      side: const BorderSide(color: Color(0xFFD1D5DB)),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _onSharePng,
                    icon: const Icon(Icons.share_rounded, size: 16),
                    label: Text(
                      'Share PNG',
                      style: GoogleFonts.notoSerif(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF0A1628),
                      side: const BorderSide(color: Color(0xFFD1D5DB)),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _onDownloadPdf,
                    icon: const Icon(Icons.picture_as_pdf_rounded, size: 16),
                    label: Text(
                      'PDF',
                      style: GoogleFonts.notoSerif(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFE65100),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _onSharePdf,
                    icon: const Icon(Icons.share_rounded, size: 16),
                    label: Text(
                      'Share PDF',
                      style: GoogleFonts.notoSerif(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFE65100),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  final String label;
  const _SectionLabel({required this.label});

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      style: GoogleFonts.notoSerif(
        fontWeight: FontWeight.w700,
        fontSize: 13,
        color: AppTheme.textPrimary,
      ),
    );
  }
}
