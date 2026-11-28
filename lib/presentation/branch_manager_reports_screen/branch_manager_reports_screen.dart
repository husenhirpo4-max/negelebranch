import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../theme/app_theme.dart';
import '../../services/supabase_service.dart';
import '../../routes/app_routes.dart';
import '../report_layout_editor_screen/report_layout_editor_screen.dart';
import 'package:go_router/go_router.dart';

class BranchManagerReportsScreen extends StatefulWidget {
  const BranchManagerReportsScreen({super.key});

  @override
  State<BranchManagerReportsScreen> createState() =>
      _BranchManagerReportsScreenState();
}

class _BranchManagerReportsScreenState extends State<BranchManagerReportsScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  bool _isLoading = false;
  List<Map<String, dynamic>> _reports = [];
  String? _selectedDate;
  String? _selectedEmployee;
  String? _selectedTeam;
  final TextEditingController _searchController = TextEditingController();
  dynamic _realtimeChannel;

  bool get _isDirector =>
      SupabaseService.instance.currentUser?.isDirector ?? false;

  bool get _isAreaManager =>
      SupabaseService.instance.currentUser?.isAreaManager ?? false;

  bool get _isDirectorOrAreaManager => _isDirector || _isAreaManager;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    final now = DateTime.now();
    _selectedDate =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    _loadReports();
    _subscribeRealtime();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchController.dispose();
    _realtimeChannel?.unsubscribe();
    super.dispose();
  }

  void _subscribeRealtime() {
    _realtimeChannel = SupabaseService.instance.subscribeToAllChanges(
      _loadReports,
    );
  }

  Future<void> _loadReports() async {
    if (!mounted) return;
    setState(() => _isLoading = true);
    try {
      final data = await SupabaseService.instance.getFilteredReports(
        date: _selectedDate,
        employeeUsername: _selectedEmployee,
        team: _selectedTeam,
      );
      if (mounted) {
        setState(() {
          _reports = data;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  List<Map<String, dynamic>> get _filteredReports {
    final q = _searchController.text.trim().toLowerCase();
    if (q.isEmpty) return _reports;
    return _reports.where((r) {
      final name = (r['full_name'] ?? r['username'] ?? '')
          .toString()
          .toLowerCase();
      final uname = (r['username'] ?? '').toString().toLowerCase();
      return name.contains(q) || uname.contains(q);
    }).toList();
  }

  Future<void> _pickDate() async {
    final initial = _selectedDate != null
        ? DateTime.tryParse(_selectedDate!) ?? DateTime.now()
        : DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2024),
      lastDate: DateTime.now(),
      builder: (ctx, child) => Theme(
        data: Theme.of(
          ctx,
        ).copyWith(colorScheme: ColorScheme.light(primary: AppTheme.primary)),
        child: child!,
      ),
    );
    if (picked != null) {
      setState(() {
        _selectedDate =
            '${picked.year}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}';
      });
      _loadReports();
    }
  }

  void _clearFilters() {
    final now = DateTime.now();
    setState(() {
      _selectedDate =
          '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
      _selectedEmployee = null;
      _selectedTeam = null;
      _searchController.clear();
    });
    _loadReports();
  }

  Future<void> _showEditDialog(Map<String, dynamic> report) async {
    final controllers = <String, TextEditingController>{
      'incremental_deposit': TextEditingController(
        text: (report['incremental_deposit'] ?? '').toString(),
      ),
      'cash_collection': TextEditingController(
        text: (report['cash_collection'] ?? '').toString(),
      ),
      'customer_base': TextEditingController(
        text: (report['customer_base'] ?? '').toString(),
      ),
      'a_birr_pro_activation': TextEditingController(
        text: (report['a_birr_pro_activation'] ?? '').toString(),
      ),
      'a_birr_activation': TextEditingController(
        text: (report['a_birr_activation'] ?? '').toString(),
      ),
      'atm_card_activation': TextEditingController(
        text: (report['atm_card_activation'] ?? '').toString(),
      ),
      'card_activation': TextEditingController(
        text: (report['card_activation'] ?? '').toString(),
      ),
      'biller_activation': TextEditingController(
        text: (report['biller_activation'] ?? '').toString(),
      ),
      'agent_activation': TextEditingController(
        text: (report['agent_activation'] ?? '').toString(),
      ),
      'pos_activation': TextEditingController(
        text: (report['pos_activation'] ?? '').toString(),
      ),
      'e_school': TextEditingController(
        text: (report['e_school'] ?? '').toString(),
      ),
    };
    final reasonController = TextEditingController();
    final formKey = GlobalKey<FormState>();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.edit_rounded, color: AppTheme.primary, size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Edit Report — ${report['full_name'] ?? report['username'] ?? ''}',
                style: GoogleFonts.inter(
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: 400,
          child: Form(
            key: formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _editField(
                    controllers['incremental_deposit']!,
                    'Deposit',
                    isDecimal: true,
                  ),
                  _editField(
                    controllers['cash_collection']!,
                    'Cash Collection',
                    isDecimal: true,
                  ),
                  _editField(controllers['customer_base']!, 'Customer Base'),
                  _editField(
                    controllers['a_birr_pro_activation']!,
                    'A-Birr Recruitment',
                  ),
                  _editField(
                    controllers['a_birr_activation']!,
                    'A-Birr Activation',
                  ),
                  _editField(
                    controllers['atm_card_activation']!,
                    'Card Recruitment',
                  ),
                  _editField(
                    controllers['card_activation']!,
                    'Card Activation',
                  ),
                  _editField(
                    controllers['biller_activation']!,
                    'Biller Activation',
                  ),
                  _editField(
                    controllers['agent_activation']!,
                    'Agent Activation',
                  ),
                  _editField(controllers['pos_activation']!, 'POS'),
                  _editField(controllers['e_school']!, 'E-School'),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: reasonController,
                    decoration: InputDecoration(
                      labelText: 'Reason for amendment *',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                      isDense: true,
                    ),
                    validator: (v) =>
                        (v == null || v.trim().isEmpty) ? 'Required' : null,
                    maxLines: 2,
                  ),
                ],
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              if (formKey.currentState!.validate()) {
                Navigator.pop(ctx, true);
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.primary,
              foregroundColor: Colors.white,
            ),
            child: const Text('Save Changes'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      final updates = <String, dynamic>{};
      controllers.forEach((key, ctrl) {
        final val = ctrl.text.trim();
        if (val.isNotEmpty) {
          updates[key] = double.tryParse(val) ?? 0.0;
        } else {
          updates[key] = null;
        }
      });

      final success = await SupabaseService.instance.managerEditReport(
        logId: report['id']?.toString() ?? '',
        updates: updates,
        reason: reasonController.text.trim(),
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              success
                  ? 'Report updated successfully'
                  : 'Failed to update report',
            ),
            backgroundColor: success ? Colors.green : Colors.red,
          ),
        );
        if (success) _loadReports();
      }
    }

    for (final c in controllers.values) {
      c.dispose();
    }
    reasonController.dispose();
  }

  Future<void> _showAmendDialog(Map<String, dynamic> report) async {
    final controllers = <String, TextEditingController>{
      'incremental_deposit': TextEditingController(
        text: (report['incremental_deposit'] ?? '').toString(),
      ),
      'cash_collection': TextEditingController(
        text: (report['cash_collection'] ?? '').toString(),
      ),
      'customer_base': TextEditingController(
        text: (report['customer_base'] ?? '').toString(),
      ),
      'a_birr_pro_activation': TextEditingController(
        text: (report['a_birr_pro_activation'] ?? '').toString(),
      ),
      'a_birr_activation': TextEditingController(
        text: (report['a_birr_activation'] ?? '').toString(),
      ),
      'atm_card_activation': TextEditingController(
        text: (report['atm_card_activation'] ?? '').toString(),
      ),
      'card_activation': TextEditingController(
        text: (report['card_activation'] ?? '').toString(),
      ),
      'biller_activation': TextEditingController(
        text: (report['biller_activation'] ?? '').toString(),
      ),
      'agent_activation': TextEditingController(
        text: (report['agent_activation'] ?? '').toString(),
      ),
      'pos_activation': TextEditingController(
        text: (report['pos_activation'] ?? '').toString(),
      ),
      'e_school': TextEditingController(
        text: (report['e_school'] ?? '').toString(),
      ),
    };
    final reasonController = TextEditingController();
    final formKey = GlobalKey<FormState>();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            Icon(
              Icons.edit_note_rounded,
              color: Colors.orange.shade700,
              size: 20,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Amend Report — ${report['full_name'] ?? report['username'] ?? ''}',
                style: GoogleFonts.inter(
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: 400,
          child: Form(
            key: formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _editField(
                    controllers['incremental_deposit']!,
                    'Deposit',
                    isDecimal: true,
                  ),
                  _editField(
                    controllers['cash_collection']!,
                    'Cash Collection',
                    isDecimal: true,
                  ),
                  _editField(controllers['customer_base']!, 'Customer Base'),
                  _editField(
                    controllers['a_birr_pro_activation']!,
                    'A-Birr Recruitment',
                  ),
                  _editField(
                    controllers['a_birr_activation']!,
                    'A-Birr Activation',
                  ),
                  _editField(
                    controllers['atm_card_activation']!,
                    'Card Recruitment',
                  ),
                  _editField(
                    controllers['card_activation']!,
                    'Card Activation',
                  ),
                  _editField(
                    controllers['biller_activation']!,
                    'Biller Activation',
                  ),
                  _editField(
                    controllers['agent_activation']!,
                    'Agent Activation',
                  ),
                  _editField(controllers['pos_activation']!, 'POS'),
                  _editField(controllers['e_school']!, 'E-School'),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: reasonController,
                    decoration: InputDecoration(
                      labelText: 'Reason for amendment *',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                      isDense: true,
                    ),
                    validator: (v) =>
                        (v == null || v.trim().isEmpty) ? 'Required' : null,
                    maxLines: 2,
                  ),
                ],
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              if (formKey.currentState!.validate()) {
                Navigator.pop(ctx, true);
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.orange.shade700,
              foregroundColor: Colors.white,
            ),
            child: const Text('Save Amendment'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      final amendments = <String, dynamic>{};
      controllers.forEach((key, ctrl) {
        final val = ctrl.text.trim();
        if (val.isNotEmpty) {
          amendments[key] = double.tryParse(val) ?? 0.0;
        } else {
          amendments[key] = null;
        }
      });

      final success = await SupabaseService.instance.managerAmendReport(
        logId: report['id']?.toString() ?? '',
        amendments: amendments,
        reason: reasonController.text.trim(),
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              success
                  ? 'Report amended successfully'
                  : 'Failed to amend report',
            ),
            backgroundColor: success ? Colors.green : Colors.red,
          ),
        );
        if (success) _loadReports();
      }
    }

    for (final c in controllers.values) {
      c.dispose();
    }
    reasonController.dispose();
  }

  Widget _editField(
    TextEditingController ctrl,
    String label, {
    bool isDecimal = false,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: TextFormField(
        controller: ctrl,
        keyboardType: isDecimal
            ? const TextInputType.numberWithOptions(decimal: true, signed: true)
            : const TextInputType.numberWithOptions(decimal: false),
        decoration: InputDecoration(
          labelText: label,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
          isDense: true,
        ),
      ),
    );
  }

  Future<void> _showDeleteDialog(Map<String, dynamic> report) async {
    final reasonController = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            const Icon(Icons.delete_rounded, color: Colors.red, size: 20),
            const SizedBox(width: 8),
            const Text('Delete Report'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            RichText(
              text: TextSpan(
                style: GoogleFonts.inter(fontSize: 13, color: Colors.black87),
                children: [
                  const TextSpan(text: 'Delete report for '),
                  TextSpan(
                    text:
                        report['full_name'] ?? report['username'] ?? 'Unknown',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const TextSpan(text: ' on '),
                  TextSpan(
                    text: report['date']?.toString() ?? '',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const TextSpan(text: '?'),
                ],
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'This action is recorded in the audit log.',
              style: GoogleFonts.inter(
                fontSize: 11,
                color: Colors.grey.shade600,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: reasonController,
              decoration: InputDecoration(
                labelText: 'Reason for deletion',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
                isDense: true,
              ),
              maxLines: 2,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      final success = await SupabaseService.instance.managerDeleteReport(
        logId: report['id']?.toString() ?? '',
        reason: reasonController.text.trim(),
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              success ? 'Report deleted' : 'Failed to delete report',
            ),
            backgroundColor: success ? Colors.green : Colors.red,
          ),
        );
        if (success) _loadReports();
      }
    }
    reasonController.dispose();
  }

  void _showReportDetail(Map<String, dynamic> report) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => DraggableScrollableSheet(
        initialChildSize: 0.75,
        maxChildSize: 0.95,
        minChildSize: 0.4,
        builder: (_, scrollCtrl) => Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: Column(
            children: [
              Container(
                margin: const EdgeInsets.only(top: 8),
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            report['full_name'] ??
                                report['username'] ??
                                'Unknown',
                            style: GoogleFonts.inter(
                              fontWeight: FontWeight.w700,
                              fontSize: 16,
                            ),
                          ),
                          Text(
                            'Date: ${report['date'] ?? ''} · Team: ${report['team'] ?? ''}',
                            style: GoogleFonts.inter(
                              fontSize: 12,
                              color: Colors.grey.shade600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () {
                        Navigator.pop(ctx);
                        _showEditDialog(report);
                      },
                      icon: const Icon(Icons.edit_rounded),
                      color: AppTheme.primary,
                      tooltip: 'Edit',
                    ),
                    IconButton(
                      onPressed: () {
                        Navigator.pop(ctx);
                        _showAmendDialog(report);
                      },
                      icon: const Icon(Icons.edit_note_rounded),
                      color: Colors.orange.shade700,
                      tooltip: 'Amend',
                    ),
                    IconButton(
                      onPressed: () {
                        Navigator.pop(ctx);
                        _showDeleteDialog(report);
                      },
                      icon: const Icon(Icons.delete_rounded),
                      color: Colors.red,
                      tooltip: 'Delete',
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: ListView(
                  controller: scrollCtrl,
                  padding: const EdgeInsets.all(16),
                  children: [
                    _detailSection('Financial Activities', [
                      _detailRow(
                        'Deposit',
                        report['incremental_deposit'],
                        isAmount: true,
                      ),
                      _detailRow(
                        'Cash Collection',
                        report['cash_collection'],
                        isAmount: true,
                      ),
                    ]),
                    _detailSection('Digital Activations', [
                      _detailRow('Customer Base', report['customer_base']),
                      _detailRow(
                        'A-Birr Recruitment',
                        report['a_birr_pro_activation'],
                      ),
                      _detailRow(
                        'A-Birr Activation',
                        report['a_birr_activation'],
                      ),
                      _detailRow(
                        'Card Recruitment',
                        report['atm_card_activation'],
                      ),
                      _detailRow('Card Activation', report['card_activation']),
                      _detailRow(
                        'Biller Activation',
                        report['biller_activation'],
                      ),
                      _detailRow(
                        'Agent Activation',
                        report['agent_activation'],
                      ),
                      _detailRow('POS', report['pos_activation']),
                      _detailRow('E-School', report['e_school']),
                    ]),
                    _detailSection('Submission Info', [
                      _detailRow('Username', report['username']),
                      _detailRow('Date', report['date']),
                      _detailRow(
                        'Submitted At',
                        report['submitted_at'] != null
                            ? _formatDateTime(report['submitted_at'].toString())
                            : null,
                      ),
                    ]),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _formatDateTime(String iso) {
    try {
      final dt = DateTime.parse(iso).toLocal();
      return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')} '
          '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
    } catch (_) {
      return iso;
    }
  }

  Widget _detailSection(String title, List<Widget> rows) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 6, top: 4),
          child: Text(
            title,
            style: GoogleFonts.inter(
              fontWeight: FontWeight.w700,
              fontSize: 13,
              color: AppTheme.primary,
            ),
          ),
        ),
        Container(
          decoration: BoxDecoration(
            border: Border.all(color: Colors.grey.shade200),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Column(children: rows),
        ),
        const SizedBox(height: 12),
      ],
    );
  }

  Widget _detailRow(String label, dynamic value, {bool isAmount = false}) {
    String display = '—';
    if (value != null) {
      final v = (value is num)
          ? value.toDouble()
          : double.tryParse(value.toString());
      if (v != null) {
        // Always whole number, comma-separated, NO decimal places
        final intVal = v.toInt();
        final abs = intVal.abs();
        final formatted = abs.toString().replaceAllMapped(
          RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
          (m) => '${m[1]},',
        );
        display = intVal < 0 ? '-$formatted' : formatted;
      } else {
        display = value.toString();
      }
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(
        children: [
          Expanded(
            flex: 2,
            child: Text(
              label,
              style: GoogleFonts.playfairDisplay(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: Colors.grey.shade700,
              ),
            ),
          ),
          Expanded(
            flex: 3,
            child: Text(
              display,
              style: GoogleFonts.playfairDisplay(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: display.startsWith('-') ? Colors.red : Colors.black87,
              ),
              textAlign: TextAlign.right,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filteredReports;

    return Scaffold(
      backgroundColor: AppTheme.backgroundLight,
      appBar: AppBar(
        backgroundColor: AppTheme.primary,
        elevation: 1,
        iconTheme: const IconThemeData(color: Colors.white),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Report Management',
              style: GoogleFonts.inter(
                fontWeight: FontWeight.w700,
                fontSize: 17,
                color: Colors.white,
              ),
            ),
            if (_isDirectorOrAreaManager)
              Text(
                SupabaseService.instance.directorSelectedBranch ??
                    'All Branches',
                style: GoogleFonts.inter(fontSize: 11, color: Colors.white70),
              ),
          ],
        ),
        actions: [
          if (_isDirectorOrAreaManager)
            IconButton(
              onPressed: () => _showDirectorBranchSelector(),
              icon: const Icon(Icons.filter_list_rounded, color: Colors.white),
              tooltip: 'Select Branch',
            ),
          // Layout editor — hussienh only
          if (SupabaseService.instance.currentUser?.isSuperAdmin == true)
            IconButton(
              onPressed: () => _openLayoutEditor(),
              icon: const Icon(Icons.table_chart_rounded, color: Colors.white),
              tooltip: 'Edit Report Layout',
            ),
          IconButton(
            onPressed: () =>
                context.push(AppRoutes.performerRankingReportScreen),
            icon: const Icon(
              Icons.emoji_events_rounded,
              color: Color(0xFFFFB300),
            ),
            tooltip: 'Performer Ranking Report',
          ),
          IconButton(
            onPressed: () => context.push(AppRoutes.taskAssignmentReportScreen),
            icon: const Icon(
              Icons.assignment_ind_rounded,
              color: Color(0xFFFF8C00),
            ),
            tooltip: 'Task Assignment Report',
          ),
          IconButton(
            onPressed: _loadReports,
            icon: const Icon(Icons.refresh_rounded, color: Colors.white),
            tooltip: 'Refresh',
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white60,
          indicatorColor: Colors.white,
          tabs: const [
            Tab(text: 'Employee Reports'),
            Tab(text: 'Audit Log'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [_buildReportsTab(filtered), const _AuditLogTab()],
      ),
    );
  }

  Future<void> _showDirectorBranchSelector() async {
    // Load authorized branches for this user (area manager = assigned only, director = all)
    final authorizedBranches = await SupabaseService.instance
        .getBranchSelectorOptions();
    final branches = ['All Branches', ...authorizedBranches];
    final currentBranch = SupabaseService.instance.directorSelectedBranch;
    final currentLabel = currentBranch ?? 'All Branches';

    if (!mounted) return;
    final selected = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Icon(Icons.account_tree_rounded, color: AppTheme.primary, size: 22),
            const SizedBox(width: 8),
            Text(
              'Select Branch',
              style: GoogleFonts.inter(
                fontWeight: FontWeight.w700,
                fontSize: 16,
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: branches.map((b) {
            final isSelected = b == currentLabel;
            return ListTile(
              dense: true,
              leading: Icon(
                isSelected
                    ? Icons.radio_button_checked
                    : Icons.radio_button_unchecked,
                color: isSelected ? AppTheme.primary : Colors.grey,
                size: 20,
              ),
              title: Text(
                b,
                style: GoogleFonts.inter(
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                  fontSize: 14,
                ),
              ),
              onTap: () => Navigator.pop(ctx, b),
            );
          }).toList(),
        ),
      ),
    );

    if (selected != null && mounted) {
      SupabaseService.instance.setDirectorBranch(
        selected == 'All Branches' ? null : selected,
      );
      setState(() {});
      _loadReports();
    }
  }

  void _openLayoutEditor() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Edit Report Layout',
                style: GoogleFonts.inter(
                  fontWeight: FontWeight.w700,
                  fontSize: 16,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Select which report layout to customize',
                style: GoogleFonts.inter(
                  fontSize: 12,
                  color: AppTheme.textSecondary,
                ),
              ),
              const SizedBox(height: 16),
              ...[
                ('kpi_report', 'KPI Report', Icons.bar_chart_rounded),
                ('team_report', 'Team Report', Icons.groups_rounded),
                (
                  'employee_activity',
                  'Employee Activity Report',
                  Icons.person_search_rounded,
                ),
                (
                  'performer_ranking',
                  'Performer Ranking Report',
                  Icons.emoji_events_rounded,
                ),
              ].map((entry) {
                final (type, title, icon) = entry;
                return ListTile(
                  leading: Icon(icon, color: AppTheme.primary),
                  title: Text(
                    title,
                    style: GoogleFonts.inter(fontWeight: FontWeight.w600),
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () {
                    Navigator.pop(ctx);
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => ReportLayoutEditorScreen(
                          reportType: type,
                          reportTitle: title,
                        ),
                      ),
                    );
                  },
                );
              }),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildReportsTab(List<Map<String, dynamic>> filtered) {
    return Column(
      children: [
        // ── Filters ──
        Container(
          color: Colors.white,
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _searchController,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        hintText: 'Search employee...',
                        prefixIcon: const Icon(Icons.search, size: 18),
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          vertical: 8,
                          horizontal: 8,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    onPressed: _pickDate,
                    icon: const Icon(Icons.calendar_today_rounded, size: 14),
                    label: Text(
                      _selectedDate ?? 'Date',
                      style: const TextStyle(fontSize: 11),
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppTheme.primary,
                      side: const BorderSide(color: AppTheme.primary),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 6,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  _filterChip('All Teams', _selectedTeam == null, () {
                    setState(() => _selectedTeam = null);
                    _loadReports();
                  }),
                  const SizedBox(width: 6),
                  _filterChip('Team A', _selectedTeam == 'Team A', () {
                    setState(() => _selectedTeam = 'Team A');
                    _loadReports();
                  }),
                  const SizedBox(width: 6),
                  _filterChip('Team B', _selectedTeam == 'Team B', () {
                    setState(() => _selectedTeam = 'Team B');
                    _loadReports();
                  }),
                  const Spacer(),
                  TextButton.icon(
                    onPressed: _clearFilters,
                    icon: const Icon(Icons.clear_all_rounded, size: 14),
                    label: const Text('Clear', style: TextStyle(fontSize: 11)),
                    style: TextButton.styleFrom(
                      foregroundColor: Colors.grey.shade600,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        // ── Count bar ──
        Container(
          color: AppTheme.primary.withAlpha(10),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: Row(
            children: [
              Text(
                '${filtered.length} report${filtered.length == 1 ? '' : 's'} found',
                style: GoogleFonts.inter(
                  fontSize: 12,
                  color: AppTheme.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Spacer(),
              Text(
                'Tap to view · Long-press to edit',
                style: GoogleFonts.inter(
                  fontSize: 10,
                  color: Colors.grey.shade500,
                ),
              ),
            ],
          ),
        ),
        // ── List ──
        Expanded(
          child: _isLoading
              ? const Center(
                  child: CircularProgressIndicator(color: AppTheme.primary),
                )
              : filtered.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.inbox_rounded,
                        size: 48,
                        color: Colors.grey.shade300,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'No reports found',
                        style: GoogleFonts.inter(
                          color: Colors.grey.shade500,
                          fontSize: 14,
                        ),
                      ),
                    ],
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(12),
                  itemCount: filtered.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (_, i) => _buildReportCard(filtered[i]),
                ),
        ),
      ],
    );
  }

  Widget _filterChip(String label, bool selected, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: selected ? AppTheme.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected ? AppTheme.primary : Colors.grey.shade300,
          ),
        ),
        child: Text(
          label,
          style: GoogleFonts.inter(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: selected ? Colors.white : Colors.grey.shade600,
          ),
        ),
      ),
    );
  }

  Widget _buildReportCard(Map<String, dynamic> report) {
    final name = report['full_name'] ?? report['username'] ?? 'Unknown';
    final team = report['team']?.toString() ?? '';
    final date = report['date']?.toString() ?? '';
    final deposit = (report['incremental_deposit'] ?? 0).toDouble();
    final collection = (report['cash_collection'] ?? 0).toDouble();

    return Card(
      elevation: 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => _showReportDetail(report),
        onLongPress: () => _showEditDialog(report),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: AppTheme.primary.withAlpha(20),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Center(
                      child: Text(
                        name.isNotEmpty ? name[0].toUpperCase() : '?',
                        style: GoogleFonts.inter(
                          fontWeight: FontWeight.w700,
                          color: AppTheme.primary,
                          fontSize: 16,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          style: GoogleFonts.inter(
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                          ),
                        ),
                        Text(
                          '$team · $date',
                          style: GoogleFonts.inter(
                            fontSize: 11,
                            color: Colors.grey.shade600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        onPressed: () => _showEditDialog(report),
                        icon: const Icon(Icons.edit_rounded, size: 18),
                        color: AppTheme.primary,
                        tooltip: 'Edit',
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(
                          minWidth: 32,
                          minHeight: 32,
                        ),
                      ),
                      IconButton(
                        onPressed: () => _showAmendDialog(report),
                        icon: const Icon(Icons.edit_note_rounded, size: 18),
                        color: Colors.orange.shade700,
                        tooltip: 'Amend',
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(
                          minWidth: 32,
                          minHeight: 32,
                        ),
                      ),
                      IconButton(
                        onPressed: () => _showDeleteDialog(report),
                        icon: const Icon(Icons.delete_rounded, size: 18),
                        color: Colors.red,
                        tooltip: 'Delete',
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(
                          minWidth: 32,
                          minHeight: 32,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  _miniStat(
                    'Deposit',
                    deposit == 0 ? '—' : _fmtAmount(deposit),
                    Colors.blue.shade700,
                  ),
                  const SizedBox(width: 8),
                  _miniStat(
                    'Collection',
                    collection == 0 ? '—' : _fmtAmount(collection),
                    Colors.green.shade700,
                  ),
                  const SizedBox(width: 8),
                  _miniStat(
                    'A-Birr Rec',
                    (report['a_birr_pro_activation'] ?? 0).toString(),
                    Colors.orange.shade700,
                  ),
                  const SizedBox(width: 8),
                  _miniStat(
                    'Card Rec',
                    (report['atm_card_activation'] ?? 0).toString(),
                    Colors.purple.shade700,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _fmtAmount(double v) {
    // Comma-separated whole number, no decimal places
    final intVal = v.toInt();
    final abs = intVal.abs();
    final formatted = abs.toString().replaceAllMapped(
      RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
      (m) => '${m[1]},',
    );
    return intVal < 0 ? '-$formatted' : formatted;
  }

  Widget _miniStat(String label, String value, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        decoration: BoxDecoration(
          color: color.withAlpha(15),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: color.withAlpha(40)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: GoogleFonts.inter(fontSize: 9, color: color)),
            Text(
              value,
              style: GoogleFonts.inter(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: color,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}

// ── Audit Log Tab ──────────────────────────────────────────────────────────
class _AuditLogTab extends StatefulWidget {
  const _AuditLogTab();

  @override
  State<_AuditLogTab> createState() => _AuditLogTabState();
}

class _AuditLogTabState extends State<_AuditLogTab> {
  bool _isLoading = false;
  List<Map<String, dynamic>> _logs = [];

  @override
  void initState() {
    super.initState();
    _loadLogs();
  }

  Future<void> _loadLogs() async {
    setState(() => _isLoading = true);
    final data = await SupabaseService.instance.getAuditLog(limit: 100);
    if (mounted) {
      setState(() {
        _logs = data;
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Center(
        child: CircularProgressIndicator(color: AppTheme.primary),
      );
    }
    if (_logs.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.history_rounded, size: 48, color: Colors.grey.shade300),
            const SizedBox(height: 12),
            Text(
              'No audit records yet',
              style: GoogleFonts.inter(
                color: Colors.grey.shade500,
                fontSize: 14,
              ),
            ),
          ],
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _loadLogs,
      child: ListView.separated(
        padding: const EdgeInsets.all(12),
        itemCount: _logs.length,
        separatorBuilder: (_, __) => const SizedBox(height: 6),
        itemBuilder: (_, i) => _buildAuditCard(_logs[i]),
      ),
    );
  }

  Widget _buildAuditCard(Map<String, dynamic> log) {
    final action = log['action']?.toString() ?? '';
    final manager = log['manager_name'] ?? log['manager_username'] ?? '';
    final branchName = log['branch_name']?.toString() ?? '';
    final employeeName = log['employee_name']?.toString() ?? '';
    final performedAt = log['performed_at']?.toString() ?? '';
    final reason = log['reason']?.toString() ?? '';

    Color actionColor;
    IconData actionIcon;
    switch (action) {
      case 'edit':
      case 'amend':
        actionColor = Colors.blue;
        actionIcon = Icons.edit_rounded;
        break;
      case 'delete':
        actionColor = Colors.red;
        actionIcon = Icons.delete_rounded;
        break;
      case 'approve':
        actionColor = Colors.green;
        actionIcon = Icons.check_circle_rounded;
        break;
      case 'reject':
        actionColor = Colors.orange;
        actionIcon = Icons.cancel_rounded;
        break;
      default:
        actionColor = Colors.grey;
        actionIcon = Icons.info_rounded;
    }

    String formattedTime = performedAt;
    try {
      final dt = DateTime.parse(performedAt).toLocal();
      formattedTime =
          '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')} '
          '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
    } catch (_) {}

    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(color: Colors.grey.shade200),
      ),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: actionColor.withAlpha(20),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(actionIcon, color: actionColor, size: 16),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: actionColor.withAlpha(20),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          action.toUpperCase(),
                          style: GoogleFonts.inter(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: actionColor,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'by $manager',
                          style: GoogleFonts.inter(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  if (reason.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      reason,
                      style: GoogleFonts.inter(
                        fontSize: 11,
                        color: Colors.grey.shade600,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                  const SizedBox(height: 2),
                  Text(
                    formattedTime,
                    style: GoogleFonts.inter(
                      fontSize: 10,
                      color: Colors.grey.shade400,
                    ),
                  ),
                  if (branchName.isNotEmpty || employeeName.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      [
                        if (employeeName.isNotEmpty) 'Employee: $employeeName',
                        if (branchName.isNotEmpty) 'Branch: $branchName',
                      ].join(' · '),
                      style: GoogleFonts.inter(
                        fontSize: 10,
                        color: Colors.grey.shade500,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
