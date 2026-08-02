import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../presentation/approval_dashboard_screen/approval_dashboard_screen.dart';
import '../presentation/branch_info_screen/branch_info_screen.dart';
import '../presentation/branch_kpi_report_screen/branch_kpi_report_screen.dart';
import '../presentation/branch_manager_reports_screen/branch_manager_reports_screen.dart';
import '../presentation/change_password_screen/change_password_screen.dart';
import '../presentation/daily_report_screen/daily_report_screen.dart';
import '../presentation/ekub_screen/ekub_screen.dart';
import '../presentation/employee_activity_report_screen/employee_activity_report_screen.dart';
import '../presentation/employees_data_screen/employees_data_screen.dart';
import '../presentation/home_screen/home_screen.dart';
import '../presentation/manager_staff_panel_screen/manager_staff_panel_screen.dart';
import '../presentation/my_tasks_screen/my_tasks_screen.dart';
import '../presentation/notifications_screen/notifications_screen.dart';
import '../presentation/notification_settings_screen/notification_settings_screen.dart';
import '../presentation/password_change_activity_screen/password_change_activity_screen.dart';
import '../presentation/report_details_screen/report_details_screen.dart';
import '../presentation/sign_up_login_screen/sign_up_login_screen.dart';
import '../presentation/task_assignment_screen/task_assignment_screen.dart';
import '../presentation/task_dashboard_screen/task_dashboard_screen.dart';
import '../presentation/team_report_screen/team_report_screen.dart';
import '../presentation/performer_ranking_report_screen/performer_ranking_report_screen.dart';
import '../presentation/task_assignment_report_screen/task_assignment_report_screen.dart';
import '../services/supabase_service.dart';
import '../widgets/app_scaffold.dart';

class AppRoutes {
  static const String initial = '/';
  static const String signUpLoginScreen = '/sign-up-login-screen';
  static const String homeScreen = '/home-screen';
  static const String dailyReportScreen = '/daily-report-screen';
  static const String approvalDashboardScreen = '/approval-dashboard-screen';
  static const String ekubScreen = '/ekub-screen';
  static const String notificationsScreen = '/notifications-screen';
  static const String employeesDataScreen = '/employees-data-screen';
  static const String branchKpiReportScreen = '/branch-kpi-report-screen';
  static const String teamReportScreen = '/team-report-screen';
  static const String changePasswordScreen = '/change-password-screen';
  static const String managerStaffPanelScreen = '/manager-staff-panel-screen';
  static const String branchManagerReportsScreen =
      '/branch-manager-reports-screen';
  static const String passwordChangeActivityScreen =
      '/password-change-activity-screen';
  static const String notificationSettingsScreen =
      '/notification-settings-screen';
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
  static const String branchInfoScreen = '/branch-info-screen';
}

GoRouter _buildAppRouter() {
  // Must be set before GoRouter is instantiated
  GoRouter.optionURLReflectsImperativeAPIs = true;
  return GoRouter(
    initialLocation: AppRoutes.initial,
    redirect: (context, state) {
      final isLoggedIn = SupabaseService.instance.isLoggedIn;
      final isLoginPage =
          state.matchedLocation == AppRoutes.initial ||
          state.matchedLocation == AppRoutes.signUpLoginScreen;
      if (!isLoggedIn && !isLoginPage) return AppRoutes.initial;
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
              position:
                  Tween<Offset>(
                    begin: const Offset(1, 0),
                    end: Offset.zero,
                  ).animate(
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
              position:
                  Tween<Offset>(
                    begin: const Offset(1, 0),
                    end: Offset.zero,
                  ).animate(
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
              position:
                  Tween<Offset>(
                    begin: const Offset(1, 0),
                    end: Offset.zero,
                  ).animate(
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
              position:
                  Tween<Offset>(
                    begin: const Offset(1, 0),
                    end: Offset.zero,
                  ).animate(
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
      // Notification Settings — Branch Manager only
      GoRoute(
        path: AppRoutes.notificationSettingsScreen,
        pageBuilder: (context, state) => CustomTransitionPage(
          key: state.pageKey,
          child: const NotificationSettingsScreen(),
          transitionsBuilder: (context, animation, secondaryAnimation, child) {
            return SlideTransition(
              position:
                  Tween<Offset>(
                    begin: const Offset(1, 0),
                    end: Offset.zero,
                  ).animate(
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
              position:
                  Tween<Offset>(
                    begin: const Offset(1, 0),
                    end: Offset.zero,
                  ).animate(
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
              position:
                  Tween<Offset>(
                    begin: const Offset(1, 0),
                    end: Offset.zero,
                  ).animate(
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
              position:
                  Tween<Offset>(
                    begin: const Offset(1, 0),
                    end: Offset.zero,
                  ).animate(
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
                pageBuilder: (context, state) =>
                    const NoTransitionPage(child: ApprovalDashboardScreen()),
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
                pageBuilder: (context, state) =>
                    const NoTransitionPage(child: EkubScreen()),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.employeesDataScreen,
                pageBuilder: (context, state) {
                  final isManager =
                      SupabaseService.instance.currentUser?.isManager ?? false;
                  return NoTransitionPage(
                    child: isManager
                        ? const EmployeesDataScreen()
                        : const NotificationsScreen(),
                  );
                },
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.employeeActivityReportScreen,
                pageBuilder: (context, state) => const NoTransitionPage(
                  child: EmployeeActivityReportScreen(),
                ),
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
          // Branch 11: Branch Info (manager only)
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.branchInfoScreen,
                pageBuilder: (context, state) =>
                    const NoTransitionPage(child: BranchInfoScreen()),
              ),
            ],
          ),
        ],
      ),
    ],
  );
}

final GoRouter appRouter = _buildAppRouter();
