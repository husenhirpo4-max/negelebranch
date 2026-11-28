import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../services/supabase_service.dart';
import '../../../services/alert_service.dart';
import '../../../routes/app_routes.dart';
import 'package:go_router/go_router.dart';

/// Shows a task alert popup dialog when the user has pending tasks on login.
/// Call [TaskAlertPopup.showIfNeeded] after login to display the popup.
class TaskAlertPopup {
  static bool _hasShownForSession = false;

  /// Reset the session flag (call on logout)
  static void resetSession() {
    _hasShownForSession = false;
  }

  /// Check for pending tasks and show popup if any exist.
  /// Should be called once after the home screen loads.
  static Future<void> showIfNeeded(
    BuildContext context,
    String username,
  ) async {
    if (_hasShownForSession) return;
    _hasShownForSession = true;

    try {
      final assignments = await SupabaseService.instance.getMyTaskAssignments(
        username,
      );
      final pending = assignments.where((a) {
        final status = (a['status']?.toString() ?? '').toLowerCase();
        return status == 'pending' || status == 'in progress';
      }).toList();

      if (pending.isEmpty) return;
      if (!context.mounted) return;

      final firstTask = pending.first['task'] as Map<String, dynamic>? ?? {};
      final alertTitle = firstTask['title']?.toString() ?? 'Task Assignment';
      AlertService.instance.alert(
        title: 'Task reminder',
        eventType: AlertEventType.approval,
        message: pending.length == 1
            ? 'You have a pending task: $alertTitle'
            : 'You have ${pending.length} pending tasks. First: $alertTitle',
      );

      await showDialog(
        context: context,
        barrierDismissible: true,
        builder: (ctx) => _TaskAlertDialog(
          assignments: pending,
          onOpenTask: () {
            Navigator.of(ctx).pop();
            context.push(AppRoutes.myTasksScreen);
          },
        ),
      );
    } catch (_) {}
  }
}

class _TaskAlertDialog extends StatelessWidget {
  final List<Map<String, dynamic>> assignments;
  final VoidCallback onOpenTask;

  const _TaskAlertDialog({required this.assignments, required this.onOpenTask});

  Color _priorityColor(String priority) {
    switch (priority.toLowerCase()) {
      case 'high':
        return Colors.red.shade600;
      case 'medium':
        return Colors.orange.shade600;
      default:
        return Colors.green.shade600;
    }
  }

  String _formatDate(String? dateStr) {
    if (dateStr == null || dateStr.isEmpty) return 'N/A';
    try {
      final d = DateTime.parse(dateStr);
      return '${d.month}/${d.day}/${d.year}';
    } catch (_) {
      return dateStr;
    }
  }

  @override
  Widget build(BuildContext context) {
    final first = assignments.first;
    final task = first['task'] as Map<String, dynamic>? ?? {};
    final title = task['title']?.toString() ?? 'Task Assignment';
    final assignedBy = task['assigned_by']?.toString() ?? 'Manager';
    final priority = task['priority']?.toString() ?? 'Medium';
    final dueDate = task['due_datetime']?.toString() ?? '';
    final assignedAt = first['assigned_at']?.toString() ?? '';
    final count = assignments.length;

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 40),
      child: Container(
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF0A1628), Color(0xFF1A3A6B)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: const Color(0xFFFF8C00).withAlpha(200),
            width: 2,
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFFFF8C00).withAlpha(80),
              blurRadius: 24,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // ── Header ──
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFFFF8C00).withAlpha(40),
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(18),
                  topRight: Radius.circular(18),
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: const Color(0xFFFF8C00),
                        width: 2,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFFFF8C00).withAlpha(100),
                          blurRadius: 10,
                        ),
                      ],
                    ),
                    padding: const EdgeInsets.all(6),
                    child: Image.asset(
                      'assets/images/awash_logo-1784852610292.png',
                      fit: BoxFit.contain,
                      semanticLabel: 'Awash Bank logo',
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '🔔 Task Alert',
                          style: GoogleFonts.playfairDisplay(
                            color: const Color(0xFFFF8C00),
                            fontWeight: FontWeight.w700,
                            fontSize: 18,
                          ),
                        ),
                        Text(
                          'You have $count pending task${count > 1 ? 's' : ''}',
                          style: GoogleFonts.inter(
                            color: Colors.white.withAlpha(200),
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFF8C00),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      '$count',
                      style: GoogleFonts.inter(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // ── Task details ──
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Task title
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.white.withAlpha(15),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: const Color(0xFFFF8C00).withAlpha(80),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Task Title',
                          style: GoogleFonts.inter(
                            color: Colors.white.withAlpha(140),
                            fontSize: 10,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          title,
                          style: GoogleFonts.playfairDisplay(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  // Info grid
                  Row(
                    children: [
                      Expanded(
                        child: _infoTile(
                          'Assigned By',
                          assignedBy,
                          Icons.person_rounded,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _infoTile(
                          'Priority',
                          priority,
                          Icons.flag_rounded,
                          valueColor: _priorityColor(priority),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: _infoTile(
                          'Assigned',
                          _formatDate(assignedAt),
                          Icons.calendar_today_rounded,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _infoTile(
                          'Due Date',
                          _formatDate(dueDate),
                          Icons.event_rounded,
                          valueColor: Colors.orange.shade300,
                        ),
                      ),
                    ],
                  ),
                  if (count > 1) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.orange.withAlpha(30),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.orange.withAlpha(80)),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.info_outline_rounded,
                            color: Colors.orange,
                            size: 14,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'You have ${count - 1} more pending task${count - 1 > 1 ? 's' : ''}. Tap "View All Tasks" to see them.',
                              style: GoogleFonts.inter(
                                color: Colors.orange.shade200,
                                fontSize: 11,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),

            // ── Actions ──
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white70,
                        side: BorderSide(color: Colors.white.withAlpha(60)),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      child: Text(
                        'Dismiss',
                        style: GoogleFonts.inter(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: ElevatedButton.icon(
                      onPressed: onOpenTask,
                      icon: const Icon(Icons.assignment_rounded, size: 16),
                      label: Text(
                        'View All Tasks',
                        style: GoogleFonts.inter(fontWeight: FontWeight.w700),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFFF8C00),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 12),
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
      ),
    );
  }

  Widget _infoTile(
    String label,
    String value,
    IconData icon, {
    Color? valueColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white.withAlpha(15),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.white.withAlpha(25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: Colors.white.withAlpha(140), size: 11),
              const SizedBox(width: 4),
              Text(
                label,
                style: GoogleFonts.inter(
                  color: Colors.white.withAlpha(140),
                  fontSize: 9,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
          const SizedBox(height: 3),
          Text(
            value,
            style: GoogleFonts.inter(
              color: valueColor ?? Colors.white,
              fontWeight: FontWeight.w700,
              fontSize: 11,
            ),
            overflow: TextOverflow.ellipsis,
            maxLines: 1,
          ),
        ],
      ),
    );
  }
}
