import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../services/supabase_service.dart';
import '../../theme/app_theme.dart';
import './activity_rules.dart';

// ─── Delegable menus definition ──────────────────────────────────────────────
// These are the menus that hussienh can safely delegate to branch employees.
// Administrator-only and manager-only menus are excluded.
const List<Map<String, String>> _kDelegableMenus = [
  {'key': 'plan', 'label': 'Plan'},
  {'key': 'plan_dashboard', 'label': 'Plan Dashboard'},
  {'key': 'branch_plan', 'label': 'Branch Plan'},
  {'key': 'individual_plan', 'label': 'Individual Plan'},
  {'key': 'review', 'label': 'Review'},
  {'key': 'upload', 'label': 'Upload'},
  {'key': 'scorecard', 'label': 'Score Card'},
  {'key': 'operational_activity', 'label': 'Operational / Activity'},
  {'key': 'daily_activity', 'label': 'Daily Activity'},
  {'key': 'ekub_collections', 'label': 'Ekub Collections'},
  {'key': 'submissions', 'label': 'Submissions'},
  {'key': 'performance_metrics', 'label': 'Performance Metrics'},
  {'key': 'system_settings', 'label': 'System Settings'},
  {'key': 'kpi_report', 'label': 'KPI Report'},
  {'key': 'team_report', 'label': 'Team Report'},
  {'key': 'emp_report', 'label': 'Employee Report'},
  {'key': 'rpt_details', 'label': 'Report Details'},
  {'key': 'tasks', 'label': 'Tasks'},
  {'key': 'mapping', 'label': 'Mapping'},
  {'key': 'my_request', 'label': 'My Request'},
  {'key': 'info', 'label': 'Info'},
  {'key': 'ekub', 'label': 'Ekub'},
  {'key': 'daily_notes', 'label': 'Daily Notes'},
];

/// Full Activity Management screen for hussienh.
/// Phase 1: Branch list → Phase 2: Activities for that branch (add/edit/delete/enable-disable).
/// Tab 1: Activity Types (definitions) — Tab 2: Submitted Activities (activity_logs).
/// Tab 3 (hussienh only): Employee Menu Access management.
/// Employees of the selected branch automatically see changes because they fetch
/// from the same `activity_types` table filtered by branch.
class ActivityManagementScreen extends StatefulWidget {
  const ActivityManagementScreen({super.key});

  @override
  State<ActivityManagementScreen> createState() =>
      _ActivityManagementScreenState();
}

class _ActivityManagementScreenState extends State<ActivityManagementScreen>
    with SingleTickerProviderStateMixin {
  // ── Phase state ──────────────────────────────────────────────────────────
  String? _selectedBranch; // null = branch list view

  // ── Data ─────────────────────────────────────────────────────────────────
  bool _isLoading = false;
  List<String> _branches = [];
  List<Map<String, dynamic>> _activities = [];
  List<Map<String, dynamic>> _submittedActivities = [];
  String? _error;

  // ── Tab controller (only active when branch is selected) ─────────────────
  late TabController _tabController;

  // ── Submitted activities filters ─────────────────────────────────────────
  String? _submittedDateFilter;
  String? _submittedEmployeeFilter;
  String? _submittedStatusFilter;

  // ── Employee Menu Access state ────────────────────────────────────────────
  List<Map<String, dynamic>> _branchEmployees = [];
  Map<String, dynamic>? _selectedMenuEmployee;
  List<Map<String, dynamic>> _employeeMenuPerms = [];
  bool _menuAccessLoading = false;

  bool get _isHussienh =>
      SupabaseService.instance.currentUser?.isSuperAdmin == true ||
      (SupabaseService.instance.currentUser?.username.toUpperCase() ==
          'HUSSIENH');

  bool get _isManager =>
      SupabaseService.instance.currentUser?.isManager == true;

  /// Any manager (hussienh or branch manager) can access Menu Access tab
  bool get _canManageMenuAccess => _isHussienh || _isManager;

  int get _tabCount => _canManageMenuAccess ? 3 : 2;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: _tabCount, vsync: this);
    _loadBranches();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  // ── Branch loading ────────────────────────────────────────────────────────

  Future<void> _loadBranches() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final branches = await SupabaseService.instance.getActiveBranchNames();
      if (mounted) {
        setState(() {
          _branches = branches;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = 'Failed to load branches';
          _isLoading = false;
        });
      }
    }
  }

  // ── Activity loading ──────────────────────────────────────────────────────

  Future<void> _loadActivitiesForBranch(String branch) async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        _isHussienh
            ? SupabaseService.instance.getAllActivitiesForBranch(branch)
            : SupabaseService.instance.getActivitiesForBranch(branch),
        SupabaseService.instance.getBranchSubmittedActivities(
          branch,
          dateFilter: _submittedDateFilter,
          employeeFilter: _submittedEmployeeFilter,
          statusFilter: _submittedStatusFilter,
        ),
      ]);
      if (mounted) {
        setState(() {
          _activities = results[0];
          _submittedActivities = results[1];
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = 'Failed to load activities';
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _loadSubmittedActivities() async {
    if (_selectedBranch == null) return;
    setState(() => _isLoading = true);
    try {
      final results = await SupabaseService.instance
          .getBranchSubmittedActivities(
            _selectedBranch!,
            dateFilter: _submittedDateFilter,
            employeeFilter: _submittedEmployeeFilter,
            statusFilter: _submittedStatusFilter,
          );
      if (mounted) {
        setState(() {
          _submittedActivities = results;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _selectBranch(String branch) {
    setState(() => _selectedBranch = branch);
    _loadActivitiesForBranch(branch);
    if (_canManageMenuAccess) {
      _loadBranchEmployeesForMenuAccess(branch);
    }
  }

  void _backToBranchList() {
    setState(() {
      _selectedBranch = null;
      _activities = [];
      _submittedActivities = [];
      _error = null;
      _submittedDateFilter = null;
      _submittedEmployeeFilter = null;
      _submittedStatusFilter = null;
      _branchEmployees = [];
      _selectedMenuEmployee = null;
      _employeeMenuPerms = [];
    });
  }

  // ── Employee Menu Access ──────────────────────────────────────────────────

  Future<void> _loadBranchEmployeesForMenuAccess(String branch) async {
    if (!_canManageMenuAccess) return;
    // Managers can only manage employees in their own branch
    final currentUser = SupabaseService.instance.currentUser;
    if (currentUser == null) return;
    // For non-hussienh managers, restrict to their own branch
    if (!_isHussienh) {
      final managerBranch = currentUser.branch.toLowerCase();
      if (!branch.toLowerCase().contains(managerBranch) &&
          !managerBranch.contains(branch.toLowerCase())) {
        // Branch doesn't match manager's branch — clear employees
        if (mounted) setState(() => _branchEmployees = []);
        return;
      }
    }
    try {
      final emps = await SupabaseService.instance
          .getEmployeesForBranchByName(branch)
          .timeout(const Duration(seconds: 12), onTimeout: () => []);
      if (mounted) {
        setState(() {
          // Exclude the current manager themselves, directors, super_admins, and area_managers
          _branchEmployees = emps.where((e) {
            final role = (e['role'] as String? ?? '').toLowerCase();
            final username = (e['username'] as String? ?? '').toUpperCase();
            // Exclude the current manager themselves
            if (username == currentUser.username.toUpperCase()) return false;
            // Exclude system-level roles
            if (role == 'director' ||
                role == 'super_admin' ||
                role == 'area_manager') {
              return false;
            }
            return true;
          }).toList();
        });
      }
    } catch (_) {}
  }

  Future<void> _loadEmployeeMenuPerms(String username) async {
    setState(() => _menuAccessLoading = true);
    try {
      final perms = await SupabaseService.instance
          .getEmployeeMenuPermissions(username)
          .timeout(const Duration(seconds: 10), onTimeout: () => []);
      if (mounted) {
        setState(() {
          _employeeMenuPerms = perms;
          _menuAccessLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _menuAccessLoading = false);
    }
  }

  bool _hasMenuPermission(String menuKey) {
    return _employeeMenuPerms.any(
      (p) => p['menu_key'] == menuKey && p['is_active'] == true,
    );
  }

  Future<void> _toggleMenuPermission(
    Map<String, dynamic> emp,
    Map<String, String> menu,
    bool currentlyGranted,
  ) async {
    final username = emp['username'] as String? ?? '';
    final branch = emp['branch'] as String? ?? 'Arsi Negele Branch';
    final menuKey = menu['key']!;
    final menuLabel = menu['label']!;

    if (currentlyGranted) {
      // Revoke
      final err = await SupabaseService.instance.revokeEmployeeMenuPermission(
        employeeUsername: username,
        menuKey: menuKey,
      );
      if (mounted) {
        if (err == null) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                '"$menuLabel" access revoked from ${emp['full_name'] ?? username}',
              ),
              backgroundColor: Colors.orange,
            ),
          );
          _loadEmployeeMenuPerms(username);
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Error: $err'), backgroundColor: Colors.red),
          );
        }
      }
    } else {
      // Grant
      final err = await SupabaseService.instance.grantEmployeeMenuPermission(
        employeeUsername: username,
        employeeBranch: branch,
        menuKey: menuKey,
        menuLabel: menuLabel,
      );
      if (mounted) {
        if (err == null) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                '"$menuLabel" access granted to ${emp['full_name'] ?? username}',
              ),
              backgroundColor: AppTheme.success,
            ),
          );
          _loadEmployeeMenuPerms(username);
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Error: $err'), backgroundColor: Colors.red),
          );
        }
      }
    }
  }

  // ── Add / Edit dialog ─────────────────────────────────────────────────────

  Future<void> _showAddEditDialog({Map<String, dynamic>? existing}) async {
    if (!_isHussienh) return;

    final nameCtrl = TextEditingController(
      text: existing?['name']?.toString() ?? '',
    );
    final descCtrl = TextEditingController(
      text: existing?['description']?.toString() ?? '',
    );
    final allBranches = _branches;

    // Pre-select current branch + any existing branches
    final selectedBranches = List<String>.from(
      (existing?['branches'] as List?)?.map((e) => e.toString()).toList() ??
          (_selectedBranch != null ? [_selectedBranch!] : []),
    );
    String reportType = existing?['report_type']?.toString() ?? 'neither';

    // Validation rules + placements (saved in the existing activity_types row)
    final initRules = ActivityRules.fromJson(existing?['validation_rules']);
    final placements = ActivityPlacements.parse(existing?['placements']);
    bool ruleRequired = initRules.required;
    String ruleType = initRules.inputType;
    bool ruleAllowZero = initRules.allowZero;
    bool ruleNoDuplicates = initRules.duplicatePolicy == 'prevent';
    bool ruleRemarks = initRules.remarksRequired;
    String fmtNum(double? v) => v == null
        ? ''
        : (v.truncateToDouble() == v ? v.toInt().toString() : v.toString());
    final minCtrl = TextEditingController(text: fmtNum(initRules.minValue));
    final maxCtrl = TextEditingController(text: fmtNum(initRules.maxValue));
    final allowedCtrl = TextEditingController(
      text: initRules.allowedValues.join(', '),
    );
    final remarksThresholdCtrl = TextEditingController(
      text: fmtNum(initRules.remarksThreshold),
    );
    final remarksMsgCtrl = TextEditingController(
      text: initRules.remarksMessage,
    );
    final errMsgCtrl = TextEditingController(text: initRules.errorMessage);

    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: Row(
            children: [
              Icon(
                existing == null
                    ? Icons.add_circle_rounded
                    : Icons.edit_rounded,
                color: AppTheme.primary,
                size: 22,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  existing == null ? 'Add Activity' : 'Edit Activity',
                  style: GoogleFonts.inter(
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                  ),
                ),
              ),
            ],
          ),
          content: SizedBox(
            width: double.maxFinite,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _dlgLabel('Activity Name *'),
                  const SizedBox(height: 6),
                  TextField(
                    controller: nameCtrl,
                    readOnly: existing?['is_builtin'] == true,
                    decoration: _inputDeco('e.g. Mobile Banking Activation'),
                    style: GoogleFonts.inter(fontSize: 14),
                  ),
                  const SizedBox(height: 14),
                  _dlgLabel('Description (optional)'),
                  const SizedBox(height: 6),
                  TextField(
                    controller: descCtrl,
                    maxLines: 2,
                    decoration: _inputDeco('Short description…'),
                    style: GoogleFonts.inter(fontSize: 13),
                  ),
                  const SizedBox(height: 14),
                  _dlgLabel('Assign to Branches *'),
                  const SizedBox(height: 4),
                  ...allBranches.map((branch) {
                    final isSelected = selectedBranches.contains(branch);
                    return CheckboxListTile(
                      dense: true,
                      value: isSelected,
                      title: Text(
                        branch.replaceAll(' Branch', ''),
                        style: GoogleFonts.inter(fontSize: 13),
                      ),
                      activeColor: AppTheme.primary,
                      controlAffinity: ListTileControlAffinity.leading,
                      contentPadding: EdgeInsets.zero,
                      onChanged: (val) {
                        setDlgState(() {
                          if (val == true) {
                            selectedBranches.add(branch);
                          } else {
                            selectedBranches.remove(branch);
                          }
                        });
                      },
                    );
                  }),
                  const SizedBox(height: 14),
                  _dlgLabel('Show In'),
                  ...ActivityPlacements.options.map(
                    (o) => CheckboxListTile(
                      dense: true,
                      value: placements[o[0]] ?? true,
                      title: Text(o[1], style: GoogleFonts.inter(fontSize: 13)),
                      activeColor: AppTheme.primary,
                      controlAffinity: ListTileControlAffinity.leading,
                      contentPadding: EdgeInsets.zero,
                      onChanged: (val) =>
                          setDlgState(() => placements[o[0]] = val == true),
                    ),
                  ),
                  const SizedBox(height: 14),
                  _dlgLabel('Validation Rules'),
                  SwitchListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      'Input required',
                      style: GoogleFonts.inter(fontSize: 13),
                    ),
                    value: ruleRequired,
                    activeThumbColor: AppTheme.primary,
                    onChanged: (v) => setDlgState(() => ruleRequired = v),
                  ),
                  DropdownButtonFormField<String>(
                    initialValue: ruleType,
                    decoration: _inputDeco(null),
                    items: const [
                      DropdownMenuItem(
                        value: 'whole_number',
                        child: Text('Whole number'),
                      ),
                      DropdownMenuItem(
                        value: 'decimal',
                        child: Text('Decimal / amount'),
                      ),
                      DropdownMenuItem(value: 'text', child: Text('Text')),
                      DropdownMenuItem(value: 'date', child: Text('Date')),
                    ],
                    onChanged: (v) {
                      if (v != null) setDlgState(() => ruleType = v);
                    },
                    style: GoogleFonts.inter(
                      fontSize: 13,
                      color: Colors.black87,
                    ),
                  ),
                  if (ruleType == 'whole_number' || ruleType == 'decimal') ...[
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: minCtrl,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                              signed: true,
                            ),
                            decoration: _inputDeco('Min value'),
                            style: GoogleFonts.inter(fontSize: 13),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: maxCtrl,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                              signed: true,
                            ),
                            decoration: _inputDeco('Max value'),
                            style: GoogleFonts.inter(fontSize: 13),
                          ),
                        ),
                      ],
                    ),
                    SwitchListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        'Allow zero',
                        style: GoogleFonts.inter(fontSize: 13),
                      ),
                      value: ruleAllowZero,
                      activeThumbColor: AppTheme.primary,
                      onChanged: (v) => setDlgState(() => ruleAllowZero = v),
                    ),
                  ],
                  const SizedBox(height: 6),
                  TextField(
                    controller: allowedCtrl,
                    decoration: _inputDeco(
                      'Allowed values (comma separated, optional)',
                    ),
                    style: GoogleFonts.inter(fontSize: 13),
                  ),
                  SwitchListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      'Prevent duplicate submissions (same employee, same day)',
                      style: GoogleFonts.inter(fontSize: 13),
                    ),
                    value: ruleNoDuplicates,
                    activeThumbColor: AppTheme.primary,
                    onChanged: (v) => setDlgState(() => ruleNoDuplicates = v),
                  ),
                  SwitchListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      'Remarks mandatory',
                      style: GoogleFonts.inter(fontSize: 13),
                    ),
                    value: ruleRemarks,
                    activeThumbColor: AppTheme.primary,
                    onChanged: (v) => setDlgState(() => ruleRemarks = v),
                  ),
                  if (ruleRemarks) ...[
                    if (ruleType == 'whole_number' || ruleType == 'decimal')
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: TextField(
                          controller: remarksThresholdCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: _inputDeco(
                            'Only when value ≥ (blank = always)',
                          ),
                          style: GoogleFonts.inter(fontSize: 13),
                        ),
                      ),
                    TextField(
                      controller: remarksMsgCtrl,
                      decoration: _inputDeco(
                        'Remarks error message (optional)',
                      ),
                      style: GoogleFonts.inter(fontSize: 13),
                    ),
                    const SizedBox(height: 8),
                  ],
                  TextField(
                    controller: errMsgCtrl,
                    decoration: _inputDeco('Custom validation error message'),
                    style: GoogleFonts.inter(fontSize: 13),
                  ),
                  if (existing != null) ...[
                    const SizedBox(height: 12),
                    _syncNotice(),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(
                'Cancel',
                style: GoogleFonts.inter(color: AppTheme.textSecondary),
              ),
            ),
            FilledButton(
              onPressed: () {
                final name = nameCtrl.text.trim();
                if (name.isEmpty) {
                  ScaffoldMessenger.of(ctx).showSnackBar(
                    const SnackBar(
                      content: Text('Activity name is required'),
                      backgroundColor: Colors.red,
                    ),
                  );
                  return;
                }
                if (selectedBranches.isEmpty) {
                  ScaffoldMessenger.of(ctx).showSnackBar(
                    const SnackBar(
                      content: Text('Select at least one branch'),
                      backgroundColor: Colors.red,
                    ),
                  );
                  return;
                }
                final minV = double.tryParse(minCtrl.text.trim());
                final maxV = double.tryParse(maxCtrl.text.trim());
                if (minV != null && maxV != null && minV > maxV) {
                  ScaffoldMessenger.of(ctx).showSnackBar(
                    const SnackBar(
                      content: Text('Min value cannot exceed max value'),
                      backgroundColor: Colors.red,
                    ),
                  );
                  return;
                }
                Navigator.pop(ctx, true);
              },
              style: FilledButton.styleFrom(
                backgroundColor: AppTheme.primary,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              child: Text(
                existing == null ? 'Add' : 'Save & Sync',
                style: GoogleFonts.inter(fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      ),
    );

    if (result != true) return;

    final name = nameCtrl.text.trim();
    final description = descCtrl.text.trim();
    final user = SupabaseService.instance.currentUser;
    final numericType = ruleType == 'whole_number' || ruleType == 'decimal';
    final rulesJson = ActivityRules(
      required: ruleRequired,
      inputType: ruleType,
      minValue: numericType ? double.tryParse(minCtrl.text.trim()) : null,
      maxValue: numericType ? double.tryParse(maxCtrl.text.trim()) : null,
      allowedValues: allowedCtrl.text
          .split(',')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList(),
      allowZero: numericType ? ruleAllowZero : true,
      duplicatePolicy: ruleNoDuplicates ? 'prevent' : 'allow',
      remarksRequired: ruleRemarks,
      remarksThreshold: (ruleRemarks && numericType)
          ? double.tryParse(remarksThresholdCtrl.text.trim())
          : null,
      errorMessage: errMsgCtrl.text.trim(),
      remarksMessage: remarksMsgCtrl.text.trim(),
    ).toJson();

    try {
      if (existing == null) {
        await SupabaseService.instance.addActivityType(
          name: name,
          branches: selectedBranches,
          reportType: reportType,
          createdBy: user?.username ?? 'hussienh',
          validationRules: rulesJson,
          placements: placements,
        );
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Activity "$name" added to ${selectedBranches.length} branch(es)',
              ),
              backgroundColor: AppTheme.success,
            ),
          );
        }
      } else {
        final oldName = existing['name']?.toString() ?? '';
        final syncedRows = await SupabaseService.instance
            .updateActivityTypeWithSync(
              id: existing['id'].toString(),
              oldName: oldName,
              newName: name,
              branches: selectedBranches,
              reportType: reportType,
              amendedBy: user?.username ?? 'hussienh',
              validationRules: rulesJson,
              placements: placements,
            );
        // Also update description if changed
        if (description != (existing['description']?.toString() ?? '')) {
          try {
            await SupabaseService.instance.client
                .from('activity_types')
                .update({
                  'description': description.isEmpty ? null : description,
                })
                .eq('id', existing['id'].toString());
          } catch (_) {}
        }
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                syncedRows > 0
                    ? 'Activity updated & synced to $syncedRows record${syncedRows != 1 ? 's' : ''}'
                    : 'Activity updated successfully',
              ),
              backgroundColor: AppTheme.success,
            ),
          );
        }
      }
      if (mounted && _selectedBranch != null) {
        _loadActivitiesForBranch(_selectedBranch!);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error: ${e.toString()}'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  // ── Toggle enable/disable ─────────────────────────────────────────────────

  Future<void> _toggleActivity(Map<String, dynamic> activity) async {
    if (!_isHussienh) return;
    final isActive = activity['is_active'] == true;
    final name = activity['name']?.toString() ?? '';
    final newState = !isActive;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Icon(
              newState ? Icons.toggle_on_rounded : Icons.toggle_off_rounded,
              color: newState ? AppTheme.success : Colors.orange,
              size: 22,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                newState ? 'Enable Activity' : 'Disable Activity',
                style: GoogleFonts.inter(
                  fontWeight: FontWeight.w700,
                  fontSize: 16,
                ),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '"$name"',
              style: GoogleFonts.inter(
                fontWeight: FontWeight.w600,
                fontSize: 14,
              ),
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: newState ? Colors.green.shade50 : Colors.orange.shade50,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: newState
                      ? Colors.green.shade200
                      : Colors.orange.shade200,
                ),
              ),
              child: Text(
                newState
                    ? 'Employees of the assigned branches will immediately see this activity in their report form.'
                    : 'This activity will be hidden from employee report forms. Historical submissions are preserved.',
                style: GoogleFonts.inter(
                  fontSize: 12,
                  color: newState
                      ? Colors.green.shade800
                      : Colors.orange.shade800,
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(
              'Cancel',
              style: GoogleFonts.inter(color: AppTheme.textSecondary),
            ),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(
              backgroundColor: newState ? AppTheme.success : Colors.orange,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: Text(
              newState ? 'Enable' : 'Disable',
              style: GoogleFonts.inter(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    try {
      await SupabaseService.instance.toggleActivityEnabled(
        id: activity['id'].toString(),
        enabled: newState,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              newState
                  ? '"$name" enabled — employees can now see it'
                  : '"$name" disabled — hidden from employee forms',
            ),
            backgroundColor: newState ? AppTheme.success : Colors.orange,
          ),
        );
        _loadActivitiesForBranch(_selectedBranch!);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error: ${e.toString()}'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  // ── Delete activity type ──────────────────────────────────────────────────

  Future<void> _deleteActivity(Map<String, dynamic> activity) async {
    if (!_isHussienh) return;
    final name = activity['name']?.toString() ?? '';

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            const Icon(
              Icons.warning_amber_rounded,
              color: Colors.red,
              size: 22,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Delete Activity',
                style: GoogleFonts.inter(
                  fontWeight: FontWeight.w700,
                  fontSize: 16,
                ),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Delete "$name"?',
              style: GoogleFonts.inter(
                fontWeight: FontWeight.w600,
                fontSize: 14,
              ),
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.amber.shade50,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.amber.shade300),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.info_outline_rounded,
                    color: Colors.amber.shade700,
                    size: 16,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Historical employee submissions using this activity are preserved. The activity will be removed from all branch employee forms.',
                      style: GoogleFonts.inter(
                        fontSize: 12,
                        color: Colors.amber.shade800,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(
              'Cancel',
              style: GoogleFonts.inter(color: AppTheme.textSecondary),
            ),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(
              backgroundColor: Colors.red,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: Text(
              'Delete',
              style: GoogleFonts.inter(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    try {
      await SupabaseService.instance.deleteActivityType(
        id: activity['id'].toString(),
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('"$name" deleted — removed from all branch forms'),
            backgroundColor: AppTheme.success,
          ),
        );
        _loadActivitiesForBranch(_selectedBranch!);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error: ${e.toString()}'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  // ── Delete submitted activity log ─────────────────────────────────────────

  Future<void> _deleteSubmittedActivity(Map<String, dynamic> log) async {
    final employeeName =
        log['employee_name']?.toString() ?? log['username']?.toString() ?? '';
    final date = log['date']?.toString() ?? '';

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: Colors.red, size: 22),
            SizedBox(width: 8),
            Text(
              'Delete Submission?',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
            ),
          ],
        ),
        content: Text(
          'Delete activity submission by $employeeName on $date?\n\nThis will also remove the associated approval record.',
          style: GoogleFonts.inter(fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(
              'Cancel',
              style: GoogleFonts.inter(color: AppTheme.textSecondary),
            ),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(
              backgroundColor: Colors.red,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: Text(
              'Delete',
              style: GoogleFonts.inter(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    try {
      final err = await SupabaseService.instance.deleteActivityLog(
        log['id']?.toString() ?? '',
      );
      if (mounted) {
        if (err == null) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Submission deleted successfully'),
              backgroundColor: AppTheme.success,
            ),
          );
          _loadSubmittedActivities();
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(err), backgroundColor: Colors.red),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error: ${e.toString()}'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  // ── Edit submitted activity notes ─────────────────────────────────────────

  Future<void> _editSubmittedActivity(Map<String, dynamic> log) async {
    final notesCtrl = TextEditingController(
      text: log['notes']?.toString() ?? '',
    );

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            const Icon(Icons.edit_rounded, color: AppTheme.primary, size: 22),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Edit Notes',
                style: GoogleFonts.inter(
                  fontWeight: FontWeight.w700,
                  fontSize: 16,
                ),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Employee: ${log['employee_name']?.toString() ?? log['username']?.toString() ?? ''}',
              style: GoogleFonts.inter(fontSize: 12, color: Colors.grey),
            ),
            Text(
              'Date: ${log['date']?.toString() ?? ''}',
              style: GoogleFonts.inter(fontSize: 12, color: Colors.grey),
            ),
            const SizedBox(height: 12),
            _dlgLabel('Notes / Comments'),
            const SizedBox(height: 6),
            TextField(
              controller: notesCtrl,
              maxLines: 3,
              decoration: _inputDeco('Add notes or comments…'),
              style: GoogleFonts.inter(fontSize: 13),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(
              'Cancel',
              style: GoogleFonts.inter(color: AppTheme.textSecondary),
            ),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(
              backgroundColor: AppTheme.primary,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: Text(
              'Save',
              style: GoogleFonts.inter(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    try {
      final err = await SupabaseService.instance.updateActivityLogNotes(
        logId: log['id']?.toString() ?? '',
        notes: notesCtrl.text.trim(),
      );
      if (mounted) {
        if (err == null) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Notes updated successfully'),
              backgroundColor: AppTheme.success,
            ),
          );
          _loadSubmittedActivities();
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(err), backgroundColor: Colors.red),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error: ${e.toString()}'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  // ── Helpers ───────────────────────────────────────────────────────────────

  Widget _dlgLabel(String text) => Text(
    text,
    style: GoogleFonts.inter(
      fontWeight: FontWeight.w600,
      fontSize: 13,
      color: AppTheme.textPrimary,
    ),
  );

  InputDecoration _inputDeco(String? hint) => InputDecoration(
    hintText: hint,
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
  );

  Widget _syncNotice() => Container(
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(
      color: Colors.blue.shade50,
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: Colors.blue.shade200),
    ),
    child: Row(
      children: [
        Icon(Icons.sync_rounded, color: Colors.blue.shade700, size: 16),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            'Changes sync automatically to all related employee submissions and reports.',
            style: GoogleFonts.inter(fontSize: 11, color: Colors.blue.shade800),
          ),
        ),
      ],
    ),
  );

  String _reportTypeLabel(String? type) {
    switch (type) {
      case 'kpi_report':
        return 'KPI';
      case 'team_report':
        return 'Team';
      case 'both':
        return 'Both';
      default:
        return 'None';
    }
  }

  Color _reportTypeColor(String? type) {
    switch (type) {
      case 'kpi_report':
        return Colors.blue;
      case 'team_report':
        return Colors.green;
      case 'both':
        return Colors.purple;
      default:
        return Colors.grey;
    }
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return WillPopScope(
      onWillPop: () async {
        if (_selectedBranch != null) {
          _backToBranchList();
          return false;
        }
        return true;
      },
      child: Scaffold(
        backgroundColor: AppTheme.backgroundLight,
        appBar: _buildAppBar(),
        floatingActionButton:
            _selectedBranch != null && _isHussienh && _tabController.index == 0
            ? FloatingActionButton.extended(
                onPressed: () => _showAddEditDialog(),
                backgroundColor: AppTheme.primary,
                foregroundColor: Colors.white,
                icon: const Icon(Icons.add_rounded),
                label: Text(
                  'Add Activity',
                  style: GoogleFonts.inter(fontWeight: FontWeight.w600),
                ),
              )
            : null,
        body: _isLoading
            ? const Center(
                child: CircularProgressIndicator(color: AppTheme.primary),
              )
            : _error != null
            ? _buildError()
            : _selectedBranch == null
            ? _buildBranchList()
            : _buildBranchTabs(),
      ),
    );
  }

  AppBar _buildAppBar() {
    return AppBar(
      backgroundColor: AppTheme.primary,
      elevation: 0,
      iconTheme: const IconThemeData(color: Colors.white),
      leading: _selectedBranch != null
          ? IconButton(
              onPressed: _backToBranchList,
              icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
            )
          : null,
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _selectedBranch != null
                ? _selectedBranch!.replaceAll(' Branch', '')
                : 'Activity Management',
            style: GoogleFonts.inter(
              fontWeight: FontWeight.w700,
              color: Colors.white,
              fontSize: 17,
            ),
          ),
          Text(
            _selectedBranch != null
                ? _canManageMenuAccess
                      ? 'Manage Activities, Submissions & Menu Access'
                      : 'Activities for this branch'
                : _canManageMenuAccess
                ? 'Select a branch to manage activities'
                : 'Branch activity configuration',
            style: GoogleFonts.inter(fontSize: 11, color: Colors.white70),
          ),
        ],
      ),
      actions: [
        if (_selectedBranch != null)
          IconButton(
            onPressed: () => _loadActivitiesForBranch(_selectedBranch!),
            icon: const Icon(Icons.refresh_rounded, color: Colors.white),
            tooltip: 'Refresh',
          )
        else
          IconButton(
            onPressed: _loadBranches,
            icon: const Icon(Icons.refresh_rounded, color: Colors.white),
            tooltip: 'Refresh',
          ),
      ],
      bottom: _selectedBranch != null
          ? TabBar(
              controller: _tabController,
              indicatorColor: Colors.white,
              labelColor: Colors.white,
              unselectedLabelColor: Colors.white70,
              isScrollable: true,
              labelStyle: GoogleFonts.inter(
                fontWeight: FontWeight.w700,
                fontSize: 13,
              ),
              onTap: (_) => setState(() {}),
              tabs: [
                Tab(text: 'Activity Types (${_activities.length})'),
                Tab(text: 'Submitted (${_submittedActivities.length})'),
                if (_canManageMenuAccess)
                  const Tab(text: 'Employee Menu Access'),
              ],
            )
          : null,
    );
  }

  Widget _buildError() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.error_outline_rounded, color: AppTheme.error, size: 48),
          const SizedBox(height: 12),
          Text(
            _error!,
            style: GoogleFonts.inter(color: AppTheme.textSecondary),
          ),
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: _selectedBranch != null
                ? () => _loadActivitiesForBranch(_selectedBranch!)
                : _loadBranches,
            child: const Text('Retry'),
          ),
        ],
      ),
    );
  }

  // ── Branch list view ──────────────────────────────────────────────────────

  Widget _buildBranchList() {
    if (_branches.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.account_tree_outlined,
              size: 64,
              color: Colors.grey.shade400,
            ),
            const SizedBox(height: 16),
            Text(
              'No branches found',
              style: GoogleFonts.inter(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: AppTheme.textSecondary,
              ),
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Header banner
        Container(
          margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [AppTheme.primary, AppTheme.primary.withAlpha(200)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.white.withAlpha(40),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.account_tree_rounded,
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
                      'Select a Branch',
                      style: GoogleFonts.inter(
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                        fontSize: 15,
                      ),
                    ),
                    Text(
                      _isHussienh
                          ? 'Tap a branch to view and manage its activities'
                          : 'Tap a branch to view its activities',
                      style: GoogleFonts.inter(
                        fontSize: 12,
                        color: Colors.white70,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
            itemCount: _branches.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (_, i) {
              final branch = _branches[i];
              return _BranchCard(
                branch: branch,
                onTap: () => _selectBranch(branch),
              );
            },
          ),
        ),
      ],
    );
  }

  // ── Branch tabs (Activity Types + Submitted + Menu Access) ───────────────

  Widget _buildBranchTabs() {
    return TabBarView(
      controller: _tabController,
      children: [
        _buildActivityList(),
        _buildSubmittedActivitiesList(),
        if (_canManageMenuAccess) _buildEmployeeMenuAccess(),
      ],
    );
  }

  // ── Employee Menu Access tab ──────────────────────────────────────────────

  Widget _buildEmployeeMenuAccess() {
    final branch = _selectedBranch ?? '';
    final currentUser = SupabaseService.instance.currentUser;

    // For non-hussienh managers, only allow managing their own branch
    if (!_isHussienh && currentUser != null) {
      final managerBranch = currentUser.branch.toLowerCase();
      final selectedBranchLower = branch.toLowerCase();
      final branchMatches =
          selectedBranchLower.contains(managerBranch) ||
          managerBranch.contains(selectedBranchLower);
      if (!branchMatches) {
        return Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.lock_outline_rounded,
                  size: 48,
                  color: Colors.grey.shade400,
                ),
                const SizedBox(height: 12),
                Text(
                  'You can only manage menu access for employees in your own branch (${currentUser.branch}).',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.inter(
                    fontSize: 14,
                    color: AppTheme.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        );
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Header info
        Container(
          margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                const Color(0xFF1B365D),
                const Color(0xFF1B365D).withAlpha(200),
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.white.withAlpha(30),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Icons.manage_accounts_rounded,
                  color: Colors.white,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Employee Menu Access',
                      style: GoogleFonts.inter(
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                        fontSize: 15,
                      ),
                    ),
                    Text(
                      'Grant or revoke menu access for Arsi Negele Branch employees. Permissions are saved persistently.',
                      style: GoogleFonts.inter(
                        fontSize: 11,
                        color: Colors.white70,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Employee selector
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: _branchEmployees.isEmpty
              ? Container(
                  padding: const EdgeInsets.all(12),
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
                          'No eligible employees found for this branch.',
                          style: GoogleFonts.inter(
                            fontSize: 12,
                            color: Colors.orange.shade800,
                          ),
                        ),
                      ),
                    ],
                  ),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Select Employee',
                      style: GoogleFonts.inter(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    DropdownButtonFormField<String>(
                      initialValue:
                          _selectedMenuEmployee?['username'] as String?,
                      decoration: InputDecoration(
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        hintText: 'Choose an employee...',
                        hintStyle: GoogleFonts.inter(fontSize: 13),
                      ),
                      items: _branchEmployees.map((emp) {
                        final name =
                            emp['full_name'] as String? ??
                            emp['username'] as String? ??
                            '';
                        final username = emp['username'] as String? ?? '';
                        final position = emp['position'] as String? ?? '';
                        return DropdownMenuItem<String>(
                          value: username,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                name,
                                style: GoogleFonts.inter(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                              Text(
                                '$username${position.isNotEmpty ? ' · $position' : ''}',
                                style: GoogleFonts.inter(
                                  fontSize: 11,
                                  color: Colors.grey,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        );
                      }).toList(),
                      onChanged: (val) {
                        if (val == null) return;
                        final emp = _branchEmployees.firstWhere(
                          (e) => e['username'] == val,
                          orElse: () => {},
                        );
                        setState(() {
                          _selectedMenuEmployee = emp;
                          _employeeMenuPerms = [];
                        });
                        _loadEmployeeMenuPerms(val);
                      },
                      style: GoogleFonts.inter(
                        fontSize: 13,
                        color: Colors.black87,
                      ),
                    ),
                  ],
                ),
        ),

        const SizedBox(height: 16),

        // Menu permissions list
        if (_selectedMenuEmployee != null) ...[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Menu Access for ${_selectedMenuEmployee!['full_name'] ?? _selectedMenuEmployee!['username']}',
                    style: GoogleFonts.inter(
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                ),
                if (_menuAccessLoading)
                  const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: _menuAccessLoading
                ? const Center(
                    child: CircularProgressIndicator(color: AppTheme.primary),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
                    itemCount: _kDelegableMenus.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 6),
                    itemBuilder: (_, i) {
                      final menu = _kDelegableMenus[i];
                      final menuKey = menu['key']!;
                      final menuLabel = menu['label']!;
                      final isGranted = _hasMenuPermission(menuKey);

                      return Container(
                        decoration: BoxDecoration(
                          color: isGranted
                              ? Colors.green.shade50
                              : Colors.white,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: isGranted
                                ? Colors.green.shade300
                                : Colors.grey.shade200,
                            width: isGranted ? 1.5 : 1,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withAlpha(8),
                              blurRadius: 4,
                              offset: const Offset(0, 1),
                            ),
                          ],
                        ),
                        child: ListTile(
                          dense: true,
                          leading: Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: isGranted
                                  ? Colors.green.shade100
                                  : Colors.grey.shade100,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Icon(
                              _menuIcon(menuKey),
                              size: 18,
                              color: isGranted
                                  ? Colors.green.shade700
                                  : Colors.grey.shade600,
                            ),
                          ),
                          title: Text(
                            menuLabel,
                            style: GoogleFonts.inter(
                              fontWeight: FontWeight.w600,
                              fontSize: 13,
                              color: isGranted
                                  ? Colors.green.shade800
                                  : AppTheme.textPrimary,
                            ),
                          ),
                          subtitle: Text(
                            isGranted ? 'Access granted' : 'No access',
                            style: GoogleFonts.inter(
                              fontSize: 11,
                              color: isGranted
                                  ? Colors.green.shade600
                                  : Colors.grey.shade500,
                            ),
                          ),
                          trailing: Switch(
                            value: isGranted,
                            activeThumbColor: Colors.green,
                            onChanged: (val) => _toggleMenuPermission(
                              _selectedMenuEmployee!,
                              menu,
                              isGranted,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ] else
          Expanded(
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.person_search_rounded,
                    size: 48,
                    color: Colors.grey.shade300,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Select an employee above to manage their menu access',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.inter(
                      fontSize: 13,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  IconData _menuIcon(String menuKey) {
    switch (menuKey) {
      case 'plan':
        return Icons.assignment_turned_in_rounded;
      case 'scorecard':
        return Icons.leaderboard_rounded;
      case 'kpi_report':
        return Icons.bar_chart_rounded;
      case 'team_report':
        return Icons.groups_rounded;
      case 'emp_report':
        return Icons.person_search_rounded;
      case 'rpt_details':
        return Icons.list_alt_rounded;
      case 'tasks':
        return Icons.assignment_rounded;
      case 'mapping':
        return Icons.map_rounded;
      case 'my_request':
        return Icons.inbox_rounded;
      case 'info':
        return Icons.folder_special_rounded;
      case 'ekub':
        return Icons.savings_rounded;
      case 'daily_notes':
        return Icons.note_rounded;
      default:
        return Icons.apps_rounded;
    }
  }

  // ── Activity types list view ──────────────────────────────────────────────

  Widget _buildActivityList() {
    final activeCount = _activities.where((a) => a['is_active'] == true).length;
    final inactiveCount = _activities.length - activeCount;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Branch summary bar
        Container(
          margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: AppTheme.primary.withAlpha(15),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppTheme.primary.withAlpha(40)),
          ),
          child: Row(
            children: [
              Icon(
                Icons.location_city_rounded,
                color: AppTheme.primary,
                size: 18,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _selectedBranch ?? '',
                  style: GoogleFonts.inter(
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                    color: AppTheme.primary,
                  ),
                ),
              ),
              _statChip('Active', activeCount, Colors.green),
              const SizedBox(width: 6),
              _statChip('Inactive', inactiveCount, Colors.orange),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Expanded(
          child: _activities.isEmpty
              ? _buildEmptyActivities()
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 100),
                  itemCount: _activities.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (_, i) {
                    final activity = _activities[i];
                    return _ActivityCard(
                      activity: activity,
                      canEdit: _isHussienh,
                      onEdit: () => _showAddEditDialog(existing: activity),
                      onToggle: () => _toggleActivity(activity),
                      onDelete: () => _deleteActivity(activity),
                      reportTypeLabel: _reportTypeLabel(
                        activity['report_type']?.toString(),
                      ),
                      reportTypeColor: _reportTypeColor(
                        activity['report_type']?.toString(),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _statChip(String label, int count, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withAlpha(30),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withAlpha(100)),
      ),
      child: Text(
        '$label: $count',
        style: GoogleFonts.inter(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }

  Widget _buildEmptyActivities() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.category_outlined, size: 64, color: Colors.grey.shade300),
          const SizedBox(height: 16),
          Text(
            'No activities configured',
            style: GoogleFonts.inter(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: AppTheme.textSecondary,
            ),
          ),
          if (_isHussienh) ...[
            const SizedBox(height: 8),
            Text(
              'Tap "Add Activity" to create the first activity for this branch',
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(
                fontSize: 13,
                color: AppTheme.textSecondary,
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ── Submitted activities list ─────────────────────────────────────────────

  Widget _buildSubmittedActivitiesList() {
    return Column(
      children: [
        // Filter bar
        Container(
          margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.grey.shade200),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withAlpha(8),
                blurRadius: 4,
                offset: const Offset(0, 1),
              ),
            ],
          ),
          child: Row(
            children: [
              Icon(
                Icons.filter_list_rounded,
                color: AppTheme.primary,
                size: 18,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Submitted Activities (${_submittedActivities.length})',
                  style: GoogleFonts.inter(
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                    color: AppTheme.textPrimary,
                  ),
                ),
              ),
              IconButton(
                onPressed: _loadSubmittedActivities,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                color: AppTheme.primary,
                tooltip: 'Refresh',
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: _submittedActivities.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.inbox_outlined,
                        size: 64,
                        color: Colors.grey.shade300,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'No submitted activities',
                        style: GoogleFonts.inter(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                    ],
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                  itemCount: _submittedActivities.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (_, i) {
                    final log = _submittedActivities[i];
                    return _SubmittedActivityCard(
                      log: log,
                      canEdit: _isHussienh,
                      onEdit: () => _editSubmittedActivity(log),
                      onDelete: () => _deleteSubmittedActivity(log),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

// ── Branch card ───────────────────────────────────────────────────────────────

class _BranchCard extends StatelessWidget {
  final String branch;
  final VoidCallback onTap;

  const _BranchCard({required this.branch, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withAlpha(13),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: AppTheme.primary.withAlpha(20),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                Icons.account_balance_rounded,
                color: AppTheme.primary,
                size: 22,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    branch,
                    style: GoogleFonts.inter(
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  Text(
                    'Tap to manage activities',
                    style: GoogleFonts.inter(
                      fontSize: 12,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.chevron_right_rounded,
              color: AppTheme.textSecondary,
            ),
          ],
        ),
      ),
    );
  }
}

// ── Activity card ─────────────────────────────────────────────────────────────

class _ActivityCard extends StatelessWidget {
  final Map<String, dynamic> activity;
  final bool canEdit;
  final VoidCallback onEdit;
  final VoidCallback onToggle;
  final VoidCallback onDelete;
  final String reportTypeLabel;
  final Color reportTypeColor;

  const _ActivityCard({
    required this.activity,
    required this.canEdit,
    required this.onEdit,
    required this.onToggle,
    required this.onDelete,
    required this.reportTypeLabel,
    required this.reportTypeColor,
  });

  @override
  Widget build(BuildContext context) {
    final name = activity['name']?.toString() ?? '';
    final description = activity['description']?.toString() ?? '';
    final isActive = activity['is_active'] == true;
    final branches =
        (activity['branches'] as List?)
            ?.map((e) => e.toString().replaceAll(' Branch', ''))
            .join(', ') ??
        '';

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isActive
              ? AppTheme.primary.withAlpha(60)
              : Colors.grey.shade200,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(10),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: isActive
                        ? AppTheme.primary.withAlpha(20)
                        : Colors.grey.shade100,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    Icons.category_rounded,
                    color: isActive ? AppTheme.primary : Colors.grey,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        style: GoogleFonts.inter(
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                          color: isActive
                              ? AppTheme.textPrimary
                              : AppTheme.textSecondary,
                        ),
                      ),
                      if (description.isNotEmpty)
                        Text(
                          description,
                          style: GoogleFonts.inter(
                            fontSize: 11,
                            color: AppTheme.textSecondary,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      if (activity['is_builtin'] == true)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            'Standard activity',
                            style: GoogleFonts.inter(
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.primary,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: isActive
                        ? Colors.green.withAlpha(30)
                        : Colors.grey.withAlpha(30),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    isActive ? 'Active' : 'Inactive',
                    style: GoogleFonts.inter(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: isActive ? Colors.green.shade700 : Colors.grey,
                    ),
                  ),
                ),
                if (canEdit) ...[
                  const SizedBox(width: 4),
                  PopupMenuButton<String>(
                    onSelected: (val) {
                      if (val == 'edit') onEdit();
                      if (val == 'toggle') onToggle();
                      if (val == 'delete') onDelete();
                    },
                    itemBuilder: (_) => [
                      PopupMenuItem(
                        value: 'edit',
                        child: Row(
                          children: [
                            const Icon(
                              Icons.edit_rounded,
                              size: 16,
                              color: AppTheme.primary,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'Edit',
                              style: GoogleFonts.inter(fontSize: 13),
                            ),
                          ],
                        ),
                      ),
                      PopupMenuItem(
                        value: 'toggle',
                        child: Row(
                          children: [
                            Icon(
                              isActive
                                  ? Icons.toggle_off_rounded
                                  : Icons.toggle_on_rounded,
                              size: 16,
                              color: isActive ? Colors.orange : Colors.green,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              isActive ? 'Disable' : 'Enable',
                              style: GoogleFonts.inter(fontSize: 13),
                            ),
                          ],
                        ),
                      ),
                      PopupMenuItem(
                        value: 'delete',
                        child: Row(
                          children: [
                            Icon(
                              Icons.delete_rounded,
                              size: 16,
                              color: Colors.red.shade600,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              activity['is_builtin'] == true
                                  ? 'Deactivate'
                                  : 'Delete',
                              style: GoogleFonts.inter(
                                fontSize: 13,
                                color: Colors.red.shade600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    icon: const Icon(
                      Icons.more_vert_rounded,
                      color: AppTheme.textSecondary,
                      size: 20,
                    ),
                  ),
                ],
              ],
            ),
            if (branches.isNotEmpty) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  Icon(
                    Icons.account_balance_rounded,
                    size: 12,
                    color: AppTheme.textSecondary,
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      branches,
                      style: GoogleFonts.inter(
                        fontSize: 11,
                        color: AppTheme.textSecondary,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: reportTypeColor.withAlpha(30),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      'Report: $reportTypeLabel',
                      style: GoogleFonts.inter(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: reportTypeColor,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ── Submitted activity card ───────────────────────────────────────────────────

class _SubmittedActivityCard extends StatelessWidget {
  final Map<String, dynamic> log;
  final bool canEdit;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _SubmittedActivityCard({
    required this.log,
    required this.canEdit,
    required this.onEdit,
    required this.onDelete,
  });

  String _fmtDateTime(String s) {
    try {
      final d = DateTime.parse(s).toLocal();
      return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year} ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
    } catch (_) {
      return s;
    }
  }

  @override
  Widget build(BuildContext context) {
    final employeeName = log['employee_name']?.toString() ?? '';
    final username = log['username']?.toString() ?? '';
    final date = log['date']?.toString() ?? '';
    final submittedAt =
        log['submitted_at']?.toString() ?? log['created_at']?.toString() ?? '';
    final approvalStatus = log['approval_status']?.toString() ?? 'pending';
    final notes = log['notes']?.toString() ?? '';

    Color statusColor;
    switch (approvalStatus.toLowerCase()) {
      case 'approved':
        statusColor = Colors.green;
        break;
      case 'rejected':
        statusColor = Colors.red;
        break;
      default:
        statusColor = Colors.orange;
    }

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(13),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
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
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Center(
                    child: Text(
                      username.isNotEmpty
                          ? username.substring(0, 1).toUpperCase()
                          : 'E',
                      style: GoogleFonts.inter(
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                        color: AppTheme.primary,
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
                        employeeName.isNotEmpty ? employeeName : username,
                        style: GoogleFonts.inter(
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        '$username · $date',
                        style: GoogleFonts.inter(
                          fontSize: 11,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: statusColor.withAlpha(30),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: statusColor.withAlpha(100)),
                  ),
                  child: Text(
                    approvalStatus[0].toUpperCase() +
                        approvalStatus.substring(1),
                    style: GoogleFonts.inter(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: statusColor,
                    ),
                  ),
                ),
                if (canEdit) ...[
                  const SizedBox(width: 4),
                  PopupMenuButton<String>(
                    onSelected: (val) {
                      if (val == 'edit') onEdit();
                      if (val == 'delete') onDelete();
                    },
                    itemBuilder: (_) => [
                      PopupMenuItem(
                        value: 'edit',
                        child: Row(
                          children: [
                            const Icon(
                              Icons.edit_note_rounded,
                              size: 16,
                              color: AppTheme.primary,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'Edit Notes',
                              style: GoogleFonts.inter(fontSize: 13),
                            ),
                          ],
                        ),
                      ),
                      PopupMenuItem(
                        value: 'delete',
                        child: Row(
                          children: [
                            Icon(
                              Icons.delete_rounded,
                              size: 16,
                              color: Colors.red.shade600,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'Delete',
                              style: GoogleFonts.inter(
                                fontSize: 13,
                                color: Colors.red.shade600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    icon: const Icon(
                      Icons.more_vert_rounded,
                      color: AppTheme.textSecondary,
                      size: 20,
                    ),
                  ),
                ],
              ],
            ),
            if (submittedAt.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                'Submitted: ${_fmtDateTime(submittedAt)}',
                style: GoogleFonts.inter(
                  fontSize: 11,
                  color: AppTheme.textSecondary,
                ),
              ),
            ],
            if (notes.isNotEmpty) ...[
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.blue.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.blue.shade100),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.notes_rounded,
                      size: 13,
                      color: Colors.blue.shade600,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        notes,
                        style: GoogleFonts.inter(
                          fontSize: 11,
                          color: Colors.blue.shade800,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
