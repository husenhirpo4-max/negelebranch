import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

/// Singleton service for real device notifications using flutter_local_notifications.
/// Handles scheduling reminders and daily note reminders as actual Android notifications.
class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  bool _initialized = false;

  static const String _reminderChannelId = 'reminders_channel';
  static const String _reminderChannelName = 'Reminders';
  static const String _reminderChannelDesc = 'Personal reminder notifications';

  static const String _dnrChannelId = 'daily_note_reminder_channel';
  static const String _dnrChannelName = 'Daily Note Reminder';
  static const String _dnrChannelDesc = 'Daily note reminder notifications';

  /// Initialize the notification plugin. Call once from main.dart or app startup.
  Future<void> initialize() async {
    if (_initialized) return;
    if (kIsWeb) {
      _initialized = true;
      return;
    }

    tz.initializeTimeZones();

    const AndroidInitializationSettings androidSettings =
        AndroidInitializationSettings('@mipmap/ic_launcher');

    const InitializationSettings initSettings = InitializationSettings(
      android: androidSettings,
    );

    await _plugin.initialize(
      settings: initSettings,
      onDidReceiveNotificationResponse: _onNotificationTap,
    );

    // Request notification permission on Android 13+
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      final androidPlugin = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      await androidPlugin?.requestNotificationsPermission();
      await androidPlugin?.requestExactAlarmsPermission();
    }

    _initialized = true;
  }

  void _onNotificationTap(NotificationResponse response) {
    // Navigation is handled by the app's navigator key if available.
    // The payload contains 'reminder' or 'daily_note_reminder' to route correctly.
    debugPrint('Notification tapped: ${response.payload}');
  }

  /// Schedule a reminder notification at the given [scheduledDate].
  /// [id] must be unique per reminder (use reminder DB id hash).
  /// [title] is the notification title, [body] is the notification body.
  /// [payload] is passed back when the notification is tapped.
  Future<void> scheduleReminderNotification({
    required int id,
    required String title,
    required String body,
    required DateTime scheduledDate,
    String payload = 'reminder',
  }) async {
    if (kIsWeb || !_initialized) return;
    try {
      final tzDate = tz.TZDateTime.from(scheduledDate, tz.local);
      // Don't schedule if time is in the past
      if (tzDate.isBefore(tz.TZDateTime.now(tz.local))) return;

      await _plugin.zonedSchedule(
        id: id,
        title: title,
        body: body,
        scheduledDate: tzDate,
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            _reminderChannelId,
            _reminderChannelName,
            channelDescription: _reminderChannelDesc,
            importance: Importance.high,
            priority: Priority.high,
            playSound: true,
            enableVibration: true,
            icon: '@mipmap/ic_launcher',
          ),
        ),
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        payload: payload,
      );
    } catch (e) {
      debugPrint('scheduleReminderNotification error: $e');
    }
  }

  /// Schedule a daily note reminder notification at the given [scheduledDate].
  Future<void> scheduleDailyNoteReminder({
    required DateTime scheduledDate,
  }) async {
    if (kIsWeb || !_initialized) return;
    try {
      final tzDate = tz.TZDateTime.from(scheduledDate, tz.local);
      if (tzDate.isBefore(tz.TZDateTime.now(tz.local))) return;

      await _plugin.zonedSchedule(
        id: 999999, // fixed ID for daily note reminder
        title: '📝 Daily Note Reminder',
        body: 'Please complete and submit your Daily Note for today.',
        scheduledDate: tzDate,
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            _dnrChannelId,
            _dnrChannelName,
            channelDescription: _dnrChannelDesc,
            importance: Importance.high,
            priority: Priority.high,
            playSound: true,
            enableVibration: true,
            icon: '@mipmap/ic_launcher',
          ),
        ),
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        payload: 'daily_note_reminder',
      );
    } catch (e) {
      debugPrint('scheduleDailyNoteReminder error: $e');
    }
  }

  /// Show an immediate notification (used for important alerts).
  Future<void> showInstantNotification({
    required String title,
    required String body,
    String payload = 'alert',
  }) async {
    if (kIsWeb) return;
    if (!_initialized) await initialize();
    try {
      await _plugin.show(
        id: DateTime.now().millisecondsSinceEpoch.remainder(100000) + 100000,
        title: title,
        body: body,
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            _reminderChannelId,
            _reminderChannelName,
            channelDescription: _reminderChannelDesc,
            importance: Importance.high,
            priority: Priority.high,
            playSound: true,
            enableVibration: true,
            icon: '@mipmap/ic_launcher',
          ),
        ),
        payload: payload,
      );
    } catch (e) {
      debugPrint('showInstantNotification error: $e');
    }
  }

  /// Cancel a specific notification by [id].
  Future<void> cancelNotification(int id) async {
    if (kIsWeb || !_initialized) return;
    try {
      await _plugin.cancel(id: id);
    } catch (e) {
      debugPrint('cancelNotification error: $e');
    }
  }

  /// Cancel all scheduled notifications.
  Future<void> cancelAll() async {
    if (kIsWeb || !_initialized) return;
    try {
      await _plugin.cancelAll();
    } catch (e) {
      debugPrint('cancelAll error: $e');
    }
  }

  /// Convert a reminder DB id string to a stable int for notification ID.
  static int reminderIdToInt(String reminderId) {
    return reminderId.hashCode.abs() % 100000;
  }
}
