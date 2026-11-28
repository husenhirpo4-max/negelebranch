import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../services/supabase_service.dart';
import '../../theme/app_theme.dart';
import '../../routes/app_routes.dart';

class ActionMenuScreen extends StatelessWidget {
  const ActionMenuScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final user = SupabaseService.instance.currentUser;
    final isManager =
        (user?.isManager ?? false) || (user?.isSuperAdmin ?? false);

    if (!isManager) {
      return Scaffold(
        backgroundColor: AppTheme.backgroundLight,
        appBar: AppBar(
          backgroundColor: const Color(0xFF0A1628),
          title: Text(
            'Action',
            style: GoogleFonts.notoSerif(
              color: Colors.white,
              fontWeight: FontWeight.w700,
              fontSize: 18,
            ),
          ),
          iconTheme: const IconThemeData(color: Colors.white),
        ),
        body: Center(
          child: Text(
            'Access denied',
            style: GoogleFonts.notoSerif(color: AppTheme.textSecondary),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: AppTheme.backgroundLight,
      appBar: AppBar(
        backgroundColor: const Color(0xFF0A1628),
        title: Text(
          'Action',
          style: GoogleFonts.notoSerif(
            color: Colors.white,
            fontWeight: FontWeight.w700,
            fontSize: 18,
          ),
        ),
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF0A1628), Color(0xFF1A3A5C)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.admin_panel_settings_rounded,
                    color: Color(0xFFFF8C00),
                    size: 28,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Branch Manager Actions',
                          style: GoogleFonts.notoSerif(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                            fontSize: 16,
                          ),
                        ),
                        Text(
                          user?.branch ?? '',
                          style: GoogleFonts.notoSerif(
                            color: const Color(0xFFFFAA33),
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // Letters Section
            Text(
              'Official Letters',
              style: GoogleFonts.notoSerif(
                color: AppTheme.textPrimary,
                fontWeight: FontWeight.w700,
                fontSize: 15,
              ),
            ),
            const SizedBox(height: 12),

            _ActionCard(
              icon: Icons.emoji_events_rounded,
              iconColor: const Color(0xFF2E7D32),
              iconBg: const Color(0xFFD4EDDA),
              title: 'Recognition Letter',
              subtitle: 'Issue a letter of recognition for best performance',
              onTap: () => context.push(AppRoutes.recognitionLetterScreen),
            ),
            const SizedBox(height: 12),

            // Underperformance / Reminder Letters section
            Text(
              'Reminder Letters',
              style: GoogleFonts.notoSerif(
                color: AppTheme.textPrimary,
                fontWeight: FontWeight.w700,
                fontSize: 15,
              ),
            ),
            const SizedBox(height: 12),

            _ActionCard(
              icon: Icons.trending_down_rounded,
              iconColor: const Color(0xFFE65100),
              iconBg: const Color(0xFFFFE8D6),
              title: 'Underperformance',
              subtitle: 'Reminder on Underperformance During the Current Month',
              onTap: () => context.push(
                AppRoutes.underperformanceLetterScreen,
                extra: 'underperformance_reminder',
              ),
            ),
            const SizedBox(height: 10),

            _ActionCard(
              icon: Icons.assignment_late_rounded,
              iconColor: const Color(0xFF7B1FA2),
              iconBg: const Color(0xFFF3E5F5),
              title: 'Failure to Submit Report',
              subtitle: 'Reminder on Failure to Submit Report on Time',
              onTap: () => context.push(
                AppRoutes.underperformanceLetterScreen,
                extra: 'failure_to_submit_report',
              ),
            ),
            const SizedBox(height: 10),

            _ActionCard(
              icon: Icons.report_problem_rounded,
              iconColor: const Color(0xFFC62828),
              iconBg: const Color(0xFFFFEBEE),
              title: 'False Reports',
              subtitle:
                  'Reminder on Repeated Submission of Inaccurate or False Reports',
              onTap: () => context.push(
                AppRoutes.underperformanceLetterScreen,
                extra: 'false_reports',
              ),
            ),
            const SizedBox(height: 10),

            _ActionCard(
              icon: Icons.battery_alert_rounded,
              iconColor: const Color(0xFF1565C0),
              iconBg: const Color(0xFFE3F2FD),
              title: 'Low Engagement',
              subtitle: 'Reminder on Low Daily Activity and Engagement',
              onTap: () => context.push(
                AppRoutes.underperformanceLetterScreen,
                extra: 'low_engagement',
              ),
            ),

            const SizedBox(height: 24),

            // History Section
            Text(
              'Records',
              style: GoogleFonts.notoSerif(
                color: AppTheme.textPrimary,
                fontWeight: FontWeight.w700,
                fontSize: 15,
              ),
            ),
            const SizedBox(height: 12),

            _ActionCard(
              icon: Icons.history_rounded,
              iconColor: const Color(0xFF1565C0),
              iconBg: const Color(0xFFE3F2FD),
              title: 'Letter History',
              subtitle: 'View, edit, and delete letters issued for your branch',
              onTap: () => context.push(AppRoutes.letterHistoryScreen),
            ),
          ],
        ),
      ),
    );
  }
}

class _ActionCard extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final Color iconBg;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _ActionCard({
    required this.icon,
    required this.iconColor,
    required this.iconBg,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
      elevation: 0,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFE5E7EB)),
          ),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: iconBg,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: iconColor, size: 24),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: GoogleFonts.notoSerif(
                        color: AppTheme.textPrimary,
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: GoogleFonts.notoSerif(
                        color: AppTheme.textSecondary,
                        fontSize: 12,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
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
  }
}
