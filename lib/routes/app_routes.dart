import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../presentation/approval_dashboard_screen/approval_dashboard_screen.dart';
import '../presentation/branch_kpi_report_screen/branch_kpi_report_screen.dart';
import '../presentation/branch_manager_reports_screen/branch_manager_reports_screen.dart';
import '../presentation/change_password_screen/change_password_screen.dart';
import '../presentation/daily_report_screen/daily_report_screen.dart';
import '../presentation/daily_notes_screen/daily_notes_screen.dart';
import '../presentation/ekub_screen/ekub_screen.dart';
import '../presentation/ekub_report_screen/ekub_report_screen.dart';
import '../presentation/employee_activity_report_screen/employee_activity_report_screen.dart';
import '../presentation/employees_data_screen/employees_data_screen.dart';
import '../presentation/home_screen/home_screen.dart';
import '../presentation/loan_followup_screen/loan_followup_screen.dart';
import '../presentation/manager_staff_panel_screen/manager_staff_panel_screen.dart';
import '../presentation/mapping_request_screen/mapping_request_screen.dart';
import '../presentation/mapping_request_screen/manager_mapping_requests_screen.dart';
import '../presentation/my_request_screen/my_request_screen.dart';
import '../presentation/my_request_screen/area_manager_requests_screen.dart';
import '../presentation/my_tasks_screen/my_tasks_screen.dart';
import '../presentation/password_change_activity_screen/password_change_activity_screen.dart';
import '../presentation/report_details_screen/report_details_screen.dart';
import '../presentation/sign_up_login_screen/sign_up_login_screen.dart';
import '../presentation/task_assignment_screen/task_assignment_screen.dart';
import '../presentation/task_dashboard_screen/task_dashboard_screen.dart';
import '../presentation/team_report_screen/team_report_screen.dart';
import '../presentation/performer_ranking_report_screen/performer_ranking_report_screen.dart';
import '../presentation/task_assignment_report_screen/task_assignment_report_screen.dart';
import '../presentation/admin_version_screen/admin_version_screen.dart';
import '../presentation/action_menu_screen/action_menu_screen.dart';
import '../presentation/action_menu_screen/recognition_letter_screen.dart';
import '../presentation/action_menu_screen/underperformance_letter_screen.dart';
import '../presentation/action_menu_screen/letter_history_screen.dart';
import '../presentation/action_menu_screen/my_letters_screen.dart';
import '../presentation/branch_management_screen/branch_management_screen.dart';
import '../presentation/info_menu_screen/info_menu_screen.dart';
import '../services/supabase_service.dart';
import '../widgets/app_scaffold.dart';
import '../presentation/activity_management_screen/activity_management_screen.dart';
import '../presentation/telegram_settings_screen/telegram_settings_screen.dart';
import '../presentation/telegram_delivery_screen/telegram_delivery_screen.dart';
import '../presentation/telegram_admin_screen/telegram_admin_screen.dart';
import '../presentation/manager_requests_screen/manager_requests_screen.dart';
import '../presentation/plan_screen/plan_screen.dart' hide Column;
import '../presentation/deposit_performance_screen/deposit_performance_screen.dart';
import '../presentation/arsi_negele_scorecard_screen/arsi_negele_scorecard_screen.dart';
import '../presentation/comparison_screen/comparison_screen.dart';
import '../presentation/business_card_screen/business_card_screen.dart';

class AppRoutes {
  static const String initial = '/';
  static const String signUpLoginScreen = '/sign-up-login-screen';
  static const String homeScreen = '/home-screen';
  static const String dailyReportScreen = '/daily-report-screen';
  static const String dailyNotesScreen = '/daily-notes-screen';
  static const String approvalDashboardScreen = '/approval-dashboard-screen';
  static const String ekubScreen = '/ekub-screen';
  static const String employeesDataScreen = '/employees-data-screen';
  static const String branchKpiReportScreen = '/branch-kpi-report-screen';
  static const String teamReportScreen = '/team-report-screen';
  static const String changePasswordScreen = '/change-password-screen';
  static const String managerStaffPanelScreen = '/manager-staff-panel-screen';
  static const String branchManagerReportsScreen =
      '/branch-manager-reports-screen';
  static const String passwordChangeActivityScreen =
      '/password-change-activity-screen';
  static const String employeeActivityReportScreen =
      '/employee-activity-report-screen';
  static const String reportDetailsScreen = '/report-details-screen';
  static const String taskAssignmentScreen = '/task-assignment-screen';
  static const String myTasksScreen = '/my-tasks-screen';
  static const String taskDashboardScreen = '/task-dashboard-screen';
  static const String performerRankingReportScreen =
      '/performer-ranking-report-screen';
  static const String taskDetailScreen = '/task-detail-screen';
  static const String taskAssignmentReportScreen =
      '/task-assignment-report-screen';
  static const String mappingRequestScreen = '/mapping-request-screen';
  static const String managerMappingRequestsScreen =
      '/manager-mapping-requests-screen';
  static const String adminVersionScreen = '/admin-version-screen';
  static const String myRequestScreen = '/my-request-screen';
  static const String areaManagerRequestsScreen =
      '/area-manager-requests-screen';
  static const String actionMenuScreen = '/action-menu-screen';
  static const String recognitionLetterScreen = '/recognition-letter-screen';
  static const String underperformanceLetterScreen =
      '/underperformance-letter-screen';
  static const String letterHistoryScreen = '/letter-history-screen';
  static const String myLettersScreen = '/my-letters-screen';
  static const String letterPdfPreviewScreen = '/letter-pdf-preview-screen';
  static const String branchManagementScreen = '/branch-management-screen';
  static const String ekubReportScreen = '/ekub-report-screen';
  static const String infoMenuScreen = '/info-menu-screen';
  static const String activityManagementScreen = '/activity-management-screen';
  static const String telegramSettingsScreen = '/telegram-settings-screen';
  static const String telegramDeliveryScreen = '/telegram-delivery-screen';
  static const String telegramAdminScreen = '/telegram-admin-screen';
  static const String managerRequestsScreen = '/manager-requests-screen';
  static const String planScreen = '/plan-screen';
  static const String depositPerformanceScreen = '/deposit-performance-screen';
  static const String loanFollowupScreen = '/loan-followup-screen';
  static const String arsiNegeleScorecard = '/arsi-negele-scorecard';
  static const String comparisonScreen = '/comparison-screen';
  static const String businessCardScreen = '/business-card-screen';
}

final GoRouter appRouter = GoRouter(
  initialLocation: AppRoutes.initial,
  redirect: (context, state) {
    final isLoggedIn = SupabaseService.instance.isLoggedIn;
    final isLoginPage =
        state.matchedLocation == AppRoutes.initial ||
        state.matchedLocation == AppRoutes.signUpLoginScreen;

    // Not logged in and trying to see a protected page → back to login.
    if (!isLoggedIn && !isLoginPage) return AppRoutes.initial;

    // Already logged in (typically via a restored "Remember Me" session)
    // and the router is trying to show the login screen → forward
    // straight to the home screen instead.
    if (isLoggedIn && isLoginPage) {
      final user = SupabaseService.instance.currentUser;
      if (user?.isRestrictedSession == true) {
        return AppRoutes.reportDetailsScreen;
      }
      return AppRoutes.homeScreen;
    }

    // Restricted session: only allow Rpt Details screen
    final user = SupabaseService.instance.currentUser;
    if (user?.isRestrictedSession == true && !isLoginPage) {
      if (state.matchedLocation != AppRoutes.reportDetailsScreen) {
        return AppRoutes.reportDetailsScreen;
      }
    }

    return null;
  },
  routes: [
    GoRoute(
      path: AppRoutes.initial,
      pageBuilder: (context, state) => CustomTransitionPage(
        key: state.pageKey,
        child: const SignUpLoginScreen(),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          return FadeTransition(
            opacity: CurvedAnimation(
              parent: animation,
              curve: Curves.easeOutCubic,
            ),
            child: child,
          );
        },
        transitionDuration: const Duration(milliseconds: 280),
      ),
    ),
    GoRoute(
      path: AppRoutes.signUpLoginScreen,
      pageBuilder: (context, state) => CustomTransitionPage(
        key: state.pageKey,
        child: const SignUpLoginScreen(),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          return FadeTransition(
            opacity: CurvedAnimation(
              parent: animation,
              curve: Curves.easeOutCubic,
            ),
            child: child,
          );
        },
        transitionDuration: const Duration(milliseconds: 280),
      ),
    ),
    // Change Password — accessible to all logged-in users
    GoRoute(
      path: AppRoutes.changePasswordScreen,
      pageBuilder: (context, state) => CustomTransitionPage(
        key: state.pageKey,
        child: const ChangePasswordScreen(),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          return SlideTransition(
            position: Tween<Offset>(begin: const Offset(1, 0), end: Offset.zero)
                .animate(
                  CurvedAnimation(
                    parent: animation,
                    curve: Curves.easeOutCubic,
                  ),
                ),
            child: child,
          );
        },
        transitionDuration: const Duration(milliseconds: 280),
      ),
    ),
    // Manager Staff Panel
    GoRoute(
      path: AppRoutes.managerStaffPanelScreen,
      pageBuilder: (context, state) => CustomTransitionPage(
        key: state.pageKey,
        child: const ManagerStaffPanelScreen(),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          return SlideTransition(
            position: Tween<Offset>(begin: const Offset(1, 0), end: Offset.zero)
                .animate(
                  CurvedAnimation(
                    parent: animation,
                    curve: Curves.easeOutCubic,
                  ),
                ),
            child: child,
          );
        },
        transitionDuration: const Duration(milliseconds: 280),
      ),
    ),
    // Branch Manager Reports
    GoRoute(
      path: AppRoutes.branchManagerReportsScreen,
      pageBuilder: (context, state) => CustomTransitionPage(
        key: state.pageKey,
        child: const BranchManagerReportsScreen(),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          return SlideTransition(
            position: Tween<Offset>(begin: const Offset(1, 0), end: Offset.zero)
                .animate(
                  CurvedAnimation(
                    parent: animation,
                    curve: Curves.easeOutCubic,
                  ),
                ),
            child: child,
          );
        },
        transitionDuration: const Duration(milliseconds: 280),
      ),
    ),
    // Password Change Activity — Branch Manager only
    GoRoute(
      path: AppRoutes.passwordChangeActivityScreen,
      pageBuilder: (context, state) => CustomTransitionPage(
        key: state.pageKey,
        child: const PasswordChangeActivityScreen(),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          return SlideTransition(
            position: Tween<Offset>(begin: const Offset(1, 0), end: Offset.zero)
                .animate(
                  CurvedAnimation(
                    parent: animation,
                    curve: Curves.easeOutCubic,
                  ),
                ),
            child: child,
          );
        },
        transitionDuration: const Duration(milliseconds: 280),
      ),
    ),
    GoRoute(
      path: AppRoutes.taskDashboardScreen,
      pageBuilder: (context, state) => CustomTransitionPage(
        key: state.pageKey,
        child: const TaskDashboardScreen(),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          return SlideTransition(
            position: Tween<Offset>(begin: const Offset(1, 0), end: Offset.zero)
                .animate(
                  CurvedAnimation(
                    parent: animation,
                    curve: Curves.easeOutCubic,
                  ),
                ),
            child: child,
          );
        },
        transitionDuration: const Duration(milliseconds: 280),
      ),
    ),
    GoRoute(
      path: AppRoutes.performerRankingReportScreen,
      pageBuilder: (context, state) => CustomTransitionPage(
        key: state.pageKey,
        child: const PerformerRankingReportScreen(),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          return SlideTransition(
            position: Tween<Offset>(begin: const Offset(1, 0), end: Offset.zero)
                .animate(
                  CurvedAnimation(
                    parent: animation,
                    curve: Curves.easeOutCubic,
                  ),
                ),
            child: child,
          );
        },
        transitionDuration: const Duration(milliseconds: 280),
      ),
    ),
    GoRoute(
      path: AppRoutes.taskAssignmentReportScreen,
      pageBuilder: (context, state) => CustomTransitionPage(
        key: state.pageKey,
        child: const TaskAssignmentReportScreen(),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          return SlideTransition(
            position: Tween<Offset>(begin: const Offset(1, 0), end: Offset.zero)
                .animate(
                  CurvedAnimation(
                    parent: animation,
                    curve: Curves.easeOutCubic,
                  ),
                ),
            child: child,
          );
        },
        transitionDuration: const Duration(milliseconds: 280),
      ),
    ),
    GoRoute(
      path: AppRoutes.adminVersionScreen,
      pageBuilder: (context, state) => CustomTransitionPage(
        key: state.pageKey,
        child: const AdminVersionScreen(),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          return SlideTransition(
            position: Tween<Offset>(begin: const Offset(1, 0), end: Offset.zero)
                .animate(
                  CurvedAnimation(
                    parent: animation,
                    curve: Curves.easeOutCubic,
                  ),
                ),
            child: child,
          );
        },
        transitionDuration: const Duration(milliseconds: 280),
      ),
    ),
    GoRoute(
      path: AppRoutes.areaManagerRequestsScreen,
      pageBuilder: (context, state) => CustomTransitionPage(
        key: state.pageKey,
        child: const AreaManagerRequestsScreen(),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          return SlideTransition(
            position: Tween<Offset>(begin: const Offset(1, 0), end: Offset.zero)
                .animate(
                  CurvedAnimation(
                    parent: animation,
                    curve: Curves.easeOutCubic,
                  ),
                ),
            child: child,
          );
        },
        transitionDuration: const Duration(milliseconds: 280),
      ),
    ),
    // Action Menu
    GoRoute(
      path: AppRoutes.actionMenuScreen,
      pageBuilder: (context, state) => CustomTransitionPage(
        key: state.pageKey,
        child: const ActionMenuScreen(),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          return SlideTransition(
            position: Tween<Offset>(begin: const Offset(1, 0), end: Offset.zero)
                .animate(
                  CurvedAnimation(
                    parent: animation,
                    curve: Curves.easeOutCubic,
                  ),
                ),
            child: child,
          );
        },
        transitionDuration: const Duration(milliseconds: 280),
      ),
    ),
    GoRoute(
      path: AppRoutes.recognitionLetterScreen,
      pageBuilder: (context, state) => CustomTransitionPage(
        key: state.pageKey,
        child: const RecognitionLetterScreen(),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          return SlideTransition(
            position: Tween<Offset>(begin: const Offset(1, 0), end: Offset.zero)
                .animate(
                  CurvedAnimation(
                    parent: animation,
                    curve: Curves.easeOutCubic,
                  ),
                ),
            child: child,
          );
        },
        transitionDuration: const Duration(milliseconds: 280),
      ),
    ),
    GoRoute(
      path: AppRoutes.underperformanceLetterScreen,
      pageBuilder: (context, state) => CustomTransitionPage(
        key: state.pageKey,
        child: UnderperformanceLetterScreen(
          letterType: (state.extra as String?) ?? 'underperformance_reminder',
        ),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          return SlideTransition(
            position: Tween<Offset>(begin: const Offset(1, 0), end: Offset.zero)
                .animate(
                  CurvedAnimation(
                    parent: animation,
                    curve: Curves.easeOutCubic,
                  ),
                ),
            child: child,
          );
        },
        transitionDuration: const Duration(milliseconds: 280),
      ),
    ),
    GoRoute(
      path: AppRoutes.letterHistoryScreen,
      pageBuilder: (context, state) => CustomTransitionPage(
        key: state.pageKey,
        child: const LetterHistoryScreen(),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          return SlideTransition(
            position: Tween<Offset>(begin: const Offset(1, 0), end: Offset.zero)
                .animate(
                  CurvedAnimation(
                    parent: animation,
                    curve: Curves.easeOutCubic,
                  ),
                ),
            child: child,
          );
        },
        transitionDuration: const Duration(milliseconds: 280),
      ),
    ),
    GoRoute(
      path: AppRoutes.myLettersScreen,
      pageBuilder: (context, state) => CustomTransitionPage(
        key: state.pageKey,
        child: const MyLettersScreen(),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          return SlideTransition(
            position: Tween<Offset>(begin: const Offset(1, 0), end: Offset.zero)
                .animate(
                  CurvedAnimation(
                    parent: animation,
                    curve: Curves.easeOutCubic,
                  ),
                ),
            child: child,
          );
        },
        transitionDuration: const Duration(milliseconds: 280),
      ),
    ),
    // Branch Management — Super Admin (hussienh) only
    GoRoute(
      path: AppRoutes.branchManagementScreen,
      pageBuilder: (context, state) => CustomTransitionPage(
        key: state.pageKey,
        child: const BranchManagementScreen(),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          return SlideTransition(
            position: Tween<Offset>(begin: const Offset(1, 0), end: Offset.zero)
                .animate(
                  CurvedAnimation(
                    parent: animation,
                    curve: Curves.easeOutCubic,
                  ),
                ),
            child: child,
          );
        },
        transitionDuration: const Duration(milliseconds: 280),
      ),
    ),
    // Ekub Report — hussienh (Arsi Negele Branch) only
    GoRoute(
      path: AppRoutes.ekubReportScreen,
      pageBuilder: (context, state) => CustomTransitionPage(
        key: state.pageKey,
        child: const EkubReportScreen(),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          return SlideTransition(
            position: Tween<Offset>(begin: const Offset(1, 0), end: Offset.zero)
                .animate(
                  CurvedAnimation(
                    parent: animation,
                    curve: Curves.easeOutCubic,
                  ),
                ),
            child: child,
          );
        },
        transitionDuration: const Duration(milliseconds: 280),
      ),
    ),
    // Info Menu — managers upload, employees view own docs
    GoRoute(
      path: AppRoutes.infoMenuScreen,
      pageBuilder: (context, state) => CustomTransitionPage(
        key: state.pageKey,
        child: const InfoMenuScreen(),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          return SlideTransition(
            position: Tween<Offset>(begin: const Offset(1, 0), end: Offset.zero)
                .animate(
                  CurvedAnimation(
                    parent: animation,
                    curve: Curves.easeOutCubic,
                  ),
                ),
            child: child,
          );
        },
        transitionDuration: const Duration(milliseconds: 280),
      ),
    ),
    // Activity Management — Super Admin (hussienh) only
    GoRoute(
      path: AppRoutes.activityManagementScreen,
      pageBuilder: (context, state) => CustomTransitionPage(
        key: state.pageKey,
        child: const ActivityManagementScreen(),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          return SlideTransition(
            position: Tween<Offset>(begin: const Offset(1, 0), end: Offset.zero)
                .animate(
                  CurvedAnimation(
                    parent: animation,
                    curve: Curves.easeOutCubic,
                  ),
                ),
            child: child,
          );
        },
        transitionDuration: const Duration(milliseconds: 280),
      ),
    ),
    // Telegram Settings — Employee
    GoRoute(
      path: AppRoutes.telegramSettingsScreen,
      pageBuilder: (context, state) => CustomTransitionPage(
        key: state.pageKey,
        child: const TelegramSettingsScreen(),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          return SlideTransition(
            position: Tween<Offset>(begin: const Offset(1, 0), end: Offset.zero)
                .animate(
                  CurvedAnimation(
                    parent: animation,
                    curve: Curves.easeOutCubic,
                  ),
                ),
            child: child,
          );
        },
        transitionDuration: const Duration(milliseconds: 280),
      ),
    ),
    // Telegram Delivery — Manager
    GoRoute(
      path: AppRoutes.telegramDeliveryScreen,
      pageBuilder: (context, state) => CustomTransitionPage(
        key: state.pageKey,
        child: const TelegramDeliveryScreen(),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          return SlideTransition(
            position: Tween<Offset>(begin: const Offset(1, 0), end: Offset.zero)
                .animate(
                  CurvedAnimation(
                    parent: animation,
                    curve: Curves.easeOutCubic,
                  ),
                ),
            child: child,
          );
        },
        transitionDuration: const Duration(milliseconds: 280),
      ),
    ),
    // Telegram Admin — Super Admin
    GoRoute(
      path: AppRoutes.telegramAdminScreen,
      pageBuilder: (context, state) => CustomTransitionPage(
        key: state.pageKey,
        child: const TelegramAdminScreen(),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          return SlideTransition(
            position: Tween<Offset>(begin: const Offset(1, 0), end: Offset.zero)
                .animate(
                  CurvedAnimation(
                    parent: animation,
                    curve: Curves.easeOutCubic,
                  ),
                ),
            child: child,
          );
        },
        transitionDuration: const Duration(milliseconds: 280),
      ),
    ),
    // Daily Notes & Reminders — Branch Managers only
    GoRoute(
      path: AppRoutes.dailyNotesScreen,
      pageBuilder: (context, state) => CustomTransitionPage(
        key: state.pageKey,
        child: const DailyNotesScreen(),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          return SlideTransition(
            position: Tween<Offset>(begin: const Offset(1, 0), end: Offset.zero)
                .animate(
                  CurvedAnimation(
                    parent: animation,
                    curve: Curves.easeOutCubic,
                  ),
                ),
            child: child,
          );
        },
        transitionDuration: const Duration(milliseconds: 280),
      ),
    ),
    // Manager Requests — Branch Managers only
    GoRoute(
      path: AppRoutes.managerRequestsScreen,
      pageBuilder: (context, state) => CustomTransitionPage(
        key: state.pageKey,
        child: const ManagerRequestsScreen(),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          return SlideTransition(
            position: Tween<Offset>(begin: const Offset(1, 0), end: Offset.zero)
                .animate(
                  CurvedAnimation(
                    parent: animation,
                    curve: Curves.easeOutCubic,
                  ),
                ),
            child: child,
          );
        },
        transitionDuration: const Duration(milliseconds: 280),
      ),
    ),
    // Plan Screen — hussienh and Arsi Negele employees
    GoRoute(
      path: AppRoutes.planScreen,
      pageBuilder: (context, state) => CustomTransitionPage(
        key: state.pageKey,
        child: const PlanScreen(),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          return SlideTransition(
            position: Tween<Offset>(begin: const Offset(1, 0), end: Offset.zero)
                .animate(
                  CurvedAnimation(
                    parent: animation,
                    curve: Curves.easeOutCubic,
                  ),
                ),
            child: child,
          );
        },
        transitionDuration: const Duration(milliseconds: 280),
      ),
    ),
    // Deposit → Deposit Performance (role-specific dashboards)
    GoRoute(
      path: AppRoutes.depositPerformanceScreen,
      pageBuilder: (context, state) => CustomTransitionPage(
        key: state.pageKey,
        child: const DepositPerformanceScreen(),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          return SlideTransition(
            position: Tween<Offset>(begin: const Offset(1, 0), end: Offset.zero)
                .animate(
                  CurvedAnimation(
                    parent: animation,
                    curve: Curves.easeOutCubic,
                  ),
                ),
            child: child,
          );
        },
        transitionDuration: const Duration(milliseconds: 280),
      ),
    ),
    // Loan Followup
    GoRoute(
      path: AppRoutes.loanFollowupScreen,
      pageBuilder: (context, state) => CustomTransitionPage(
        key: state.pageKey,
        child: const LoanFollowupScreen(),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          return SlideTransition(
            position: Tween<Offset>(begin: const Offset(1, 0), end: Offset.zero)
                .animate(
                  CurvedAnimation(
                    parent: animation,
                    curve: Curves.easeOutCubic,
                  ),
                ),
            child: child,
          );
        },
        transitionDuration: const Duration(milliseconds: 280),
      ),
    ),
    // Arsi Negele Branch Cascading Scorecard
    GoRoute(
      path: AppRoutes.arsiNegeleScorecard,
      pageBuilder: (context, state) => CustomTransitionPage(
        key: state.pageKey,
        child: const ArsiNegeleScorecard(),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          return SlideTransition(
            position: Tween<Offset>(begin: const Offset(1, 0), end: Offset.zero)
                .animate(
                  CurvedAnimation(
                    parent: animation,
                    curve: Curves.easeOutCubic,
                  ),
                ),
            child: child,
          );
        },
        transitionDuration: const Duration(milliseconds: 280),
      ),
    ),
    // Comparison — More → Plan → Comparison
    GoRoute(
      path: AppRoutes.comparisonScreen,
      pageBuilder: (context, state) => CustomTransitionPage(
        key: state.pageKey,
        child: const ComparisonScreen(),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          return SlideTransition(
            position: Tween<Offset>(begin: const Offset(1, 0), end: Offset.zero)
                .animate(
                  CurvedAnimation(
                    parent: animation,
                    curve: Curves.easeOutCubic,
                  ),
                ),
            child: child,
          );
        },
        transitionDuration: const Duration(milliseconds: 280),
      ),
    ),
    // Business Card — authorized managers only
    GoRoute(
      path: AppRoutes.businessCardScreen,
      pageBuilder: (context, state) => CustomTransitionPage(
        key: state.pageKey,
        child: const BusinessCardScreen(),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          return SlideTransition(
            position: Tween<Offset>(begin: const Offset(1, 0), end: Offset.zero)
                .animate(
                  CurvedAnimation(
                    parent: animation,
                    curve: Curves.easeOutCubic,
                  ),
                ),
            child: child,
          );
        },
        transitionDuration: const Duration(milliseconds: 280),
      ),
    ),
    StatefulShellRoute.indexedStack(
      builder: (context, state, navigationShell) {
        return AppScaffold(navigationShell: navigationShell);
      },
      branches: [
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: AppRoutes.homeScreen,
              pageBuilder: (context, state) =>
                  const NoTransitionPage(child: HomeScreen()),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: AppRoutes.dailyReportScreen,
              pageBuilder: (context, state) =>
                  const NoTransitionPage(child: DailyReportScreen()),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: AppRoutes.approvalDashboardScreen,
              pageBuilder: (context, state) {
                final user = SupabaseService.instance.currentUser;
                final isManager = user?.isManager ?? false;
                final isDirector = user?.isDirector ?? false;
                final isAreaManager = user?.isAreaManager ?? false;
                final isSuperAdmin = user?.isSuperAdmin ?? false;
                // My Reports (approval dashboard) is manager/director/super_admin only
                if (!isManager &&
                    !isDirector &&
                    !isAreaManager &&
                    !isSuperAdmin) {
                  return const NoTransitionPage(
                    child: _AccessDeniedScreen(feature: 'My Reports'),
                  );
                }
                return const NoTransitionPage(child: ApprovalDashboardScreen());
              },
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: AppRoutes.branchKpiReportScreen,
              pageBuilder: (context, state) =>
                  const NoTransitionPage(child: BranchKpiReportScreen()),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: AppRoutes.teamReportScreen,
              pageBuilder: (context, state) =>
                  const NoTransitionPage(child: TeamReportScreen()),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: AppRoutes.ekubScreen,
              pageBuilder: (context, state) {
                final user = SupabaseService.instance.currentUser;
                final branch = user?.branch ?? '';
                final isArsiNegele =
                    branch.toLowerCase().contains('arsi negele') ||
                    branch.toLowerCase().contains('arsinegele');
                final isDirectorOrAreaManager =
                    (user?.isDirector ?? false) ||
                    (user?.isAreaManager ?? false);
                final isManager = user?.isManager ?? false;
                final isSuperAdmin = user?.isSuperAdmin ?? false;
                final isEmployee =
                    !isManager && !isSuperAdmin && !isDirectorOrAreaManager;

                // Director/Area Manager/SuperAdmin: never
                if (isDirectorOrAreaManager || isSuperAdmin) {
                  return const NoTransitionPage(
                    child: _AccessDeniedScreen(feature: 'Ekub'),
                  );
                }
                // Non-Arsi Negele: never
                if (!isArsiNegele) {
                  return const NoTransitionPage(
                    child: _AccessDeniedScreen(feature: 'Ekub'),
                  );
                }
                // Manager: always allowed
                if (isManager) {
                  return const NoTransitionPage(child: EkubScreen());
                }
                // Employee: only on Saturday or Sunday
                if (isEmployee) {
                  final weekday = DateTime.now().weekday;
                  final isWeekend =
                      weekday == DateTime.saturday ||
                      weekday == DateTime.sunday;
                  if (!isWeekend) {
                    return const NoTransitionPage(
                      child: _AccessDeniedScreen(
                        feature: 'Ekub (available on weekends only)',
                      ),
                    );
                  }
                  return const NoTransitionPage(child: EkubScreen());
                }
                return const NoTransitionPage(
                  child: _AccessDeniedScreen(feature: 'Ekub'),
                );
              },
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: AppRoutes.employeesDataScreen,
              pageBuilder: (context, state) {
                final user = SupabaseService.instance.currentUser;
                final isManager = user?.isManager ?? false;
                final isAreaManager = user?.isAreaManager ?? false;
                // Area Manager: access denied to employees screen
                if (isAreaManager) {
                  return const NoTransitionPage(
                    child: _AccessDeniedScreen(feature: 'Employees'),
                  );
                }
                // Super admin also gets full employees screen
                final isSuperAdmin = user?.isSuperAdmin ?? false;
                if (isManager || isSuperAdmin) {
                  return const NoTransitionPage(child: EmployeesDataScreen());
                }
                // Staff: show a placeholder (notifications removed)
                return const NoTransitionPage(child: EmployeesDataScreen());
              },
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: AppRoutes.employeeActivityReportScreen,
              pageBuilder: (context, state) =>
                  const NoTransitionPage(child: EmployeeActivityReportScreen()),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: AppRoutes.reportDetailsScreen,
              pageBuilder: (context, state) =>
                  const NoTransitionPage(child: ReportDetailsScreen()),
            ),
          ],
        ),
        // Branch 9: Task Assignment (manager) / My Tasks (staff)
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: AppRoutes.taskAssignmentScreen,
              pageBuilder: (context, state) =>
                  const NoTransitionPage(child: TaskAssignmentScreen()),
            ),
          ],
        ),
        // Branch 10: My Tasks for staff
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: AppRoutes.myTasksScreen,
              pageBuilder: (context, state) =>
                  const NoTransitionPage(child: MyTasksScreen()),
            ),
          ],
        ),
        // Branch 11: Mapping Request (staff) / Manager Mapping Requests (manager)
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: AppRoutes.mappingRequestScreen,
              pageBuilder: (context, state) {
                final user = SupabaseService.instance.currentUser;
                final isManager = user?.isManager ?? false;
                final isSuperAdmin = user?.isSuperAdmin ?? false;
                final isAreaManager = user?.isAreaManager ?? false;
                // Area Manager: access denied to mapping screen
                if (isAreaManager) {
                  return const NoTransitionPage(
                    child: _AccessDeniedScreen(feature: 'Mapping'),
                  );
                }
                return NoTransitionPage(
                  child: (isManager || isSuperAdmin)
                      ? const ManagerMappingRequestsScreen()
                      : const MappingRequestScreen(),
                );
              },
            ),
          ],
        ),
        // Branch 12: My Request (staff and managers)
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: AppRoutes.myRequestScreen,
              pageBuilder: (context, state) =>
                  const NoTransitionPage(child: MyRequestScreen()),
            ),
          ],
        ),
      ],
    ),
  ],
);

// ─── Access Denied Screen (for Area Manager route protection) ─────────────────
class _AccessDeniedScreen extends StatelessWidget {
  final String feature;
  const _AccessDeniedScreen({required this.feature});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF9FAFB),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: const Color(0xFFFFE8D6),
                  borderRadius: BorderRadius.circular(36),
                ),
                child: const Icon(
                  Icons.lock_rounded,
                  color: Color(0xFFE65100),
                  size: 36,
                ),
              ),
              const SizedBox(height: 20),
              Text(
                'Access Denied',
                style: GoogleFonts.notoSerif(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF111827),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'You do not have permission to access $feature.',
                style: GoogleFonts.notoSerif(
                  fontSize: 14,
                  color: const Color(0xFF6B7280),
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
