import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../theme/app_theme.dart';
import '../../services/supabase_service.dart';
import '../../services/alert_service.dart';

class NotificationSettingsScreen extends StatefulWidget {
  const NotificationSettingsScreen({super.key});

  @override
  State<NotificationSettingsScreen> createState() =>
      _NotificationSettingsScreenState();
}

class _NotificationSettingsScreenState
    extends State<NotificationSettingsScreen> {
  bool _isLoading = false;
  bool _isSaving = false;
  Map<String, dynamic> _settings = {};

  bool _reminderEnabled = true;
  TimeOfDay _reminderTime = const TimeOfDay(hour: 19, minute: 30);
  final _messageController = TextEditingController();

  bool _soundAlerts = true;
  bool _speechAlerts = false;
  bool _deviceNotifications = true;

  bool _kpiAlerts = true;
  bool _approvalReminders = true;
  bool _ekubUpdates = true;
  bool _quietEnabled = false;
  TimeOfDay _quietStart = const TimeOfDay(hour: 22, minute: 0);
  TimeOfDay _quietEnd = const TimeOfDay(hour: 6, minute: 0);
  int _maxPerHour = 0;
  int _maxPerDay = 0;

  static const List<int> _hourLimitOptions = [0, 1, 2, 3, 5, 10];
  static const List<int> _dayLimitOptions = [0, 3, 5, 10, 20, 50];

  @override
  void initState() {
    super.initState();
    _loadSettings();
    _loadAlertPrefs();
  }

  @override
  void dispose() {
    _messageController.dispose();
    super.dispose();
  }

  Future<void> _loadSettings() async {
    setState(() => _isLoading = true);
    try {
      final data = await SupabaseService.instance.getNotificationSettings();
      if (mounted) {
        setState(() {
          _settings = data;
          _reminderEnabled = data['reminder_enabled'] as bool? ?? true;
          final timeStr = data['reminder_time']?.toString() ?? '19:30';
          final parts = timeStr.split(':');
          _reminderTime = TimeOfDay(
            hour: int.tryParse(parts[0]) ?? 19,
            minute: int.tryParse(parts.length > 1 ? parts[1] : '30') ?? 30,
          );
          _messageController.text =
              data['reminder_message']?.toString() ??
              'Reminder: Please complete and submit your daily activity report before the reporting deadline.';
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        _messageController.text =
            'Reminder: Please complete and submit your daily activity report before the reporting deadline.';
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _loadAlertPrefs() async {
    await AlertService.instance.load();
    if (!mounted) return;
    final a = AlertService.instance;
    setState(() {
      _soundAlerts = a.soundEnabled;
      _speechAlerts = a.speechEnabled;
      _deviceNotifications = a.notificationEnabled;
      _kpiAlerts = a.kpiAlertsEnabled;
      _approvalReminders = a.approvalRemindersEnabled;
      _ekubUpdates = a.ekubUpdatesEnabled;
      _quietEnabled = a.quietHoursEnabled;
      _quietStart = TimeOfDay(
        hour: a.quietStartMinutes ~/ 60,
        minute: a.quietStartMinutes % 60,
      );
      _quietEnd = TimeOfDay(
        hour: a.quietEndMinutes ~/ 60,
        minute: a.quietEndMinutes % 60,
      );
      _maxPerHour = _hourLimitOptions.contains(a.maxPerHour) ? a.maxPerHour : 0;
      _maxPerDay = _dayLimitOptions.contains(a.maxPerDay) ? a.maxPerDay : 0;
    });
  }

  Future<void> _pickQuietTime({required bool isStart}) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: isStart ? _quietStart : _quietEnd,
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: const ColorScheme.light(primary: AppTheme.primary),
        ),
        child: child!,
      ),
    );
    if (picked == null) return;
    setState(() {
      if (isStart) {
        _quietStart = picked;
      } else {
        _quietEnd = picked;
      }
    });
    final minutes = picked.hour * 60 + picked.minute;
    AlertService.instance.setQuietHours(
      startMinutes: isStart ? minutes : null,
      endMinutes: isStart ? null : minutes,
    );
  }

  Widget _quietTimeButton({
    required String label,
    required TimeOfDay time,
    required bool isStart,
  }) {
    return Expanded(
      child: InkWell(
        onTap: _quietEnabled ? () => _pickQuietTime(isStart: isStart) : null,
        borderRadius: BorderRadius.circular(8),
        child: Opacity(
          opacity: _quietEnabled ? 1 : 0.5,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: AppTheme.primary.withAlpha(15),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AppTheme.primary.withAlpha(60)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: GoogleFonts.inter(
                    fontSize: 11,
                    color: AppTheme.textSecondary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  time.format(context),
                  style: GoogleFonts.inter(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.primary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _limitDropdown({
    required String label,
    required int value,
    required List<int> options,
    required ValueChanged<int> onChanged,
  }) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: GoogleFonts.inter(
              fontSize: 12,
              color: AppTheme.textSecondary,
            ),
          ),
          const SizedBox(height: 4),
          DropdownButtonFormField<int>(
            initialValue: value,
            isExpanded: true,
            decoration: InputDecoration(
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 10,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            items: options
                .map(
                  (o) => DropdownMenuItem<int>(
                    value: o,
                    child: Text(
                      o == 0 ? 'Unlimited' : '$o max',
                      style: GoogleFonts.inter(fontSize: 13),
                    ),
                  ),
                )
                .toList(),
            onChanged: (v) {
              if (v != null) onChanged(v);
            },
          ),
        ],
      ),
    );
  }

  Widget _sectionLabel(String text) {
    return Text(
      text,
      style: GoogleFonts.inter(
        fontWeight: FontWeight.w700,
        fontSize: 12,
        letterSpacing: 0.4,
        color: AppTheme.textSecondary,
      ),
    );
  }

  Future<void> _testAlert() async {
    final message = _messageController.text.trim().isNotEmpty
        ? _messageController.text.trim()
        : 'This is a test reminder.';
    await AlertService.instance.alert(
      title: 'Reminder',
      message: message,
      force: true,
    );
  }

  Widget _alertSwitchRow({
    required IconData icon,
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return Row(
      children: [
        Icon(icon, color: AppTheme.primary, size: 22),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: GoogleFonts.inter(
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                  color: AppTheme.textPrimary,
                ),
              ),
              Text(
                subtitle,
                style: GoogleFonts.inter(
                  fontSize: 12,
                  color: AppTheme.textSecondary,
                ),
              ),
            ],
          ),
        ),
        Switch(
          value: value,
          onChanged: onChanged,
          activeThumbColor: AppTheme.primary,
        ),
      ],
    );
  }

  Widget _buildAlertPreferencesCard() {
    return _buildCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Alert Preferences (this device)',
            style: GoogleFonts.inter(
              fontWeight: FontWeight.w700,
              fontSize: 14,
              color: AppTheme.textPrimary,
            ),
          ),
          const SizedBox(height: 12),
          _alertSwitchRow(
            icon: Icons.volume_up_rounded,
            title: 'Sound alerts',
            subtitle: 'Play a chime when a task or reminder triggers',
            value: _soundAlerts,
            onChanged: (v) {
              setState(() => _soundAlerts = v);
              AlertService.instance.setSoundEnabled(v);
            },
          ),
          const Divider(height: 20),
          _alertSwitchRow(
            icon: Icons.record_voice_over_rounded,
            title: 'Read alerts aloud',
            subtitle: AlertService.instance.speechSupported
                ? 'Speak important alerts using text-to-speech'
                : 'Text-to-speech is available in the browser version',
            value: _speechAlerts,
            onChanged: (v) {
              setState(() => _speechAlerts = v);
              AlertService.instance.setSpeechEnabled(v);
            },
          ),
          const Divider(height: 20),
          _alertSwitchRow(
            icon: Icons.notifications_active_rounded,
            title: 'Device / browser notifications',
            subtitle: 'Show push-style alerts for reminders',
            value: _deviceNotifications,
            onChanged: (v) {
              setState(() => _deviceNotifications = v);
              AlertService.instance.setNotificationEnabled(v);
            },
          ),
          const Divider(height: 28),
          _sectionLabel('ALERT TYPES'),
          const SizedBox(height: 12),
          _alertSwitchRow(
            icon: Icons.insights_rounded,
            title: 'KPI alerts',
            subtitle: 'Targets, performance and KPI updates',
            value: _kpiAlerts,
            onChanged: (v) {
              setState(() => _kpiAlerts = v);
              AlertService.instance.setEventEnabled(AlertEventType.kpi, v);
            },
          ),
          const Divider(height: 20),
          _alertSwitchRow(
            icon: Icons.fact_check_rounded,
            title: 'Approval reminders',
            subtitle: 'Pending tasks and approvals awaiting action',
            value: _approvalReminders,
            onChanged: (v) {
              setState(() => _approvalReminders = v);
              AlertService.instance.setEventEnabled(AlertEventType.approval, v);
            },
          ),
          const Divider(height: 20),
          _alertSwitchRow(
            icon: Icons.groups_rounded,
            title: 'Ekub updates',
            subtitle: 'Ekub collections and contribution changes',
            value: _ekubUpdates,
            onChanged: (v) {
              setState(() => _ekubUpdates = v);
              AlertService.instance.setEventEnabled(AlertEventType.ekub, v);
            },
          ),
          const Divider(height: 28),
          _sectionLabel('QUIET HOURS'),
          const SizedBox(height: 12),
          _alertSwitchRow(
            icon: Icons.bedtime_rounded,
            title: 'Enable quiet hours',
            subtitle: 'Silence sound, voice and notifications in this window',
            value: _quietEnabled,
            onChanged: (v) {
              setState(() => _quietEnabled = v);
              AlertService.instance.setQuietHoursEnabled(v);
            },
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              _quietTimeButton(label: 'From', time: _quietStart, isStart: true),
              const SizedBox(width: 10),
              _quietTimeButton(label: 'To', time: _quietEnd, isStart: false),
            ],
          ),
          const Divider(height: 28),
          _sectionLabel('DELIVERY FREQUENCY LIMITS'),
          const SizedBox(height: 10),
          Row(
            children: [
              _limitDropdown(
                label: 'Per hour',
                value: _maxPerHour,
                options: _hourLimitOptions,
                onChanged: (v) {
                  setState(() => _maxPerHour = v);
                  AlertService.instance.setFrequencyLimits(perHour: v);
                },
              ),
              const SizedBox(width: 10),
              _limitDropdown(
                label: 'Per day',
                value: _maxPerDay,
                options: _dayLimitOptions,
                onChanged: (v) {
                  setState(() => _maxPerDay = v);
                  AlertService.instance.setFrequencyLimits(perDay: v);
                },
              ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _testAlert,
              icon: const Icon(Icons.play_circle_outline_rounded, size: 20),
              label: Text(
                'Test Sound, Voice & Notification',
                style: GoogleFonts.inter(fontWeight: FontWeight.w600),
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppTheme.primary,
                side: const BorderSide(color: AppTheme.primary),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _reminderTime,
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: const ColorScheme.light(primary: AppTheme.primary),
        ),
        child: child!,
      ),
    );
    if (picked != null) {
      setState(() => _reminderTime = picked);
    }
  }

  Future<void> _saveSettings() async {
    setState(() => _isSaving = true);
    try {
      final timeStr =
          '${_reminderTime.hour.toString().padLeft(2, '0')}:${_reminderTime.minute.toString().padLeft(2, '0')}';
      final ok = await SupabaseService.instance.saveNotificationSettings(
        reminderEnabled: _reminderEnabled,
        reminderTime: timeStr,
        reminderMessage: _messageController.text.trim(),
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              ok
                  ? 'Notification settings saved successfully.'
                  : 'Failed to save settings.',
              style: GoogleFonts.inter(fontWeight: FontWeight.w600),
            ),
            backgroundColor: ok ? AppTheme.success : AppTheme.error,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Failed to save settings.',
              style: GoogleFonts.inter(),
            ),
            backgroundColor: AppTheme.error,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
    if (mounted) setState(() => _isSaving = false);
  }

  Future<void> _sendTestNotification() async {
    setState(() => _isSaving = true);
    try {
      await SupabaseService.instance.sendReminderNotification(
        message: _messageController.text.trim().isNotEmpty
            ? _messageController.text.trim()
            : 'Reminder: Please complete and submit your daily activity report before the reporting deadline.',
        isTest: true,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Test notification sent to all active employees.',
              style: GoogleFonts.inter(fontWeight: FontWeight.w600),
            ),
            backgroundColor: AppTheme.success,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
        );
      }
    } catch (_) {}
    if (mounted) setState(() => _isSaving = false);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: AppTheme.backgroundLight,
      appBar: AppBar(
        backgroundColor: AppTheme.primary,
        elevation: 1,
        iconTheme: const IconThemeData(color: Colors.white),
        leading: Padding(
          padding: const EdgeInsets.all(8.0),
          child: Image.asset(
            'assets/images/awash_logo-1784852610292.png',
            fit: BoxFit.contain,
            semanticLabel: 'Awash Bank logo',
          ),
        ),
        title: Text(
          'Notification Settings',
          style: GoogleFonts.inter(
            fontWeight: FontWeight.w700,
            color: AppTheme.textPrimary,
            fontSize: 17,
          ),
        ),
        actions: [
          if (_isSaving)
            const Padding(
              padding: EdgeInsets.all(12),
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AppTheme.primary,
                ),
              ),
            ),
        ],
      ),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(color: AppTheme.primary),
            )
          : SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Header card
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            AppTheme.primary.withAlpha(200),
                            AppTheme.primary,
                          ],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: Colors.white.withAlpha(40),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Icon(
                              Icons.notifications_active_rounded,
                              color: Colors.white,
                              size: 24,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Daily Report Reminder',
                                  style: GoogleFonts.inter(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 15,
                                  ),
                                ),
                                Text(
                                  'Manage automatic reminder notifications for all active employees',
                                  style: GoogleFonts.inter(
                                    color: Colors.white.withAlpha(200),
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),

                    // Enable/Disable toggle
                    _buildCard(
                      child: Row(
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color:
                                  (_reminderEnabled
                                          ? Colors.green
                                          : Colors.grey)
                                      .withAlpha(20),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Icon(
                              _reminderEnabled
                                  ? Icons.notifications_active_rounded
                                  : Icons.notifications_off_rounded,
                              color: _reminderEnabled
                                  ? Colors.green.shade600
                                  : Colors.grey,
                              size: 22,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Enable Daily Reminder',
                                  style: GoogleFonts.inter(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 14,
                                    color: AppTheme.textPrimary,
                                  ),
                                ),
                                Text(
                                  _reminderEnabled
                                      ? 'Reminders are active'
                                      : 'Reminders are disabled',
                                  style: GoogleFonts.inter(
                                    fontSize: 12,
                                    color: AppTheme.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Switch(
                            value: _reminderEnabled,
                            onChanged: (v) =>
                                setState(() => _reminderEnabled = v),
                            activeThumbColor: AppTheme.primary,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Reminder time
                    _buildCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 40,
                                height: 40,
                                decoration: BoxDecoration(
                                  color: AppTheme.primary.withAlpha(20),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: const Icon(
                                  Icons.access_time_rounded,
                                  color: AppTheme.primary,
                                  size: 22,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Reminder Time',
                                      style: GoogleFonts.inter(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 14,
                                        color: AppTheme.textPrimary,
                                      ),
                                    ),
                                    Text(
                                      'Default: 07:30 PM',
                                      style: GoogleFonts.inter(
                                        fontSize: 12,
                                        color: AppTheme.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              GestureDetector(
                                onTap: _pickTime,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 8,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppTheme.primary.withAlpha(15),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                      color: AppTheme.primary.withAlpha(60),
                                    ),
                                  ),
                                  child: Text(
                                    _reminderTime.format(context),
                                    style: GoogleFonts.inter(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w800,
                                      color: AppTheme.primary,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          TextButton.icon(
                            onPressed: _pickTime,
                            icon: const Icon(Icons.edit_rounded, size: 16),
                            label: Text(
                              'Change Time',
                              style: GoogleFonts.inter(fontSize: 13),
                            ),
                            style: TextButton.styleFrom(
                              foregroundColor: AppTheme.primary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Notification message
                    _buildCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 40,
                                height: 40,
                                decoration: BoxDecoration(
                                  color: Colors.blue.withAlpha(20),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Icon(
                                  Icons.message_rounded,
                                  color: Colors.blue.shade600,
                                  size: 22,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Text(
                                'Notification Message',
                                style: GoogleFonts.inter(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 14,
                                  color: AppTheme.textPrimary,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: _messageController,
                            maxLines: 3,
                            decoration: InputDecoration(
                              hintText: 'Enter reminder message...',
                              hintStyle: GoogleFonts.inter(
                                color: AppTheme.textSecondary,
                                fontSize: 13,
                              ),
                              filled: true,
                              fillColor: Colors.grey.shade50,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10),
                                borderSide: BorderSide(
                                  color: Colors.grey.shade300,
                                ),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10),
                                borderSide: BorderSide(
                                  color: Colors.grey.shade300,
                                ),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10),
                                borderSide: const BorderSide(
                                  color: AppTheme.primary,
                                  width: 2,
                                ),
                              ),
                              contentPadding: const EdgeInsets.all(12),
                            ),
                            style: GoogleFonts.inter(
                              fontSize: 13,
                              color: AppTheme.textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),

                    _buildAlertPreferencesCard(),
                    const SizedBox(height: 20),

                    // Save button
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton.icon(
                        onPressed: _isSaving ? null : _saveSettings,
                        icon: const Icon(Icons.save_rounded, size: 20),
                        label: Text(
                          'Save Settings',
                          style: GoogleFonts.inter(
                            fontWeight: FontWeight.w700,
                            fontSize: 15,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.primary,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          elevation: 2,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Test notification button
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: OutlinedButton.icon(
                        onPressed: _isSaving ? null : _sendTestNotification,
                        icon: const Icon(Icons.send_rounded, size: 20),
                        label: Text(
                          'Send Test Notification Now',
                          style: GoogleFonts.inter(
                            fontWeight: FontWeight.w600,
                            fontSize: 14,
                          ),
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppTheme.primary,
                          side: const BorderSide(color: AppTheme.primary),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),

                    // Info section
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.blue.shade50,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: Colors.blue.shade200),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                Icons.info_outline_rounded,
                                color: Colors.blue.shade700,
                                size: 18,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                'How Reminders Work',
                                style: GoogleFonts.inter(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                  color: Colors.blue.shade800,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          _infoRow(
                            '• Notifications are sent daily at the configured time',
                          ),
                          _infoRow(
                            '• All active employees receive the reminder',
                          ),
                          _infoRow('• Duplicate notifications are prevented'),
                          _infoRow('• Works on mobile and web applications'),
                          _infoRow(
                            '• In-app notifications are always delivered',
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

  Widget _buildCard({required Widget child}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(8),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: child,
    );
  }

  Widget _infoRow(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Text(
        text,
        style: GoogleFonts.inter(fontSize: 12, color: Colors.blue.shade700),
      ),
    );
  }
}
