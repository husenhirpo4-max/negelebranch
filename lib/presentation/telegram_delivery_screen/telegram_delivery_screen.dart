import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../services/supabase_service.dart';
import '../../services/telegram_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_bar_widget.dart';

class TelegramDeliveryScreen extends StatefulWidget {
  const TelegramDeliveryScreen({super.key});

  @override
  State<TelegramDeliveryScreen> createState() => _TelegramDeliveryScreenState();
}

class _TelegramDeliveryScreenState extends State<TelegramDeliveryScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  bool _isLoading = true;
  bool _isSending = false;
  List<TelegramSettings> _employees = [];
  List<TelegramDeliveryLog> _logs = [];
  Map<String, int> _stats = {};
  final Set<String> _selectedEmployeeIds = {};
  String _reportDate = '';

  StaffUser? get _user => SupabaseService.instance.currentUser;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    final now = DateTime.now();
    _reportDate =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    _loadData();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      final user = _user;
      if (user == null) return;

      final branch = user.isSuperAdmin ? null : user.branch;
      final settings = user.isSuperAdmin
          ? await TelegramService.instance.getAllSettings()
          : await TelegramService.instance.getBranchSettings(user.branch);
      final logs = await TelegramService.instance.getDeliveryLogs(
        branch: branch,
      );
      final stats = await TelegramService.instance.getDashboardStats(branch);

      if (mounted) {
        setState(() {
          _employees = settings;
          _logs = logs;
          _stats = stats;
        });
      }
    } catch (_) {}
    if (mounted) setState(() => _isLoading = false);
  }

  Future<void> _sendToEmployee(TelegramSettings emp) async {
    if (!emp.telegramConnected) {
      _showSnack(
        '${emp.employeeName} has not connected Telegram',
        isError: true,
      );
      return;
    }
    setState(() => _isSending = true);
    final result = await TelegramService.instance.callEdgeFunction({
      'employee_id': emp.employeeId,
      'report_date': _reportDate,
      'frequency': 'daily',
      'is_test': false,
    }, _user?.username ?? '');

    if (result['ok'] == true) {
      _showSnack('KPI Report sent to ${emp.employeeName} ✓');
      await _loadData();
    } else {
      _showSnack(
        result['error']?.toString() ?? 'Failed to send',
        isError: true,
      );
    }
    if (mounted) setState(() => _isSending = false);
  }

  /// Sends the exact test message "Daily Task Telegram Test — Connection Successful ✓"
  /// to the employee. Only shows SENT confirmation if Telegram confirms success.
  Future<void> _sendTestMessageToEmployee(TelegramSettings emp) async {
    if (!emp.telegramConnected) {
      _showSnack(
        '${emp.employeeName} has not connected Telegram',
        isError: true,
      );
      return;
    }
    setState(() => _isSending = true);
    final result = await TelegramService.instance.sendTestMessage(
      employeeId: emp.employeeId,
      requesterUsername: _user?.username ?? '',
    );

    if (result['ok'] == true) {
      _showSnack('Test message sent to ${emp.employeeName} ✓');
      await _loadData();
    } else {
      _showSnack(
        result['error']?.toString() ?? 'Failed to send test message',
        isError: true,
      );
    }
    if (mounted) setState(() => _isSending = false);
  }

  Future<void> _sendToSelected() async {
    if (_selectedEmployeeIds.isEmpty) {
      _showSnack('Please select at least one employee', isError: true);
      return;
    }
    setState(() => _isSending = true);
    final result = await TelegramService.instance.callEdgeFunction({
      'action': 'bulk_send',
      'bulk_employee_ids': _selectedEmployeeIds.toList(),
      'report_date': _reportDate,
      'frequency': 'daily',
    }, _user?.username ?? '');

    if (result['ok'] == true) {
      final results = result['results'] as List? ?? [];
      final sent = results.where((r) => r['ok'] == true).length;
      _showSnack('Sent to $sent employee(s) ✓');
      setState(() => _selectedEmployeeIds.clear());
      await _loadData();
    } else {
      _showSnack(
        result['error']?.toString() ?? 'Failed to send',
        isError: true,
      );
    }
    if (mounted) setState(() => _isSending = false);
  }

  Future<void> _sendToAll() async {
    final eligible = _employees.where((e) => e.telegramConnected).toList();
    if (eligible.isEmpty) {
      _showSnack('No employees with Telegram connected', isError: true);
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          'Send to All Eligible',
          style: GoogleFonts.inter(fontWeight: FontWeight.w700),
        ),
        content: Text(
          'Send KPI Report to ${eligible.length} connected employee(s) for $_reportDate?',
          style: GoogleFonts.inter(fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primary),
            child: Text(
              'Send All',
              style: GoogleFonts.inter(
                color: Colors.white,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _isSending = true);
    final result = await TelegramService.instance.callEdgeFunction({
      'action': 'bulk_send',
      'report_date': _reportDate,
      'frequency': 'daily',
    }, _user?.username ?? '');

    if (result['ok'] == true) {
      final results = result['results'] as List? ?? [];
      final sent = results.where((r) => r['ok'] == true).length;
      _showSnack('Sent to $sent employee(s) ✓');
      await _loadData();
    } else {
      _showSnack(
        result['error']?.toString() ?? 'Failed to send',
        isError: true,
      );
    }
    if (mounted) setState(() => _isSending = false);
  }

  Future<void> _retryDelivery(TelegramDeliveryLog log) async {
    if (log.retryCount >= 3) {
      _showSnack('Maximum retry attempts reached', isError: true);
      return;
    }
    setState(() => _isSending = true);
    final success = await TelegramService.instance.retryDelivery(
      log.id,
      _user?.username ?? '',
    );
    if (success) {
      _showSnack('Retry successful ✓');
      await _loadData();
    } else {
      _showSnack('Retry failed', isError: true);
    }
    if (mounted) setState(() => _isSending = false);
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
      appBar: AppBarWidget(title: 'KPI Telegram Delivery'),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(color: AppTheme.accent),
            )
          : Column(
              children: [
                _buildStatsBar(),
                _buildDateSelector(),
                TabBar(
                  controller: _tabController,
                  labelColor: AppTheme.primary,
                  unselectedLabelColor: Colors.grey.shade600,
                  indicatorColor: AppTheme.primary,
                  labelStyle: GoogleFonts.inter(
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                  tabs: const [
                    Tab(text: 'Send Now'),
                    Tab(text: 'History'),
                    Tab(text: 'Failed'),
                  ],
                ),
                Expanded(
                  child: TabBarView(
                    controller: _tabController,
                    children: [
                      _buildSendTab(),
                      _buildHistoryTab(),
                      _buildFailedTab(),
                    ],
                  ),
                ),
              ],
            ),
    );
  }

  Widget _buildStatsBar() {
    final items = [
      {
        'label': 'Connected',
        'value': _stats['connected'] ?? 0,
        'color': Colors.green,
      },
      {
        'label': 'Auto',
        'value': _stats['auto_enabled'] ?? 0,
        'color': AppTheme.primary,
      },
      {
        'label': 'Sent Today',
        'value': _stats['sent_today'] ?? 0,
        'color': Colors.blue,
      },
      {'label': 'Failed', 'value': _stats['failed'] ?? 0, 'color': Colors.red},
    ];
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
      child: Row(
        children: items.map((item) {
          return Expanded(
            child: Column(
              children: [
                Text(
                  '${item['value']}',
                  style: GoogleFonts.inter(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: item['color'] as Color,
                  ),
                ),
                Text(
                  item['label'] as String,
                  style: GoogleFonts.inter(
                    fontSize: 11,
                    color: Colors.grey.shade600,
                  ),
                ),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildDateSelector() {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          const Icon(
            Icons.calendar_today_rounded,
            size: 16,
            color: AppTheme.primary,
          ),
          const SizedBox(width: 8),
          Text(
            'Report Date:',
            style: GoogleFonts.inter(fontSize: 13, color: Colors.grey.shade600),
          ),
          const SizedBox(width: 8),
          GestureDetector(
            onTap: () async {
              final picked = await showDatePicker(
                context: context,
                initialDate: DateTime.now(),
                firstDate: DateTime(2024),
                lastDate: DateTime.now(),
              );
              if (picked != null && mounted) {
                setState(() {
                  _reportDate =
                      '${picked.year}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}';
                });
              }
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: AppTheme.primary.withAlpha(20),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppTheme.primary.withAlpha(80)),
              ),
              child: Text(
                _reportDate,
                style: GoogleFonts.inter(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.primary,
                ),
              ),
            ),
          ),
          const Spacer(),
          if (_selectedEmployeeIds.isNotEmpty)
            TextButton.icon(
              onPressed: _isSending ? null : _sendToSelected,
              icon: const Icon(Icons.send_rounded, size: 16),
              label: Text(
                'Send (${_selectedEmployeeIds.length})',
                style: GoogleFonts.inter(
                  fontWeight: FontWeight.w600,
                  fontSize: 12,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildSendTab() {
    final connected = _employees.where((e) => e.telegramConnected).toList();
    final notConnected = _employees.where((e) => !e.telegramConnected).toList();

    return RefreshIndicator(
      onRefresh: _loadData,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (connected.isNotEmpty) ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Connected Employees (${connected.length})',
                  style: GoogleFonts.inter(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                  ),
                ),
                TextButton.icon(
                  onPressed: _isSending ? null : _sendToAll,
                  icon: const Icon(Icons.send_rounded, size: 14),
                  label: Text(
                    'Send All',
                    style: GoogleFonts.inter(
                      fontWeight: FontWeight.w600,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ...connected.map((emp) => _buildEmployeeCard(emp)),
          ],
          if (notConnected.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text(
              'Not Connected (${notConnected.length})',
              style: GoogleFonts.inter(
                fontWeight: FontWeight.w700,
                fontSize: 14,
                color: Colors.grey.shade600,
              ),
            ),
            const SizedBox(height: 8),
            ...notConnected.map((emp) => _buildEmployeeCard(emp)),
          ],
          if (_employees.isEmpty)
            Center(
              child: Padding(
                padding: const EdgeInsets.all(40),
                child: Column(
                  children: [
                    Icon(
                      Icons.send_rounded,
                      size: 48,
                      color: Colors.grey.shade300,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'No employees found',
                      style: GoogleFonts.inter(color: Colors.grey.shade500),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildEmployeeCard(TelegramSettings emp) {
    final isConnected = emp.telegramConnected;
    final isSelected = _selectedEmployeeIds.contains(emp.employeeId);

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
        child: ListTile(
          leading: isConnected
              ? Checkbox(
                  value: isSelected,
                  onChanged: (v) {
                    setState(() {
                      if (v == true) {
                        _selectedEmployeeIds.add(emp.employeeId);
                      } else {
                        _selectedEmployeeIds.remove(emp.employeeId);
                      }
                    });
                  },
                  activeColor: AppTheme.primary,
                )
              : CircleAvatar(
                  radius: 18,
                  backgroundColor: Colors.grey.shade200,
                  child: Text(
                    emp.employeeName.isNotEmpty
                        ? emp.employeeName[0].toUpperCase()
                        : '?',
                    style: GoogleFonts.inter(
                      fontWeight: FontWeight.w700,
                      color: Colors.grey.shade600,
                    ),
                  ),
                ),
          title: Text(
            emp.employeeName,
            style: GoogleFonts.inter(fontWeight: FontWeight.w600, fontSize: 14),
            overflow: TextOverflow.ellipsis,
          ),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                emp.branch,
                style: GoogleFonts.inter(
                  fontSize: 11,
                  color: Colors.grey.shade600,
                ),
                overflow: TextOverflow.ellipsis,
              ),
              if (isConnected && emp.telegramUsername != null)
                Text(
                  '@${emp.telegramUsername}',
                  style: GoogleFonts.inter(
                    fontSize: 11,
                    color: const Color(0xFF0088CC),
                  ),
                ),
            ],
          ),
          trailing: isConnected
              ? Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Test message button
                    IconButton(
                      onPressed: _isSending
                          ? null
                          : () => _sendTestMessageToEmployee(emp),
                      icon: const Icon(
                        Icons.science_rounded,
                        color: Colors.teal,
                        size: 20,
                      ),
                      tooltip: 'Send Test Message',
                    ),
                    // Send KPI report button
                    IconButton(
                      onPressed: _isSending ? null : () => _sendToEmployee(emp),
                      icon: _isSending
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(
                              Icons.send_rounded,
                              color: AppTheme.primary,
                              size: 20,
                            ),
                      tooltip: 'Send KPI Report',
                    ),
                  ],
                )
              : Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade100,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    'Not Connected',
                    style: GoogleFonts.inter(
                      fontSize: 10,
                      color: Colors.grey.shade500,
                    ),
                  ),
                ),
        ),
      ),
    );
  }

  Widget _buildHistoryTab() {
    final allLogs = _logs;
    return RefreshIndicator(
      onRefresh: _loadData,
      child: allLogs.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(40),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.history_rounded,
                      size: 48,
                      color: Colors.grey.shade300,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'No delivery history',
                      style: GoogleFonts.inter(color: Colors.grey.shade500),
                    ),
                  ],
                ),
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: allLogs.length,
              itemBuilder: (_, i) => _buildLogCard(allLogs[i]),
            ),
    );
  }

  Widget _buildFailedTab() {
    final failed = _logs.where((l) => l.deliveryStatus == 'failed').toList();
    return RefreshIndicator(
      onRefresh: _loadData,
      child: failed.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(40),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.check_circle_rounded,
                      size: 48,
                      color: Colors.green.shade300,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'No failed deliveries',
                      style: GoogleFonts.inter(color: Colors.grey.shade500),
                    ),
                  ],
                ),
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: failed.length,
              itemBuilder: (_, i) => _buildLogCard(failed[i], showRetry: true),
            ),
    );
  }

  Widget _buildLogCard(TelegramDeliveryLog log, {bool showRetry = false}) {
    final statusColor = log.deliveryStatus == 'sent'
        ? Colors.green
        : log.deliveryStatus == 'failed'
        ? Colors.red
        : log.deliveryStatus == 'pending'
        ? Colors.orange
        : Colors.grey;

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Container(
              width: 8,
              height: 50,
              decoration: BoxDecoration(
                color: statusColor,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    log.employeeName,
                    style: GoogleFonts.inter(
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    '${log.reportDate} • ${log.frequency}',
                    style: GoogleFonts.inter(
                      fontSize: 11,
                      color: Colors.grey.shade600,
                    ),
                  ),
                  if (log.errorMessage != null)
                    Text(
                      log.errorMessage!,
                      style: GoogleFonts.inter(
                        fontSize: 11,
                        color: Colors.red.shade600,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: statusColor.withAlpha(30),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    log.deliveryStatus.toUpperCase(),
                    style: GoogleFonts.inter(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: statusColor,
                    ),
                  ),
                ),
                if (showRetry && log.retryCount < 3) ...[
                  const SizedBox(height: 4),
                  GestureDetector(
                    onTap: _isSending ? null : () => _retryDelivery(log),
                    child: Text(
                      'Retry (${log.retryCount}/3)',
                      style: GoogleFonts.inter(
                        fontSize: 11,
                        color: AppTheme.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}
