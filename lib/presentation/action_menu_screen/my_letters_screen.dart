import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../services/supabase_service.dart';
import '../../theme/app_theme.dart';
import './widgets/letter_preview_widget.dart';

class MyLettersScreen extends StatefulWidget {
  const MyLettersScreen({super.key});

  @override
  State<MyLettersScreen> createState() => _MyLettersScreenState();
}

class _MyLettersScreenState extends State<MyLettersScreen> {
  bool _isLoading = true;
  List<Map<String, dynamic>> _letters = [];
  String? _error;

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
      final letters = await SupabaseService.instance.getMyLetters();
      if (mounted) {
        setState(() {
          _letters = letters;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = 'Failed to load letters.';
          _isLoading = false;
        });
      }
    }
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

  void _viewLetter(Map<String, dynamic> letter) async {
    // Mark as read
    if (!(letter['is_read'] as bool? ?? false)) {
      await SupabaseService.instance.markLetterRead(letter['id'] as String);
      if (mounted) {
        setState(() {
          final idx = _letters.indexWhere((l) => l['id'] == letter['id']);
          if (idx != -1) {
            _letters[idx] = {..._letters[idx], 'is_read': true};
          }
        });
      }
    }
    if (!mounted) return;
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => _LetterViewScreen(letter: letter)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.backgroundLight,
      appBar: AppBar(
        backgroundColor: const Color(0xFF0A1628),
        title: Text(
          'My Letters',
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
      body: _isLoading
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
          : _letters.isEmpty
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
                    'No letters received',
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
                itemCount: _letters.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (ctx, i) {
                  final letter = _letters[i];
                  final isRead = letter['is_read'] as bool? ?? false;
                  final isRecognition = letter['letter_type'] == 'recognition';
                  return Material(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    child: InkWell(
                      onTap: () => _viewLetter(letter),
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: isRead
                                ? const Color(0xFFE5E7EB)
                                : const Color(0xFFFF8C00),
                            width: isRead ? 1 : 1.5,
                          ),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 44,
                              height: 44,
                              decoration: BoxDecoration(
                                color: isRecognition
                                    ? const Color(0xFFD4EDDA)
                                    : const Color(0xFFFFE8D6),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Icon(
                                isRecognition
                                    ? Icons.emoji_events_rounded
                                    : Icons.warning_amber_rounded,
                                color: isRecognition
                                    ? const Color(0xFF2E7D32)
                                    : const Color(0xFFE65100),
                                size: 22,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          isRecognition
                                              ? 'Letter of Recognition'
                                              : 'Underperformance Reminder',
                                          style: GoogleFonts.notoSerif(
                                            fontWeight: FontWeight.w700,
                                            fontSize: 13,
                                            color: AppTheme.textPrimary,
                                          ),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                      if (!isRead)
                                        Container(
                                          width: 8,
                                          height: 8,
                                          decoration: const BoxDecoration(
                                            color: Color(0xFFFF8C00),
                                            shape: BoxShape.circle,
                                          ),
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    'From: ${letter['created_by_name'] ?? '-'}',
                                    style: GoogleFonts.notoSerif(
                                      fontSize: 12,
                                      color: AppTheme.textSecondary,
                                    ),
                                  ),
                                  Text(
                                    _formatDate(
                                      letter['letter_date'] as String?,
                                    ),
                                    style: GoogleFonts.notoSerif(
                                      fontSize: 11,
                                      color: AppTheme.textMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const Icon(
                              Icons.chevron_right_rounded,
                              color: Color(0xFF9CA3AF),
                              size: 20,
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
    );
  }
}

class _LetterViewScreen extends StatelessWidget {
  final Map<String, dynamic> letter;
  const _LetterViewScreen({required this.letter});

  @override
  Widget build(BuildContext context) {
    final content = letter['letter_content'] as String? ?? '';
    return Scaffold(
      backgroundColor: AppTheme.backgroundLight,
      appBar: AppBar(
        backgroundColor: const Color(0xFF0A1628),
        title: Text(
          letter['letter_type'] == 'recognition'
              ? 'Recognition Letter'
              : 'Underperformance Reminder',
          style: GoogleFonts.notoSerif(
            color: Colors.white,
            fontWeight: FontWeight.w700,
            fontSize: 18,
          ),
        ),
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: LetterPreviewWidget(
        letterContent: content,
        letterType: letter['letter_type'] as String? ?? 'recognition',
        isSubmitting: false,
        submitted: true,
        onSubmit: () {},
        onBack: () => Navigator.of(context).pop(),
      ),
    );
  }
}
