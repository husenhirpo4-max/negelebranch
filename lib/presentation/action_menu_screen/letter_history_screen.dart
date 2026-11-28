import 'dart:async';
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
import 'letter_io_stub.dart' if (dart.library.io) 'letter_io_helper.dart';

import 'letter_web_download_stub.dart'
    if (dart.library.js_interop) 'letter_web_download.dart';

class LetterHistoryScreen extends StatefulWidget {
  const LetterHistoryScreen({super.key});

  @override
  State<LetterHistoryScreen> createState() => _LetterHistoryScreenState();
}

class _LetterHistoryScreenState extends State<LetterHistoryScreen> {
  bool _isLoading = true;
  List<Map<String, dynamic>> _letters = [];
  String? _error;
  String _filterType = 'all';

  final _user = SupabaseService.instance.currentUser;

  @override
  void initState() {
    super.initState();
    _loadLetters();
  }

  Future<void> _loadLetters() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final letters = await SupabaseService.instance.getBranchLetterHistory();
      if (mounted) {
        setState(() {
          _letters = letters;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = 'Failed to load letter history.';
          _isLoading = false;
        });
      }
    }
  }

  List<Map<String, dynamic>> get _filteredLetters {
    if (_filterType == 'all') return _letters;
    return _letters.where((l) => l['letter_type'] == _filterType).toList();
  }

  String _formatDate(String? dateStr) {
    if (dateStr == null || dateStr.isEmpty) return '-';
    try {
      final d = DateTime.parse(dateStr);
      const months = [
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
      return '${d.day} ${months[d.month - 1]} ${d.year}';
    } catch (_) {
      return dateStr;
    }
  }

  /// Converts stored YYYY-MM-DD performance period date to human-readable format.
  /// Returns empty string if null/empty (LetterCard will show blank line).
  String _formatDateDisplay(String? dateStr) {
    if (dateStr == null || dateStr.isEmpty) return '';
    try {
      final d = DateTime.parse(dateStr);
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
    } catch (_) {
      return dateStr;
    }
  }

  String _letterTypeLabel(String? type) {
    switch (type) {
      case 'recognition':
        return 'Recognition';
      case 'underperformance_reminder':
        return 'Underperformance';
      case 'failure_to_submit_report':
        return 'Failure to Submit';
      case 'false_reports':
        return 'False Reports';
      case 'low_engagement':
        return 'Low Engagement';
      default:
        return 'Reminder';
    }
  }

  Color _letterTypeColor(String? type) {
    switch (type) {
      case 'recognition':
        return const Color(0xFF2E7D32);
      case 'underperformance_reminder':
        return const Color(0xFFE65100);
      case 'failure_to_submit_report':
        return const Color(0xFF7B1FA2);
      case 'false_reports':
        return const Color(0xFFC62828);
      case 'low_engagement':
        return const Color(0xFF1565C0);
      default:
        return const Color(0xFFE65100);
    }
  }

  Color _letterTypeBg(String? type) {
    switch (type) {
      case 'recognition':
        return const Color(0xFFD4EDDA);
      case 'underperformance_reminder':
        return const Color(0xFFFFE8D6);
      case 'failure_to_submit_report':
        return const Color(0xFFF3E5F5);
      case 'false_reports':
        return const Color(0xFFFFEBEE);
      case 'low_engagement':
        return const Color(0xFFE3F2FD);
      default:
        return const Color(0xFFFFE8D6);
    }
  }

  void _viewLetter(Map<String, dynamic> letter) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) =>
            _LetterViewScreen(letter: letter, onDeleted: _loadLetters),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.backgroundLight,
      appBar: AppBar(
        backgroundColor: const Color(0xFF0A1628),
        title: Text(
          'Letter History',
          style: GoogleFonts.notoSerif(
            color: Colors.white,
            fontWeight: FontWeight.w700,
            fontSize: 18,
          ),
        ),
        iconTheme: const IconThemeData(color: Colors.white),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded, color: Colors.white),
            onPressed: _loadLetters,
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            color: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _FilterChip(
                    label: 'All',
                    selected: _filterType == 'all',
                    onTap: () => setState(() => _filterType = 'all'),
                  ),
                  const SizedBox(width: 8),
                  _FilterChip(
                    label: 'Recognition',
                    selected: _filterType == 'recognition',
                    onTap: () => setState(() => _filterType = 'recognition'),
                    color: const Color(0xFF2E7D32),
                  ),
                  const SizedBox(width: 8),
                  _FilterChip(
                    label: 'Underperformance',
                    selected: _filterType == 'underperformance_reminder',
                    onTap: () => setState(
                      () => _filterType = 'underperformance_reminder',
                    ),
                    color: const Color(0xFFE65100),
                  ),
                  const SizedBox(width: 8),
                  _FilterChip(
                    label: 'Failure to Submit',
                    selected: _filterType == 'failure_to_submit_report',
                    onTap: () => setState(
                      () => _filterType = 'failure_to_submit_report',
                    ),
                    color: const Color(0xFF7B1FA2),
                  ),
                  const SizedBox(width: 8),
                  _FilterChip(
                    label: 'False Reports',
                    selected: _filterType == 'false_reports',
                    onTap: () => setState(() => _filterType = 'false_reports'),
                    color: const Color(0xFFC62828),
                  ),
                  const SizedBox(width: 8),
                  _FilterChip(
                    label: 'Low Engagement',
                    selected: _filterType == 'low_engagement',
                    onTap: () => setState(() => _filterType = 'low_engagement'),
                    color: const Color(0xFF1565C0),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: _isLoading
                ? const Center(
                    child: CircularProgressIndicator(color: Color(0xFFFF8C00)),
                  )
                : _error != null
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.error_outline_rounded,
                          color: AppTheme.error,
                          size: 40,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          _error!,
                          style: GoogleFonts.notoSerif(color: AppTheme.error),
                        ),
                        const SizedBox(height: 12),
                        ElevatedButton(
                          onPressed: _loadLetters,
                          child: const Text('Retry'),
                        ),
                      ],
                    ),
                  )
                : _filteredLetters.isEmpty
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.mail_outline_rounded,
                          color: Color(0xFF9CA3AF),
                          size: 48,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'No letters found',
                          style: GoogleFonts.notoSerif(
                            color: AppTheme.textSecondary,
                            fontSize: 15,
                          ),
                        ),
                      ],
                    ),
                  )
                : RefreshIndicator(
                    onRefresh: _loadLetters,
                    color: const Color(0xFFFF8C00),
                    child: ListView.separated(
                      padding: const EdgeInsets.all(16),
                      itemCount: _filteredLetters.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (ctx, i) {
                        final letter = _filteredLetters[i];
                        return _LetterHistoryCard(
                          letter: letter,
                          index: i + 1,
                          formatDate: _formatDate,
                          typeLabel: _letterTypeLabel(
                            letter['letter_type'] as String?,
                          ),
                          typeColor: _letterTypeColor(
                            letter['letter_type'] as String?,
                          ),
                          typeBg: _letterTypeBg(
                            letter['letter_type'] as String?,
                          ),
                          onView: () => _viewLetter(letter),
                        );
                      },
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Color? color;

  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final activeColor = color ?? const Color(0xFFFF8C00);
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? activeColor : const Color(0xFFF3F4F6),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected ? activeColor : const Color(0xFFE5E7EB),
          ),
        ),
        child: Text(
          label,
          style: GoogleFonts.notoSerif(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: selected ? Colors.white : AppTheme.textSecondary,
          ),
        ),
      ),
    );
  }
}

class _LetterHistoryCard extends StatelessWidget {
  final Map<String, dynamic> letter;
  final int index;
  final String Function(String?) formatDate;
  final String typeLabel;
  final Color typeColor;
  final Color typeBg;
  final VoidCallback onView;

  const _LetterHistoryCard({
    required this.letter,
    required this.index,
    required this.formatDate,
    required this.typeLabel,
    required this.typeColor,
    required this.typeBg,
    required this.onView,
  });

  @override
  Widget build(BuildContext context) {
    final recipientCount = letter['recipient_count'] as int? ?? 1;
    final reminderNum = letter['reminder_number'] as int? ?? 1;
    final reminderPrefix = LetterCard.reminderPrefix(reminderNum);
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE5E7EB)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: const Color(0xFFF3F4F6),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Center(
                    child: Text(
                      '$index',
                      style: GoogleFonts.notoSerif(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: typeBg,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    typeLabel,
                    style: GoogleFonts.notoSerif(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: typeColor,
                    ),
                  ),
                ),
                if (reminderNum > 1) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF3E0),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      '${reminderPrefix}Reminder',
                      style: GoogleFonts.notoSerif(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFFE65100),
                      ),
                    ),
                  ),
                ],
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE3F2FD),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    (letter['status'] as String? ?? 'sent').toUpperCase(),
                    style: GoogleFonts.notoSerif(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF1565C0),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if ((letter['to_employee_name'] as String?)?.isNotEmpty ==
                true) ...[
              Row(
                children: [
                  const Icon(
                    Icons.person_rounded,
                    size: 14,
                    color: Color(0xFF2E7D32),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'To: ${letter['to_employee_name']}',
                      style: GoogleFonts.notoSerif(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textPrimary,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
            ],
            Row(
              children: [
                const Icon(
                  Icons.groups_rounded,
                  size: 14,
                  color: Color(0xFF6B7280),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'CC: $recipientCount recipient${recipientCount != 1 ? 's' : ''} (Branch + Area Manager)',
                    style: GoogleFonts.notoSerif(
                      fontSize: 12,
                      color: AppTheme.textSecondary,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                const Icon(
                  Icons.calendar_today_rounded,
                  size: 13,
                  color: Color(0xFF9CA3AF),
                ),
                const SizedBox(width: 6),
                Text(
                  formatDate(letter['letter_date'] as String?),
                  style: GoogleFonts.notoSerif(
                    fontSize: 12,
                    color: AppTheme.textSecondary,
                  ),
                ),
                const SizedBox(width: 16),
                const Icon(
                  Icons.business_rounded,
                  size: 13,
                  color: Color(0xFF9CA3AF),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    letter['branch'] as String? ?? '-',
                    style: GoogleFonts.notoSerif(
                      fontSize: 12,
                      color: AppTheme.textSecondary,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                const Icon(
                  Icons.manage_accounts_rounded,
                  size: 13,
                  color: Color(0xFF9CA3AF),
                ),
                const SizedBox(width: 6),
                Text(
                  'By: ${letter['created_by_name'] as String? ?? '-'}',
                  style: GoogleFonts.notoSerif(
                    fontSize: 12,
                    color: AppTheme.textSecondary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: onView,
                icon: const Icon(Icons.visibility_rounded, size: 16),
                label: Text(
                  'View Letter',
                  style: GoogleFonts.notoSerif(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFF0A1628),
                  side: const BorderSide(color: Color(0xFFD1D5DB)),
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Letter View Screen ───────────────────────────────────────────────────────

class _LetterViewScreen extends StatefulWidget {
  final Map<String, dynamic> letter;
  final VoidCallback? onDeleted;
  const _LetterViewScreen({required this.letter, this.onDeleted});

  @override
  State<_LetterViewScreen> createState() => _LetterViewScreenState();
}

class _LetterViewScreenState extends State<_LetterViewScreen> {
  final GlobalKey _letterKey = GlobalKey();
  List<Map<String, dynamic>> _recipients = [];
  bool _loadingRecipients = false;
  bool _isDeleting = false;

  // Persisted signature bytes loaded from Supabase Storage snapshot
  Uint8List? _signatureBytes;
  bool _loadingSignature = false;

  /// Branch manager contact info for this letter's branch
  Map<String, String> _managerContact = {};

  final _user = SupabaseService.instance.currentUser;

  bool get _isRecognition => widget.letter['letter_type'] == 'recognition';
  // Allow manager OR super_admin to edit/delete their own branch letters
  bool get _canManageLetter =>
      (_user?.isManager == true || _user?.isSuperAdmin == true);

  String get _letterTypeTitle {
    switch (widget.letter['letter_type'] as String?) {
      case 'recognition':
        return 'Recognition Letter';
      case 'underperformance_reminder':
        return 'Underperformance Reminder';
      case 'failure_to_submit_report':
        return 'Failure to Submit Report';
      case 'false_reports':
        return 'False Reports Reminder';
      case 'low_engagement':
        return 'Low Engagement Reminder';
      default:
        return 'Official Letter';
    }
  }

  String _formatDate(String? dateStr) {
    if (dateStr == null || dateStr.isEmpty) return '-';
    try {
      final d = DateTime.parse(dateStr);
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
    } catch (_) {
      return dateStr ?? '-';
    }
  }

  /// Converts stored YYYY-MM-DD performance period date to human-readable format.
  String _formatDateDisplay(String? dateStr) {
    if (dateStr == null || dateStr.isEmpty) return '';
    try {
      final d = DateTime.parse(dateStr);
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
    } catch (_) {
      return dateStr;
    }
  }

  @override
  void initState() {
    super.initState();
    _loadRecipients();
    _loadSignatureSnapshot();
    _loadManagerContact();
  }

  /// Load branch manager contact info for the letter's branch.
  Future<void> _loadManagerContact() async {
    final branch = widget.letter['branch'] as String? ?? '';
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

  /// Load the immutable signature snapshot for this letter from Supabase.
  /// Uses signature_snapshot_url (set atomically at submission) so the
  /// signature is always the one used at submission time.
  Future<void> _loadSignatureSnapshot() async {
    final letterId = widget.letter['id'] as String? ?? '';
    if (letterId.isEmpty) return;

    // First try from the letter data already loaded
    String? snapshotUrl =
        (widget.letter['signature_snapshot_url'] as String?)?.isNotEmpty == true
        ? widget.letter['signature_snapshot_url'] as String
        : (widget.letter['signature_url'] as String?)?.isNotEmpty == true
        ? widget.letter['signature_url'] as String
        : null;

    // If not in the loaded data, fetch from DB
    if (snapshotUrl == null || snapshotUrl.isEmpty) {
      snapshotUrl = await SupabaseService.instance
          .getLetterSignatureSnapshotUrl(letterId);
    }

    if (snapshotUrl == null || snapshotUrl.isEmpty) return;

    if (mounted) setState(() => _loadingSignature = true);
    try {
      final bytes = await SupabaseService.instance.downloadSignatureBytes(
        snapshotUrl,
      );
      if (mounted) {
        setState(() {
          _signatureBytes = bytes;
          _loadingSignature = false;
        });
      }
    } catch (e) {
      debugPrint('_loadSignatureSnapshot error: $e');
      if (mounted) setState(() => _loadingSignature = false);
    }
  }

  Future<void> _loadRecipients() async {
    setState(() => _loadingRecipients = true);
    try {
      final letterId = widget.letter['id'] as String? ?? '';
      if (letterId.isNotEmpty) {
        final r = await SupabaseService.instance.getLetterRecipients(letterId);
        if (mounted) {
          setState(() {
            _recipients = r;
            _loadingRecipients = false;
          });
        }
      } else {
        if (mounted) setState(() => _loadingRecipients = false);
      }
    } catch (_) {
      if (mounted) setState(() => _loadingRecipients = false);
    }
  }

  /// Generate a high-resolution A4 PNG of the letter using direct canvas rendering.
  /// This approach is reliable on all platforms including iOS.
  Future<Uint8List?> _captureScreenshot() async {
    try {
      return await Future.any([
        _doCanvasPngGeneration(),
        Future.delayed(const Duration(seconds: 45), () => null),
      ]);
    } catch (e) {
      debugPrint('Screenshot error: $e');
      return null;
    }
  }

  Future<Uint8List?> _doCanvasPngGeneration() async {
    const double scale = 3.0;
    const double pageW = 595.0 * scale;
    const double pageH = 842.0 * scale;
    const double marginL = 56.0 * scale;
    const double marginR = 56.0 * scale;
    const double marginT = 24.0 * scale;
    final double contentWidth = pageW - marginL - marginR;

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder, Rect.fromLTWH(0, 0, pageW, pageH));

    // White background
    canvas.drawRect(
      Rect.fromLTWH(0, 0, pageW, pageH),
      Paint()..color = Colors.white,
    );

    double y = marginT;

    // ── Logo — top-right corner ───────────────────────────────────────────
    try {
      final logoData = await rootBundle.load(
        'assets/images/FBA53F37-6FC6-4BFB-AD5B-8C1E7017227C-1786557022560.jpg',
      );
      final codec = await ui.instantiateImageCodec(
        logoData.buffer.asUint8List(),
      );
      final frame = await codec.getNextFrame();
      final logoImg = frame.image;
      const double logoTargetW = 234.0 * scale; // 30% larger than 180pt
      final double aspectRatio = logoImg.width / logoImg.height;
      final double logoTargetH = logoTargetW / aspectRatio;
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
    final memoPara = _buildParagraph(
      'INTER OFFICE MEMO',
      fontSize: 13 * scale,
      bold: true,
      width: contentWidth,
      align: TextAlign.center,
    );
    canvas.drawParagraph(memoPara, Offset(marginL, y));
    y += memoPara.height + (12 * scale);

    // ── Field rows ────────────────────────────────────────────────────────
    final toName = (widget.letter['to_employee_name'] as String?) ?? '';
    y = _drawFieldRow(
      canvas,
      marginL,
      y,
      contentWidth,
      scale,
      'Date:',
      _formatDate(widget.letter['letter_date'] as String?),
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
      widget.letter['branch'] as String? ?? '',
    );
    y += 18 * scale;

    // ── Subject ───────────────────────────────────────────────────────────
    final reminderNum = widget.letter['reminder_number'] as int? ?? 1;
    final prefix = LetterCard.reminderPrefix(reminderNum);
    String subjectBody;
    switch (widget.letter['letter_type'] as String?) {
      case 'recognition':
        subjectBody = 'Letter of Recognition for Best Performance';
        break;
      case 'underperformance_reminder':
        subjectBody =
            '${prefix}Reminder on Underperformance During the Current Month';
        break;
      case 'failure_to_submit_report':
        subjectBody = '${prefix}Reminder on Failure to Submit Report on Time';
        break;
      case 'false_reports':
        subjectBody =
            '${prefix}Reminder on Repeated Submission of Inaccurate or False Reports';
        break;
      case 'low_engagement':
        subjectBody = '${prefix}Reminder on Low Daily Activity and Engagement';
        break;
      default:
        subjectBody =
            '${prefix}Reminder on Underperformance During the Current Month';
    }
    y = _drawSubjectLine(
      canvas,
      marginL,
      y,
      contentWidth,
      scale,
      'Subject: $subjectBody',
    );
    y += 14 * scale;

    // ── Body ──────────────────────────────────────────────────────────────
    final fromDisplay = _formatDateDisplay(
      widget.letter['from_date'] as String?,
    );
    final toDisplay = _formatDateDisplay(widget.letter['to_date'] as String?);
    final letterType =
        widget.letter['letter_type'] as String? ?? 'underperformance_reminder';
    final paragraphs = _buildBodyParagraphsForPdf(
      letterType,
      fromDisplay,
      toDisplay,
    );

    for (final para in paragraphs) {
      final text = para['text'] as String;
      final isBold = para['bold'] == true;
      final indent = (para['indent'] as double? ?? 0) * scale;
      final spacing = (para['spacing'] as double? ?? 8) * scale;
      final p = _buildParagraph(
        text,
        fontSize: 11.5 * scale,
        bold: isBold,
        width: contentWidth - indent,
        align: TextAlign.justify,
      );
      canvas.drawParagraph(p, Offset(marginL + indent, y));
      y += p.height + spacing;
    }

    y += 12 * scale;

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

    if (_signatureBytes != null) {
      try {
        final codec = await ui.instantiateImageCodec(_signatureBytes!);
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

    final branch = widget.letter['branch'] as String? ?? '';
    final branchShort = branch.replaceAll(' Branch', '');
    final createdBy = widget.letter['created_by_name'] as String? ?? '';

    final namePara = _buildParagraph(
      createdBy.isNotEmpty ? createdBy : 'Branch Manager',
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

  // ── Canvas drawing helpers ────────────────────────────────────────────────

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

    // Underline
    final underlineW = (valuePara.maxIntrinsicWidth + 4 * scale).clamp(
      80 * scale,
      contentWidth - labelW,
    );
    canvas.drawLine(
      Offset(x + labelW, y + labelPara.height),
      Offset(x + labelW + underlineW, y + labelPara.height),
      Paint()
        ..color = const Color(0xFF1A1A1A)
        ..strokeWidth = 0.8 * scale,
    );
    return y + labelPara.height;
  }

  double _drawSubjectLine(
    Canvas canvas,
    double x,
    double y,
    double contentWidth,
    double scale,
    String fullText,
  ) {
    final colonIdx = fullText.indexOf(': ');
    final prefix = colonIdx >= 0 ? fullText.substring(0, colonIdx + 2) : '';
    final rest = colonIdx >= 0 ? fullText.substring(colonIdx + 2) : fullText;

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

    // Underline the subject body
    canvas.drawLine(
      Offset(x + prefixW, y + restPara.height),
      Offset(x + prefixW + restPara.maxIntrinsicWidth, y + restPara.height),
      Paint()
        ..color = const Color(0xFF1A1A1A)
        ..strokeWidth = 0.8 * scale,
    );
    return y + restPara.height;
  }

  Future<void> _onScreenshot() async {
    final bytes = await _captureScreenshot();
    if (bytes == null) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Screenshot failed.')));
      }
      return;
    }
    final branch = (widget.letter['branch'] as String? ?? 'Branch').replaceAll(
      ' ',
      '_',
    );
    final date = widget.letter['letter_date'] as String? ?? '';
    final filename =
        '${_letterTypeTitle.replaceAll(' ', '_')}_${branch}_$date.png';
    await _shareImageBytes(bytes, filename);
  }

  Future<void> _onShare() async {
    final bytes = await _captureScreenshot();
    if (bytes == null) return;
    final branch = (widget.letter['branch'] as String? ?? 'Branch').replaceAll(
      ' ',
      '_',
    );
    final date = widget.letter['letter_date'] as String? ?? '';
    final filename =
        '${_letterTypeTitle.replaceAll(' ', '_')}_${branch}_$date.png';
    await _shareImageBytes(bytes, filename);
  }

  Future<void> _shareImageBytes(Uint8List bytes, String filename) async {
    try {
      if (kIsWeb) {
        downloadBytesWeb(bytes, filename);
      } else {
        // Write to temp file for sharing
        final dir = await getTemporaryDirectory();
        // Use a unique timestamped path to avoid iOS file-cache issues
        final ts = DateTime.now().millisecondsSinceEpoch;
        final uniqueName = '${ts}_$filename';
        final path = '${dir.path}/$uniqueName';
        final file = await saveFileIo(path, bytes);
        // Ensure file is fully flushed/synced before invoking share sheet (critical on iOS)
        await Future.delayed(const Duration(milliseconds: 500));
        // Use XFile.fromData for maximum iOS reliability — bypasses file-path caching issues
        await Share.shareXFiles([
          XFile.fromData(bytes, name: uniqueName, mimeType: 'image/png'),
        ], text: _letterTypeTitle);
        // Suppress unused variable warning
        debugPrint('Shared from: $file');
      }
    } catch (e) {
      debugPrint('Share error: $e');
    }
  }

  Future<void> _onExportPdf() async {
    try {
      final pdfBytes = await _generatePdf();
      final branch = (widget.letter['branch'] as String? ?? 'Branch')
          .replaceAll(' ', '_');
      final date = widget.letter['letter_date'] as String? ?? '';
      final ts = DateTime.now().millisecondsSinceEpoch;
      final filename =
          '${_letterTypeTitle.replaceAll(' ', '_')}_${branch}_${date}_$ts.pdf';
      if (kIsWeb) {
        downloadBytesWeb(pdfBytes, filename);
      } else {
        // On mobile: share directly via native share sheet using bytes (iOS-reliable)
        final dir = await getTemporaryDirectory();
        final path = '${dir.path}/$filename';
        await saveFileIo(path, pdfBytes);
        // Ensure file is fully flushed/synced before invoking share sheet (critical on iOS)
        await Future.delayed(const Duration(milliseconds: 500));
        // Use XFile.fromData for maximum iOS reliability
        await Share.shareXFiles([
          XFile.fromData(pdfBytes, name: filename, mimeType: 'application/pdf'),
        ], text: _letterTypeTitle);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('PDF failed: $e')));
      }
    }
  }

  Future<void> _onDelete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            const Icon(
              Icons.delete_forever_rounded,
              color: Color(0xFFC62828),
              size: 26,
            ),
            const SizedBox(width: 8),
            Text(
              'Delete Letter',
              style: GoogleFonts.notoSerif(fontWeight: FontWeight.w700),
            ),
          ],
        ),
        content: Text(
          'Are you sure you want to delete this letter?\n\nThis action cannot be undone.',
          style: GoogleFonts.notoSerif(fontSize: 14),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(
              'Cancel',
              style: GoogleFonts.notoSerif(color: AppTheme.textSecondary),
            ),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFC62828),
            ),
            child: Text(
              'Delete',
              style: GoogleFonts.notoSerif(
                color: Colors.white,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    setState(() => _isDeleting = true);
    try {
      final letterId = widget.letter['id'] as String? ?? '';
      await SupabaseService.instance.deleteBranchLetter(letterId);
      if (mounted) {
        widget.onDeleted?.call();
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Letter deleted successfully.'),
            backgroundColor: Color(0xFF2E7D32),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isDeleting = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Delete failed: ${e.toString().replaceAll('Exception: ', '')}',
            ),
            backgroundColor: AppTheme.error,
          ),
        );
      }
    }
  }

  Future<void> _onEdit() async {
    final letterId = widget.letter['id'] as String? ?? '';
    final currentContent = widget.letter['letter_content'] as String? ?? '';
    final controller = TextEditingController(text: currentContent);

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            const Icon(Icons.edit_rounded, color: Color(0xFF1565C0), size: 24),
            const SizedBox(width: 8),
            Text(
              'Edit Letter',
              style: GoogleFonts.notoSerif(fontWeight: FontWeight.w700),
            ),
          ],
        ),
        content: SizedBox(
          width: double.maxFinite,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Amend the letter content below:',
                style: GoogleFonts.notoSerif(
                  fontSize: 13,
                  color: AppTheme.textSecondary,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                maxLines: 10,
                style: GoogleFonts.notoSerif(fontSize: 13),
                decoration: InputDecoration(
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                  contentPadding: const EdgeInsets.all(12),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(
              'Cancel',
              style: GoogleFonts.notoSerif(color: AppTheme.textSecondary),
            ),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF1565C0),
            ),
            child: Text(
              'Save Changes',
              style: GoogleFonts.notoSerif(
                color: Colors.white,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );

    if (saved != true) return;

    try {
      await SupabaseService.instance.updateBranchLetter(
        letterId: letterId,
        letterContent: controller.text,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Letter updated successfully.'),
            backgroundColor: Color(0xFF2E7D32),
          ),
        );
        // Refresh the letter data
        setState(() {
          widget.letter['letter_content'] = controller.text;
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Update failed: ${e.toString().replaceAll('Exception: ', '')}',
            ),
            backgroundColor: AppTheme.error,
          ),
        );
      }
    }
  }

  Future<Uint8List> _generatePdf() async {
    // Use the official Awash Bank letter format (same as underperformance_letter_screen)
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

    double y = marginT;

    // ── Logo — top-right corner ──────────────────────────────────────────
    const double logoTargetW = 234.0; // 30% larger than 180pt
    try {
      final ByteData logoData = await rootBundle.load(
        'assets/images/FBA53F37-6FC6-4BFB-AD5B-8C1E7017227C-1786557022560.jpg',
      );
      final Uint8List logoBytes = logoData.buffer.asUint8List();
      final PdfBitmap logoBitmap = PdfBitmap(logoBytes);
      final double aspectRatio = logoBitmap.width / logoBitmap.height;
      final double logoH = logoTargetW / aspectRatio;
      final double logoX = pageWidth - marginR - logoTargetW;
      graphics.drawImage(
        logoBitmap,
        Rect.fromLTWH(logoX, y, logoTargetW, logoH),
      );
      y = marginT + logoH + 4;
    } catch (e) {
      debugPrint('Failed to load logo for PDF: $e');
      y = marginT + 76;
    }

    // ── INTER OFFICE MEMO ────────────────────────────────────────────────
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

    // ── Field rows ───────────────────────────────────────────────────────
    final boldFont = PdfStandardFont(
      PdfFontFamily.timesRoman,
      12,
      style: PdfFontStyle.bold,
    );
    final regularFont = PdfStandardFont(PdfFontFamily.timesRoman, 12);
    final branch = widget.letter['branch'] as String? ?? '';
    final createdBy = widget.letter['created_by_name'] as String? ?? '';
    final toName =
        (widget.letter['to_employee_name'] as String?)?.isNotEmpty == true
        ? widget.letter['to_employee_name'] as String
        : '';

    _drawFieldLine(
      graphics,
      marginL,
      y,
      contentWidth,
      'Date:',
      _formatDate(widget.letter['letter_date'] as String?),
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
      branch,
      boldFont,
      regularFont,
      black,
    );
    y += 26;

    // ── Subject ──────────────────────────────────────────────────────────
    final reminderNum = widget.letter['reminder_number'] as int? ?? 1;
    final prefix = LetterCard.reminderPrefix(reminderNum);
    String subjectBody;
    switch (widget.letter['letter_type'] as String?) {
      case 'recognition':
        subjectBody = 'Letter of Recognition for Best Performance';
        break;
      case 'underperformance_reminder':
        subjectBody =
            '${prefix}Reminder on Underperformance During the Current Month';
        break;
      case 'failure_to_submit_report':
        subjectBody = '${prefix}Reminder on Failure to Submit Report on Time';
        break;
      case 'false_reports':
        subjectBody =
            '${prefix}Reminder on Repeated Submission of Inaccurate or False Reports';
        break;
      case 'low_engagement':
        subjectBody = '${prefix}Reminder on Low Daily Activity and Engagement';
        break;
      default:
        subjectBody =
            '${prefix}Reminder on Underperformance During the Current Month';
    }

    final subjectLabelFont = PdfStandardFont(
      PdfFontFamily.timesRoman,
      12,
      style: PdfFontStyle.bold,
    );
    final subjectBodyFont = PdfStandardFont(
      PdfFontFamily.timesRoman,
      12,
      style: PdfFontStyle.bold,
      multiStyle: [PdfFontStyle.underline],
    );
    final subjectLabelSize = subjectLabelFont.measureString('Subject: ');
    graphics.drawString(
      'Subject: ',
      subjectLabelFont,
      brush: PdfSolidBrush(black),
      bounds: Rect.fromLTWH(marginL, y, subjectLabelSize.width + 2, 16),
    );
    final subjectBodySize = subjectBodyFont.measureString(
      subjectBody,
      layoutArea: Size(contentWidth - subjectLabelSize.width - 2, 60),
    );
    graphics.drawString(
      subjectBody,
      subjectBodyFont,
      brush: PdfSolidBrush(black),
      bounds: Rect.fromLTWH(
        marginL + subjectLabelSize.width + 2,
        y,
        contentWidth - subjectLabelSize.width - 2,
        subjectBodySize.height + 4,
      ),
    );
    y += subjectBodySize.height + 10;

    // ── Body ─────────────────────────────────────────────────────────────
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

    final fromDisplay = _formatDateDisplay(
      widget.letter['from_date'] as String?,
    );
    final toDisplay = _formatDateDisplay(widget.letter['to_date'] as String?);

    final letterType =
        widget.letter['letter_type'] as String? ?? 'underperformance_reminder';
    final bodyParagraphs = _buildBodyParagraphsForPdf(
      letterType,
      fromDisplay,
      toDisplay,
    );

    for (final para in bodyParagraphs) {
      final size = (para['bold'] == true ? bodyBold : bodyFont).measureString(
        para['text'] as String,
        layoutArea: Size(contentWidth, 400),
      );
      graphics.drawString(
        para['text'] as String,
        para['bold'] == true ? bodyBold : bodyFont,
        brush: PdfSolidBrush(black),
        bounds: Rect.fromLTWH(
          marginL + (para['indent'] as double? ?? 0),
          y,
          contentWidth - (para['indent'] as double? ?? 0),
          size.height + 6,
        ),
        format: bodyFormat,
      );
      y += size.height + (para['spacing'] as double? ?? 8);
    }

    y += 12;

    // ── Stamp + Signature ─────────────────────────────────────────────────
    const double stampSize = 100.0;
    const double sigW = 140.0;
    const double sigH = 65.0;
    const double overlapPt = 28.0;

    try {
      final ByteData stampData = await rootBundle.load(
        'assets/images/804E5BE2-C11C-4951-A960-378171D8FBA3-1786560276235.jpg',
      );
      final PdfBitmap stampBitmap = PdfBitmap(stampData.buffer.asUint8List());
      graphics.drawImage(
        stampBitmap,
        Rect.fromLTWH(marginL, y, stampSize, stampSize),
      );
    } catch (e) {
      debugPrint('Stamp load error: $e');
    }

    // Signature — use the loaded snapshot bytes
    if (_signatureBytes != null) {
      try {
        final PdfBitmap sigBitmap = PdfBitmap(_signatureBytes!);
        final double sigX = marginL + stampSize - overlapPt;
        final double sigY = y + stampSize * 0.35;
        graphics.drawImage(sigBitmap, Rect.fromLTWH(sigX, sigY, sigW, sigH));
      } catch (e) {
        debugPrint('Signature embed error: $e');
      }
    }

    y += stampSize + 6;
    final branchShort = branch.replaceAll(' Branch', '');
    final sigFont = PdfStandardFont(
      PdfFontFamily.timesRoman,
      12,
      style: PdfFontStyle.bold,
    );
    final sigRegular = PdfStandardFont(PdfFontFamily.timesRoman, 11);
    graphics.drawString(
      createdBy.isNotEmpty ? createdBy : 'Branch Manager',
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

  List<Map<String, dynamic>> _buildBodyParagraphsForPdf(
    String letterType,
    String fromDisplay,
    String toDisplay,
  ) {
    final from = fromDisplay.isNotEmpty ? fromDisplay : '_____________';
    final to = toDisplay.isNotEmpty ? toDisplay : '_____________';
    switch (letterType) {
      case 'recognition':
        return [
          {
            'text':
                'This letter is issued to formally recognize and appreciate the commitment, dedication, and positive contribution of the team toward the achievement of the Branch\'s objectives during the current month.',
            'spacing': 8.0,
          },
          {
            'text':
                'Based on the performance results recorded to date, the efforts of the team in the assigned key performance areas have demonstrated a positive contribution toward the Branch\'s overall business performance.',
            'spacing': 8.0,
          },
          {
            'text':
                'In particular, the team\'s efforts and contribution are recognized in the following areas:',
            'spacing': 8.0,
          },
          {
            'text':
                '1.  Strengthening deposit and resource mobilization efforts;',
            'bold': true,
            'indent': 12.0,
            'spacing': 4.0,
          },
          {
            'text':
                '2.  Following up existing customers and identifying new business opportunities;',
            'bold': true,
            'indent': 12.0,
            'spacing': 4.0,
          },
          {
            'text':
                '3.  Actively working on Digital Channel (DC) acquisition, activation, and utilization;',
            'bold': true,
            'indent': 12.0,
            'spacing': 4.0,
          },
          {
            'text':
                '4.  Maintaining consistent and productive daily activities and reporting; and',
            'bold': true,
            'indent': 12.0,
            'spacing': 4.0,
          },
          {
            'text':
                '5.  Demonstrating commitment toward achieving the Branch\'s assigned targets.',
            'bold': true,
            'indent': 12.0,
            'spacing': 8.0,
          },
          {
            'text':
                'We encourage the team to maintain this positive momentum, continue strengthening performance, and remain committed to achieving and exceeding assigned targets.',
            'spacing': 8.0,
          },
          {
            'text':
                'Keep up the good work and continue striving for excellence.',
            'bold': true,
            'spacing': 8.0,
          },
        ];
      case 'failure_to_submit_report':
        return [
          {
            'text':
                'This letter is issued to formally bring to your attention the repeated failure to submit the required daily/periodic reports on time in accordance with the Branch\'s reporting schedule and expectations.',
            'spacing': 8.0,
          },
          {
            'text':
                'Timely and accurate reporting is a fundamental responsibility of every staff member. Failure to submit reports on time disrupts the Branch\'s monitoring and decision-making processes and reflects negatively on individual performance.',
            'spacing': 8.0,
          },
          {
            'text':
                'You are therefore advised to strictly adhere to the reporting schedule, ensure all required reports are submitted on time, and take immediate corrective action to address this issue.',
            'spacing': 8.0,
          },
          {
            'text':
                'Your immediate attention, commitment, and cooperation are highly expected.',
            'bold': true,
            'spacing': 8.0,
          },
        ];
      case 'false_reports':
        return [
          {
            'text':
                'This letter is issued to formally bring to your attention the repeated submission of inaccurate or false reports, which is a serious violation of the Branch\'s reporting standards and professional conduct expectations.',
            'spacing': 8.0,
          },
          {
            'text':
                'Accurate and truthful reporting is a fundamental obligation of every staff member. Submitting false or misleading reports undermines the integrity of the Branch\'s performance data and decision-making processes.',
            'spacing': 8.0,
          },
          {
            'text':
                'You are therefore strongly advised to ensure that all reports submitted are accurate, truthful, and based on actual performance data. Any further instances of inaccurate reporting will be treated as a serious disciplinary matter.',
            'spacing': 8.0,
          },
          {
            'text':
                'Your immediate attention, commitment, and cooperation are highly expected.',
            'bold': true,
            'spacing': 8.0,
          },
        ];
      case 'low_engagement':
        return [
          {
            'text':
                'This letter is issued to formally bring to your attention the low level of daily activity and engagement observed in relation to your assigned responsibilities and expected performance standards.',
            'spacing': 8.0,
          },
          {
            'text':
                'Consistent daily engagement, proactive customer follow-up, and active participation in business development activities are essential requirements for achieving the Branch\'s objectives.',
            'spacing': 8.0,
          },
          {
            'text':
                'You are therefore advised to significantly increase your daily activity level, strengthen customer engagement, and demonstrate measurable improvement in your overall performance and contribution to the Branch.',
            'spacing': 8.0,
          },
          {
            'text':
                'Your immediate attention, commitment, and cooperation are highly expected.',
            'bold': true,
            'spacing': 8.0,
          },
        ];
      default: // underperformance_reminder
        return [
          {
            'text':
                'This letter is issued to formally bring to your attention the underperformance observed from date $from to $to in relation to your assigned responsibilities and expected performance targets.',
            'spacing': 8.0,
          },
          {
            'text':
                'Based on the performance results recorded during this period, your achievement in the assigned key performance areas has remained below the expected level.',
            'spacing': 8.0,
          },
          {
            'text':
                'You are therefore advised to take immediate corrective measures, strengthen your daily activities, and give particular attention to the areas where performance gaps have been identified.',
            'spacing': 8.0,
          },
          {'text': 'Particular attention should be given to:', 'spacing': 8.0},
          {
            'text':
                '1.  Strengthening deposit and resource mobilization efforts;',
            'bold': true,
            'indent': 12.0,
            'spacing': 4.0,
          },
          {
            'text':
                '2.  Following up existing customers and identifying new business opportunities;',
            'bold': true,
            'indent': 12.0,
            'spacing': 4.0,
          },
          {
            'text':
                '3.  Actively working on Digital Channel (DC) acquisition, activation, and utilization;',
            'bold': true,
            'indent': 12.0,
            'spacing': 4.0,
          },
          {
            'text':
                '4.  Maintaining consistent and productive daily activities and reporting; and',
            'bold': true,
            'indent': 12.0,
            'spacing': 4.0,
          },
          {
            'text':
                '5.  Taking timely corrective action to address the identified performance gaps.',
            'bold': true,
            'indent': 12.0,
            'spacing': 8.0,
          },
          {
            'text':
                'Your immediate attention, commitment, and cooperation are highly expected.',
            'bold': true,
            'spacing': 8.0,
          },
        ];
    }
  }

  @override
  Widget build(BuildContext context) {
    final branch = widget.letter['branch'] as String? ?? '';
    final createdBy = widget.letter['created_by_name'] as String? ?? '';
    final date = _formatDate(widget.letter['letter_date'] as String?);
    final reminderNum = widget.letter['reminder_number'] as int? ?? 1;

    return Scaffold(
      backgroundColor: AppTheme.backgroundLight,
      appBar: AppBar(
        backgroundColor: const Color(0xFF0A1628),
        title: Text(
          _letterTypeTitle,
          style: GoogleFonts.notoSerif(
            color: Colors.white,
            fontWeight: FontWeight.w700,
            fontSize: 18,
          ),
        ),
        iconTheme: const IconThemeData(color: Colors.white),
        actions: [
          if (_canManageLetter) ...[
            IconButton(
              icon: const Icon(Icons.edit_rounded, color: Colors.white),
              tooltip: 'Edit Letter',
              onPressed: _onEdit,
            ),
            IconButton(
              icon: _isDeleting
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.delete_rounded, color: Colors.white),
              tooltip: 'Delete Letter',
              onPressed: _isDeleting ? null : _onDelete,
            ),
          ],
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  RepaintBoundary(
                    key: _letterKey,
                    child: Container(
                      color: Colors.white,
                      child: LetterCard(
                        letterType:
                            widget.letter['letter_type'] as String? ??
                            'recognition',
                        date: date,
                        branch: branch,
                        managerName: createdBy,
                        toEmployee:
                            widget.letter['to_employee_name'] as String? ?? '',
                        reminderNumber: reminderNum,
                        fromDate: _formatDateDisplay(
                          widget.letter['from_date'] as String?,
                        ),
                        toDate: _formatDateDisplay(
                          widget.letter['to_date'] as String?,
                        ),
                        // Pass the loaded signature snapshot bytes
                        signatureBytes: _signatureBytes,
                        managerAddress:
                            _managerContact['manager_address'] ?? '',
                        managerPhone: _managerContact['manager_phone'] ?? '',
                        managerEmail: _managerContact['manager_email'] ?? '',
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (_loadingRecipients)
                    const Center(
                      child: CircularProgressIndicator(
                        color: Color(0xFFFF8C00),
                      ),
                    )
                  else if (_recipients.isNotEmpty)
                    Container(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFE5E7EB)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.all(14),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.groups_rounded,
                                  color: Color(0xFF1565C0),
                                  size: 18,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  'Recipients (${_recipients.length})',
                                  style: GoogleFonts.notoSerif(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 14,
                                    color: AppTheme.textPrimary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const Divider(height: 1, color: Color(0xFFE5E7EB)),
                          ..._recipients.map(
                            (r) => Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 8,
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    r['recipient_role'] == 'area_manager'
                                        ? Icons.supervisor_account_rounded
                                        : Icons.person_rounded,
                                    size: 16,
                                    color: const Color(0xFF6B7280),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      r['recipient_name'] as String? ?? '',
                                      style: GoogleFonts.notoSerif(
                                        fontSize: 13,
                                        color: AppTheme.textPrimary,
                                      ),
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color:
                                          r['recipient_role'] == 'area_manager'
                                          ? const Color(0xFFE3F2FD)
                                          : const Color(0xFFF3F4F6),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Text(
                                      r['recipient_role'] == 'area_manager'
                                          ? 'Area Mgr'
                                          : 'Staff',
                                      style: GoogleFonts.notoSerif(
                                        fontSize: 10,
                                        color: const Color(0xFF6B7280),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
          // Action bar
          Container(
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
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _onScreenshot,
                    icon: const Icon(Icons.camera_alt_rounded, size: 16),
                    label: Text(
                      'Screenshot',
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
                    onPressed: _onShare,
                    icon: const Icon(Icons.share_rounded, size: 16),
                    label: Text(
                      'Share',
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
                  child: ElevatedButton.icon(
                    onPressed: _onExportPdf,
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
              ],
            ),
          ),
        ],
      ),
    );
  }
}
