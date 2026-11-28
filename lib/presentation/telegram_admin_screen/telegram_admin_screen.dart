import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../services/supabase_service.dart';
import '../../services/telegram_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_bar_widget.dart';

class TelegramAdminScreen extends StatefulWidget {
  const TelegramAdminScreen({super.key});

  @override
  State<TelegramAdminScreen> createState() => _TelegramAdminScreenState();
}

class _TelegramAdminScreenState extends State<TelegramAdminScreen> {
  bool _isLoading = false;
  bool _isTesting = false;
  bool _isSettingWebhook = false;
  Map<String, dynamic>? _botInfo;
  Map<String, dynamic>? _webhookInfo;
  String? _botError;
  String? _webhookError;
  List<TelegramSettings> _allSettings = [];
  TelegramSettings? _selectedTestEmployee;
  bool _isSendingTest = false;
  Map<String, int> _stats = {};

  StaffUser? get _user => SupabaseService.instance.currentUser;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      final settings = await TelegramService.instance.getAllSettings();
      final stats = await TelegramService.instance.getDashboardStats(null);
      if (mounted) {
        setState(() {
          _allSettings = settings;
          _stats = stats;
        });
      }
      await _testBotConnection();
      await _getWebhookInfo();
    } catch (_) {}
    if (mounted) setState(() => _isLoading = false);
  }

  Future<void> _testBotConnection() async {
    setState(() {
      _isTesting = true;
      _botError = null;
      _botInfo = null;
    });
    try {
      final result = await TelegramService.instance.testBotConnection(
        _user?.username ?? '',
      );
      if (mounted) {
        if (result['ok'] == true) {
          setState(() => _botInfo = result['result'] as Map<String, dynamic>?);
        } else {
          final errMsg =
              result['error']?.toString() ??
              result['description']?.toString() ??
              'Connection failed';
          // Provide human-readable error differentiation
          String displayError = errMsg;
          if (errMsg.contains('not deployed') ||
              errMsg.contains('Not Found') ||
              errMsg.contains('404')) {
            displayError =
                'Edge Function telegram-bot is not deployed. Deploy it from the Supabase dashboard under Edge Functions.';
          } else if (errMsg.contains('TELEGRAM_BOT_TOKEN')) {
            displayError =
                'Backend configuration error: TELEGRAM_BOT_TOKEN secret is missing. Add it in Supabase → Edge Functions → Secrets.';
          } else if (errMsg.contains('CORS')) {
            displayError =
                'CORS error: The Edge Function is not configured to allow requests from this origin.';
          } else if (errMsg.contains('401') || errMsg.contains('403')) {
            displayError =
                'Authentication error: Check your Supabase anon key configuration.';
          }
          setState(() => _botError = displayError);
        }
      }
    } catch (e) {
      if (mounted) setState(() => _botError = e.toString());
    }
    if (mounted) setState(() => _isTesting = false);
  }

  Future<void> _getWebhookInfo() async {
    setState(() => _webhookError = null);
    try {
      final result = await TelegramService.instance.getWebhookInfo(
        _user?.username ?? '',
      );
      if (mounted) {
        if (result['ok'] == true) {
          // result['result'] is the flat map with webhook_url, is_active, etc.
          final inner = result['result'];
          if (inner is Map) {
            setState(() => _webhookInfo = Map<String, dynamic>.from(inner));
          } else {
            // Fallback: store the top-level result itself
            setState(() => _webhookInfo = Map<String, dynamic>.from(result));
          }
        } else {
          final errMsg =
              result['error']?.toString() ?? 'Failed to get webhook info';
          String displayError = errMsg;
          if (errMsg.contains('not deployed') || errMsg.contains('404')) {
            displayError =
                'Edge Function telegram-bot is not deployed. Please deploy it first.';
          } else if (errMsg.contains('TELEGRAM_BOT_TOKEN')) {
            displayError =
                'TELEGRAM_BOT_TOKEN secret is not configured in Supabase.';
          }
          setState(() => _webhookError = displayError);
        }
      }
    } catch (e) {
      if (mounted) setState(() => _webhookError = e.toString());
    }
  }

  Future<void> _setWebhook() async {
    setState(() => _isSettingWebhook = true);
    try {
      final result = await TelegramService.instance.configureWebhook(
        _user?.username ?? '',
      );
      if (mounted) {
        if (result['ok'] == true) {
          _showSnack('Webhook configured successfully ✓');
          // Wait briefly then refresh webhook info to confirm
          await Future.delayed(const Duration(milliseconds: 500));
          await _getWebhookInfo();
        } else {
          _showSnack(
            result['error']?.toString() ??
                result['description']?.toString() ??
                'Failed to set webhook',
            isError: true,
          );
        }
      }
    } catch (e) {
      _showSnack(e.toString(), isError: true);
    }
    if (mounted) setState(() => _isSettingWebhook = false);
  }

  Future<void> _sendTestMessage() async {
    if (_selectedTestEmployee == null) {
      _showSnack('Please select an employee', isError: true);
      return;
    }
    if (!(_selectedTestEmployee!.telegramConnected)) {
      _showSnack('Selected employee has not connected Telegram', isError: true);
      return;
    }
    setState(() => _isSendingTest = true);
    final result = await TelegramService.instance.sendTestMessage(
      employeeId: _selectedTestEmployee!.employeeId,
      requesterUsername: _user?.username ?? '',
    );

    if (result['ok'] == true) {
      _showSnack('Test message sent successfully ✓');
    } else {
      _showSnack(
        result['error']?.toString() ?? 'Failed to send test message',
        isError: true,
      );
    }
    if (mounted) setState(() => _isSendingTest = false);
  }

  void _showSnack(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg, style: GoogleFonts.inter(color: Colors.white)),
        backgroundColor: isError ? Colors.red.shade700 : Colors.green.shade700,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.backgroundLight,
      appBar: AppBarWidget(title: 'Telegram Configuration'),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(color: AppTheme.accent),
            )
          : RefreshIndicator(
              onRefresh: _loadData,
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildBotStatusCard(),
                    const SizedBox(height: 16),
                    _buildWebhookCard(),
                    const SizedBox(height: 16),
                    _buildStatsCard(),
                    const SizedBox(height: 16),
                    _buildTestMessageCard(),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _buildBotStatusCard() {
    final isConnected = _botInfo != null;
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0088CC).withAlpha(30),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.smart_toy_rounded,
                    color: Color(0xFF0088CC),
                    size: 24,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Telegram Integration',
                        style: GoogleFonts.inter(
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                        ),
                      ),
                      Text(
                        '@kpi_reportbot',
                        style: GoogleFonts.inter(
                          fontSize: 12,
                          color: Colors.grey.shade600,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: isConnected
                        ? Colors.green.shade50
                        : Colors.red.shade50,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: isConnected
                          ? Colors.green.shade300
                          : Colors.red.shade300,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isConnected
                            ? Icons.check_circle_rounded
                            : Icons.error_rounded,
                        size: 14,
                        color: isConnected
                            ? Colors.green.shade700
                            : Colors.red.shade700,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        isConnected
                            ? 'Telegram Bot Connected ✓'
                            : 'Not Configured',
                        style: GoogleFonts.inter(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: isConnected
                              ? Colors.green.shade700
                              : Colors.red.shade700,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (_botInfo != null) ...[
              const SizedBox(height: 12),
              const Divider(),
              const SizedBox(height: 8),
              _buildInfoRow(
                Icons.check_circle_outline_rounded,
                'Status',
                'Telegram Bot Connected ✓',
              ),
              const SizedBox(height: 4),
              _buildInfoRow(
                Icons.alternate_email_rounded,
                'Bot Username',
                '@${_botInfo!['username'] ?? 'kpi_reportbot'}',
              ),
              const SizedBox(height: 4),
              _buildInfoRow(
                Icons.badge_rounded,
                'Bot Name',
                _botInfo!['first_name']?.toString() ?? 'KPI Report Bot',
              ),
            ],
            if (_botError != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.red.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.red.shade200),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.error_outline_rounded,
                      color: Colors.red.shade700,
                      size: 16,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _botError!,
                        style: GoogleFonts.inter(
                          fontSize: 12,
                          color: Colors.red.shade700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'To configure: Add TELEGRAM_BOT_TOKEN as a Supabase Edge Function secret in your Supabase dashboard.',
                style: GoogleFonts.inter(
                  fontSize: 11,
                  color: Colors.grey.shade600,
                ),
              ),
            ],
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _isTesting ? null : _testBotConnection,
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFF0088CC),
                  side: const BorderSide(color: Color(0xFF0088CC)),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: _isTesting
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.refresh_rounded, size: 18),
                label: Text(
                  _isTesting ? 'Testing...' : 'Test Connection',
                  style: GoogleFonts.inter(
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildWebhookCard() {
    // Use is_active from the normalized response (set by telegram-bot function)
    final webhookUrl =
        _webhookInfo?['webhook_url']?.toString() ??
        _webhookInfo?['url']?.toString() ??
        '';
    // is_active is true only when Telegram reports a non-empty webhook URL
    final isActive =
        _webhookInfo?['is_active'] == true && webhookUrl.isNotEmpty;
    final isConfigured = webhookUrl.isNotEmpty;
    final lastError =
        _webhookInfo?['last_error_message']?.toString() ??
        _webhookInfo?['last_error']?.toString();
    final pendingCount = _webhookInfo?['pending_update_count'];

    // Determine status label:
    // - Bot connected + webhook active → "Active"
    // - Bot connected + no webhook → "Not Configured"
    // - No bot info → "Not Active"
    String statusLabel;
    Color statusColor;
    Color statusBg;
    Color statusBorder;

    if (_botInfo != null && isActive) {
      statusLabel = 'Active';
      statusColor = Colors.green.shade700;
      statusBg = Colors.green.shade50;
      statusBorder = Colors.green.shade300;
    } else if (_botInfo != null && !isActive && _webhookInfo != null) {
      statusLabel = 'Not Configured';
      statusColor = Colors.orange.shade700;
      statusBg = Colors.orange.shade50;
      statusBorder = Colors.orange.shade300;
    } else {
      statusLabel = 'Not Active';
      statusColor = Colors.red.shade700;
      statusBg = Colors.red.shade50;
      statusBorder = Colors.red.shade300;
    }

    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.webhook_rounded,
                  color: AppTheme.primary,
                  size: 22,
                ),
                const SizedBox(width: 8),
                Text(
                  'Webhook',
                  style: GoogleFonts.inter(
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                  ),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: statusBg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: statusBorder),
                  ),
                  child: Text(
                    statusLabel,
                    style: GoogleFonts.inter(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: statusColor,
                    ),
                  ),
                ),
              ],
            ),
            if (isConfigured) ...[
              const SizedBox(height: 12),
              const Divider(),
              const SizedBox(height: 8),
              _buildInfoRow(
                Icons.link_rounded,
                'Webhook URL',
                webhookUrl.length > 50
                    ? '...${webhookUrl.substring(webhookUrl.length - 50)}'
                    : webhookUrl,
              ),
              const SizedBox(height: 4),
              _buildInfoRow(
                isActive
                    ? Icons.check_circle_outline_rounded
                    : Icons.radio_button_unchecked_rounded,
                'Webhook',
                isActive ? 'Active' : 'Not Configured',
              ),
              if (pendingCount != null) ...[
                const SizedBox(height: 4),
                _buildInfoRow(
                  Icons.pending_rounded,
                  'Pending Updates',
                  pendingCount.toString(),
                ),
              ],
              if (lastError != null && lastError.isNotEmpty) ...[
                const SizedBox(height: 4),
                _buildInfoRow(Icons.warning_rounded, 'Last Error', lastError),
              ] else ...[
                const SizedBox(height: 4),
                _buildInfoRow(
                  Icons.check_circle_outline_rounded,
                  'Last Error',
                  'None',
                ),
              ],
            ] else if (_webhookInfo != null && !isConfigured) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.orange.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.orange.shade200),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.info_outline_rounded,
                      color: Colors.orange.shade700,
                      size: 16,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Webhook not configured. Click "Configure Webhook" to register the bot with Telegram.',
                        style: GoogleFonts.inter(
                          fontSize: 12,
                          color: Colors.orange.shade700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (_webhookError != null) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.red.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.red.shade200),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.error_outline_rounded,
                      color: Colors.red.shade700,
                      size: 16,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _webhookError!,
                        style: GoogleFonts.inter(
                          fontSize: 11,
                          color: Colors.red.shade700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _isSettingWebhook ? null : _getWebhookInfo,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppTheme.primary,
                      side: BorderSide(color: AppTheme.primary),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    icon: const Icon(Icons.refresh_rounded, size: 16),
                    label: Text(
                      'Refresh',
                      style: GoogleFonts.inter(
                        fontWeight: FontWeight.w600,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 2,
                  child: ElevatedButton.icon(
                    onPressed: _isSettingWebhook ? null : _setWebhook,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    icon: _isSettingWebhook
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.settings_rounded, size: 16),
                    label: Text(
                      _isSettingWebhook
                          ? 'Configuring...'
                          : 'Configure Webhook',
                      style: GoogleFonts.inter(
                        fontWeight: FontWeight.w600,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatsCard() {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.analytics_rounded,
                  color: AppTheme.accent,
                  size: 22,
                ),
                const SizedBox(width: 8),
                Text(
                  'Telegram KPI Delivery',
                  style: GoogleFonts.inter(
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            _buildStatRow(
              'Connected',
              '${_stats['connected'] ?? 0}',
              Colors.green,
            ),
            _buildStatRow(
              'Automatic Delivery Enabled',
              '${_stats['auto_enabled'] ?? 0}',
              AppTheme.primary,
            ),
            _buildStatRow(
              'Sent Today',
              '${_stats['sent_today'] ?? 0}',
              Colors.blue,
            ),
            _buildStatRow(
              'Pending',
              '${_stats['pending'] ?? 0}',
              Colors.orange,
            ),
            _buildStatRow('Failed', '${_stats['failed'] ?? 0}', Colors.red),
            _buildStatRow(
              'Not Configured',
              '${_stats['not_configured'] ?? 0}',
              Colors.grey,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTestMessageCard() {
    final connected = _allSettings.where((s) => s.telegramConnected).toList();
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.send_rounded,
                  color: AppTheme.primary,
                  size: 22,
                ),
                const SizedBox(width: 8),
                Text(
                  'Send Test Message',
                  style: GoogleFonts.inter(
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              'Send a test KPI report to a connected employee to verify the bot is working.',
              style: GoogleFonts.inter(
                fontSize: 13,
                color: Colors.grey.shade600,
              ),
            ),
            const SizedBox(height: 16),
            if (connected.isEmpty)
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.orange.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.orange.shade200),
                ),
                child: Text(
                  'No employees have connected Telegram yet.',
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    color: Colors.orange.shade700,
                  ),
                ),
              )
            else ...[
              DropdownButtonFormField<TelegramSettings>(
                initialValue: _selectedTestEmployee,
                decoration: InputDecoration(
                  labelText: 'Select Employee',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 12,
                  ),
                ),
                items: connected
                    .map(
                      (s) => DropdownMenuItem(
                        value: s,
                        child: Text(
                          '${s.employeeName} (@${s.telegramUsername ?? 'N/A'})',
                          style: GoogleFonts.inter(fontSize: 13),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    )
                    .toList(),
                onChanged: (v) => setState(() => _selectedTestEmployee = v),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: (_isSendingTest || _selectedTestEmployee == null)
                      ? null
                      : _sendTestMessage,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.accent,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: _isSendingTest
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.send_rounded, size: 18),
                  label: Text(
                    _isSendingTest ? 'Sending...' : 'Send Test Message',
                    style: GoogleFonts.inter(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildInfoRow(IconData icon, String label, String value) {
    return Row(
      children: [
        Icon(icon, size: 16, color: Colors.grey.shade500),
        const SizedBox(width: 8),
        Text(
          '$label: ',
          style: GoogleFonts.inter(fontSize: 13, color: Colors.grey.shade600),
        ),
        Expanded(
          child: Text(
            value,
            style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }

  Widget _buildStatRow(String label, String value, Color color) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: GoogleFonts.inter(fontSize: 13, color: Colors.grey.shade700),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(
              color: color.withAlpha(30),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              value,
              style: GoogleFonts.inter(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
