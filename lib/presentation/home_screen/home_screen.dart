import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../main.dart' show checkForAppUpdate;
import '../../routes/app_routes.dart';
import '../../services/supabase_service.dart';
import '../../theme/app_theme.dart';
import './widgets/home_recent_submissions_widget.dart';
import './widgets/task_alert_popup.dart';
import './widgets/task_notification_widget.dart';

// ── Menu item model ──────────────────────────────────────────────────────────
class _MenuItem {
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  const _MenuItem({
    required this.label,
    required this.icon,
    required this.color,
    required this.onTap,
  });
}

// ── Menu group model for dropdown sections ───────────────────────────────────
class _MenuGroup {
  final String groupLabel;
  final IconData groupIcon;
  final List<_MenuItem> items;

  const _MenuGroup({
    required this.groupLabel,
    required this.groupIcon,
    required this.items,
  });
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  bool _isLoading = false;
  Map<String, dynamic> _todayKpi = {};
  bool _hasSubmittedToday = false;
  int _pendingCount = 0;
  RealtimeChannel? _realtimeChannel;
  bool _alertShown = false;
  Map<String, dynamic>? _latestLetter;
  // Guard against concurrent duplicate _loadData calls triggered by realtime events
  bool _loadDataInProgress = false;

  // ── Employee menu permissions (for staff users) ───────────────────────────
  List> _grantedMenuPerms = [];
  bool _menuPermsLoaded = false;

  StaffUser? get _user => SupabaseService.instance.currentUser;
  bool get _isManager => _user?.isManager ?? false;
  bool get _isDirector => _user?.isDirector ?? false;
  bool get _isAreaManager => _user?.isAreaManager ?? false;
  bool get _isSuperAdmin => _user?.isSuperAdmin ?? false;
  bool get _isManagerOrDirector => _isManager || _isDirector || _isSuperAdmin;
  bool get _canCreateTasks => _user?.canCreateTasks ?? false;
  bool get _isHussienh => (_user?.username ?? '').toLowerCase() == 'hussienh';

  String get _appBarTitle {
    if (_isAreaManager) {
      return 'Habtamu Ambaye – Area Manager of Hawassa & Dilla Area';
    } else if (_isDirector) {
      return 'Director';
    } else if (_isSuperAdmin && _isHussienh) {
      return 'Super Admin & Arsi Negele Branch Manager';
    } else if (_isSuperAdmin) {
      return 'Super Administrator';
    } else if (_isManager) {
      return 'Branch Manager';
    }
    return _user?.fullName.split(' ').first ?? 'Staff';
  }

  String get _managerRoleLabel {
    if (_isAreaManager) return 'Area Manager – Hawassa & Dilla Area';
    if (_isDirector) return 'Director';
    if (_isSuperAdmin && _isHussienh) return 'Super Admin & Branch Manager';
    if (_isSuperAdmin) return 'Super Administrator';
    return 'Branch Manager';
  }

  String get _managerSubtitle {
    if (_isAreaManager) {
      final sel = SupabaseService.instance.directorSelectedBranch;
      return sel ?? 'Hawassa & Dilla Area';
    }
    if (_isDirector) {
      return SupabaseService.instance.directorSelectedBranch ?? 'All Branches';
    }
    if (_isSuperAdmin && _isHussienh) {
      return 'All Branches (Arsi Negele Home Branch)';
    }
    return _user?.branch ?? 'Branch';
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadData();
    _subscribeRealtime();
    // Load menu permissions for staff users on init
    _loadMenuPermissions();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _checkForUpdates();
      _showTaskAlertIfNeeded();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkForUpdates();
    }
  }

  Future<void> _checkForUpdates() async {
    if (!mounted) return;
    await checkForAppUpdate(context);
  }

  Future<void> _showTaskAlertIfNeeded() async {
    if (_alertShown) return;
    _alertShown = true;
    final username = _user?.username ?? '';
    if (username.isEmpty) return;
    if (!(_isManagerOrDirector) && mounted) {
      await TaskAlertPopup.showIfNeeded(context, username);
    }
  }

  @override
  void dispose() {
    _realtimeChannel?.unsubscribe();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _subscribeRealtime() {
    _realtimeChannel = SupabaseService.instance.subscribeToAllChanges(
      _loadData,
    );
  }

  Future<void> _loadData() async {
    if (!mounted) return;
    // Prevent duplicate concurrent loads from rapid realtime events
    if (_loadDataInProgress) return;
    _loadDataInProgress = true;
    setState(() => _isLoading = true);
    try {
      final today = DateTime.now();
      final dateKey =
          '${today.year}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';

      if (_isManagerOrDirector) {
        final kpi = await SupabaseService.instance
            .getCumulativeKpiForDate(dateKey)
            .timeout(const Duration(seconds: 15), onTimeout: () => {});
        final count = await SupabaseService.instance.getPendingCount().timeout(
          const Duration(seconds: 10),
          onTimeout: () => 0,
        );
        if (mounted) {
          setState(() {
            _todayKpi = kpi;
            _pendingCount = count;
          });
        }
      } else {
        final submitted = await SupabaseService.instance
            .hasSubmittedToday(_user?.username ?? '')
            .timeout(const Duration(seconds: 10), onTimeout: () => false);
        final letter = await SupabaseService.instance
            .getLatestLetterForEmployee()
            .timeout(const Duration(seconds: 10), onTimeout: () => null);
        if (mounted) {
          setState(() {
            _hasSubmittedToday = submitted;
            _latestLetter = letter;
          });
        }
        // Refresh menu permissions on each data load for staff users
        _loadMenuPermissions();
      }
    } catch (_) {}
    _loadDataInProgress = false;
    if (mounted) setState(() => _isLoading = false);
  }

  /// Load granted menu permissions from Supabase for the current staff user.
  /// Only runs for non-manager, non-director, non-admin users.
  Future<void> _loadMenuPermissions() async {
    final user = _user;
    if (user == null) return;
    // Only load for regular staff — managers/directors/admins use hardcoded menus
    if (user.isManager ||
        user.isDirector ||
        user.isAreaManager ||
        user.isSuperAdmin) {
      return;
    }
    try {
      final perms = await SupabaseService.instance
          .getEmployeeMenuPermissions(user.username)
          .timeout(const Duration(seconds: 10), onTimeout: () => []);
      if (mounted) {
        setState(() {
          _grantedMenuPerms = perms
              .where((p) => p['is_active'] == true)
              .toList();
          _menuPermsLoaded = true;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _menuPermsLoaded = true);
    }
  }

  /// Check if the current staff user has been granted a specific menu permission.
  bool _hasGrantedMenu(String menuKey) {
    return _grantedMenuPerms.any(
      (p) => p['menu_key'] == menuKey && p['is_active'] == true,
    );
  }

  void _handleLogout() {
    SupabaseService.instance.logout();
    context.go(AppRoutes.initial);
  }

  Future<void> _showDirectorBranchSelector(ThemeData theme) async {
    final branches = [
      'All Branches',
      ...SupabaseService.instance.allKnownBranches,
    ];
    final currentBranch = SupabaseService.instance.directorSelectedBranch;
    final currentLabel = currentBranch ?? 'All Branches';

    final selected = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            const Icon(
              Icons.account_tree_rounded,
              color: AppTheme.primary,
              size: 22,
            ),
            const SizedBox(width: 8),
            const Text(
              'Select Branch',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: branches.map((b) {
            final isSelected = b == currentLabel;
            return ListTile(
              dense: true,
              leading: Icon(
                isSelected
                    ? Icons.radio_button_checked
                    : Icons.radio_button_unchecked,
                color: isSelected ? AppTheme.primary : Colors.grey,
                size: 20,
              ),
              title: Text(
                b,
                style: TextStyle(
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                  fontSize: 14,
                ),
              ),
              onTap: () => Navigator.pop(ctx, b),
            );
          }).toList(),
        ),
      ),
    );

    if (selected != null && mounted) {
      SupabaseService.instance.setDirectorBranch(
        selected == 'All Branches' ? null : selected,
      );
      setState(() {});
      _loadData();
    }
  }

  // ── Build authorized menu items per role ─────────────────────────────────
  List<_MenuItem> _buildMenuItems() {
    final items = <_MenuItem>[];

    if (_isHussienh) {
      items.addAll([
        _MenuItem(
          label: 'KPI Report',
          icon: Icons.bar_chart_rounded,
          color: AppTheme.accent,
          onTap: () => context.go(AppRoutes.branchKpiReportScreen),
        ),
        _MenuItem(
          label: 'Team Report',
          icon: Icons.groups_rounded,
          color: AppTheme.accentDark,
          onTap: () => context.go(AppRoutes.teamReportScreen),
        ),
        _MenuItem(
          label: 'Employees',
          icon: Icons.manage_accounts_rounded,
          color: AppTheme.primary,
          onTap: () => context.go(AppRoutes.employeesDataScreen),
        ),
        _MenuItem(
          label: 'Emp Report',
          icon: Icons.person_search_rounded,
          color: AppTheme.primaryLight,
          onTap: () => context.go(AppRoutes.employeeActivityReportScreen),
        ),
        _MenuItem(
          label: 'Rpt Details',
          icon: Icons.list_alt_rounded,
          color: AppTheme.primary,
          onTap: () => context.push(AppRoutes.reportDetailsScreen),
        ),
        _MenuItem(
          label: 'Tasks',
          icon: Icons.assignment_rounded,
          color: AppTheme.accent,
          onTap: () => context.go(AppRoutes.taskAssignmentScreen),
        ),
        _MenuItem(
          label: 'Req Reports',
          icon: Icons.assignment_turned_in_rounded,
          color: AppTheme.primaryLight,
          onTap: () => context.push(AppRoutes.managerRequestsScreen),
        ),
        _MenuItem(
          label: 'Branches',
          icon: Icons.account_balance_rounded,
          color: AppTheme.primary,
          onTap: () => context.push(AppRoutes.branchManagementScreen),
        ),
        _MenuItem(
          label: 'Activities',
          icon: Icons.category_rounded,
          color: AppTheme.primaryDark,
          onTap: () => context.push(AppRoutes.activityManagementScreen),
        ),
        _MenuItem(
          label: 'Actions',
          icon: Icons.admin_panel_settings_rounded,
          color: AppTheme.accentDark,
          onTap: () => context.push(AppRoutes.actionMenuScreen),
        ),
        _MenuItem(
          label: 'Plan',
          icon: Icons.assignment_turned_in_rounded,
          color: AppTheme.primary,
          onTap: () => context.push(AppRoutes.planScreen),
        ),
        _MenuItem(
          label: 'Scorecard',
          icon: Icons.leaderboard_rounded,
          color: AppTheme.primaryLight,
          onTap: () => context.push(AppRoutes.arsiNegeleScorecard),
        ),
        _MenuItem(
          label: 'Task Report',
          icon: Icons.assignment_turned_in_rounded,
          color: AppTheme.primary,
          onTap: () => context.push(AppRoutes.taskAssignmentReportScreen),
        ),
        _MenuItem(
          label: 'Loan Followup',
          icon: Icons.request_quote_rounded,
          color: AppTheme.accentDark,
          onTap: () => context.push(AppRoutes.loanFollowupScreen),
        ),
      ]);
    } else if (_isAreaManager) {
      items.addAll([
        _MenuItem(
          label: 'KPI Report',
          icon: Icons.bar_chart_rounded,
          color: AppTheme.accent,
          onTap: () => context.go(AppRoutes.branchKpiReportScreen),
        ),
        _MenuItem(
          label: 'Team Report',
          icon: Icons.groups_rounded,
          color: AppTheme.accentDark,
          onTap: () => context.go(AppRoutes.teamReportScreen),
        ),
        _MenuItem(
          label: 'Emp Report',
          icon: Icons.person_search_rounded,
          color: AppTheme.primaryLight,
          onTap: () => context.go(AppRoutes.employeeActivityReportScreen),
        ),
        _MenuItem(
          label: 'Rpt Details',
          icon: Icons.list_alt_rounded,
          color: AppTheme.primary,
          onTap: () => context.push(AppRoutes.reportDetailsScreen),
        ),
        _MenuItem(
          label: 'Tasks',
          icon: Icons.assignment_rounded,
          color: AppTheme.accent,
          onTap: () => context.go(AppRoutes.taskAssignmentScreen),
        ),
        _MenuItem(
          label: 'Requests',
          icon: Icons.inbox_rounded,
          color: AppTheme.primary,
          onTap: () => context.push(AppRoutes.areaManagerRequestsScreen),
        ),
        _MenuItem(
          label: 'Pending',
          icon: Icons.pending_actions_rounded,
          color: AppTheme.accent,
          onTap: () => context.push(AppRoutes.approvalDashboardScreen),
        ),
        _MenuItem(
          label: 'Report Mgmt',
          icon: Icons.admin_panel_settings_rounded,
          color: AppTheme.primaryDark,
          onTap: () => context.push(AppRoutes.branchManagerReportsScreen),
        ),
      ]);
    } else if (_isDirector) {
      items.addAll([
        _MenuItem(
          label: 'KPI Report',
          icon: Icons.bar_chart_rounded,
          color: AppTheme.accent,
          onTap: () => context.go(AppRoutes.branchKpiReportScreen),
        ),
        _MenuItem(
          label: 'Team Report',
          icon: Icons.groups_rounded,
          color: AppTheme.accentDark,
          onTap: () => context.go(AppRoutes.teamReportScreen),
        ),
        _MenuItem(
          label: 'Emp Report',
          icon: Icons.person_search_rounded,
          color: AppTheme.primaryLight,
          onTap: () => context.go(AppRoutes.employeeActivityReportScreen),
        ),
        _MenuItem(
          label: 'Rpt Details',
          icon: Icons.list_alt_rounded,
          color: AppTheme.primary,
          onTap: () => context.push(AppRoutes.reportDetailsScreen),
        ),
        _MenuItem(
          label: 'Tasks',
          icon: Icons.assignment_rounded,
          color: AppTheme.accent,
          onTap: () => context.go(AppRoutes.taskAssignmentScreen),
        ),
        _MenuItem(
          label: 'Pending',
          icon: Icons.pending_actions_rounded,
          color: AppTheme.accent,
          onTap: () => context.push(AppRoutes.approvalDashboardScreen),
        ),
        _MenuItem(
          label: 'Report Mgmt',
          icon: Icons.admin_panel_settings_rounded,
          color: AppTheme.primaryDark,
          onTap: () => context.push(AppRoutes.branchManagerReportsScreen),
        ),
        _MenuItem(
          label: 'Performer',
          icon: Icons.emoji_events_rounded,
          color: AppTheme.accent,
          onTap: () => context.push(AppRoutes.performerRankingReportScreen),
        ),
      ]);
    } else if (_isManager) {
      // Branch Manager
      items.addAll([
        _MenuItem(
          label: 'KPI Report',
          icon: Icons.bar_chart_rounded,
          color: AppTheme.accent,
          onTap: () => context.go(AppRoutes.branchKpiReportScreen),
        ),
        _MenuItem(
          label: 'Team Report',
          icon: Icons.groups_rounded,
          color: AppTheme.accentDark,
          onTap: () => context.go(AppRoutes.teamReportScreen),
        ),
        _MenuItem(
          label: 'Employees',
          icon: Icons.manage_accounts_rounded,
          color: AppTheme.primary,
          onTap: () => context.go(AppRoutes.employeesDataScreen),
        ),
        _MenuItem(
          label: 'Emp Report',
          icon: Icons.person_search_rounded,
          color: AppTheme.primaryLight,
          onTap: () => context.go(AppRoutes.employeeActivityReportScreen),
        ),
        _MenuItem(
          label: 'Rpt Details',
          icon: Icons.list_alt_rounded,
          color: AppTheme.primary,
          onTap: () => context.push(AppRoutes.reportDetailsScreen),
        ),
        _MenuItem(
          label: 'Tasks',
          icon: Icons.assignment_rounded,
          color: AppTheme.accent,
          onTap: () => context.go(AppRoutes.taskAssignmentScreen),
        ),
        _MenuItem(
          label: 'Pending',
          icon: Icons.pending_actions_rounded,
          color: AppTheme.accent,
          onTap: () => context.push(AppRoutes.approvalDashboardScreen),
        ),
        _MenuItem(
          label: 'Report Mgmt',
          icon: Icons.admin_panel_settings_rounded,
          color: AppTheme.primaryDark,
          onTap: () => context.push(AppRoutes.branchManagerReportsScreen),
        ),
        _MenuItem(
          label: 'Actions',
          icon: Icons.gavel_rounded,
          color: AppTheme.accentDark,
          onTap: () => context.push(AppRoutes.actionMenuScreen),
        ),
        _MenuItem(
          label: 'Info',
          icon: Icons.folder_special_rounded,
          color: AppTheme.primary,
          onTap: () => context.push(AppRoutes.infoMenuScreen),
        ),
        _MenuItem(
          label: 'Plan',
          icon: Icons.assignment_turned_in_rounded,
          color: AppTheme.primaryLight,
          onTap: () => context.push(AppRoutes.planScreen),
        ),
        _MenuItem(
          label: 'Scorecard',
          icon: Icons.leaderboard_rounded,
          color: AppTheme.primary,
          onTap: () => context.push(AppRoutes.arsiNegeleScorecard),
        ),
        _MenuItem(
          label: 'Loan Followup',
          icon: Icons.request_quote_rounded,
          color: AppTheme.accentDark,
          onTap: () => context.push(AppRoutes.loanFollowupScreen),
        ),
      ]);
    } else {
      // Employee / Staff
      if (_canCreateTasks) {
        items.add(
          _MenuItem(
            label: 'Task Assign',
            icon: Icons.assignment_rounded,
            color: AppTheme.accent,
            onTap: () => context.go(AppRoutes.taskAssignmentScreen),
          ),
        );
      }
      items.addAll([
        _MenuItem(
          label: 'My Letters',
          icon: Icons.mail_rounded,
          color: AppTheme.primaryLight,
          onTap: () => context.push(AppRoutes.myLettersScreen),
        ),
        _MenuItem(
          label: 'Emp Report',
          icon: Icons.person_search_rounded,
          color: AppTheme.primaryLight,
          onTap: () => context.go(AppRoutes.employeeActivityReportScreen),
        ),
        _MenuItem(
          label: 'Info',
          icon: Icons.folder_special_rounded,
          color: AppTheme.primary,
          onTap: () => context.push(AppRoutes.infoMenuScreen),
        ),
      ]);

      final branch = _user?.branch ?? '';
      final isArsiNegele =
          branch.toLowerCase().contains('arsi negele') ||
          branch.toLowerCase().contains('arsinegele');
      if (isArsiNegele) {
        items.add(
          _MenuItem(
            label: 'Plan',
            icon: Icons.assignment_turned_in_rounded,
            color: AppTheme.primaryLight,
            onTap: () => context.push(AppRoutes.planScreen),
          ),
        );
      }

      if (_hasGrantedMenu('scorecard') || _hasGrantedMenu('score_card')) {
        items.add(
          _MenuItem(
            label: 'Scorecard',
            icon: Icons.leaderboard_rounded,
            color: AppTheme.primary,
            onTap: () => context.push(AppRoutes.arsiNegeleScorecard),
          ),
        );
      }
      if (_hasGrantedMenu('kpi_report')) {
        items.add(
          _MenuItem(
            label: 'KPI Report',
            icon: Icons.bar_chart_rounded,
            color: AppTheme.accent,
            onTap: () => context.go(AppRoutes.branchKpiReportScreen),
          ),
        );
      }
      if (_hasGrantedMenu('team_report')) {
        items.add(
          _MenuItem(
            label: 'Team Report',
            icon: Icons.groups_rounded,
            color: AppTheme.accentDark,
            onTap: () => context.go(AppRoutes.teamReportScreen),
          ),
        );
      }
      if (_hasGrantedMenu('performance_metrics')) {
        items.add(
          _MenuItem(
            label: 'Performer',
            icon: Icons.emoji_events_rounded,
            color: AppTheme.accent,
            onTap: () => context.push(AppRoutes.performerRankingReportScreen),
          ),
        );
      }
      if (_hasGrantedMenu('daily_activity')) {
        // Already in base items (Report / My Reports tabs in nav)
      }
      if (_hasGrantedMenu('ekub_collections') || _hasGrantedMenu('ekub')) {
        items.add(
          _MenuItem(
            label: 'Ekub',
            icon: Icons.savings_outlined,
            color: AppTheme.primaryLight,
            onTap: () => context.push(AppRoutes.ekubScreen),
          ),
        );
      }
      if (_hasGrantedMenu('loan_followup') ||
          _hasGrantedMenu('loan_follow_up')) {
        items.add(
          _MenuItem(
            label: 'Loan Followup',
            icon: Icons.request_quote_rounded,
            color: AppTheme.accentDark,
            onTap: () => context.push(AppRoutes.loanFollowupScreen),
          ),
        );
      }
      if (_hasGrantedMenu('submissions') || _hasGrantedMenu('rpt_details')) {
        items.add(
          _MenuItem(
            label: 'Rpt Details',
            icon: Icons.list_alt_rounded,
            color: AppTheme.primary,
            onTap: () => context.push(AppRoutes.reportDetailsScreen),
          ),
        );
      }
      if (_hasGrantedMenu('system_settings')) {
        items.add(
          _MenuItem(
            label: 'Settings',
            icon: Icons.settings_rounded,
            color: AppTheme.primaryDark,
            onTap: () => context.push(AppRoutes.telegramSettingsScreen),
          ),
        );
      }
    }

    // Deposit → Deposit Performance (role-specific dashboard decided server-side).
    // Directors / area managers have no branch upload scope, so it is shown to
    // branch managers, admins and employees only.
    if (!_isDirector && !_isAreaManager) {
      items.add(
        _MenuItem(
          label: 'Deposit',
          icon: Icons.account_balance_wallet_rounded,
          color: AppTheme.primary,
          onTap: _showDepositSubmenu,
        ),
      );
    }

    return items;
  }

  void _showDepositSubmenu() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18.0)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Deposit',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF26399A),
                ),
              ),
              const SizedBox(height: 8),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: const Color(0xFFFDF1E3),
                    borderRadius: BorderRadius.circular(10.0),
                  ),
                  child: const Icon(
                    Icons.insights_rounded,
                    color: Color(0xFFEA933E),
                  ),
                ),
                title: const Text('Deposit Performance'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () {
                  Navigator.of(ctx).pop();
                  context.push(AppRoutes.depositPerformanceScreen);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hour = DateTime.now().hour;
    final greeting = hour < 12
        ? 'Good Morning'
        : hour < 17
        ? 'Good Afternoon'
        : 'Good Evening';

    return Scaffold(
      backgroundColor: AppTheme.backgroundLight,
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _loadData,
          color: AppTheme.accent,
          child: CustomScrollView(
            slivers: [
              SliverAppBar(
                backgroundColor: AppTheme.primary,
                elevation: 0,
                scrolledUnderElevation: 2,
                shadowColor: AppTheme.cardShadowColor,
                pinned: true,
                leading: Padding(
                  padding: const EdgeInsets.all(8.0),
                  child: Image.asset(
                    'assets/images/awash_logo-1784852610292.png',
                    fit: BoxFit.contain,
                    semanticLabel: 'Awash Bank official logo',
                  ),
                ),
                title: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$greeting,',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: Colors.white.withAlpha(200),
                      ),
                    ),
                    Text(
                      _appBarTitle,
                      style: theme.textTheme.titleLarge?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                actions: [
                  // ── More ▾ menu ──────────────────────────────────────────
                  PopupMenuButton<String>(
                    tooltip: 'More',
                    offset: const Offset(0, 48),
                    color: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'More',
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const Icon(
                            Icons.arrow_drop_down_rounded,
                            color: Colors.white,
                            size: 20,
                          ),
                        ],
                      ),
                    ),
                    itemBuilder: (ctx) {
                      final items = <PopupMenuEntry<String>>[];

                      // Report Management — managers/directors/superadmin
                      if (_isManagerOrDirector || _isAreaManager) {
                        items.add(
                          PopupMenuItem<String>(
                            value: 'report_mgmt',
                            child: _moreMenuItem(
                              Icons.admin_panel_settings_rounded,
                              'Report Management',
                              AppTheme.primary,
                            ),
                          ),
                        );
                      }

                      // Password Activity
                      if (_isManagerOrDirector || _isAreaManager) {
                        items.add(
                          PopupMenuItem<String>(
                            value: 'password_activity',
                            child: _moreMenuItem(
                              Icons.lock_clock_rounded,
                              'Password Activity',
                              AppTheme.primaryLight,
                            ),
                          ),
                        );
                      }

                      // Task Assignment Report
                      if (_isManagerOrDirector ||
                          _isAreaManager ||
                          _canCreateTasks) {
                        items.add(
                          PopupMenuItem<String>(
                            value: 'task_report',
                            child: _moreMenuItem(
                              Icons.assignment_turned_in_rounded,
                              'Task Assignment Report',
                              AppTheme.primary,
                            ),
                          ),
                        );
                      }

                      // Performer Ranking Report
                      if (_isManagerOrDirector || _isAreaManager) {
                        items.add(
                          PopupMenuItem<String>(
                            value: 'performer_ranking',
                            child: _moreMenuItem(
                              Icons.emoji_events_rounded,
                              'Performer Ranking Report',
                              AppTheme.accent,
                            ),
                          ),
                        );
                      }

                      // Comparison — Plan → Comparison
                      if (_isManagerOrDirector || _isAreaManager) {
                        items.add(
                          PopupMenuItem<String>(
                            value: 'comparison',
                            child: _moreMenuItem(
                              Icons.compare_arrows_rounded,
                              'Plan → Comparison',
                              AppTheme.primaryLight,
                            ),
                          ),
                        );
                      }

                      // Business Card — managers only
                      if (_isManagerOrDirector || _isAreaManager) {
                        items.add(
                          PopupMenuItem<String>(
                            value: 'business_card',
                            child: _moreMenuItem(
                              Icons.badge_rounded,
                              'Business Card',
                              AppTheme.accent,
                            ),
                          ),
                        );
                      }

                      // App Version Management — hussienh only
                      if (_isHussienh) {
                        items.add(
                          PopupMenuItem<String>(
                            value: 'app_version',
                            child: _moreMenuItem(
                              Icons.system_update_rounded,
                              'App Version Management',
                              AppTheme.primaryLight,
                            ),
                          ),
                        );
                      }

                      // Ekub Report — hussienh only
                      if (_isHussienh) {
                        items.add(
                          PopupMenuItem<String>(
                            value: 'ekub_report',
                            child: _moreMenuItem(
                              Icons.savings_rounded,
                              'Ekub Report',
                              AppTheme.primary,
                            ),
                          ),
                        );
                      }

                      // Daily Notes & Reminders — branch managers (not area/director)
                      if (_isManagerOrDirector &&
                          !_isAreaManager &&
                          !_isDirector) {
                        items.add(
                          PopupMenuItem<String>(
                            value: 'daily_notes',
                            child: _moreMenuItem(
                              Icons.sticky_note_2_rounded,
                              'Daily Notes & Reminders',
                              AppTheme.accent,
                            ),
                          ),
                        );
                      }

                      // My Request removed for all users

                      return items;
                    },
                    onSelected: (value) {
                      switch (value) {
                        case 'report_mgmt':
                          context.push(AppRoutes.branchManagerReportsScreen);
                          break;
                        case 'password_activity':
                          context.push(AppRoutes.passwordChangeActivityScreen);
                          break;
                        case 'task_report':
                          context.push(AppRoutes.taskAssignmentReportScreen);
                          break;
                        case 'performer_ranking':
                          context.push(AppRoutes.performerRankingReportScreen);
                          break;
                        case 'comparison':
                          context.push(AppRoutes.comparisonScreen);
                          break;
                        case 'business_card':
                          context.push(AppRoutes.businessCardScreen);
                          break;
                        case 'app_version':
                          context.push(AppRoutes.adminVersionScreen);
                          break;
                        case 'ekub_report':
                          context.push(AppRoutes.ekubReportScreen);
                          break;
                        case 'daily_notes':
                          context.push(AppRoutes.dailyNotesScreen);
                          break;
                        case 'my_request':
                          if (_isAreaManager) {
                            context.push(AppRoutes.areaManagerRequestsScreen);
                          } else {
                            context.go(AppRoutes.myRequestScreen);
                          }
                          break;
                      }
                    },
                  ),
                  IconButton(
                    onPressed: () =>
                        context.push(AppRoutes.changePasswordScreen),
                    icon: const Icon(
                      Icons.lock_outline_rounded,
                      color: Colors.white,
                      size: 24,
                    ),
                    tooltip: 'Change Password',
                  ),
                  if (_isManagerOrDirector)
                    IconButton(
                      onPressed: () =>
                          context.push(AppRoutes.managerStaffPanelScreen),
                      icon: const Icon(
                        Icons.manage_accounts_rounded,
                        color: Colors.white,
                        size: 24,
                      ),
                      tooltip: 'Staff Credentials',
                    ),
                  Padding(
                    padding: const EdgeInsets.only(right: 4),
                    child: CircleAvatar(
                      radius: 17,
                      backgroundColor: AppTheme.accent.withAlpha(220),
                      child: Text(
                        _isAreaManager
                            ? 'AM'
                            : _isDirector
                            ? 'DR'
                            : _isManager
                            ? 'BM'
                            : (_user?.username.length != null &&
                                      _user!.username.length >= 2
                                  ? _user!.username
                                        .substring(0, 2)
                                        .toUpperCase()
                                  : 'ST'),
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                          fontSize: 11,
                        ),
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: _handleLogout,
                    icon: const Icon(
                      Icons.logout_rounded,
                      color: Colors.white,
                      size: 22,
                    ),
                    tooltip: 'Logout',
                  ),
                ],
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: _isLoading
                      ? const Center(
                          child: Padding(
                            padding: EdgeInsets.all(40),
                            child: CircularProgressIndicator(
                              color: AppTheme.accent,
                            ),
                          ),
                        )
                      : _isManagerOrDirector
                      ? _buildManagerContent(theme)
                      : _buildStaffContent(theme),
                ),
              ),
            ],
          ),
        ),
      ),
      floatingActionButton:
          (!_isManagerOrDirector && !_isAreaManager && !_hasSubmittedToday)
          ? FloatingActionButton.extended(
              onPressed: () => context.go(AppRoutes.dailyReportScreen),
              backgroundColor: AppTheme.accent,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.add_rounded),
              label: const Text(
                'Submit Report',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            )
          : null,
    );
  }

  // ── Quick Access Dropdown ─────────────────────────────────────────────────
  Widget _buildMenuGrid(ThemeData theme) {
    final items = _buildMenuItems();
    return _QuickAccessDropdown(items: items, theme: theme);
  }

  Widget _buildStaffContent(ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // User info card
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [AppTheme.primaryDark, AppTheme.primary],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: AppTheme.primaryDark.withAlpha(80),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Row(
            children: [
              CircleAvatar(
                radius: 24,
                backgroundColor: AppTheme.accent.withAlpha(200),
                child: Text(
                  _user?.username.length != null && _user!.username.length >= 2
                      ? _user!.username.substring(0, 2).toUpperCase()
                      : 'ST',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _user?.fullName ?? '',
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      '${_user?.team ?? ''} · ${_user?.username ?? ''}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: Colors.white.withAlpha(204),
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: _hasSubmittedToday
                      ? Colors.green.withAlpha(200)
                      : AppTheme.accent.withAlpha(220),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  _hasSubmittedToday ? 'Submitted' : 'Pending',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (_hasSubmittedToday)
          _statusBanner(
            icon: Icons.check_circle_rounded,
            color: Colors.green,
            message: 'You have already submitted your report for today.',
          )
        else
          _statusBanner(
            icon: Icons.pending_actions_rounded,
            color: AppTheme.accent,
            message:
                'You have not submitted your daily report yet. Tap "Submit Report" below.',
          ),
        const SizedBox(height: 12),
        if (_latestLetter != null) _buildLatestLetterBanner(theme),
        if (_latestLetter != null) const SizedBox(height: 12),
        TaskNotificationWidget(
          username: _user?.username ?? '',
          onTap: () => context.push(AppRoutes.myTasksScreen),
        ),
        const SizedBox(height: 16),
        // Role-based menu dropdown
        _buildMenuGrid(theme),
        const SizedBox(height: 12),
        // More menu section below Quick Access
        _buildMoreMenuSection(theme),
        const SizedBox(height: 16),
        HomeRecentSubmissionsWidget(
          isManager: _isManager,
          currentUsername: _user?.username,
        ),
      ],
    );
  }

  Widget _statusBanner({
    required IconData icon,
    required Color color,
    required String message,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withAlpha(20),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withAlpha(80)),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                color: color.withAlpha(220),
                fontWeight: FontWeight.w500,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLatestLetterBanner(ThemeData theme) {
    final letter = _latestLetter!;
    final letterType = letter['letter_type']?.toString() ?? 'Letter';
    final managerName =
        letter['created_by_name']?.toString() ?? 'Branch Manager';
    final content = letter['letter_content']?.toString() ?? '';
    final isRead = letter['is_read'] as bool? ?? false;
    final letterId = letter['id']?.toString() ?? '';

    String dateStr = '';
    try {
      final rawDate =
          letter['letter_date']?.toString() ??
          letter['created_at']?.toString() ??
          '';
      if (rawDate.isNotEmpty) {
        final d = DateTime.parse(rawDate);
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
        dateStr = '${d.day} ${months[d.month - 1]} ${d.year}';
      }
    } catch (_) {}

    final preview = content.length > 120
        ? '${content.substring(0, 120)}...'
        : content;

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            AppTheme.primary.withAlpha(15),
            AppTheme.accent.withAlpha(10),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isRead ? AppTheme.primary.withAlpha(60) : AppTheme.accent,
          width: isRead ? 1 : 2,
        ),
        boxShadow: [
          BoxShadow(
            color: AppTheme.primary.withAlpha(20),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [AppTheme.primaryDark, AppTheme.primary],
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
              ),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(14),
              ),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: Colors.white.withAlpha(30),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(
                    Icons.mail_rounded,
                    color: Colors.white,
                    size: 16,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Latest Letter from Branch Manager',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: Colors.white.withAlpha(200),
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.5,
                        ),
                      ),
                      Text(
                        letterType,
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                if (!isRead)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.accent,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: const Text(
                      'NEW',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.person_outline_rounded,
                      size: 13,
                      color: AppTheme.primary,
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        managerName,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppTheme.primary,
                          fontWeight: FontWeight.w600,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (dateStr.isNotEmpty) ...[
                      const SizedBox(width: 8),
                      Icon(
                        Icons.calendar_today_rounded,
                        size: 12,
                        color: AppTheme.textSecondary,
                      ),
                      const SizedBox(width: 3),
                      Text(
                        dateStr,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppTheme.textSecondary,
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppTheme.surfaceLight,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppTheme.primary.withAlpha(30)),
                  ),
                  child: Text(
                    preview,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppTheme.textPrimary,
                      height: 1.5,
                    ),
                    maxLines: 4,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () => _viewLatestLetter(letter),
                    icon: const Icon(Icons.open_in_new_rounded, size: 16),
                    label: Text(isRead ? 'Read Letter' : 'View Letter'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: isRead
                          ? AppTheme.primary
                          : AppTheme.accent,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                      textStyle: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _viewLatestLetter(Map<String, dynamic> letter) async {
    final letterId = letter['id']?.toString() ?? '';
    if (!(letter['is_read'] as bool? ?? false) && letterId.isNotEmpty) {
      await SupabaseService.instance.markLetterRead(letterId);
      if (mounted) {
        setState(() {
          _latestLetter = {..._latestLetter!, 'is_read': true};
        });
      }
    }
    if (!mounted) return;
    context.push(AppRoutes.myLettersScreen);
  }

  Widget _buildManagerContent(ThemeData theme) {
    final submitted = (_todayKpi['total_staff_submitted'] ?? 0) as int;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Manager/Director header card
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [AppTheme.primaryDark, AppTheme.primary],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.white.withAlpha(60), width: 1),
            boxShadow: [
              BoxShadow(
                color: AppTheme.primaryDark.withAlpha(100),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: [
                    BoxShadow(
                      color: AppTheme.accent.withAlpha(80),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                padding: const EdgeInsets.all(4),
                child: Image.asset(
                  'assets/images/awash_logo-1784852610292.png',
                  fit: BoxFit.contain,
                  semanticLabel: 'Awash Bank official logo',
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _managerRoleLabel,
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      _managerSubtitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: Colors.white.withAlpha(220),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              if (_isDirector || _isAreaManager)
                TextButton.icon(
                  onPressed: () => _showDirectorBranchSelector(theme),
                  icon: const Icon(
                    Icons.filter_list_rounded,
                    color: Colors.white,
                    size: 18,
                  ),
                  label: const Text(
                    'Branch',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  style: TextButton.styleFrom(
                    backgroundColor: Colors.white.withAlpha(40),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        // Role-based menu dropdown
        _buildMenuGrid(theme),
        const SizedBox(height: 12),
        // More menu section below Quick Access
        _buildMoreMenuSection(theme),
        const SizedBox(height: 16),
        // Report Management section — hidden (accessible via More menu above)
        // _sectionHeader(theme, 'Report Management'),
        // const SizedBox(height: 10),
        // _reportNavCard(...) — removed from front page, available via More ▾
        _buildDeveloperBadge(theme),
        const SizedBox(height: 12),
        _buildAwashLogoCard(),
        const SizedBox(height: 8),
      ],
    );
  }

  Widget _buildAwashLogoCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(25),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 320),
          child: Image.asset(
            'assets/images/awash_logo-1784852610292.png',
            width: double.infinity,
            fit: BoxFit.contain,
            filterQuality: FilterQuality.high,
            semanticLabel: 'Awash Bank official logo',
          ),
        ),
      ),
    );
  }

  Widget _sectionHeader(ThemeData theme, String title) {
    return Row(
      children: [
        Container(
          width: 4,
          height: 20,
          decoration: BoxDecoration(
            color: AppTheme.accent,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          title,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
            color: AppTheme.textPrimary,
          ),
        ),
      ],
    );
  }

  Widget _kpiSummaryCard(
    ThemeData theme,
    String label,
    String value,
    IconData icon,
    Gradient gradient,
    VoidCallback? onTap,
  ) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          gradient: gradient,
          borderRadius: BorderRadius.circular(14),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withAlpha(40),
              blurRadius: 8,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Row(
          children: [
            Icon(icon, color: Colors.white, size: 28),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    value,
                    style: theme.textTheme.titleLarge?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    label,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: Colors.white.withAlpha(220),
                    ),
                  ),
                ],
              ),
            ),
            if (onTap != null)
              const Icon(
                Icons.chevron_right_rounded,
                color: Colors.white70,
                size: 18,
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildDeveloperBadge(ThemeData theme) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppTheme.primaryDark, AppTheme.primary],
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
        ),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withAlpha(60), width: 1),
        boxShadow: [
          BoxShadow(
            color: AppTheme.primaryDark.withAlpha(80),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: Colors.white.withAlpha(180),
                width: 1.5,
              ),
              boxShadow: [
                BoxShadow(
                  color: AppTheme.accent.withAlpha(60),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8.5),
              child: Image.asset(
                'assets/images/F140F368-AFAF-4C39-9C76-96687AAEF8F6-1789243320441.jpg',
                fit: BoxFit.cover,
                semanticLabel: 'Developer Hussien H profile photo',
              ),
            ),
          ),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Developed by Hussien.H',
                style: theme.textTheme.labelLarge?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.3,
                ),
              ),
              Text(
                '${_user?.branch ?? 'Branch'} · Daily KPI System',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: Colors.white.withAlpha(190),
                  fontSize: 10,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _fmtDisplay(dynamic v) {
    final d = (v ?? 0).toDouble();
    // Use full number with thousands separators for readability
    final bool hasDec = (d - d.truncateToDouble()).abs() >= 0.005;
    final String raw = hasDec ? d.toStringAsFixed(2) : d.truncate().toString();
    final parts = raw.split('.');
    final intPart = parts[0];
    final decPart = parts.length > 1 ? '.${parts[1]}' : '';
    final buffer = StringBuffer();
    final absInt = intPart.startsWith('-') ? intPart.substring(1) : intPart;
    final prefix = intPart.startsWith('-') ? '-' : '';
    for (int i = 0; i < absInt.length; i++) {
      if (i > 0 && (absInt.length - i) % 3 == 0) buffer.write(',');
      buffer.write(absInt[i]);
    }
    return '$prefix${buffer.toString()}$decPart';
  }

  // Keep _fmt for backward compat
  String _fmt(dynamic v) => _fmtDisplay(v);

  /// Helper: builds a row item for the More ▾ popup menu
  Widget _moreMenuItem(IconData icon, String label, Color color) {
    return Row(
      children: [
        Icon(icon, color: color, size: 20),
        const SizedBox(width: 10),
        Text(
          label,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
        ),
      ],
    );
  }

  Widget _reportNavCard(
    ThemeData theme,
    String title,
    String subtitle,
    IconData icon,
    Color color,
    VoidCallback onTap,
  ) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppTheme.surfaceLight,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withAlpha(60)),
          boxShadow: [
            BoxShadow(
              color: AppTheme.cardShadowColor,
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: color.withAlpha(20),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: color, size: 24),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppTheme.textSecondary,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            Icon(
              Icons.chevron_right_rounded,
              color: color.withAlpha(180),
              size: 20,
            ),
          ],
        ),
      ),
    );
  }

  /// Builds the More menu section shown directly below Quick Access.
  Widget _buildMoreMenuSection(ThemeData theme) {
    final moreItems = _buildMoreMenuItems();
    if (moreItems.isEmpty) return const SizedBox.shrink();
    return _MoreMenuDropdown(items: moreItems, theme: theme);
  }

  /// Builds the list of More menu items based on current user role/permissions.
  List<_MenuItem> _buildMoreMenuItems() {
    final items = <_MenuItem>[];

    // Report Management — managers/directors/superadmin/area manager
    if (_isManagerOrDirector || _isAreaManager) {
      items.add(
        _MenuItem(
          label: 'Report Management',
          icon: Icons.admin_panel_settings_rounded,
          color: AppTheme.primary,
          onTap: () => context.push(AppRoutes.branchManagerReportsScreen),
        ),
      );
    }

    // Password Activity — managers/directors/superadmin/area manager
    if (_isManagerOrDirector || _isAreaManager) {
      items.add(
        _MenuItem(
          label: 'Password Activity',
          icon: Icons.lock_clock_rounded,
          color: AppTheme.primaryLight,
          onTap: () => context.push(AppRoutes.passwordChangeActivityScreen),
        ),
      );
    }

    // Task Assignment Report — managers/directors/area managers/task creators
    if (_isManagerOrDirector || _isAreaManager || _canCreateTasks) {
      items.add(
        _MenuItem(
          label: 'Task Assignment Report',
          icon: Icons.assignment_turned_in_rounded,
          color: AppTheme.primary,
          onTap: () => context.push(AppRoutes.taskAssignmentReportScreen),
        ),
      );
    }

    // Performer Ranking Report — managers/directors/area managers
    if (_isManagerOrDirector || _isAreaManager) {
      items.add(
        _MenuItem(
          label: 'Performer Ranking Report',
          icon: Icons.emoji_events_rounded,
          color: AppTheme.accent,
          onTap: () => context.push(AppRoutes.performerRankingReportScreen),
        ),
      );
    }

    // Comparison — Plan → Comparison (managers/directors/area managers/superadmin)
    if (_isManagerOrDirector || _isAreaManager) {
      items.add(
        _MenuItem(
          label: 'Plan → Comparison',
          icon: Icons.compare_arrows_rounded,
          color: AppTheme.primaryLight,
          onTap: () => context.push(AppRoutes.comparisonScreen),
        ),
      );
    }

    // Business Card — authorized managers
    if (_isManagerOrDirector || _isAreaManager) {
      items.add(
        _MenuItem(
          label: 'Business Card',
          icon: Icons.badge_rounded,
          color: AppTheme.accent,
          onTap: () => context.push(AppRoutes.businessCardScreen),
        ),
      );
    }

    // App Version Management — hussienh only
    if (_isHussienh) {
      items.add(
        _MenuItem(
          label: 'App Version Management',
          icon: Icons.system_update_rounded,
          color: AppTheme.primaryLight,
          onTap: () => context.push(AppRoutes.adminVersionScreen),
        ),
      );
    }

    // Ekub Report — hussienh only
    if (_isHussienh) {
      items.add(
        _MenuItem(
          label: 'Ekub Report',
          icon: Icons.savings_rounded,
          color: AppTheme.primary,
          onTap: () => context.push(AppRoutes.ekubReportScreen),
        ),
      );
    }

    // Daily Notes & Reminders — branch managers (not area/director)
    if (_isManagerOrDirector && !_isAreaManager && !_isDirector) {
      items.add(
        _MenuItem(
          label: 'Daily Notes & Reminders',
          icon: Icons.sticky_note_2_rounded,
          color: AppTheme.accent,
          onTap: () => context.push(AppRoutes.dailyNotesScreen),
        ),
      );
    }

    // My Request removed for all users

    return items;
  }
}

// ── Quick Access Dropdown Widget ─────────────────────────────────────────────
class _QuickAccessDropdown extends StatefulWidget {
  final List<_MenuItem> items;
  final ThemeData theme;

  const _QuickAccessDropdown({required this.items, required this.theme});

  @override
  State<_QuickAccessDropdown> createState() => _QuickAccessDropdownState();
}

class _QuickAccessDropdownState extends State<_QuickAccessDropdown>
    with SingleTickerProviderStateMixin {
  bool _isExpanded = false;
  late AnimationController _animController;
  late Animation<double> _expandAnimation;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 250),
    );
    _expandAnimation = CurvedAnimation(
      parent: _animController,
      curve: Curves.easeInOut,
    );
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  void _toggleExpanded() {
    setState(() => _isExpanded = !_isExpanded);
    if (_isExpanded) {
      _animController.forward();
    } else {
      _animController.reverse();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Header / trigger button
        GestureDetector(
          onTap: _toggleExpanded,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [AppTheme.primary, AppTheme.primaryLight],
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
              ),
              borderRadius: BorderRadius.circular(12),
              boxShadow: [
                BoxShadow(
                  color: AppTheme.primary.withAlpha(60),
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: Colors.white.withAlpha(30),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(
                    Icons.apps_rounded,
                    color: Colors.white,
                    size: 18,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Quick Access',
                        style: widget.theme.textTheme.titleSmall?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        '${widget.items.length} features available',
                        style: widget.theme.textTheme.bodySmall?.copyWith(
                          color: Colors.white.withAlpha(200),
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
                AnimatedRotation(
                  turns: _isExpanded ? 0.5 : 0,
                  duration: const Duration(milliseconds: 250),
                  child: const Icon(
                    Icons.keyboard_arrow_down_rounded,
                    color: Colors.white,
                    size: 22,
                  ),
                ),
              ],
            ),
          ),
        ),
        // Expandable grid
        SizeTransition(
          sizeFactor: _expandAnimation,
          child: Container(
            margin: const EdgeInsets.only(top: 4),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppTheme.primary.withAlpha(40)),
              boxShadow: [
                BoxShadow(
                  color: AppTheme.cardShadowColor,
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Column(
              children: [
                // Grid of items
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 4,
                          mainAxisSpacing: 10,
                          crossAxisSpacing: 8,
                          childAspectRatio: 0.85,
                        ),
                    itemCount: widget.items.length,
                    itemBuilder: (context, index) {
                      final item = widget.items[index];
                      return _DropdownMenuItem(
                        item: item,
                        onTap: () {
                          _toggleExpanded();
                          item.onTap();
                        },
                      );
                    },
                  ),
                ),
                // Close button
                GestureDetector(
                  onTap: _toggleExpanded,
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    decoration: BoxDecoration(
                      color: AppTheme.primary.withAlpha(10),
                      borderRadius: const BorderRadius.vertical(
                        bottom: Radius.circular(12),
                      ),
                      border: Border(
                        top: BorderSide(color: AppTheme.primary.withAlpha(30)),
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.keyboard_arrow_up_rounded,
                          color: AppTheme.primary,
                          size: 18,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'Close',
                          style: TextStyle(
                            color: AppTheme.primary,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _DropdownMenuItem extends StatelessWidget {
  final _MenuItem item;
  final VoidCallback onTap;

  const _DropdownMenuItem({required this.item, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: item.color.withAlpha(20),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: item.color.withAlpha(60), width: 1),
            ),
            child: Icon(item.icon, color: item.color, size: 24),
          ),
          const SizedBox(height: 4),
          Text(
            item.label,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: AppTheme.textPrimary,
            ),
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

// ── More Menu Dropdown Widget (shown below Quick Access) ─────────────────────
class _MoreMenuDropdown extends StatefulWidget {
  final List<_MenuItem> items;
  final ThemeData theme;

  const _MoreMenuDropdown({required this.items, required this.theme});

  @override
  State<_MoreMenuDropdown> createState() => _MoreMenuDropdownState();
}

class _MoreMenuDropdownState extends State<_MoreMenuDropdown>
    with SingleTickerProviderStateMixin {
  bool _isExpanded = false;
  late AnimationController _animController;
  late Animation<double> _expandAnimation;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 250),
    );
    _expandAnimation = CurvedAnimation(
      parent: _animController,
      curve: Curves.easeInOut,
    );
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  void _toggleExpanded() {
    setState(() => _isExpanded = !_isExpanded);
    if (_isExpanded) {
      _animController.forward();
    } else {
      _animController.reverse();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Header / trigger button
        GestureDetector(
          onTap: _toggleExpanded,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF1A2E6B), AppTheme.primary],
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
              ),
              borderRadius: BorderRadius.circular(12),
              boxShadow: [
                BoxShadow(
                  color: AppTheme.primaryDark.withAlpha(60),
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: Colors.white.withAlpha(30),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(
                    Icons.more_horiz_rounded,
                    color: Colors.white,
                    size: 18,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'More',
                        style: widget.theme.textTheme.titleSmall?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        '${widget.items.length} additional features',
                        style: widget.theme.textTheme.bodySmall?.copyWith(
                          color: Colors.white.withAlpha(200),
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
                AnimatedRotation(
                  turns: _isExpanded ? 0.5 : 0,
                  duration: const Duration(milliseconds: 250),
                  child: const Icon(
                    Icons.keyboard_arrow_down_rounded,
                    color: Colors.white,
                    size: 22,
                  ),
                ),
              ],
            ),
          ),
        ),
        // Expandable list
        SizeTransition(
          sizeFactor: _expandAnimation,
          child: Container(
            margin: const EdgeInsets.only(top: 4),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppTheme.primary.withAlpha(40)),
              boxShadow: [
                BoxShadow(
                  color: AppTheme.cardShadowColor,
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Column(
              children: [
                ...widget.items.asMap().entries.map((entry) {
                  final index = entry.key;
                  final item = entry.value;
                  final isLast = index == widget.items.length - 1;
                  return Column(
                    children: [
                      InkWell(
                        onTap: () {
                          _toggleExpanded();
                          item.onTap();
                        },
                        borderRadius: BorderRadius.circular(8),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 12,
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 38,
                                height: 38,
                                decoration: BoxDecoration(
                                  color: item.color.withAlpha(20),
                                  borderRadius: BorderRadius.circular(9),
                                  border: Border.all(
                                    color: item.color.withAlpha(60),
                                    width: 1,
                                  ),
                                ),
                                child: Icon(
                                  item.icon,
                                  color: item.color,
                                  size: 20,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  item.label,
                                  style: widget.theme.textTheme.bodyMedium
                                      ?.copyWith(
                                        fontWeight: FontWeight.w600,
                                        color: AppTheme.textPrimary,
                                      ),
                                ),
                              ),
                              Icon(
                                Icons.chevron_right_rounded,
                                color: item.color.withAlpha(160),
                                size: 18,
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (!isLast)
                        Divider(
                          height: 1,
                          indent: 66,
                          endIndent: 16,
                          color: AppTheme.primary.withAlpha(20),
                        ),
                    ],
                  );
                }),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
