import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../theme/app_theme.dart';

class DocumentationSectionWidget extends StatelessWidget {
  final TextEditingController signatureCapturedCtrl;
  final TextEditingController eSchoolCtrl;

  /// Built-in field keys hidden by hussienh (inactive / not on employee forms)
  final Set<String> hiddenFields;

  const DocumentationSectionWidget({
    super.key,
    required this.signatureCapturedCtrl,
    required this.eSchoolCtrl,
    this.hiddenFields = const {},
  });

  @override
  Widget build(BuildContext context) {
    final showSignature = !hiddenFields.contains('signature_captured');
    final showESchool = !hiddenFields.contains('e_school');
    if (!showSignature && !showESchool) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.surfaceLight,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: AppTheme.cardShadowColor,
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppTheme.successContainer.withAlpha(128),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(16),
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: AppTheme.success,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.description_rounded,
                    color: Colors.white,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 10),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Documentation',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                    Text(
                      'Signature and e-school enrollment',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                if (showSignature)
                  Expanded(
                    child: TextFormField(
                      controller: signatureCapturedCtrl,
                      keyboardType: TextInputType.number,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(3),
                      ],
                      decoration: const InputDecoration(
                        labelText: 'Signature Captured',
                        hintText: '0',
                        helperText: 'Max 999',
                        prefixIcon: Icon(
                          Icons.draw_rounded,
                          color: AppTheme.success,
                          size: 18,
                        ),
                      ),
                      validator: (v) {
                        if (v == null || v.isEmpty) return null;
                        final n = int.tryParse(v);
                        if (n == null || n > 999) return 'Max value is 999';
                        return null;
                      },
                    ),
                  ),
                if (showSignature && showESchool) const SizedBox(width: 12),
                if (showESchool)
                  Expanded(
                    child: TextFormField(
                      controller: eSchoolCtrl,
                      keyboardType: TextInputType.number,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(3),
                      ],
                      decoration: const InputDecoration(
                        labelText: 'E-School',
                        hintText: '0',
                        helperText: 'Enrollments (max 999)',
                        prefixIcon: Icon(
                          Icons.school_rounded,
                          color: AppTheme.secondary,
                          size: 18,
                        ),
                      ),
                      validator: (v) {
                        if (v == null || v.isEmpty) return null;
                        final n = int.tryParse(v);
                        if (n == null || n > 999) return 'Max value is 999';
                        return null;
                      },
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
