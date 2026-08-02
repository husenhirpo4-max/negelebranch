import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../theme/app_theme.dart';

class AttendanceWellbeingSectionWidget extends StatelessWidget {
  final TextEditingController hoursLoggedCtrl;
  final TextEditingController summaryCtrl;
  final String attendanceType;
  final String mood;
  final ValueChanged<String> onAttendanceChanged;
  final ValueChanged<String> onMoodChanged;

  const AttendanceWellbeingSectionWidget({
    super.key,
    required this.hoursLoggedCtrl,
    required this.summaryCtrl,
    required this.attendanceType,
    required this.mood,
    required this.onAttendanceChanged,
    required this.onMoodChanged,
  });

  static const List<Map<String, String>> _attendanceOptions = [
    {'value': 'Present', 'label': 'Present'},
    {'value': 'Remote', 'label': 'Remote'},
    {'value': 'Leave', 'label': 'Leave'},
    {'value': 'Sick', 'label': 'Sick Leave'},
  ];

  static const List<Map<String, String>> _moodOptions = [
    {'value': 'happy', 'emoji': '😊', 'label': 'Happy'},
    {'value': 'neutral', 'emoji': '😐', 'label': 'Neutral'},
    {'value': 'stressed', 'emoji': '😔', 'label': 'Stressed'},
    {'value': 'frustrated', 'emoji': '😤', 'label': 'Frustrated'},
  ];

  @override
  Widget build(BuildContext context) {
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
              color: AppTheme.accentContainer.withAlpha(128),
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
                    color: AppTheme.accent,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.person_rounded,
                    color: Colors.white,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 10),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Attendance & Wellbeing',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                    Text(
                      'Your attendance and mood today',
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
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Attendance Type *',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: AppTheme.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: _attendanceOptions.map((opt) {
                    final isSelected = attendanceType == opt['value'];
                    return ChoiceChip(
                      label: Text(opt['label']!),
                      selected: isSelected,
                      onSelected: (_) => onAttendanceChanged(opt['value']!),
                      selectedColor: AppTheme.primaryContainer,
                      backgroundColor: AppTheme.backgroundLight,
                      labelStyle: TextStyle(
                        color: isSelected
                            ? AppTheme.primary
                            : AppTheme.textSecondary,
                        fontWeight: isSelected
                            ? FontWeight.w700
                            : FontWeight.w400,
                        fontSize: 13,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(100),
                        side: BorderSide(
                          color: isSelected
                              ? AppTheme.primary
                              : AppTheme.primary.withAlpha(51),
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: hoursLoggedCtrl,
                  keyboardType: TextInputType.number,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(2),
                  ],
                  decoration: const InputDecoration(
                    labelText: 'Hours Logged',
                    hintText: '8',
                    helperText: 'Enter hours worked today (0–24)',
                    prefixIcon: Icon(
                      Icons.access_time_rounded,
                      color: AppTheme.textSecondary,
                      size: 18,
                    ),
                    suffixText: 'hrs',
                  ),
                  validator: (v) {
                    if (v == null || v.isEmpty) return null;
                    final h = int.tryParse(v);
                    if (h == null || h < 0 || h > 24) {
                      return 'Enter hours between 0 and 24';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 14),
                Text(
                  'How are you feeling today?',
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: AppTheme.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: _moodOptions.map((opt) {
                    final isSelected = mood == opt['value'];
                    return Expanded(
                      child: GestureDetector(
                        onTap: () => onMoodChanged(opt['value']!),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          margin: EdgeInsets.only(
                            right: opt == _moodOptions.last ? 0 : 8,
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          decoration: BoxDecoration(
                            color: isSelected
                                ? AppTheme.primaryContainer
                                : AppTheme.backgroundLight,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: isSelected
                                  ? AppTheme.primary
                                  : AppTheme.primary.withAlpha(38),
                              width: isSelected ? 2 : 1,
                            ),
                          ),
                          child: Column(
                            children: [
                              Text(
                                opt['emoji']!,
                                style: TextStyle(
                                  fontSize: isSelected ? 24 : 20,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                opt['label']!,
                                style: TextStyle(
                                  fontSize: 9,
                                  fontWeight: isSelected
                                      ? FontWeight.w700
                                      : FontWeight.w400,
                                  color: isSelected
                                      ? AppTheme.primary
                                      : AppTheme.textSecondary,
                                ),
                                textAlign: TextAlign.center,
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: summaryCtrl,
                  maxLines: 4,
                  textInputAction: TextInputAction.newline,
                  decoration: const InputDecoration(
                    labelText: 'Daily Summary',
                    hintText:
                        'Describe your activities, challenges, and highlights for today...',
                    alignLabelWithHint: true,
                    prefixIcon: Padding(
                      padding: EdgeInsets.only(bottom: 60),
                      child: Icon(
                        Icons.notes_rounded,
                        color: AppTheme.textSecondary,
                        size: 18,
                      ),
                    ),
                  ),
                  validator: (v) {
                    if (v == null || v.trim().isEmpty) {
                      return 'Please provide a brief summary';
                    }
                    return null;
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
