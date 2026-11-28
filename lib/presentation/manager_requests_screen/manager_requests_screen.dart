import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../routes/app_routes.dart';
import '../../services/supabase_service.dart';
import '../../theme/app_theme.dart';

/// Manager Requests Screen — Branch Managers view and manage Loan and Leave requests
/// from their branch employees. Includes approval/rejection and filtered reports.
class ManagerRequestsScreen extends StatefulWidget {
  const ManagerRequestsScreen({super.key});

  @override
  State<ManagerRequestsScreen> createState() => _ManagerRequestsScreenState();
}

class _ManagerRequestsScreenState extends State<ManagerRequestsScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  bool _isLoading = false;

  // Loan filters
  String? _loanStatusFilter;
  String? _loanTypeFilter;
  String? _loanEmployeeFilter;
  DateTime? _loanFromDate;
  DateTime? _loanToDate;

  // Leave filters
  String? _leaveStatusFilter;
  String? _leaveEmployeeFilter;
  DateTime? _leaveFromDate;
  DateTime? _leaveToDate;

  List<Map<String, dynamic>> _loanRequests = [];
  List<Map<String, dynamic>> _leaveRequests = [];

  static const List<String> _loanTypes = [
    'Housing Loan',
    'Car/Vehicle Loan',
    'Emergency Staff Loan',
  ];
  static const List<String> _statuses = ['Pending', 'Approved', 'Rejected'];

  StaffUser? get _user => SupabaseService.instance.currentUser;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _loadData();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    if (!mounted) return;
    setState(() => _isLoading = true);
    try {
      final results = await Future.wait([
        SupabaseService.instance.getBranchLoanRequests(
          statusFilter: _loanStatusFilter,
          loanTypeFilter: _loanTypeFilter,
          employeeFilter: _loanEmployeeFilter,
          fromDate: _loanFromDate,
          toDate: _loanToDate,
        ),
        SupabaseService.instance.getBranchLeaveRequests(
          statusFilter: _leaveStatusFilter,
          employeeFilter: _leaveEmployeeFilter,
          fromDate: _leaveFromDate,
          toDate: _leaveToDate,
        ),
      ]);
      if (mounted) {
        setState(() {
          _loanRequests = results[0];
          _leaveRequests = results[1];
        });
      }
    } catch (_) {}
    if (mounted) setState(() => _isLoading = false);
  }

  @override
  Widget build(BuildContext context) {
    final user = _user;
    if (user == null || (!user.isManager && !user.isSuperAdmin)) {
      return Scaffold(
        appBar: AppBar(title: const Text('Manager Requests')),
        body: const Center(child: Text('Access denied. Branch Managers only.')),
      );
    }

    return Scaffold(
      backgroundColor: AppTheme.backgroundLight,
      appBar: AppBar(
        backgroundColor: AppTheme.primary,
        elevation: 0,
        leading: IconButton(
          onPressed: () => context.go(AppRoutes.homeScreen),
          icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Request Management',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: Colors.white,
                fontSize: 17,
              ),
            ),
            Text(
              user.branch,
              style: const TextStyle(color: Colors.white70, fontSize: 11),
            ),
          ],
        ),
        actions: [
          IconButton(
            onPressed: _loadData,
            icon: const Icon(Icons.refresh_rounded, color: Colors.white),
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: Colors.white,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          labelStyle: const TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 13,
          ),
          tabs: [
            Tab(text: 'Loans (${_loanRequests.length})'),
            Tab(text: 'Leave (${_leaveRequests.length})'),
          ],
        ),
      ),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(color: AppTheme.primary),
            )
          : TabBarView(
              controller: _tabController,
              children: [
                _LoanRequestsTab(
                  requests: _loanRequests,
                  statusFilter: _loanStatusFilter,
                  loanTypeFilter: _loanTypeFilter,
                  employeeFilter: _loanEmployeeFilter,
                  fromDate: _loanFromDate,
                  toDate: _loanToDate,
                  onFilterChanged: (status, loanType, employee, from, to) {
                    setState(() {
                      _loanStatusFilter = status;
                      _loanTypeFilter = loanType;
                      _loanEmployeeFilter = employee;
                      _loanFromDate = from;
                      _loanToDate = to;
                    });
                    _loadData();
                  },
                  onRefresh: _loadData,
                ),
                _LeaveRequestsTab(
                  requests: _leaveRequests,
                  statusFilter: _leaveStatusFilter,
                  employeeFilter: _leaveEmployeeFilter,
                  fromDate: _leaveFromDate,
                  toDate: _leaveToDate,
                  onFilterChanged: (status, employee, from, to) {
                    setState(() {
                      _leaveStatusFilter = status;
                      _leaveEmployeeFilter = employee;
                      _leaveFromDate = from;
                      _leaveToDate = to;
                    });
                    _loadData();
                  },
                  onRefresh: _loadData,
                ),
              ],
            ),
    );
  }
}

// ─── Loan Requests Tab ────────────────────────────────────────────────────────
class _LoanRequestsTab extends StatefulWidget {
  final List<Map<String, dynamic>> requests;
  final String? statusFilter;
  final String? loanTypeFilter;
  final String? employeeFilter;
  final DateTime? fromDate;
  final DateTime? toDate;
  final Function(String?, String?, String?, DateTime?, DateTime?)
  onFilterChanged;
  final VoidCallback onRefresh;

  const _LoanRequestsTab({
    required this.requests,
    required this.statusFilter,
    required this.loanTypeFilter,
    required this.employeeFilter,
    required this.fromDate,
    required this.toDate,
    required this.onFilterChanged,
    required this.onRefresh,
  });

  @override
  State<_LoanRequestsTab> createState() => _LoanRequestsTabState();
}

class _LoanRequestsTabState extends State<_LoanRequestsTab> {
  bool _showFilters = false;
  final _employeeCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _employeeCtrl.text = widget.employeeFilter ?? '';
  }

  @override
  void dispose() {
    _employeeCtrl.dispose();
    super.dispose();
  }

  String _fmtDate(DateTime? d) {
    if (d == null) return 'Any';
    return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
  }

  Future<void> _pickDate({required bool isFrom}) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: isFrom
          ? (widget.fromDate ?? DateTime.now())
          : (widget.toDate ?? DateTime.now()),
      firstDate: DateTime(2024),
      lastDate: DateTime.now().add(const Duration(days: 1)),
      builder: (ctx, child) => Theme(
        data: Theme.of(
          ctx,
        ).copyWith(colorScheme: ColorScheme.light(primary: AppTheme.primary)),
        child: child!,
      ),
    );
    if (picked != null) {
      widget.onFilterChanged(
        widget.statusFilter,
        widget.loanTypeFilter,
        widget.employeeFilter,
        isFrom ? picked : widget.fromDate,
        isFrom ? widget.toDate : picked,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // Filter bar
        Container(
          color: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '${widget.requests.length} request${widget.requests.length == 1 ? '' : 's'}',
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: () => setState(() => _showFilters = !_showFilters),
                icon: Icon(
                  _showFilters
                      ? Icons.filter_list_off_rounded
                      : Icons.filter_list_rounded,
                  size: 18,
                ),
                label: Text(_showFilters ? 'Hide Filters' : 'Filters'),
              ),
            ],
          ),
        ),
        if (_showFilters) _buildLoanFilters(),
        Expanded(
          child: widget.requests.isEmpty
              ? const Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.account_balance_wallet_outlined,
                        size: 48,
                        color: Colors.grey,
                      ),
                      SizedBox(height: 12),
                      Text(
                        'No loan requests found.',
                        style: TextStyle(color: Colors.grey),
                      ),
                    ],
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: widget.requests.length,
                  itemBuilder: (ctx, i) => _LoanRequestManagerCard(
                    request: widget.requests[i],
                    onRefresh: widget.onRefresh,
                  ),
                ),
        ),
      ],
    );
  }

  Widget _buildLoanFilters() {
    return Container(
      color: Colors.grey.shade50,
      padding: const EdgeInsets.all(12),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: _FilterDropdown(
                  label: 'Status',
                  value: widget.statusFilter,
                  items: const ['Pending', 'Approved', 'Rejected'],
                  onChanged: (v) => widget.onFilterChanged(
                    v,
                    widget.loanTypeFilter,
                    widget.employeeFilter,
                    widget.fromDate,
                    widget.toDate,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _FilterDropdown(
                  label: 'Loan Type',
                  value: widget.loanTypeFilter,
                  items: const [
                    'Housing Loan',
                    'Car/Vehicle Loan',
                    'Emergency Staff Loan',
                  ],
                  onChanged: (v) => widget.onFilterChanged(
                    widget.statusFilter,
                    v,
                    widget.employeeFilter,
                    widget.fromDate,
                    widget.toDate,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _employeeCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Employee/Staff ID',
                    isDense: true,
                    border: OutlineInputBorder(),
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                  ),
                  onSubmitted: (v) => widget.onFilterChanged(
                    widget.statusFilter,
                    widget.loanTypeFilter,
                    v.trim().isEmpty ? null : v.trim(),
                    widget.fromDate,
                    widget.toDate,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                onPressed: () => widget.onFilterChanged(
                  widget.statusFilter,
                  widget.loanTypeFilter,
                  _employeeCtrl.text.trim().isEmpty
                      ? null
                      : _employeeCtrl.text.trim(),
                  widget.fromDate,
                  widget.toDate,
                ),
                child: const Text('Apply'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _pickDate(isFrom: true),
                  icon: const Icon(Icons.calendar_today_rounded, size: 14),
                  label: Text(
                    'From: ${_fmtDate(widget.fromDate)}',
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _pickDate(isFrom: false),
                  icon: const Icon(Icons.calendar_today_rounded, size: 14),
                  label: Text(
                    'To: ${_fmtDate(widget.toDate)}',
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              TextButton(
                onPressed: () {
                  _employeeCtrl.clear();
                  widget.onFilterChanged(null, null, null, null, null);
                },
                child: const Text('Clear'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ─── Leave Requests Tab ───────────────────────────────────────────────────────
class _LeaveRequestsTab extends StatefulWidget {
  final List<Map<String, dynamic>> requests;
  final String? statusFilter;
  final String? employeeFilter;
  final DateTime? fromDate;
  final DateTime? toDate;
  final Function(String?, String?, DateTime?, DateTime?) onFilterChanged;
  final VoidCallback onRefresh;

  const _LeaveRequestsTab({
    required this.requests,
    required this.statusFilter,
    required this.employeeFilter,
    required this.fromDate,
    required this.toDate,
    required this.onFilterChanged,
    required this.onRefresh,
  });

  @override
  State<_LeaveRequestsTab> createState() => _LeaveRequestsTabState();
}

class _LeaveRequestsTabState extends State<_LeaveRequestsTab> {
  bool _showFilters = false;
  final _employeeCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _employeeCtrl.text = widget.employeeFilter ?? '';
  }

  @override
  void dispose() {
    _employeeCtrl.dispose();
    super.dispose();
  }

  String _fmtDate(DateTime? d) {
    if (d == null) return 'Any';
    return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
  }

  Future<void> _pickDate({required bool isFrom}) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: isFrom
          ? (widget.fromDate ?? DateTime.now())
          : (widget.toDate ?? DateTime.now()),
      firstDate: DateTime(2024),
      lastDate: DateTime.now().add(const Duration(days: 1)),
      builder: (ctx, child) => Theme(
        data: Theme.of(
          ctx,
        ).copyWith(colorScheme: ColorScheme.light(primary: AppTheme.primary)),
        child: child!,
      ),
    );
    if (picked != null) {
      widget.onFilterChanged(
        widget.statusFilter,
        widget.employeeFilter,
        isFrom ? picked : widget.fromDate,
        isFrom ? widget.toDate : picked,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          color: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '${widget.requests.length} request${widget.requests.length == 1 ? '' : 's'}',
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: () => setState(() => _showFilters = !_showFilters),
                icon: Icon(
                  _showFilters
                      ? Icons.filter_list_off_rounded
                      : Icons.filter_list_rounded,
                  size: 18,
                ),
                label: Text(_showFilters ? 'Hide Filters' : 'Filters'),
              ),
            ],
          ),
        ),
        if (_showFilters) _buildLeaveFilters(),
        Expanded(
          child: widget.requests.isEmpty
              ? const Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.event_available_outlined,
                        size: 48,
                        color: Colors.grey,
                      ),
                      SizedBox(height: 12),
                      Text(
                        'No leave requests found.',
                        style: TextStyle(color: Colors.grey),
                      ),
                    ],
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: widget.requests.length,
                  itemBuilder: (ctx, i) => _LeaveRequestManagerCard(
                    request: widget.requests[i],
                    onRefresh: widget.onRefresh,
                  ),
                ),
        ),
      ],
    );
  }

  Widget _buildLeaveFilters() {
    return Container(
      color: Colors.grey.shade50,
      padding: const EdgeInsets.all(12),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: _FilterDropdown(
                  label: 'Status',
                  value: widget.statusFilter,
                  items: const ['Pending', 'Approved', 'Rejected'],
                  onChanged: (v) => widget.onFilterChanged(
                    v,
                    widget.employeeFilter,
                    widget.fromDate,
                    widget.toDate,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _employeeCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Employee/Staff ID',
                    isDense: true,
                    border: OutlineInputBorder(),
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                  ),
                  onSubmitted: (v) => widget.onFilterChanged(
                    widget.statusFilter,
                    v.trim().isEmpty ? null : v.trim(),
                    widget.fromDate,
                    widget.toDate,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _pickDate(isFrom: true),
                  icon: const Icon(Icons.calendar_today_rounded, size: 14),
                  label: Text(
                    'From: ${_fmtDate(widget.fromDate)}',
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _pickDate(isFrom: false),
                  icon: const Icon(Icons.calendar_today_rounded, size: 14),
                  label: Text(
                    'To: ${_fmtDate(widget.toDate)}',
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              TextButton(
                onPressed: () {
                  _employeeCtrl.clear();
                  widget.onFilterChanged(null, null, null, null);
                },
                child: const Text('Clear'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ─── Loan Request Manager Card ────────────────────────────────────────────────
class _LoanRequestManagerCard extends StatefulWidget {
  final Map<String, dynamic> request;
  final VoidCallback onRefresh;
  const _LoanRequestManagerCard({
    required this.request,
    required this.onRefresh,
  });

  @override
  State<_LoanRequestManagerCard> createState() =>
      _LoanRequestManagerCardState();
}

class _LoanRequestManagerCardState extends State<_LoanRequestManagerCard> {
  bool _isDeciding = false;

  Future<void> _decide(String decision) async {
    String? rejectionReason;
    if (decision == 'Rejected') {
      final ctrl = TextEditingController();
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: const Text(
            'Rejection Reason',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          content: TextField(
            controller: ctrl,
            maxLines: 3,
            autofocus: true,
            decoration: const InputDecoration(
              hintText: 'Enter reason for rejection...',
              border: OutlineInputBorder(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                if (ctrl.text.trim().isEmpty) {
                  ScaffoldMessenger.of(ctx).showSnackBar(
                    const SnackBar(
                      content: Text('Rejection reason is required.'),
                      backgroundColor: AppTheme.error,
                    ),
                  );
                  return;
                }
                Navigator.pop(ctx, true);
              },
              style: FilledButton.styleFrom(backgroundColor: AppTheme.error),
              child: const Text('Reject'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
      rejectionReason = ctrl.text.trim();
    } else {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: const Text(
            'Approve Loan Request?',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          content: Text(
            'Approve ${widget.request['loan_type']} for ${widget.request['requester_name']}?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: FilledButton.styleFrom(backgroundColor: Colors.green),
              child: const Text('Approve'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    }

    setState(() => _isDeciding = true);
    final err = await SupabaseService.instance.decideLoanRequest(
      requestId: widget.request['id']?.toString() ?? '',
      decision: decision,
      rejectionReason: rejectionReason,
    );
    if (mounted) {
      setState(() => _isDeciding = false);
      if (err == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Loan request $decision.'),
            backgroundColor: decision == 'Approved'
                ? Colors.green
                : AppTheme.error,
          ),
        );
        widget.onRefresh();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(err), backgroundColor: AppTheme.error),
        );
      }
    }
  }

  Future<void> _viewDocument() async {
    final filePath = widget.request['file_path']?.toString() ?? '';
    if (filePath.isEmpty) return;
    final signedUrl = await SupabaseService.instance.getLoanLeaveRequestFileUrl(
      filePath,
    );
    if (signedUrl == null || !mounted) return;
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          widget.request['file_name']?.toString() ?? 'Document',
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        content: const Text(
          'Document is ready. Use the button below to open it.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
          FilledButton.icon(
            onPressed: () async {
              Navigator.pop(ctx);
              // Open URL
            },
            icon: const Icon(Icons.open_in_new_rounded, size: 16),
            label: const Text('Open'),
            style: FilledButton.styleFrom(backgroundColor: AppTheme.primary),
          ),
        ],
      ),
    );
  }

  Future<void> _editRequest() async {
    final req = widget.request;
    final loanTypeCtrl = ValueNotifier<String>(
      req['loan_type']?.toString() ?? 'Housing Loan',
    );
    final amountCtrl = TextEditingController(
      text: req['loan_amount']?.toString() ?? '',
    );
    final detailsCtrl = TextEditingController(
      text: req['request_details']?.toString() ?? '',
    );
    final guarantorCtrl = TextEditingController(
      text: req['guarantor']?.toString() ?? '',
    );
    final repaymentCtrl = TextEditingController(
      text: req['monthly_repayment_amount']?.toString() ?? '',
    );

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: const Text(
            'Edit Loan Request',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Loan Type',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                ),
                const SizedBox(height: 4),
                DropdownButtonFormField<String>(
                  initialValue: loanTypeCtrl.value,
                  decoration: const InputDecoration(
                    isDense: true,
                    border: OutlineInputBorder(),
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: 'Housing Loan',
                      child: Text('Housing Loan'),
                    ),
                    DropdownMenuItem(
                      value: 'Car/Vehicle Loan',
                      child: Text('Car/Vehicle Loan'),
                    ),
                    DropdownMenuItem(
                      value: 'Emergency Staff Loan',
                      child: Text('Emergency Staff Loan'),
                    ),
                  ],
                  onChanged: (v) {
                    if (v != null) {
                      loanTypeCtrl.value = v;
                      setDlg(() {});
                    }
                  },
                ),
                const SizedBox(height: 12),
                const Text(
                  'Loan Amount (ETB) *',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                ),
                const SizedBox(height: 4),
                TextField(
                  controller: amountCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    isDense: true,
                    border: OutlineInputBorder(),
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Request Details',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                ),
                const SizedBox(height: 4),
                TextField(
                  controller: detailsCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    isDense: true,
                    border: OutlineInputBorder(),
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                  ),
                ),
                if (loanTypeCtrl.value == 'Emergency Staff Loan') ...[
                  const SizedBox(height: 12),
                  const Text(
                    'Guarantor *',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                  ),
                  const SizedBox(height: 4),
                  TextField(
                    controller: guarantorCtrl,
                    decoration: const InputDecoration(
                      isDense: true,
                      border: OutlineInputBorder(),
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Monthly Repayment (ETB) *',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                  ),
                  const SizedBox(height: 4),
                  TextField(
                    controller: repaymentCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      isDense: true,
                      border: OutlineInputBorder(),
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                if (amountCtrl.text.trim().isEmpty) {
                  ScaffoldMessenger.of(ctx).showSnackBar(
                    const SnackBar(
                      content: Text('Loan amount is required.'),
                      backgroundColor: Colors.red,
                    ),
                  );
                  return;
                }
                Navigator.pop(ctx, true);
              },
              style: FilledButton.styleFrom(backgroundColor: AppTheme.primary),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );

    if (confirmed != true) return;

    final amount = double.tryParse(amountCtrl.text.trim()) ?? 0;
    final repayment = double.tryParse(repaymentCtrl.text.trim());

    setState(() => _isDeciding = true);
    final err = await SupabaseService.instance.editLoanRequest(
      requestId: req['id']?.toString() ?? '',
      loanType: loanTypeCtrl.value,
      loanAmount: amount,
      requestDetails: detailsCtrl.text.trim().isEmpty
          ? null
          : detailsCtrl.text.trim(),
      guarantor: guarantorCtrl.text.trim().isEmpty
          ? null
          : guarantorCtrl.text.trim(),
      monthlyRepaymentAmount: repayment,
    );
    if (mounted) {
      setState(() => _isDeciding = false);
      if (err == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Loan request updated.'),
            backgroundColor: Colors.green,
          ),
        );
        widget.onRefresh();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(err), backgroundColor: AppTheme.error),
        );
      }
    }
  }

  Future<void> _deleteRequest() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text(
          'Delete Loan Request?',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        content: Text(
          'Delete ${widget.request['loan_type']} request for ${widget.request['requester_name']}? This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _isDeciding = true);
    final err = await SupabaseService.instance.deleteLoanRequest(
      widget.request['id']?.toString() ?? '',
    );
    if (mounted) {
      setState(() => _isDeciding = false);
      if (err == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Loan request deleted.'),
            backgroundColor: Colors.green,
          ),
        );
        widget.onRefresh();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(err), backgroundColor: AppTheme.error),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final req = widget.request;
    final status = req['status']?.toString() ?? 'Pending';
    final isPending = status == 'Pending';
    final loanType = req['loan_type']?.toString() ?? '';
    final amount = req['loan_amount'];
    final requesterName = req['requester_name']?.toString() ?? '';
    final staffId =
        req['staff_id']?.toString() ??
        req['requester_username']?.toString() ??
        '';
    final branch = req['branch']?.toString() ?? '';
    final createdAt = req['created_at']?.toString() ?? '';
    final guarantor = req['guarantor']?.toString() ?? '';
    final monthlyRepayment = req['monthly_repayment_amount'];
    final details = req['request_details']?.toString() ?? '';
    final rejectionReason = req['rejection_reason']?.toString() ?? '';
    final managerBy = req['manager_decision_by']?.toString() ?? '';
    final hasFile = (req['file_path']?.toString() ?? '').isNotEmpty;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.account_balance_wallet_rounded,
                  color: AppTheme.primary,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    loanType,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                    ),
                  ),
                ),
                _StatusBadge(status: status),
                const SizedBox(width: 4),
                // Edit button
                IconButton(
                  onPressed: _isDeciding ? null : _editRequest,
                  icon: const Icon(Icons.edit_rounded, size: 18),
                  color: AppTheme.primary,
                  tooltip: 'Edit',
                  constraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                  padding: EdgeInsets.zero,
                ),
                // Delete button
                IconButton(
                  onPressed: _isDeciding ? null : _deleteRequest,
                  icon: const Icon(Icons.delete_rounded, size: 18),
                  color: Colors.red,
                  tooltip: 'Delete',
                  constraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                  padding: EdgeInsets.zero,
                ),
              ],
            ),
            const Divider(height: 16),
            _InfoRow('Employee', requesterName),
            _InfoRow('Staff ID', staffId),
            _InfoRow('Branch', branch),
            _InfoRow('Loan Amount', 'ETB ${amount?.toString() ?? '-'}'),
            if (guarantor.isNotEmpty) _InfoRow('Guarantor', guarantor),
            if (monthlyRepayment != null)
              _InfoRow('Monthly Repayment', 'ETB $monthlyRepayment'),
            if (details.isNotEmpty) _InfoRow('Details', details),
            _InfoRow('Submitted', _fmtDateTime(createdAt)),
            if (hasFile) ...[
              const SizedBox(height: 6),
              GestureDetector(
                onTap: _viewDocument,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: AppTheme.primary.withAlpha(15),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppTheme.primary.withAlpha(60)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.attach_file_rounded,
                        size: 14,
                        color: AppTheme.primary,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        req['file_name']?.toString() ?? 'View Document',
                        style: const TextStyle(
                          color: AppTheme.primary,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(width: 4),
                      const Icon(
                        Icons.open_in_new_rounded,
                        size: 12,
                        color: AppTheme.primary,
                      ),
                    ],
                  ),
                ),
              ),
            ],
            if (status == 'Rejected' && rejectionReason.isNotEmpty) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.red.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.red.shade200),
                ),
                child: Text(
                  'Rejection Reason: $rejectionReason',
                  style: TextStyle(color: Colors.red.shade700, fontSize: 12),
                ),
              ),
            ],
            if (status == 'Approved' && managerBy.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                'Approved by: $managerBy',
                style: const TextStyle(fontSize: 11, color: Colors.green),
              ),
            ],
            if (isPending) ...[
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (_isDeciding)
                    const SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  else ...[
                    OutlinedButton.icon(
                      onPressed: () => _decide('Rejected'),
                      icon: const Icon(Icons.close_rounded, size: 16),
                      label: const Text('Reject'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppTheme.error,
                        side: const BorderSide(color: AppTheme.error),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.icon(
                      onPressed: () => _decide('Approved'),
                      icon: const Icon(Icons.check_rounded, size: 16),
                      label: const Text('Approve'),
                      style: FilledButton.styleFrom(
                        backgroundColor: Colors.green,
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ─── Leave Request Manager Card ───────────────────────────────────────────────
class _LeaveRequestManagerCard extends StatefulWidget {
  final Map<String, dynamic> request;
  final VoidCallback onRefresh;
  const _LeaveRequestManagerCard({
    required this.request,
    required this.onRefresh,
  });

  @override
  State<_LeaveRequestManagerCard> createState() =>
      _LeaveRequestManagerCardState();
}

class _LeaveRequestManagerCardState extends State<_LeaveRequestManagerCard> {
  bool _isDeciding = false;

  Future<void> _decide(String decision) async {
    String? rejectionReason;
    if (decision == 'Rejected') {
      final ctrl = TextEditingController();
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: const Text(
            'Rejection Reason',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          content: TextField(
            controller: ctrl,
            maxLines: 3,
            autofocus: true,
            decoration: const InputDecoration(
              hintText: 'Enter reason for rejection...',
              border: OutlineInputBorder(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                if (ctrl.text.trim().isEmpty) {
                  ScaffoldMessenger.of(ctx).showSnackBar(
                    const SnackBar(
                      content: Text('Rejection reason is required.'),
                      backgroundColor: AppTheme.error,
                    ),
                  );
                  return;
                }
                Navigator.pop(ctx, true);
              },
              style: FilledButton.styleFrom(backgroundColor: AppTheme.error),
              child: const Text('Reject'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
      rejectionReason = ctrl.text.trim();
    } else {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: const Text(
            'Approve Leave Request?',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          content: Text(
            'Approve leave for ${widget.request['requester_name']}?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: FilledButton.styleFrom(backgroundColor: Colors.green),
              child: const Text('Approve'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    }

    setState(() => _isDeciding = true);
    final err = await SupabaseService.instance.decideLeaveRequest(
      requestId: widget.request['id']?.toString() ?? '',
      decision: decision,
      rejectionReason: rejectionReason,
    );
    if (mounted) {
      setState(() => _isDeciding = false);
      if (err == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Leave request $decision.'),
            backgroundColor: decision == 'Approved'
                ? Colors.green
                : AppTheme.error,
          ),
        );
        widget.onRefresh();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(err), backgroundColor: AppTheme.error),
        );
      }
    }
  }

  Future<void> _viewDocument() async {
    final filePath = widget.request['file_path']?.toString() ?? '';
    if (filePath.isEmpty) return;
    final signedUrl = await SupabaseService.instance.getLoanLeaveRequestFileUrl(
      filePath,
    );
    if (signedUrl == null || !mounted) return;
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          widget.request['file_name']?.toString() ?? 'Document',
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        content: const Text(
          'Document is ready. Use the button below to open it.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.pop(ctx),
            icon: const Icon(Icons.open_in_new_rounded, size: 16),
            label: const Text('Open'),
            style: FilledButton.styleFrom(backgroundColor: AppTheme.primary),
          ),
        ],
      ),
    );
  }

  Future<void> _editRequest() async {
    final req = widget.request;
    DateTime fromDate =
        DateTime.tryParse(req['from_date']?.toString() ?? '') ?? DateTime.now();
    DateTime toDate =
        DateTime.tryParse(req['to_date']?.toString() ?? '') ??
        DateTime.now().add(const Duration(days: 1));
    final detailsCtrl = TextEditingController(
      text: req['request_details']?.toString() ?? '',
    );

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) {
          final totalDays = toDate.difference(fromDate).inDays + 1;

          Future<void> pickDate(bool isFrom) async {
            final picked = await showDatePicker(
              context: ctx,
              initialDate: isFrom ? fromDate : toDate,
              firstDate: DateTime(2024),
              lastDate: DateTime.now().add(const Duration(days: 365)),
              builder: (c, child) => Theme(
                data: Theme.of(c).copyWith(
                  colorScheme: ColorScheme.light(primary: AppTheme.primary),
                ),
                child: child!,
              ),
            );
            if (picked != null) {
              setDlg(() {
                if (isFrom) {
                  fromDate = picked;
                  if (toDate.isBefore(fromDate)) toDate = fromDate;
                } else {
                  toDate = picked;
                }
              });
            }
          }

          String fmtD(DateTime d) =>
              '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

          return AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            title: const Text(
              'Edit Leave Request',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'From Date *',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                  ),
                  const SizedBox(height: 4),
                  OutlinedButton.icon(
                    onPressed: () => pickDate(true),
                    icon: const Icon(Icons.calendar_today_rounded, size: 14),
                    label: Text(fmtD(fromDate)),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'To Date *',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                  ),
                  const SizedBox(height: 4),
                  OutlinedButton.icon(
                    onPressed: () => pickDate(false),
                    icon: const Icon(Icons.calendar_today_rounded, size: 14),
                    label: Text(fmtD(toDate)),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Total: $totalDays day${totalDays == 1 ? '' : 's'}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      color: AppTheme.primary,
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Reason / Details',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                  ),
                  const SizedBox(height: 4),
                  TextField(
                    controller: detailsCtrl,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      isDense: true,
                      border: OutlineInputBorder(),
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () {
                  if (toDate.isBefore(fromDate)) {
                    ScaffoldMessenger.of(ctx).showSnackBar(
                      const SnackBar(
                        content: Text('To date must be after from date.'),
                        backgroundColor: Colors.red,
                      ),
                    );
                    return;
                  }
                  Navigator.pop(ctx, true);
                },
                style: FilledButton.styleFrom(
                  backgroundColor: AppTheme.primary,
                ),
                child: const Text('Save'),
              ),
            ],
          );
        },
      ),
    );

    if (confirmed != true) return;

    final totalDays = toDate.difference(fromDate).inDays + 1;
    setState(() => _isDeciding = true);
    final err = await SupabaseService.instance.editLeaveRequest(
      requestId: req['id']?.toString() ?? '',
      fromDate: fromDate,
      toDate: toDate,
      totalLeaveDays: totalDays,
      requestDetails: detailsCtrl.text.trim().isEmpty
          ? null
          : detailsCtrl.text.trim(),
    );
    if (mounted) {
      setState(() => _isDeciding = false);
      if (err == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Leave request updated.'),
            backgroundColor: Colors.green,
          ),
        );
        widget.onRefresh();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(err), backgroundColor: AppTheme.error),
        );
      }
    }
  }

  Future<void> _deleteRequest() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text(
          'Delete Leave Request?',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        content: Text(
          'Delete leave request for ${widget.request['requester_name']}? This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _isDeciding = true);
    final err = await SupabaseService.instance.deleteLeaveRequest(
      widget.request['id']?.toString() ?? '',
    );
    if (mounted) {
      setState(() => _isDeciding = false);
      if (err == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Leave request deleted.'),
            backgroundColor: Colors.green,
          ),
        );
        widget.onRefresh();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(err), backgroundColor: AppTheme.error),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final req = widget.request;
    final status = req['status']?.toString() ?? 'Pending';
    final isPending = status == 'Pending';
    final requesterName = req['requester_name']?.toString() ?? '';
    final staffId =
        req['staff_id']?.toString() ??
        req['requester_username']?.toString() ??
        '';
    final branch = req['branch']?.toString() ?? '';
    final fromDate = req['from_date']?.toString() ?? '';
    final toDate = req['to_date']?.toString() ?? '';
    final totalDays = req['total_leave_days']?.toString() ?? '';
    final details = req['request_details']?.toString() ?? '';
    final createdAt = req['created_at']?.toString() ?? '';
    final rejectionReason = req['rejection_reason']?.toString() ?? '';
    final managerBy = req['manager_decision_by']?.toString() ?? '';
    final hasFile = (req['file_path']?.toString() ?? '').isNotEmpty;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.event_available_rounded,
                  color: Colors.teal,
                  size: 20,
                ),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Leave Request',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                  ),
                ),
                _StatusBadge(status: status),
                const SizedBox(width: 4),
                // Edit button
                IconButton(
                  onPressed: _isDeciding ? null : _editRequest,
                  icon: const Icon(Icons.edit_rounded, size: 18),
                  color: AppTheme.primary,
                  tooltip: 'Edit',
                  constraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                  padding: EdgeInsets.zero,
                ),
                // Delete button
                IconButton(
                  onPressed: _isDeciding ? null : _deleteRequest,
                  icon: const Icon(Icons.delete_rounded, size: 18),
                  color: Colors.red,
                  tooltip: 'Delete',
                  constraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                  padding: EdgeInsets.zero,
                ),
              ],
            ),
            const Divider(height: 16),
            _InfoRow('Employee', requesterName),
            _InfoRow('Staff ID', staffId),
            _InfoRow('Branch', branch),
            _InfoRow('From Date', fromDate),
            _InfoRow('To Date', toDate),
            _InfoRow(
              'Total Leave',
              '$totalDays day${totalDays == '1' ? '' : 's'}',
            ),
            if (details.isNotEmpty) _InfoRow('Reason', details),
            _InfoRow('Submitted', _fmtDateTime(createdAt)),
            if (hasFile) ...[
              const SizedBox(height: 6),
              GestureDetector(
                onTap: _viewDocument,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.teal.withAlpha(20),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.teal.withAlpha(80)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.attach_file_rounded,
                        size: 14,
                        color: Colors.teal,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        req['file_name']?.toString() ?? 'View Document',
                        style: const TextStyle(
                          color: Colors.teal,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(width: 4),
                      const Icon(
                        Icons.open_in_new_rounded,
                        size: 12,
                        color: Colors.teal,
                      ),
                    ],
                  ),
                ),
              ),
            ],
            if (status == 'Rejected' && rejectionReason.isNotEmpty) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.red.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.red.shade200),
                ),
                child: Text(
                  'Rejection Reason: $rejectionReason',
                  style: TextStyle(color: Colors.red.shade700, fontSize: 12),
                ),
              ),
            ],
            if (status == 'Approved' && managerBy.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                'Approved by: $managerBy',
                style: const TextStyle(fontSize: 11, color: Colors.green),
              ),
            ],
            if (isPending) ...[
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (_isDeciding)
                    const SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  else ...[
                    OutlinedButton.icon(
                      onPressed: () => _decide('Rejected'),
                      icon: const Icon(Icons.close_rounded, size: 16),
                      label: const Text('Reject'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppTheme.error,
                        side: const BorderSide(color: AppTheme.error),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.icon(
                      onPressed: () => _decide('Approved'),
                      icon: const Icon(Icons.check_rounded, size: 16),
                      label: const Text('Approve'),
                      style: FilledButton.styleFrom(
                        backgroundColor: Colors.green,
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ─── Shared Helpers ───────────────────────────────────────────────────────────
class _InfoRow extends StatelessWidget {
  final String label;
  final String value;
  const _InfoRow(this.label, this.value);

  @override
  Widget build(BuildContext context) {
    if (value.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 110,
            child: Text(
              '$label:',
              style: const TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 12,
                color: Colors.grey,
              ),
            ),
          ),
          Expanded(child: Text(value, style: const TextStyle(fontSize: 12))),
        ],
      ),
    );
  }
}

class _FilterDropdown extends StatelessWidget {
  final String label;
  final String? value;
  final List<String> items;
  final ValueChanged<String?> onChanged;

  const _FilterDropdown({
    required this.label,
    required this.value,
    required this.items,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return DropdownButtonFormField<String>(
      initialValue: value,
      decoration: InputDecoration(
        labelText: label,
        isDense: true,
        border: const OutlineInputBorder(),
        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      ),
      items: [
        const DropdownMenuItem(value: null, child: Text('All')),
        ...items.map(
          (s) => DropdownMenuItem(
            value: s,
            child: Text(s, style: const TextStyle(fontSize: 13)),
          ),
        ),
      ],
      onChanged: onChanged,
    );
  }
}

class _StatusBadge extends StatelessWidget {
  final String status;
  const _StatusBadge({required this.status});

  @override
  Widget build(BuildContext context) {
    Color color;
    switch (status.toLowerCase()) {
      case 'approved':
        color = Colors.green;
        break;
      case 'rejected':
        color = Colors.red;
        break;
      case 'pending':
        color = Colors.orange;
        break;
      default:
        color = Colors.blue;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withAlpha(30),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withAlpha(100)),
      ),
      child: Text(
        status,
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

String _fmtDateTime(String s) {
  try {
    final d = DateTime.parse(s).toLocal();
    return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year} ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
  } catch (_) {
    return s;
  }
}
