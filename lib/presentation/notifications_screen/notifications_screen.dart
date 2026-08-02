import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import '../../widgets/empty_state_widget.dart';
import '../../widgets/watermark_background.dart';
import './widgets/notification_item_widget.dart';
import './widgets/notifications_filter_widget.dart';

// TODO: Replace with Riverpod/Bloc for production
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  String _activeFilter = 'All';

  // TODO: Replace with Supabase query — notifications table filtered by target_roles
  static final List<Map<String, dynamic>> _notificationMaps = [
    {
      'id': 'NOTIF-001',
      'title': 'Report Approved ✓',
      'body':
          'Your daily activity report for 21 Jul 2026 has been approved by the branch manager.',
      'type': 'approval',
      'target_roles': ['staff'],
      'is_read': false,
      'timestamp': '22 Jul 2026, 09:45 AM',
      'icon': 'check_circle',
    },
    {
      'id': 'NOTIF-002',
      'title': 'New KPI Targets for Q3',
      'body':
          'Management has updated the KPI targets for Q3 2026. Incremental deposit target increased by 15%. Please review the updated targets.',
      'type': 'announcement',
      'target_roles': ['staff', 'manager'],
      'is_read': false,
      'timestamp': '21 Jul 2026, 02:30 PM',
      'icon': 'announcement',
    },
    {
      'id': 'NOTIF-003',
      'title': 'Report Rejected — Action Required',
      'body':
          'Your report for 20 Jul 2026 was rejected. Reason: Incomplete data. Please resubmit with complete KPI information.',
      'type': 'rejection',
      'target_roles': ['staff'],
      'is_read': false,
      'timestamp': '21 Jul 2026, 11:15 AM',
      'icon': 'cancel',
    },
    {
      'id': 'NOTIF-004',
      'title': '12 Reports Pending Review',
      'body':
          'There are 12 daily activity reports awaiting your review and approval. Please complete approvals before end of day.',
      'type': 'pending',
      'target_roles': ['manager'],
      'is_read': false,
      'timestamp': '22 Jul 2026, 08:00 AM',
      'icon': 'pending_actions',
    },
    {
      'id': 'NOTIF-005',
      'title': 'Telegram Bot Connected',
      'body':
          'Your account has been successfully linked to the Negele Branch Telegram bot. You will now receive report reminders.',
      'type': 'system',
      'target_roles': ['staff', 'manager'],
      'is_read': true,
      'timestamp': '20 Jul 2026, 03:00 PM',
      'icon': 'telegram',
    },
    {
      'id': 'NOTIF-006',
      'title': 'Monthly Performance Report Ready',
      'body':
          'The June 2026 branch performance report is now available. Team B led in deposit mobilization with 45% of total branch deposits.',
      'type': 'report',
      'target_roles': ['manager'],
      'is_read': true,
      'timestamp': '1 Jul 2026, 09:00 AM',
      'icon': 'bar_chart',
    },
    {
      'id': 'NOTIF-007',
      'title': 'Reminder: Submit Daily Report',
      'body':
          'This is a reminder to submit your daily activity report before 5:00 PM today. Arsi Negele Branch — Team A.',
      'type': 'reminder',
      'target_roles': ['staff'],
      'is_read': true,
      'timestamp': '22 Jul 2026, 07:00 AM',
      'icon': 'alarm',
    },
    {
      'id': 'NOTIF-008',
      'title': 'A-Birr Pro Target Achievement',
      'body':
          'Congratulations! Team B has achieved 120% of the monthly A-Birr Pro activation target. Excellent digital banking performance.',
      'type': 'achievement',
      'target_roles': ['staff', 'manager'],
      'is_read': true,
      'timestamp': '18 Jul 2026, 04:00 PM',
      'icon': 'emoji_events',
    },
  ];

  List<Map<String, dynamic>> _notifications = [];

  static const List<String> _filters = [
    'All',
    'Unread',
    'Approvals',
    'Announcements',
    'System',
  ];

  @override
  void initState() {
    super.initState();
    // TODO: Replace with Supabase fromMap conversion
    _notifications = List.from(_notificationMaps);
  }

  int get _unreadCount =>
      _notifications.where((n) => !(n['is_read'] as bool)).length;

  List<Map<String, dynamic>> get _filteredNotifications {
    switch (_activeFilter) {
      case 'Unread':
        return _notifications.where((n) => !(n['is_read'] as bool)).toList();
      case 'Approvals':
        return _notifications
            .where((n) => n['type'] == 'approval' || n['type'] == 'rejection')
            .toList();
      case 'Announcements':
        return _notifications
            .where(
              (n) => n['type'] == 'announcement' || n['type'] == 'achievement',
            )
            .toList();
      case 'System':
        return _notifications
            .where((n) => n['type'] == 'system' || n['type'] == 'reminder')
            .toList();
      default:
        return _notifications;
    }
  }

  void _markAsRead(String id) {
    setState(() {
      final idx = _notifications.indexWhere((n) => n['id'] == id);
      if (idx >= 0) {
        _notifications[idx] = Map.from(_notifications[idx])..['is_read'] = true;
      }
    });
    // TODO: Replace with Supabase update — notifications set is_read = true WHERE id = id
  }

  void _markAllAsRead() {
    setState(() {
      _notifications = _notifications.map((n) {
        return Map<String, dynamic>.from(n)..['is_read'] = true;
      }).toList();
    });
    // TODO: Replace with Supabase batch update — notifications set is_read = true WHERE target_roles contains role
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text('All notifications marked as read'),
        backgroundColor: AppTheme.success,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final filtered = _filteredNotifications;

    return Scaffold(
      backgroundColor: AppTheme.backgroundLight,
      body: WatermarkBackground(
        child: SafeArea(
          child: RefreshIndicator(
            onRefresh: () async {
              // TODO: Replace with Supabase refresh
              await Future.delayed(const Duration(milliseconds: 700));
            },
            color: AppTheme.primary,
            child: CustomScrollView(
              slivers: [
                SliverAppBar(
                  backgroundColor: const Color(0xFF0A1628),
                  elevation: 0,
                  scrolledUnderElevation: 2,
                  shadowColor: AppTheme.cardShadowColor,
                  pinned: true,
                  title: Row(
                    children: [
                      Text(
                        'Notifications',
                        style: theme.textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                      if (_unreadCount > 0) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: AppTheme.error,
                            borderRadius: BorderRadius.circular(100),
                          ),
                          child: Text(
                            '$_unreadCount',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  actions: [
                    if (_unreadCount > 0)
                      TextButton.icon(
                        onPressed: _markAllAsRead,
                        icon: const Icon(
                          Icons.done_all_rounded,
                          color: AppTheme.primary,
                          size: 16,
                        ),
                        label: const Text(
                          'Mark all read',
                          style: TextStyle(
                            color: AppTheme.primary,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                  ],
                ),
                SliverToBoxAdapter(
                  child: NotificationsFilterWidget(
                    filters: _filters,
                    activeFilter: _activeFilter,
                    onFilterChanged: (f) => setState(() => _activeFilter = f),
                  ),
                ),
                if (filtered.isEmpty)
                  SliverFillRemaining(
                    child: EmptyStateWidget(
                      icon: Icons.notifications_none_rounded,
                      title: 'No Notifications',
                      description: _activeFilter == 'Unread'
                          ? 'You\'re all caught up! No unread notifications.'
                          : 'No notifications in this category yet.',
                    ),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.all(16),
                    sliver: SliverList(
                      delegate: SliverChildBuilderDelegate((context, index) {
                        final notif = filtered[index];
                        return TweenAnimationBuilder<double>(
                          tween: Tween(begin: 0.0, end: 1.0),
                          duration: Duration(milliseconds: 250 + index * 50),
                          curve: Curves.easeOutCubic,
                          builder: (context, value, child) => Opacity(
                            opacity: value,
                            child: Transform.translate(
                              offset: Offset(0, (1 - value) * 10),
                              child: child,
                            ),
                          ),
                          child: NotificationItemWidget(
                            notification: notif,
                            onTap: () => _markAsRead(notif['id'] as String),
                          ),
                        );
                      }, childCount: filtered.length),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
