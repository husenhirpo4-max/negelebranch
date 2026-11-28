import 'dart:convert';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class TelegramSettings {
  final String id;
  final String employeeId;
  final String employeeUsername;
  final String employeeName;
  final String branch;
  final String? telegramUsername;
  final String? telegramChatId;
  final bool telegramConnected;
  final bool autoDeliveryEnabled;
  final String frequency;
  final String preferredTime;
  final String timezone;
  final DateTime? lastSentAt;
  final String? lastDeliveryStatus;

  const TelegramSettings({
    required this.id,
    required this.employeeId,
    required this.employeeUsername,
    required this.employeeName,
    required this.branch,
    this.telegramUsername,
    this.telegramChatId,
    required this.telegramConnected,
    required this.autoDeliveryEnabled,
    required this.frequency,
    required this.preferredTime,
    required this.timezone,
    this.lastSentAt,
    this.lastDeliveryStatus,
  });

  factory TelegramSettings.fromJson(Map<String, dynamic> json) {
    return TelegramSettings(
      id: json['id']?.toString() ?? '',
      employeeId: json['employee_id']?.toString() ?? '',
      employeeUsername: json['employee_username']?.toString() ?? '',
      employeeName: json['employee_name']?.toString() ?? '',
      branch: json['branch']?.toString() ?? '',
      telegramUsername: json['telegram_username']?.toString(),
      telegramChatId: json['telegram_chat_id']?.toString(),
      telegramConnected: json['telegram_connected'] == true,
      autoDeliveryEnabled: json['auto_delivery_enabled'] == true,
      frequency: json['frequency']?.toString() ?? 'daily',
      preferredTime: json['preferred_time']?.toString() ?? '08:00',
      timezone: json['timezone']?.toString() ?? 'Africa/Addis_Ababa',
      lastSentAt: json['last_sent_at'] != null
          ? DateTime.tryParse(json['last_sent_at'].toString())
          : null,
      lastDeliveryStatus: json['last_delivery_status']?.toString(),
    );
  }
}

class TelegramDeliveryLog {
  final String id;
  final String employeeId;
  final String employeeName;
  final String branchId;
  final String reportDate;
  final String frequency;
  final String? telegramChatId;
  final String deliveryStatus;
  final String? telegramMessageId;
  final String? errorMessage;
  final int retryCount;
  final DateTime? sentAt;
  final DateTime createdAt;

  const TelegramDeliveryLog({
    required this.id,
    required this.employeeId,
    required this.employeeName,
    required this.branchId,
    required this.reportDate,
    required this.frequency,
    this.telegramChatId,
    required this.deliveryStatus,
    this.telegramMessageId,
    this.errorMessage,
    required this.retryCount,
    this.sentAt,
    required this.createdAt,
  });

  factory TelegramDeliveryLog.fromJson(Map<String, dynamic> json) {
    return TelegramDeliveryLog(
      id: json['id']?.toString() ?? '',
      employeeId: json['employee_id']?.toString() ?? '',
      employeeName: json['employee_name']?.toString() ?? '',
      branchId: json['branch_id']?.toString() ?? '',
      reportDate: json['report_date']?.toString() ?? '',
      frequency: json['frequency']?.toString() ?? 'daily',
      telegramChatId: json['telegram_chat_id']?.toString(),
      deliveryStatus: json['delivery_status']?.toString() ?? 'pending',
      telegramMessageId: json['telegram_message_id']?.toString(),
      errorMessage: json['error_message']?.toString(),
      retryCount: (json['retry_count'] as num?)?.toInt() ?? 0,
      sentAt: json['sent_at'] != null
          ? DateTime.tryParse(json['sent_at'].toString())
          : null,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
    );
  }
}

class TelegramService {
  static TelegramService? _instance;
  static TelegramService get instance => _instance ??= TelegramService._();
  TelegramService._();

  static const String _botUsername = 'kpi_reportbot';

  final _supabase = Supabase.instance.client;

  static const String supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: '',
  );

  String get _edgeFunctionBase => '$supabaseUrl/functions/v1';

  /// Generate a cryptographically secure random token
  String _generateToken() {
    final random = Random.secure();
    final bytes = List<int>.generate(32, (_) => random.nextInt(256));
    return base64Url
        .encode(bytes)
        .replaceAll('=', '')
        .replaceAll('+', '-')
        .replaceAll('/', '_');
  }

  /// Get or create telegram settings for an employee
  Future<TelegramSettings?> getSettings(String employeeId) async {
    try {
      final response = await _supabase
          .from('kpi_telegram_settings')
          .select()
          .eq('employee_id', employeeId)
          .maybeSingle();
      if (response == null) return null;
      return TelegramSettings.fromJson(response);
    } catch (e) {
      debugPrint('TelegramService.getSettings error: $e');
      return null;
    }
  }

  /// Get settings by username
  Future<TelegramSettings?> getSettingsByUsername(String username) async {
    try {
      final response = await _supabase
          .from('kpi_telegram_settings')
          .select()
          .eq('employee_username', username)
          .maybeSingle();
      if (response == null) return null;
      return TelegramSettings.fromJson(response);
    } catch (e) {
      debugPrint('TelegramService.getSettingsByUsername error: $e');
      return null;
    }
  }

  /// Generate a connection token and return the Telegram deep link
  Future<String?> generateConnectionLink({
    required String employeeId,
    required String employeeUsername,
  }) async {
    try {
      final token = _generateToken();
      final expiresAt = DateTime.now().add(const Duration(minutes: 30));

      // Invalidate any previous unused tokens for this employee first
      await _supabase
          .from('telegram_connection_tokens')
          .update({'used_at': DateTime.now().toIso8601String()})
          .eq('employee_id', employeeId)
          .isFilter('used_at', null);

      await _supabase.from('telegram_connection_tokens').insert({
        'employee_id': employeeId,
        'employee_username': employeeUsername,
        'token': token,
        'expires_at': expiresAt.toIso8601String(),
      });

      return 'https://t.me/$_botUsername?start=$token';
    } catch (e) {
      debugPrint('TelegramService.generateConnectionLink error: $e');
      return null;
    }
  }

  /// Poll connection status for an employee — returns true if connected
  Future<bool> checkConnectionStatus(String employeeId) async {
    try {
      final response = await _supabase
          .from('kpi_telegram_settings')
          .select('telegram_connected')
          .eq('employee_id', employeeId)
          .maybeSingle();
      return response?['telegram_connected'] == true;
    } catch (e) {
      debugPrint('TelegramService.checkConnectionStatus error: $e');
      return false;
    }
  }

  /// Update telegram settings
  Future<bool> updateSettings({
    required String employeeId,
    required String employeeUsername,
    required String employeeName,
    required String branch,
    bool? autoDeliveryEnabled,
    String? frequency,
    String? preferredTime,
    String? timezone,
  }) async {
    try {
      final data = <String, dynamic>{
        'employee_id': employeeId,
        'employee_username': employeeUsername,
        'employee_name': employeeName,
        'branch': branch,
        'updated_at': DateTime.now().toIso8601String(),
      };
      if (autoDeliveryEnabled != null) {
        data['auto_delivery_enabled'] = autoDeliveryEnabled;
      }
      if (frequency != null) data['frequency'] = frequency;
      if (preferredTime != null) data['preferred_time'] = preferredTime;
      if (timezone != null) data['timezone'] = timezone;

      await _supabase
          .from('kpi_telegram_settings')
          .upsert(data, onConflict: 'employee_id');
      return true;
    } catch (e) {
      debugPrint('TelegramService.updateSettings error: $e');
      return false;
    }
  }

  /// Disconnect Telegram for an employee
  Future<bool> disconnect(String employeeId) async {
    try {
      await _supabase
          .from('kpi_telegram_settings')
          .update({
            'telegram_connected': false,
            'telegram_chat_id': null,
            'telegram_username': null,
            'auto_delivery_enabled': false,
            'updated_at': DateTime.now().toIso8601String(),
          })
          .eq('employee_id', employeeId);
      return true;
    } catch (e) {
      debugPrint('TelegramService.disconnect error: $e');
      return false;
    }
  }

  /// Get delivery logs for an employee
  Future<List<TelegramDeliveryLog>> getDeliveryLogs({
    String? employeeId,
    String? branch,
    int limit = 50,
  }) async {
    try {
      var query = _supabase.from('kpi_telegram_delivery_logs').select();

      if (employeeId != null) {
        query = query.eq('employee_id', employeeId);
      }
      if (branch != null) {
        query = query.eq('branch_id', branch);
      }

      final response = await query
          .order('created_at', ascending: false)
          .limit(limit);
      return (response as List)
          .map((e) => TelegramDeliveryLog.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (e) {
      debugPrint('TelegramService.getDeliveryLogs error: $e');
      return [];
    }
  }

  /// Get all telegram settings for a branch (manager view)
  Future<List<TelegramSettings>> getBranchSettings(String branch) async {
    try {
      final response = await _supabase
          .from('kpi_telegram_settings')
          .select()
          .eq('branch', branch)
          .order('employee_name');
      return (response as List)
          .map((e) => TelegramSettings.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (e) {
      debugPrint('TelegramService.getBranchSettings error: $e');
      return [];
    }
  }

  /// Get all telegram settings (super admin view)
  Future<List<TelegramSettings>> getAllSettings() async {
    try {
      final response = await _supabase
          .from('kpi_telegram_settings')
          .select()
          .order('employee_name');
      return (response as List)
          .map((e) => TelegramSettings.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (e) {
      debugPrint('TelegramService.getAllSettings error: $e');
      return [];
    }
  }

  /// Call send-kpi-telegram edge function
  Future<Map<String, dynamic>> callEdgeFunction(
    Map<String, dynamic> body,
    String requesterUsername,
  ) async {
    try {
      final response = await _supabase.functions.invoke(
        'send-kpi-telegram',
        body: {...body, 'requester_username': requesterUsername},
      );
      if (response.data != null) {
        if (response.data is Map) {
          return Map<String, dynamic>.from(response.data as Map);
        }
        return {'ok': true, 'data': response.data};
      }
      return {'ok': false, 'error': 'No response data'};
    } catch (e) {
      debugPrint('TelegramService.callEdgeFunction error: $e');
      return {'ok': false, 'error': e.toString()};
    }
  }

  /// Call telegram-bot edge function directly (for all Telegram operations)
  Future<Map<String, dynamic>> _callBotFunction(
    Map<String, dynamic> body,
  ) async {
    try {
      final response = await _supabase.functions.invoke(
        'telegram-bot',
        body: body,
      );
      if (response.data != null) {
        if (response.data is Map) {
          return Map<String, dynamic>.from(response.data as Map);
        }
        return {'success': true, 'data': response.data};
      }
      return {
        'success': false,
        'error': 'No response data from telegram-bot function',
      };
    } catch (e) {
      debugPrint('TelegramService._callBotFunction error: $e');
      final errStr = e.toString();
      // Provide human-readable error messages
      if (errStr.contains('404') || errStr.contains('Not Found')) {
        return {
          'success': false,
          'error':
              'Edge Function telegram-bot is not deployed. Please deploy it from the Supabase dashboard.',
        };
      }
      if (errStr.contains('401') || errStr.contains('403')) {
        return {
          'success': false,
          'error':
              'Authentication error calling Edge Function. Check Supabase anon key.',
        };
      }
      return {'success': false, 'error': errStr};
    }
  }

  /// Call telegram-webhook edge function directly (legacy — kept for backward compat)
  Future<Map<String, dynamic>> _callWebhookFunction(
    Map<String, dynamic> body,
  ) async {
    return _callBotFunction(body);
  }

  /// Retry a failed delivery
  Future<bool> retryDelivery(String logId, String requesterUsername) async {
    try {
      final log = await _supabase
          .from('kpi_telegram_delivery_logs')
          .select()
          .eq('id', logId)
          .single();

      final retryCount = (log['retry_count'] as num?)?.toInt() ?? 0;
      if (retryCount >= 3) return false;

      // Update retry count
      await _supabase
          .from('kpi_telegram_delivery_logs')
          .update({'retry_count': retryCount + 1, 'delivery_status': 'pending'})
          .eq('id', logId);

      // Get settings
      final settings = await getSettings(log['employee_id']?.toString() ?? '');
      if (settings == null || !settings.telegramConnected) return false;

      final result = await callEdgeFunction({
        'employee_id': log['employee_id'],
        'report_date': log['report_date'],
        'frequency': log['frequency'],
        'is_test': false,
      }, requesterUsername);

      return result['ok'] == true;
    } catch (e) {
      debugPrint('TelegramService.retryDelivery error: $e');
      return false;
    }
  }

  /// Test bot connection — calls getMe via telegram-bot function.
  Future<Map<String, dynamic>> testBotConnection(
    String requesterUsername,
  ) async {
    final result = await _callBotFunction({'action': 'test'});
    if (result['success'] == true) {
      final bot = result['bot'] as Map<String, dynamic>? ?? {};
      return {
        'ok': true,
        'message': 'Telegram Bot Connected ✓',
        'result': {
          'username': bot['username'] ?? '',
          'first_name': bot['first_name'] ?? '',
          'id': bot['id'],
        },
      };
    }
    return {
      'ok': false,
      'error': result['error']?.toString() ?? 'Connection failed',
    };
  }

  /// Get webhook info — returns webhook URL, status, and error info.
  Future<Map<String, dynamic>> getWebhookInfo(String requesterUsername) async {
    final result = await _callBotFunction({'action': 'webhook-info'});
    if (result['success'] == true) {
      return {
        'ok': true,
        'result': {
          'webhook_url': result['webhook_url'] ?? '',
          'url': result['webhook_url'] ?? '',
          'pending_update_count': result['pending_update_count'] ?? 0,
          'last_error_message': result['last_error_message'],
          'last_error_date': result['last_error_date'],
          'is_active': result['is_active'] ?? false,
          'ok': result['success'] == true && (result['is_active'] == true),
          'points_to_function': (result['webhook_url']?.toString() ?? '')
              .contains('telegram-bot'),
        },
      };
    }
    return {
      'ok': false,
      'error': result['error']?.toString() ?? 'Failed to get webhook info',
    };
  }

  /// Configure the Telegram webhook to point to the deployed telegram-bot Edge Function.
  Future<Map<String, dynamic>> configureWebhook(
    String requesterUsername,
  ) async {
    final result = await _callBotFunction({'action': 'set-webhook'});
    if (result['success'] == true) {
      return {
        'ok': true,
        'message': result['message'] ?? 'Webhook configured successfully',
        'webhook_url': result['webhook_url'] ?? '',
      };
    }
    return {
      'ok': false,
      'error': result['error']?.toString() ?? 'Failed to configure webhook',
    };
  }

  /// Send the exact test message "Daily Task Telegram Test — Connection Successful ✓"
  /// to a connected employee. Only marks SENT if Telegram confirms success.
  Future<Map<String, dynamic>> sendTestMessage({
    required String employeeId,
    required String requesterUsername,
  }) async {
    return callEdgeFunction({
      'action': 'send_test_message',
      'employee_id': employeeId,
    }, requesterUsername);
  }

  /// Get dashboard stats for a branch
  Future<Map<String, int>> getDashboardStats(String? branch) async {
    try {
      var query = _supabase.from('kpi_telegram_settings').select();
      if (branch != null) {
        query = query.eq('branch', branch);
      }
      final all = await query;
      final settings = (all as List)
          .map((e) => TelegramSettings.fromJson(e as Map<String, dynamic>))
          .toList();

      final today = DateTime.now();
      final todayStr =
          '${today.year}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';

      var logsQuery = _supabase
          .from('kpi_telegram_delivery_logs')
          .select()
          .eq('report_date', todayStr);
      if (branch != null) {
        logsQuery = logsQuery.eq('branch_id', branch);
      }
      final todayLogs = await logsQuery;
      final logs = (todayLogs as List)
          .map((e) => TelegramDeliveryLog.fromJson(e as Map<String, dynamic>))
          .toList();

      return {
        'total': settings.length,
        'connected': settings.where((s) => s.telegramConnected).length,
        'auto_enabled': settings.where((s) => s.autoDeliveryEnabled).length,
        'sent_today': logs.where((l) => l.deliveryStatus == 'sent').length,
        'pending': logs.where((l) => l.deliveryStatus == 'pending').length,
        'failed': logs.where((l) => l.deliveryStatus == 'failed').length,
        'not_configured': settings.where((s) => !s.telegramConnected).length,
      };
    } catch (e) {
      debugPrint('TelegramService.getDashboardStats error: $e');
      return {
        'total': 0,
        'connected': 0,
        'auto_enabled': 0,
        'sent_today': 0,
        'pending': 0,
        'failed': 0,
        'not_configured': 0,
      };
    }
  }
}
