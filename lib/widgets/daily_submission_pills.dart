import 'package:flutter/material.dart';
import '../services/daily_submission_service.dart';

class DailySubmissionPills extends StatelessWidget {
  const DailySubmissionPills({
    super.key,
    required this.summary,
    this.isLoading = false,
    this.onRefresh,
  });

  final DailySubmissionSummary summary;
  final bool isLoading;
  final VoidCallback? onRefresh;

  static const Color _deepBlue = Color(0xFF1B367D);
  static const Color _warmOrange = Color(0xFFF37021);
  static const Color _submittedGreen = Color(0xFF1E7E48);

  @override
  Widget build(BuildContext context) {
    final submittedLabel = isLoading ? '...' : '${summary.submittedCount}';
    final notSubmittedLabel = isLoading ? '...' : '${summary.notSubmittedCount}';

    return Row(
      children: [
        Expanded(
          child: _SubmissionPillCard(
            label: 'Submitted: $submittedLabel',
            icon: Icons.check_circle,
            accentColor: _submittedGreen,
            backgroundColor: const Color(0xFFF1F8F4),
            borderColor: const Color(0xFFC8E6D4),
            onTap: () => _openStaffListSheet(
              context: context,
              title: 'Submitted Staff',
              staffList: summary.submittedStaff,
              isSubmitted: true,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _SubmissionPillCard(
            label: 'Not Submitted: $notSubmittedLabel',
            icon: Icons.assignment_late_outlined,
            accentColor: _warmOrange,
            backgroundColor: const Color(0xFFFFF6F0),
            borderColor: const Color(0xFFFAD7BE),
            onTap: () => _openStaffListSheet(
              context: context,
              title: 'Not Submitted Staff',
              staffList: summary.notSubmittedStaff,
              isSubmitted: false,
            ),
          ),
        ),
      ],
    );
  }

  void _openStaffListSheet({
    required BuildContext context,
    required String title,
    required List> staffList,
    required bool isSubmitted,
  }) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (ctx) {
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.6,
          minChildSize: 0.35,
          maxChildSize: 0.9,
          builder: (_, scrollController) {
            return Column(
              children: [
                const SizedBox(height: 10),
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 8, 10),
                  child: Row(
                    children: [
                      Icon(
                        isSubmitted
                            ? Icons.check_circle
                            : Icons.assignment_late_outlined,
                        color: isSubmitted ? _submittedGreen : _warmOrange,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '$title (${staffList.length})',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: _deepBlue,
                          ),
                        ),
                      ),
                      if (onRefresh != null)
                        IconButton(
                          icon: const Icon(Icons.refresh, color: _deepBlue),
                          tooltip: 'Refresh',
                          onPressed: () {
                            Navigator.pop(ctx);
                            onRefresh!();
                          },
                        ),
                      IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: staffList.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Text(
                              isSubmitted
                                  ? 'No staff have submitted their daily activity report yet.'
                                  : 'All active staff have submitted their daily activity report.',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: Colors.grey.shade600),
                            ),
                          ),
                        )
                      : ListView.separated(
                          controller: scrollController,
                          itemCount: staffList.length,
                          separatorBuilder: (_, __) => const Divider(height: 1),
                          itemBuilder: (_, index) {
                            final person = staffList[index];
                            final name =
                                (person['full_name'] ?? 'Unknown Staff')
                                    .toString();
                            final details = [
                              if (person['team'] != null &&
                                  person['team'].toString().trim().isNotEmpty)
                                person['team'].toString().trim(),
                              if (person['role'] != null &&
                                  person['role'].toString().trim().isNotEmpty)
                                person['role'].toString().trim(),
                            ].join(' • ');

                            return ListTile(
                              leading: CircleAvatar(
                                backgroundColor: _deepBlue.withOpacity(0.1),
                                foregroundColor: _deepBlue,
                                child: Text(
                                  name.isNotEmpty ? name[0].toUpperCase() : '?',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              title: Text(
                                name,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  color: _deepBlue,
                                ),
                              ),
                              subtitle:
                                  details.isNotEmpty ? Text(details) : null,
                              trailing: Icon(
                                isSubmitted
                                    ? Icons.verified
                                    : Icons.schedule,
                                color:
                                    isSubmitted ? _submittedGreen : _warmOrange,
                                size: 20,
                              ),
                            );
                          },
                        ),
                ),
              ],
            );
          },
        );
      },
    );
  }
}

class _SubmissionPillCard extends StatelessWidget {
  const _SubmissionPillCard({
    required this.label,
    required this.icon,
    required this.accentColor,
    required this.backgroundColor,
    required this.borderColor,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final Color accentColor;
  final Color backgroundColor;
  final Color borderColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: backgroundColor,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: borderColor),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 18, color: accentColor),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: accentColor,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
