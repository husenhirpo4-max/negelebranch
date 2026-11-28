import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../theme/app_theme.dart';

class LetterPreviewWidget extends StatelessWidget {
  final String letterContent;
  final String letterType;
  final bool isSubmitting;
  final bool submitted;
  final VoidCallback onSubmit;
  final VoidCallback onBack;

  const LetterPreviewWidget({
    super.key,
    required this.letterContent,
    required this.letterType,
    required this.isSubmitting,
    required this.submitted,
    required this.onSubmit,
    required this.onBack,
  });

  bool get _isRecognition => letterType == 'recognition';

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                // Official letter card
                Container(
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFE5E7EB)),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withAlpha(15),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Column(
                    children: [
                      // Letterhead
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          vertical: 16,
                          horizontal: 20,
                        ),
                        decoration: const BoxDecoration(
                          color: Color(0xFF0A1628),
                          borderRadius: BorderRadius.only(
                            topLeft: Radius.circular(12),
                            topRight: Radius.circular(12),
                          ),
                        ),
                        child: Column(
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Container(
                                  width: 36,
                                  height: 36,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFFF8C00),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: const Icon(
                                    Icons.account_balance,
                                    color: Colors.white,
                                    size: 20,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Text(
                                  'Awash Bank',
                                  style: GoogleFonts.notoSerif(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 18,
                                    letterSpacing: 0.5,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Inter-Office Memo',
                              style: GoogleFonts.notoSerif(
                                color: const Color(0xFFFFAA33),
                                fontSize: 12,
                                fontStyle: FontStyle.italic,
                              ),
                            ),
                          ],
                        ),
                      ),

                      // Letter body
                      Padding(
                        padding: const EdgeInsets.all(20),
                        child: _buildLetterBody(),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),

        // Bottom action bar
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
          child: Column(
            children: [
              if (!submitted) ...[
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: isSubmitting ? null : onBack,
                        icon: const Icon(Icons.arrow_back_rounded, size: 18),
                        label: Text(
                          'Edit',
                          style: GoogleFonts.notoSerif(
                            fontWeight: FontWeight.w700,
                          ),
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
                        onPressed: isSubmitting ? null : onSubmit,
                        icon: isSubmitting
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
                          isSubmitting ? 'Submitting...' : 'Submit & Send',
                          style: GoogleFonts.notoSerif(
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _isRecognition
                              ? const Color(0xFF2E7D32)
                              : const Color(0xFFE65100),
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
              ] else ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFD4EDDA),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(
                        Icons.check_circle_rounded,
                        color: Color(0xFF2E7D32),
                        size: 20,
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
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildLetterBody() {
    // Parse the letter content into structured sections
    final lines = letterContent.split('\n');
    final widgets = <Widget>[];

    bool inBody = false;
    bool inNumberedList = false;
    int lineIndex = 0;

    for (final line in lines) {
      final trimmed = line.trim();

      if (lineIndex < 3) {
        // Header fields: Date, To, Branch
        if (trimmed.startsWith('Date:') ||
            trimmed.startsWith('To:') ||
            trimmed.startsWith('Branch:')) {
          final colonIdx = trimmed.indexOf(':');
          final key = trimmed.substring(0, colonIdx).trim();
          final value = trimmed.substring(colonIdx + 1).trim();
          widgets.add(_HeaderField(label: key, value: value));
          widgets.add(const SizedBox(height: 4));
        }
        lineIndex++;
        continue;
      }

      if (trimmed.isEmpty) {
        if (inBody) widgets.add(const SizedBox(height: 10));
        inNumberedList = false;
        lineIndex++;
        continue;
      }

      if (trimmed.startsWith('Subject:')) {
        widgets.add(const SizedBox(height: 12));
        widgets.add(const Divider(color: Color(0xFFE5E7EB)));
        widgets.add(const SizedBox(height: 12));
        final subject = trimmed.substring('Subject:'.length).trim();
        widgets.add(
          Center(
            child: Text(
              subject,
              textAlign: TextAlign.center,
              style: GoogleFonts.notoSerif(
                fontWeight: FontWeight.w700,
                fontSize: 14,
                decoration: TextDecoration.underline,
                color: AppTheme.textPrimary,
              ),
            ),
          ),
        );
        widgets.add(const SizedBox(height: 16));
        inBody = true;
        lineIndex++;
        continue;
      }

      // Numbered list items
      final numMatch = RegExp(r'^(\d+)\.\s+(.+)$').firstMatch(trimmed);
      if (numMatch != null) {
        if (!inNumberedList) {
          inNumberedList = true;
        }
        widgets.add(
          Padding(
            padding: const EdgeInsets.only(left: 8, bottom: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${numMatch.group(1)}. ',
                  style: GoogleFonts.notoSerif(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textPrimary,
                  ),
                ),
                Expanded(
                  child: Text(
                    numMatch.group(2)!,
                    style: GoogleFonts.notoSerif(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
        lineIndex++;
        continue;
      }

      // Signature block (last lines)
      if (trimmed == 'Yours faithfully,' ||
          trimmed.startsWith('Manager,') ||
          trimmed == 'Awash Bank') {
        widgets.add(
          Text(
            trimmed,
            style: GoogleFonts.notoSerif(
              fontSize: 13,
              fontWeight: trimmed == 'Awash Bank'
                  ? FontWeight.w700
                  : FontWeight.w400,
              color: AppTheme.textPrimary,
            ),
          ),
        );
        lineIndex++;
        continue;
      }

      // Regular paragraph text
      if (inBody) {
        widgets.add(
          Text(
            trimmed,
            style: GoogleFonts.notoSerif(
              fontSize: 13,
              color: AppTheme.textPrimary,
              height: 1.6,
            ),
          ),
        );
      }
      lineIndex++;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: widgets,
    );
  }
}

class _HeaderField extends StatelessWidget {
  final String label;
  final String value;
  const _HeaderField({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 60,
          child: Text(
            '$label:',
            style: GoogleFonts.notoSerif(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: AppTheme.textSecondary,
            ),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: GoogleFonts.notoSerif(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: AppTheme.textPrimary,
            ),
          ),
        ),
      ],
    );
  }
}
