import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import './notification_service.dart';

import 'alert_service_stub.dart'
    if (dart.library.js_interop) 'alert_service_web.dart'
    as impl;

enum AlertEventType { kpi, approval, ekub, general }

/// Central helper for in-app audio alerts (chime), optional text-to-speech
/// and local / browser notifications for important tasks and reminders.
class AlertService {
  AlertService._();
  static final AlertService instance = AlertService._();

  static const String _kSoundKey = 'alert_sound_enabled';
  static const String _kSpeechKey = 'alert_speech_enabled';
  static const String _kNotifyKey = 'alert_notification_enabled';
  static const String _kKpiKey = 'alert_event_kpi';
  static const String _kApprovalKey = 'alert_event_approval';
  static const String _kEkubKey = 'alert_event_ekub';
  static const String _kQuietEnabledKey = 'alert_quiet_enabled';
  static const String _kQuietStartKey = 'alert_quiet_start_min';
  static const String _kQuietEndKey = 'alert_quiet_end_min';
  static const String _kMaxPerHourKey = 'alert_max_per_hour';
  static const String _kMaxPerDayKey = 'alert_max_per_day';

  bool _loaded = false;
  bool soundEnabled = true;
  bool speechEnabled = false;
  bool notificationEnabled = true;

  bool kpiAlertsEnabled = true;
  bool approvalRemindersEnabled = true;
  bool ekubUpdatesEnabled = true;

  bool quietHoursEnabled = false;
  int quietStartMinutes = 22 * 60;
  int quietEndMinutes = 6 * 60;

  /// 0 = unlimited
  int maxPerHour = 0;
  int maxPerDay = 0;

  final List<DateTime> _deliveryLog = [];

  bool get speechSupported => impl.alertSpeechSupported();

  Future<void> load() async {
    if (_loaded) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      soundEnabled = prefs.getBool(_kSoundKey) ?? true;
      speechEnabled = prefs.getBool(_kSpeechKey) ?? false;
      notificationEnabled = prefs.getBool(_kNotifyKey) ?? true;
      kpiAlertsEnabled = prefs.getBool(_kKpiKey) ?? true;
      approvalRemindersEnabled = prefs.getBool(_kApprovalKey) ?? true;
      ekubUpdatesEnabled = prefs.getBool(_kEkubKey) ?? true;
      quietHoursEnabled = prefs.getBool(_kQuietEnabledKey) ?? false;
      quietStartMinutes = prefs.getInt(_kQuietStartKey) ?? 22 * 60;
      quietEndMinutes = prefs.getInt(_kQuietEndKey) ?? 6 * 60;
      maxPerHour = prefs.getInt(_kMaxPerHourKey) ?? 0;
      maxPerDay = prefs.getInt(_kMaxPerDayKey) ?? 0;
    } catch (e) {
      debugPrint('AlertService.load error: $e');
    }
    _loaded = true;
  }

  Future<void> setSoundEnabled(bool v) async {
    soundEnabled = v;
    await _save(_kSoundKey, v);
  }

  Future<void> setSpeechEnabled(bool v) async {
    speechEnabled = v;
    await _save(_kSpeechKey, v);
  }

  Future<void> setNotificationEnabled(bool v) async {
    notificationEnabled = v;
    await _save(_kNotifyKey, v);
    if (v) await requestNotificationPermission();
  }

  Future<void> setEventEnabled(AlertEventType type, bool v) async {
    switch (type) {
      case AlertEventType.kpi:
        kpiAlertsEnabled = v;
        await _save(_kKpiKey, v);
        break;
      case AlertEventType.approval:
        approvalRemindersEnabled = v;
        await _save(_kApprovalKey, v);
        break;
      case AlertEventType.ekub:
        ekubUpdatesEnabled = v;
        await _save(_kEkubKey, v);
        break;
      case AlertEventType.general:
        break;
    }
  }

  Future<void> setQuietHoursEnabled(bool v) async {
    quietHoursEnabled = v;
    await _save(_kQuietEnabledKey, v);
  }

  Future<void> setQuietHours({int? startMinutes, int? endMinutes}) async {
    if (startMinutes != null) {
      quietStartMinutes = startMinutes;
      await _saveInt(_kQuietStartKey, startMinutes);
    }
    if (endMinutes != null) {
      quietEndMinutes = endMinutes;
      await _saveInt(_kQuietEndKey, endMinutes);
    }
  }

  Future<void> setFrequencyLimits({int? perHour, int? perDay}) async {
    if (perHour != null) {
      maxPerHour = perHour;
      await _saveInt(_kMaxPerHourKey, perHour);
    }
    if (perDay != null) {
      maxPerDay = perDay;
      await _saveInt(_kMaxPerDayKey, perDay);
    }
  }

  Future<void> _save(String key, bool value) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(key, value);
    } catch (_) {}
  }

  Future<void> _saveInt(String key, int value) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(key, value);
    } catch (_) {}
  }

  bool isEventEnabled(AlertEventType type) {
    switch (type) {
      case AlertEventType.kpi:
        return kpiAlertsEnabled;
      case AlertEventType.approval:
        return approvalRemindersEnabled;
      case AlertEventType.ekub:
        return ekubUpdatesEnabled;
      case AlertEventType.general:
        return true;
    }
  }

  bool isInQuietHours([DateTime? now]) {
    if (!quietHoursEnabled) return false;
    final t = now ?? DateTime.now();
    final cur = t.hour * 60 + t.minute;
    final s = quietStartMinutes;
    final e = quietEndMinutes;
    if (s == e) return false;
    return s < e ? (cur >= s && cur < e) : (cur >= s || cur < e);
  }

  bool _withinFrequencyLimits(DateTime now) {
    _deliveryLog.removeWhere((d) => now.difference(d).inHours >= 24);
    if (maxPerDay > 0 && _deliveryLog.length >= maxPerDay) return false;
    if (maxPerHour > 0) {
      final lastHour = _deliveryLog
          .where((d) => now.difference(d).inMinutes < 60)
          .length;
      if (lastHour >= maxPerHour) return false;
    }
    return true;
  }

  /// Ask the browser / device for notification permission.
  Future<bool> requestNotificationPermission() async {
    if (kIsWeb) return impl.browserRequestNotificationPermission();
    await NotificationService.instance.initialize();
    return true;
  }

  Future<void> playChime() async {
    await load();
    if (!soundEnabled) return;
    await impl.alertPlayChime();
  }

  Future<void> speak(String text) async {
    await load();
    if (!speechEnabled) return;
    await impl.alertSpeak(text);
  }

  Future<void> stopSpeaking() => impl.alertStopSpeaking();

  /// Fire an alert now: chime + optional spoken text + system notification.
  /// Respects per-event toggles, quiet hours and delivery frequency limits
  /// unless [force] is true (used for the "Test" button).
  /// Returns true when the alert was delivered.
  Future<bool> alert({
    required String title,
    required String message,
    bool showNotification = true,
    AlertEventType eventType = AlertEventType.general,
    bool force = false,
  }) async {
    await load();
    if (!force) {
      if (!isEventEnabled(eventType)) return false;
      if (isInQuietHours()) return false;
      if (!_withinFrequencyLimits(DateTime.now())) return false;
    }
    _deliveryLog.add(DateTime.now());
    await playChime();
    await speak('$title. $message');
    if (showNotification && notificationEnabled) {
      await showLocalNotification(title: title, body: message);
    }
    return true;
  }

  Future<void> showLocalNotification({
    required String title,
    required String body,
  }) async {
    await load();
    if (!notificationEnabled) return;
    if (kIsWeb) {
      await impl.browserShowNotification(title, body);
    } else {
      await NotificationService.instance.showInstantNotification(
        title: title,
        body: body,
      );
    }
  }
}
