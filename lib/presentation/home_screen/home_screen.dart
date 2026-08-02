import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../routes/app_routes.dart';
import '../../theme/app_theme.dart';
import '../../services/supabase_service.dart';
import '../../widgets/watermark_background.dart';
import './widgets/home_recent_submissions_widget.dart';
import './widgets/home_summary_card_widget.dart';
import './widgets/home_team_stats_widget.dart';
import './widgets/task_notification_widget.dart';
import './widgets/task_alert_popup.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  bool _isLoading = false;
  Map<String, dynamic> _todayKpi = {};
  bool _hasSubmittedToday = false;
  int _pendingCount = 0;
  RealtimeChannel? _realtimeChannel;
  bool _alertShown = false;

  StaffUser? get _user => SupabaseService.instance.currentUser;
  bool get _isManager => _user?.isManager ?? false;
  bool get _canCreateTasks => _user?.canCreateTasks ?? false;

  @override
  void initState() {
    super.initState();
    _loadData();
    _subscribeRealtime();
    // Show task alert popup after first frame
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _showTaskAlertIfNeeded();
    });
  }

  Future<void> _showTaskAlertIfNeeded() async {
    if (_alertShown) return;
    _alertShown = true;
    final username = _user?.username ?? '';
    if (username.isEmpty) return;
    // Only show for non-managers (employees)
    if (!_isManager && mounted) {
      await TaskAlertPopup.showIfNeeded(context, username);
    }
  }

  @override
  void dispose() {
    _realtimeChannel?.unsubscribe();
    super.dispose();
  }

  void _subscribeRealtime() {
    // Real-time sync across all devices — spec §14
    _realtimeChannel = SupabaseService.instance.subscribeToAllChanges(
      _loadData,
    );
  }

  Future<void> _loadData() async {
    if (!mounted) return;
    setState(() => _isLoading = true);
    try {
      final today = DateTime.now();
      final dateKey =
          '${today.year}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';

      if (_isManager) {
        final kpi = await SupabaseService.instance.getCumulativeKpiForDate(
          dateKey,
        );
        final count = await SupabaseService.instance.getPendingCount();
        if (mounted) {
          setState(() {
            _todayKpi = kpi;
            _pendingCount = count;
          });
        }
      } else {
        final submitted = await SupabaseService.instance.hasSubmittedToday(
          _user?.username ?? '',
        );
        if (mounted) setState(() => _hasSubmittedToday = submitted);
      }
    } catch (_) {}
    if (mounted) setState(() => _isLoading = false);
  }

  void _handleLogout() {
    SupabaseService.instance.logout();
    context.go(AppRoutes.initial);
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
      body: WatermarkBackground(
        child: SafeArea(
          child: RefreshIndicator(
            onRefresh: _loadData,
            color: AppTheme.primary,
            child: CustomScrollView(
              slivers: [
                SliverAppBar(
                  backgroundColor: AppTheme.surfaceLight,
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
                          color: AppTheme.textSecondary,
                        ),
                      ),
                      Text(
                        _isManager
                            ? 'Branch Manager'
                            : (_user?.fullName.split(' ').first ?? 'Staff'),
                        style: theme.textTheme.titleLarge?.copyWith(
                          color: AppTheme.textPrimary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                  actions: [
                    IconButton(
                      onPressed: () =>
                          context.go(AppRoutes.employeesDataScreen),
                      icon: const Icon(
                        Icons.notifications_none_rounded,
                        color: AppTheme.textPrimary,
                        size: 26,
                      ),
                    ),
                    // Change Password — available to all users
                    IconButton(
                      onPressed: () =>
                          context.push(AppRoutes.changePasswordScreen),
                      icon: const Icon(
                        Icons.lock_outline_rounded,
                        color: AppTheme.textPrimary,
                        size: 24,
                      ),
                      tooltip: 'Change Password',
                    ),
                    // Manager-only: Staff Credentials panel
                    if (_isManager)
                      IconButton(
                        onPressed: () =>
                            context.push(AppRoutes.managerStaffPanelScreen),
                        icon: const Icon(
                          Icons.manage_accounts_rounded,
                          color: AppTheme.primary,
                          size: 24,
                        ),
                        tooltip: 'Staff Credentials',
                      ),
                    Padding(
                      padding: const EdgeInsets.only(right: 4),
                      child: CircleAvatar(
                        radius: 17,
                        backgroundColor: AppTheme.primaryContainer,
                        child: Text(
                          _isManager
                              ? 'BM'
                              : (_user?.username.length != null &&
                                        _user!.username.length >= 2
                                    ? _user!.username
                                          .substring(0, 2)
                                          .toUpperCase()
                                    : 'ST'),
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: AppTheme.primary,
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
                        color: AppTheme.textSecondary,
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
                                color: AppTheme.primary,
                              ),
                            ),
                          )
                        : _isManager
                        ? _buildManagerContent(theme)
                        : _buildStaffContent(theme),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      floatingActionButton: (!_isManager && !_hasSubmittedToday)
          ? FloatingActionButton.extended(
              onPressed: () => context.go(AppRoutes.dailyReportScreen),
              backgroundColor: AppTheme.primary,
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

  Widget _buildStaffContent(ThemeData theme) {
    final isGirdeg = _user?.isGirdeg ?? false;
    final isHayter = _user?.isHayter ?? false;
    final canCreateTasks = isGirdeg || isHayter;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // User info card
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [AppTheme.primary, AppTheme.secondary],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            children: [
              CircleAvatar(
                radius: 24,
                backgroundColor: Colors.white.withAlpha(51),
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
                      ? Colors.green.withAlpha(180)
                      : Colors.orange.withAlpha(180),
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
        const SizedBox(height: 16),
        if (_hasSubmittedToday)
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.green.shade50,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.green.shade200),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.check_circle_rounded,
                  color: Colors.green.shade600,
                  size: 22,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'You have already submitted your report for today.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: Colors.green.shade700,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          )
        else
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.orange.shade50,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.orange.shade200),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.pending_actions_rounded,
                  color: Colors.orange.shade700,
                  size: 22,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'You have not submitted your daily report yet. Tap "Submit Report" below.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: Colors.orange.shade800,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 16),
        // Task Assignment Notification (replaces Deposit Trend)
        TaskNotificationWidget(
          username: _user?.username ?? '',
          onTap: () => context.push(AppRoutes.myTasksScreen),
        ),
        const SizedBox(height: 16),
        HomeRecentSubmissionsWidget(
          isManager: _isManager,
          currentUsername: _user?.username,
        ),
        if (canCreateTasks) ...[
          const SizedBox(height: 16),
          _reportNavCard(
            theme,
            'Task Assignment',
            'Create and assign tasks to employees',
            Icons.assignment_rounded,
            Colors.deepOrange,
            () => context.go(AppRoutes.taskAssignmentScreen),
          ),
        ],
      ],
    );
  }

  Widget _buildManagerContent(ThemeData theme) {
    final submitted = (_todayKpi['total_staff_submitted'] ?? 0) as int;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Manager header card
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF0A1628), Color(0xFF1A3A6B)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: const Color(0xFFFF8C00).withAlpha(80),
              width: 1.5,
            ),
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
                      color: const Color(0xFFFF8C00).withAlpha(80),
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
                      'Branch Manager',
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      _user?.branch ?? 'Branch',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: const Color(0xFFFFAA33),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        // Today's submission summary
        Row(
          children: [
            Expanded(
              child: _bmStatCard(
                theme,
                'Submitted Today',
                '$submitted / 16',
                Icons.how_to_reg_rounded,
                AppTheme.success,
                null,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _bmStatCard(
                theme,
                'Pending',
                '$_pendingCount',
                Icons.pending_actions_rounded,
                Colors.orange,
                () => context.push(AppRoutes.approvalDashboardScreen),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        // Quick KPI summary
        if (_todayKpi.isNotEmpty) ...[
          Text(
            "Today's Branch KPIs",
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
              color: AppTheme.textPrimary,
            ),
          ),
          const SizedBox(height: 10),
          HomeSummaryCardWidget(
            title: "Today's KPIs",
            cards: [
              {
                'label': 'Deposit',
                'value': _fmtDisplay(_todayKpi['incremental_deposit'] ?? 0),
                'unit': 'ETB',
                'trend': '',
              },
              {
                'label': 'Customers',
                'value': _fmtDisplay(_todayKpi['customer_base'] ?? 0),
                'unit': 'count',
                'trend': '',
              },
              {
                'label': 'A-Birr',
                'value': _fmtDisplay(_todayKpi['a_birr_pro_activation'] ?? 0),
                'unit': 'act',
                'trend': '',
              },
            ],
          ),
          const SizedBox(height: 16),
        ],
        // Quick nav buttons for BM reports
        Text(
          'Reports',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
            color: AppTheme.textPrimary,
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _reportNavCard(
                theme,
                'Branch KPI Report',
                'Cumulative KPIs with Projection vs Actual',
                Icons.bar_chart_rounded,
                AppTheme.primary,
                () => context.go(AppRoutes.branchKpiReportScreen),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _reportNavCard(
                theme,
                'Team Report',
                'Daily Work Done for Team A & B',
                Icons.groups_rounded,
                AppTheme.secondary,
                () => context.go(AppRoutes.teamReportScreen),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        // Report Management — Branch Manager full access
        _reportNavCard(
          theme,
          'Report Management',
          'View, edit, delete & audit employee reports',
          Icons.admin_panel_settings_rounded,
          Colors.deepPurple,
          () => context.push(AppRoutes.branchManagerReportsScreen),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _reportNavCard(
                theme,
                'Password Activity',
                'Monitor employee password changes',
                Icons.lock_clock_rounded,
                Colors.teal,
                () => context.push(AppRoutes.passwordChangeActivityScreen),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _reportNavCard(
                theme,
                'Notification Settings',
                'Manage daily reminder notifications',
                Icons.notifications_active_rounded,
                Colors.orange,
                () => context.push(AppRoutes.notificationSettingsScreen),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _reportNavCard(
          theme,
          'Task Assignment',
          'Assign tasks to employees and track progress',
          Icons.assignment_rounded,
          Colors.deepOrange,
          () => context.go(AppRoutes.taskAssignmentScreen),
        ),
        const SizedBox(height: 12),
        _reportNavCard(
          theme,
          'Performer Ranking Report',
          'Top 3 Best & Poor Performers by activity',
          Icons.emoji_events_rounded,
          const Color(0xFFB8860B),
          () => context.push(AppRoutes.performerRankingReportScreen),
        ),
        const SizedBox(height: 16),
        const HomeTeamStatsWidget(),
        const SizedBox(height: 16),
        _buildDeveloperBadge(theme),
        const SizedBox(height: 8),
      ],
    );
  }

  Widget _buildDeveloperBadge(ThemeData theme) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF0A1628), Color(0xFF1A3A6B)],
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
        ),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: const Color(0xFFFF8C00).withAlpha(100),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0A1628).withAlpha(80),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          // Developer photo
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: const Color(0xFFFF8C00).withAlpha(180),
                width: 1.5,
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFFFF8C00).withAlpha(60),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8.5),
              child: Image.asset(
                'assets/images/FBA9D58D-574E-4028-9AA8-D55E130BEAB5-1785414125249.jpg',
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
                  color: const Color(0xFFFF8C00),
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

  /// Format number with thousands separator for display
  String _fmtDisplay(dynamic v) {
    final d = (v ?? 0).toDouble();
    if (d >= 1000000) {
      final formatted = (d / 1000000).toStringAsFixed(1);
      return '${formatted}M';
    }
    if (d >= 1000) {
      final formatted = (d / 1000).toStringAsFixed(1);
      return '${formatted}K';
    }
    return d.toInt().toString().replaceAllMapped(
      RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
      (m) => '${m[1]},',
    );
  }

  // Keep _fmt for backward compat
  String _fmt(dynamic v) => _fmtDisplay(v);

  Widget _bmStatCard(
    ThemeData theme,
    String label,
    String value,
    IconData icon,
    Color color,
    VoidCallback? onTap,
  ) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: color.withAlpha(20),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withAlpha(60)),
        ),
        child: Row(
          children: [
            Icon(icon, color: color, size: 28),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value,
                  style: theme.textTheme.titleLarge?.copyWith(
                    color: color,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  label,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppTheme.textSecondary,
                  ),
                ),
              ],
            ),
            if (onTap != null) ...[
              const Spacer(),
              Icon(Icons.chevron_right_rounded, color: color, size: 18),
            ],
          ],
        ),
      ),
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
          border: Border.all(color: color.withAlpha(80)),
          boxShadow: [
            BoxShadow(
              color: AppTheme.cardShadowColor,
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: color, size: 28),
            const SizedBox(height: 8),
            Text(
              title,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: AppTheme.textPrimary,
              ),
            ),
            const SizedBox(height: 4),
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
    );
  }
}
