import 'package:flutter/material.dart';
import '../../../theme/app_theme.dart';

class NotificationItemWidget extends StatelessWidget {
  final Map<String, dynamic> notification;
  final VoidCallback onTap;

  const NotificationItemWidget({
    super.key,
    required this.notification,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isRead = notification['is_read'] as bool;
    final type = notification['type'] as String;
    final config = _typeConfig(type);

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        margin: const EdgeInsets.only(bottom: 10),
        decoration: BoxDecoration(
          color: isRead
              ? AppTheme.surfaceLight
              : AppTheme.primaryContainer.withAlpha(77),
          borderRadius: BorderRadius.circular(14),
          border: Border(
            left: BorderSide(
              color: isRead ? Colors.transparent : config['color'] as Color,
              width: 3,
            ),
          ),
          boxShadow: [
            BoxShadow(
              color: AppTheme.cardShadowColor,
              blurRadius: isRead ? 6 : 10,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: (config['color'] as Color).withAlpha(31),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  config['icon'] as IconData,
                  color: config['color'] as Color,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            notification['title'] as String,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: isRead
                                  ? FontWeight.w600
                                  : FontWeight.w800,
                              color: AppTheme.textPrimary,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (!isRead)
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: config['color'] as Color,
                              shape: BoxShape.circle,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      notification['body'] as String,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppTheme.textSecondary,
                        height: 1.4,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: (config['color'] as Color).withAlpha(26),
                            borderRadius: BorderRadius.circular(100),
                          ),
                          child: Text(
                            _roleLabel(notification['target_roles'] as List),
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: config['color'] as Color,
                              fontWeight: FontWeight.w600,
                              fontSize: 9,
                            ),
                          ),
                        ),
                        Text(
                          notification['timestamp'] as String,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: AppTheme.textMuted,
                            fontSize: 10,
                          ),
                        ),
                      ],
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

  String _roleLabel(List roles) {
    if (roles.contains('staff') && roles.contains('manager')) {
      return 'All Staff';
    } else if (roles.contains('manager')) {
      return 'Manager';
    }
    return 'Staff';
  }

  Map<String, dynamic> _typeConfig(String type) {
    switch (type) {
      case 'approval':
        return {'color': AppTheme.success, 'icon': Icons.check_circle_rounded};
      case 'rejection':
        return {'color': AppTheme.error, 'icon': Icons.cancel_rounded};
      case 'pending':
        return {
          'color': AppTheme.warning,
          'icon': Icons.pending_actions_rounded,
        };
      case 'announcement':
        return {'color': AppTheme.secondary, 'icon': Icons.campaign_rounded};
      case 'achievement':
        return {'color': AppTheme.accent, 'icon': Icons.emoji_events_rounded};
      case 'reminder':
        return {'color': AppTheme.primary, 'icon': Icons.alarm_rounded};
      case 'system':
        return {
          'color': const Color(0xFF7B1FA2),
          'icon': Icons.settings_rounded,
        };
      case 'report':
        return {'color': AppTheme.secondary, 'icon': Icons.bar_chart_rounded};
      default:
        return {
          'color': AppTheme.textSecondary,
          'icon': Icons.notifications_rounded,
        };
    }
  }
}
