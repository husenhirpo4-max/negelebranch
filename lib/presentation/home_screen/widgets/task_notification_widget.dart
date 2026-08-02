import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../services/supabase_service.dart';

class TaskNotificationWidget extends StatefulWidget {
  final String username;
  final VoidCallback? onTap;

  const TaskNotificationWidget({super.key, required this.username, this.onTap});

  @override
  State<TaskNotificationWidget> createState() => _TaskNotificationWidgetState();
}

class _TaskNotificationWidgetState extends State<TaskNotificationWidget>
    with SingleTickerProviderStateMixin {
  List<Map<String, dynamic>> _assignments = [];
  bool _isLoading = true;
  Timer? _countdownTimer;
  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat(reverse: true);
    _pulseAnimation = Tween<double>(begin: 0.95, end: 1.05).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );
    _loadAssignments();
    _countdownTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    _pulseController.dispose();
    super.dispose();
  }

  Future<void> _loadAssignments() async {
    try {
      final data = await SupabaseService.instance.getMyTaskAssignments(
        widget.username,
      );
      if (mounted) {
        setState(() {
          _assignments = data.where((a) {
            final status = (a['status']?.toString() ?? '').toLowerCase();
            return status == 'pending' || status == 'in progress';
          }).toList();
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  String _getCountdown(Map<String, dynamic> assignment) {
    final task = assignment['task'] as Map<String, dynamic>? ?? {};
    final dueStr = task['due_datetime']?.toString() ?? '';
    if (dueStr.isEmpty) return 'No due date';
    try {
      final due = DateTime.parse(dueStr);
      final now = DateTime.now();
      final diff = due.difference(now);
      if (diff.isNegative) {
        final overdue = now.difference(due);
        if (overdue.inDays > 0) {
          return 'Overdue by ${overdue.inDays} Day${overdue.inDays > 1 ? 's' : ''}';
        }
        return 'Overdue by ${overdue.inHours} Hour${overdue.inHours > 1 ? 's' : ''}';
      }
      if (diff.inDays == 1) return 'Due Tomorrow';
      if (diff.inDays > 1) return 'Due in ${diff.inDays} Days';
      if (diff.inHours > 0) return 'Due in ${diff.inHours} Hours';
      return 'Due Soon';
    } catch (_) {
      return 'No due date';
    }
  }

  bool _isOverdue(Map<String, dynamic> assignment) {
    final task = assignment['task'] as Map<String, dynamic>? ?? {};
    final dueStr = task['due_datetime']?.toString() ?? '';
    if (dueStr.isEmpty) return false;
    try {
      return DateTime.parse(dueStr).isBefore(DateTime.now());
    } catch (_) {
      return false;
    }
  }

  DateTime? _getNextDueDate() {
    DateTime? next;
    for (final a in _assignments) {
      final task = a['task'] as Map<String, dynamic>? ?? {};
      final dueStr = task['due_datetime']?.toString() ?? '';
      if (dueStr.isEmpty) continue;
      try {
        final due = DateTime.parse(dueStr);
        if (next == null || due.isBefore(next)) next = due;
      } catch (_) {}
    }
    return next;
  }

  String _getHighestPriority() {
    final priorities = _assignments.map((a) {
      final task = a['task'] as Map<String, dynamic>? ?? {};
      return (task['priority']?.toString() ?? 'Medium');
    }).toList();
    if (priorities.contains('High')) return 'High';
    if (priorities.contains('Medium')) return 'Medium';
    return 'Low';
  }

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

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF0A1628), Color(0xFF1A3A6B)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(16),
        ),
        child: const Center(
          child: SizedBox(
            width: 24,
            height: 24,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: Color(0xFFFF8C00),
            ),
          ),
        ),
      );
    }

    if (_assignments.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF0A1628), Color(0xFF1A3A6B)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: const Color(0xFFFF8C00).withAlpha(60),
            width: 1.5,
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
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFFFF8C00).withAlpha(80),
                    blurRadius: 8,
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
                    '✅ No Active Tasks',
                    style: GoogleFonts.playfairDisplay(
                      color: const Color(0xFFFF8C00),
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'You have no pending task assignments.',
                    style: GoogleFonts.inter(
                      color: Colors.white.withAlpha(180),
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    final priority = _getHighestPriority();
    final nextDue = _getNextDueDate();
    final countdownText = _assignments.isNotEmpty
        ? _getCountdown(_assignments.first)
        : '';
    final overdue = _assignments.isNotEmpty && _isOverdue(_assignments.first);

    return GestureDetector(
      onTap: widget.onTap,
      child: ScaleTransition(
        scale: _pulseAnimation,
        child: Container(
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF0A1628), Color(0xFF1A3A6B)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: const Color(0xFFFF8C00).withAlpha(180),
              width: 2,
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFFFF8C00).withAlpha(60),
                blurRadius: 16,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // ── Header ──
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFFF8C00).withAlpha(30),
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(16),
                    topRight: Radius.circular(16),
                  ),
                ),
                child: Row(
                  children: [
                    // Bank logo in circle
                    Container(
                      width: 44,
                      height: 44,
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
                      padding: const EdgeInsets.all(5),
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
                            '📋 You Have Task Assignment',
                            style: GoogleFonts.playfairDisplay(
                              color: const Color(0xFFFF8C00),
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Tap to view task details',
                            style: GoogleFonts.inter(
                              color: Colors.white.withAlpha(160),
                              fontSize: 10,
                            ),
                          ),
                        ],
                      ),
                    ),
                    // Active badge
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFF8C00),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        '${_assignments.length}',
                        style: GoogleFonts.inter(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              // ── Info rows ──
              Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: _infoTile(
                            icon: Icons.assignment_turned_in_rounded,
                            label: 'Active Tasks',
                            value: '${_assignments.length}',
                            valueColor: const Color(0xFFFF8C00),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _infoTile(
                            icon: Icons.flag_rounded,
                            label: 'Priority',
                            value: priority,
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
                            icon: overdue
                                ? Icons.warning_amber_rounded
                                : Icons.timer_rounded,
                            label: 'Next Due',
                            value: countdownText,
                            valueColor: overdue
                                ? Colors.red.shade400
                                : Colors.green.shade400,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _infoTile(
                            icon: Icons.info_outline_rounded,
                            label: 'Status',
                            value:
                                _assignments.first['status']?.toString() ??
                                'Pending',
                            valueColor: Colors.blue.shade300,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              // ── Tap hint ──
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 8),
                decoration: BoxDecoration(
                  color: const Color(0xFFFF8C00).withAlpha(20),
                  borderRadius: const BorderRadius.only(
                    bottomLeft: Radius.circular(16),
                    bottomRight: Radius.circular(16),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
                      Icons.touch_app_rounded,
                      color: Color(0xFFFF8C00),
                      size: 14,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'Tap to open Task Details',
                      style: GoogleFonts.inter(
                        color: const Color(0xFFFF8C00),
                        fontWeight: FontWeight.w600,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _infoTile({
    required IconData icon,
    required String label,
    required String value,
    required Color valueColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white.withAlpha(15),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.white.withAlpha(30)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: Colors.white.withAlpha(160), size: 12),
              const SizedBox(width: 4),
              Text(
                label,
                style: GoogleFonts.inter(
                  color: Colors.white.withAlpha(160),
                  fontSize: 9,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
          const SizedBox(height: 3),
          Text(
            value,
            style: GoogleFonts.playfairDisplay(
              color: valueColor,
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
