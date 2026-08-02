import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../services/supabase_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/watermark_background.dart';

class EmployeesDataScreen extends StatefulWidget {
  const EmployeesDataScreen({super.key});

  @override
  State<EmployeesDataScreen> createState() => _EmployeesDataScreenState();
}

class _EmployeesDataScreenState extends State<EmployeesDataScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  bool _isLoading = false;
  List<Map<String, dynamic>> _employees = [];
  List<Map<String, dynamic>> _credentials = [];
  String? _error;

  final _currentUser = SupabaseService.instance.currentUser;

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
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final emps = await SupabaseService.instance.getEmployeesForBranch();
      final creds = await SupabaseService.instance.getEmployeeCredentials();
      if (mounted) {
        setState(() {
          _employees = emps;
          _credentials = creds;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = 'Failed to load data';
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isManager = _currentUser?.isManager ?? false;
    final isAdmin =
        _currentUser?.role == 'admin' ||
        _currentUser?.role == 'hr_admin' ||
        _currentUser?.role == 'system_admin';

    return Scaffold(
      backgroundColor: AppTheme.backgroundLight,
      appBar: AppBar(
        backgroundColor: const Color(0xFF0A1628),
        title: Text(
          'Employees Data',
          style: GoogleFonts.inter(
            color: Colors.white,
            fontWeight: FontWeight.w700,
            fontSize: 18,
          ),
        ),
        iconTheme: const IconThemeData(color: Colors.white),
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: const Color(0xFFFF8C00),
          labelColor: const Color(0xFFFF8C00),
          unselectedLabelColor: Colors.white70,
          labelStyle: GoogleFonts.inter(
            fontWeight: FontWeight.w700,
            fontSize: 13,
          ),
          tabs: const [
            Tab(text: 'Employees', icon: Icon(Icons.people_rounded, size: 18)),
            Tab(text: 'Credentials', icon: Icon(Icons.key_rounded, size: 18)),
          ],
        ),
        actions: [
          if (isManager || isAdmin)
            IconButton(
              icon: const Icon(Icons.person_add_rounded, color: Colors.white),
              tooltip: 'Add Employee',
              onPressed: () => _showAddEmployeeDialog(context),
            ),
          IconButton(
            icon: const Icon(Icons.refresh_rounded, color: Colors.white),
            onPressed: _loadData,
          ),
        ],
      ),
      body: WatermarkBackground(
        child: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
            ? Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.error_outline, color: AppTheme.error, size: 48),
                    const SizedBox(height: 12),
                    Text(
                      _error!,
                      style: GoogleFonts.inter(color: AppTheme.error),
                    ),
                    const SizedBox(height: 12),
                    ElevatedButton(
                      onPressed: _loadData,
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              )
            : TabBarView(
                controller: _tabController,
                children: [
                  _buildEmployeesTab(isManager || isAdmin),
                  _buildCredentialsTab(isManager || isAdmin),
                ],
              ),
      ),
    );
  }

  // ── EMPLOYEES TAB ────────────────────────────────────────────────────────
  Widget _buildEmployeesTab(bool canManage) {
    if (_employees.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.people_outline, size: 64, color: Colors.grey.shade400),
            const SizedBox(height: 16),
            Text(
              'No employees found',
              style: GoogleFonts.inter(
                color: Colors.grey.shade600,
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
            if (canManage) ...[
              const SizedBox(height: 12),
              ElevatedButton.icon(
                onPressed: () => _showAddEmployeeDialog(context),
                icon: const Icon(Icons.person_add_rounded),
                label: const Text('Add Employee'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.primary,
                  foregroundColor: Colors.white,
                ),
              ),
            ],
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadData,
      child: ListView.builder(
        padding: const EdgeInsets.all(12),
        itemCount: _employees.length,
        itemBuilder: (context, index) {
          final emp = _employees[index];
          return _buildEmployeeCard(emp, canManage);
        },
      ),
    );
  }

  Widget _buildEmployeeCard(Map<String, dynamic> emp, bool canManage) {
    final isActive = emp['is_active'] == true;
    final name = emp['full_name']?.toString() ?? '';
    final username = emp['username']?.toString() ?? '';
    final team = emp['team']?.toString() ?? '';
    final role = emp['role']?.toString() ?? 'staff';
    final branch = emp['branch']?.toString() ?? '';
    final position = emp['position']?.toString() ?? '';

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: isActive
                      ? AppTheme.primary.withAlpha(30)
                      : Colors.grey.shade200,
                  radius: 22,
                  child: Text(
                    name.isNotEmpty ? name[0].toUpperCase() : '?',
                    style: GoogleFonts.inter(
                      fontWeight: FontWeight.w700,
                      fontSize: 18,
                      color: isActive ? AppTheme.primary : Colors.grey,
                    ),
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
                          fontSize: 15,
                          color: const Color(0xFF0A1628),
                        ),
                      ),
                      Text(
                        '@$username',
                        style: GoogleFonts.inter(
                          fontSize: 12,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: isActive
                        ? Colors.green.withAlpha(25)
                        : Colors.red.withAlpha(25),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: isActive
                          ? Colors.green.withAlpha(80)
                          : Colors.red.withAlpha(80),
                    ),
                  ),
                  child: Text(
                    isActive ? 'Active' : 'Inactive',
                    style: GoogleFonts.inter(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: isActive ? Colors.green.shade700 : Colors.red,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                _infoChip(Icons.business_rounded, branch),
                _infoChip(Icons.groups_rounded, team),
                _infoChip(Icons.badge_rounded, role),
                if (position.isNotEmpty)
                  _infoChip(Icons.work_rounded, position),
              ],
            ),
            if (canManage) ...[
              const SizedBox(height: 10),
              const Divider(height: 1),
              const SizedBox(height: 8),
              Row(
                children: [
                  _actionBtn(
                    icon: Icons.edit_rounded,
                    label: 'Edit',
                    color: AppTheme.primary,
                    onTap: () => _showEditEmployeeDialog(context, emp),
                  ),
                  const SizedBox(width: 8),
                  _actionBtn(
                    icon: isActive
                        ? Icons.toggle_off_rounded
                        : Icons.toggle_on_rounded,
                    label: isActive ? 'Deactivate' : 'Activate',
                    color: isActive ? Colors.orange : Colors.green,
                    onTap: () => _toggleEmployeeStatus(emp),
                  ),
                  const SizedBox(width: 8),
                  _actionBtn(
                    icon: Icons.delete_rounded,
                    label: 'Delete',
                    color: AppTheme.error,
                    onTap: () => _confirmDeleteEmployee(context, emp),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _infoChip(IconData icon, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: const Color(0xFF0A1628).withAlpha(8),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: const Color(0xFF0A1628).withAlpha(20)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: AppTheme.textSecondary),
          const SizedBox(width: 4),
          Text(
            label,
            style: GoogleFonts.inter(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: AppTheme.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _actionBtn({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 7),
          decoration: BoxDecoration(
            color: color.withAlpha(15),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: color.withAlpha(60)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 14, color: color),
              const SizedBox(width: 4),
              Text(
                label,
                style: GoogleFonts.inter(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── CREDENTIALS TAB ──────────────────────────────────────────────────────
  Widget _buildCredentialsTab(bool canView) {
    if (!canView) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.lock_rounded, size: 64, color: Colors.grey.shade400),
            const SizedBox(height: 16),
            Text(
              'Access Restricted',
              style: GoogleFonts.inter(
                color: Colors.grey.shade600,
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Only Branch Managers and Admins\ncan view employee credentials.',
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(
                color: Colors.grey.shade500,
                fontSize: 13,
              ),
            ),
          ],
        ),
      );
    }

    if (_credentials.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.key_off_rounded, size: 64, color: Colors.grey.shade400),
            const SizedBox(height: 16),
            Text(
              'No credentials found',
              style: GoogleFonts.inter(
                color: Colors.grey.shade600,
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Credentials are auto-generated\nwhen you add a new employee.',
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(
                color: Colors.grey.shade500,
                fontSize: 13,
              ),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadData,
      child: ListView.builder(
        padding: const EdgeInsets.all(12),
        itemCount: _credentials.length,
        itemBuilder: (context, index) {
          return _buildCredentialCard(_credentials[index]);
        },
      ),
    );
  }

  Widget _buildCredentialCard(Map<String, dynamic> cred) {
    final name = cred['full_name']?.toString() ?? '';
    final username = cred['username']?.toString() ?? '';
    final password = cred['plain_password']?.toString() ?? '1211';
    final branch = cred['branch']?.toString() ?? '';
    final team = cred['team']?.toString() ?? '';

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: const Color(0xFF0A1628).withAlpha(20),
                  radius: 20,
                  child: Icon(
                    Icons.person_rounded,
                    color: const Color(0xFF0A1628),
                    size: 20,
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
                          fontSize: 14,
                          color: const Color(0xFF0A1628),
                        ),
                      ),
                      Text(
                        '$branch · $team',
                        style: GoogleFonts.inter(
                          fontSize: 11,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _credentialRow(
              label: 'Username',
              value: username,
              icon: Icons.person_outline_rounded,
            ),
            const SizedBox(height: 8),
            _credentialRow(
              label: 'Password',
              value: password,
              icon: Icons.lock_outline_rounded,
            ),
          ],
        ),
      ),
    );
  }

  Widget _credentialRow({
    required String label,
    required String value,
    required IconData icon,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF0A1628).withAlpha(6),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFF0A1628).withAlpha(20)),
      ),
      child: Row(
        children: [
          Icon(icon, size: 16, color: AppTheme.primary),
          const SizedBox(width: 8),
          Text(
            '$label: ',
            style: GoogleFonts.inter(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppTheme.textSecondary,
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: GoogleFonts.inter(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: const Color(0xFF0A1628),
              ),
            ),
          ),
          GestureDetector(
            onTap: () {
              Clipboard.setData(ClipboardData(text: value));
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('$label copied to clipboard'),
                  duration: const Duration(seconds: 2),
                  backgroundColor: AppTheme.primary,
                ),
              );
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: AppTheme.primary.withAlpha(20),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.copy_rounded, size: 12, color: AppTheme.primary),
                  const SizedBox(width: 3),
                  Text(
                    'Copy',
                    style: GoogleFonts.inter(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.primary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── ADD EMPLOYEE DIALOG ──────────────────────────────────────────────────
  void _showAddEmployeeDialog(BuildContext context) {
    final fullNameCtrl = TextEditingController();
    final positionCtrl = TextEditingController();
    String selectedTeam = 'Team A';
    String selectedRole = 'staff';
    final formKey = GlobalKey<FormState>();
    bool isSaving = false;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Row(
            children: [
              Icon(Icons.person_add_rounded, color: AppTheme.primary),
              const SizedBox(width: 8),
              Text(
                'Add Employee',
                style: GoogleFonts.inter(fontWeight: FontWeight.w700),
              ),
            ],
          ),
          content: SizedBox(
            width: double.maxFinite,
            child: Form(
              key: formKey,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextFormField(
                      controller: fullNameCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Full Name *',
                        hintText: 'e.g. Abebe Bekele Tadesse',
                        border: OutlineInputBorder(),
                        prefixIcon: Icon(Icons.person_rounded),
                      ),
                      validator: (v) => (v == null || v.trim().isEmpty)
                          ? 'Full name is required'
                          : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: positionCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Position',
                        hintText: 'e.g. Customer Service Officer',
                        border: OutlineInputBorder(),
                        prefixIcon: Icon(Icons.work_rounded),
                      ),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue: selectedTeam,
                      decoration: const InputDecoration(
                        labelText: 'Team',
                        border: OutlineInputBorder(),
                        prefixIcon: Icon(Icons.groups_rounded),
                      ),
                      items: const [
                        DropdownMenuItem(
                          value: 'Team A',
                          child: Text('Team A'),
                        ),
                        DropdownMenuItem(
                          value: 'Team B',
                          child: Text('Team B'),
                        ),
                      ],
                      onChanged: (v) =>
                          setDialogState(() => selectedTeam = v ?? 'Team A'),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue: selectedRole,
                      decoration: const InputDecoration(
                        labelText: 'Role',
                        border: OutlineInputBorder(),
                        prefixIcon: Icon(Icons.badge_rounded),
                      ),
                      items: const [
                        DropdownMenuItem(value: 'staff', child: Text('Staff')),
                        DropdownMenuItem(
                          value: 'manager',
                          child: Text('Manager'),
                        ),
                      ],
                      onChanged: (v) =>
                          setDialogState(() => selectedRole = v ?? 'staff'),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.blue.withAlpha(15),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.blue.withAlpha(60)),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.info_outline_rounded,
                            color: Colors.blue,
                            size: 16,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Username and password will be auto-generated.\nDefault password: 1211',
                              style: GoogleFonts.inter(
                                fontSize: 11,
                                color: Colors.blue.shade700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: isSaving ? null : () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton.icon(
              onPressed: isSaving
                  ? null
                  : () async {
                      if (!formKey.currentState!.validate()) return;
                      setDialogState(() => isSaving = true);
                      final result = await SupabaseService.instance
                          .addEmployeeWithCredentials(
                            fullName: fullNameCtrl.text.trim(),
                            team: selectedTeam,
                            role: selectedRole,
                            position: positionCtrl.text.trim(),
                          );
                      if (!ctx.mounted) return;
                      Navigator.pop(ctx);
                      if (result['success'] == true) {
                        _loadData();
                        _showCredentialsCreatedDialog(
                          context,
                          username: result['username'] ?? '',
                          password: result['password'] ?? '1211',
                          fullName: fullNameCtrl.text.trim(),
                        );
                      } else {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              result['error'] ?? 'Failed to add employee',
                            ),
                            backgroundColor: AppTheme.error,
                          ),
                        );
                      }
                    },
              icon: isSaving
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.save_rounded, size: 16),
              label: Text(isSaving ? 'Saving...' : 'Add Employee'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primary,
                foregroundColor: Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showCredentialsCreatedDialog(
    BuildContext context, {
    required String username,
    required String password,
    required String fullName,
  }) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            const Icon(Icons.check_circle_rounded, color: Colors.green),
            const SizedBox(width: 8),
            Text(
              'Employee Added!',
              style: GoogleFonts.inter(fontWeight: FontWeight.w700),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '$fullName has been added successfully.',
              style: GoogleFonts.inter(fontSize: 13),
            ),
            const SizedBox(height: 16),
            Text(
              'Auto-Generated Credentials:',
              style: GoogleFonts.inter(
                fontWeight: FontWeight.w700,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 8),
            _credentialDisplayRow('Username', username),
            const SizedBox(height: 6),
            _credentialDisplayRow('Password', password),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.amber.withAlpha(30),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.amber.withAlpha(80)),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.warning_amber_rounded,
                    color: Colors.amber,
                    size: 16,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Share these credentials with the employee securely.',
                      style: GoogleFonts.inter(
                        fontSize: 11,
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
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.primary,
              foregroundColor: Colors.white,
            ),
            child: const Text('Done'),
          ),
        ],
      ),
    );
  }

  Widget _credentialDisplayRow(String label, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF0A1628).withAlpha(6),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFF0A1628).withAlpha(20)),
      ),
      child: Row(
        children: [
          Text(
            '$label: ',
            style: GoogleFonts.inter(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppTheme.textSecondary,
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: GoogleFonts.inter(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: const Color(0xFF0A1628),
              ),
            ),
          ),
          GestureDetector(
            onTap: () {
              Clipboard.setData(ClipboardData(text: value));
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('$label copied'),
                  duration: const Duration(seconds: 1),
                  backgroundColor: AppTheme.primary,
                ),
              );
            },
            child: Icon(Icons.copy_rounded, size: 16, color: AppTheme.primary),
          ),
        ],
      ),
    );
  }

  // ── EDIT EMPLOYEE DIALOG ─────────────────────────────────────────────────
  void _showEditEmployeeDialog(BuildContext context, Map<String, dynamic> emp) {
    final fullNameCtrl = TextEditingController(
      text: emp['full_name']?.toString() ?? '',
    );
    final positionCtrl = TextEditingController(
      text: emp['position']?.toString() ?? '',
    );
    String selectedTeam = emp['team']?.toString() ?? 'Team A';
    String selectedRole = emp['role']?.toString() ?? 'staff';
    final formKey = GlobalKey<FormState>();
    bool isSaving = false;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Row(
            children: [
              Icon(Icons.edit_rounded, color: AppTheme.primary),
              const SizedBox(width: 8),
              Text(
                'Edit Employee',
                style: GoogleFonts.inter(fontWeight: FontWeight.w700),
              ),
            ],
          ),
          content: SizedBox(
            width: double.maxFinite,
            child: Form(
              key: formKey,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextFormField(
                      controller: fullNameCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Full Name *',
                        border: OutlineInputBorder(),
                        prefixIcon: Icon(Icons.person_rounded),
                      ),
                      validator: (v) => (v == null || v.trim().isEmpty)
                          ? 'Full name is required'
                          : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: positionCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Position',
                        border: OutlineInputBorder(),
                        prefixIcon: Icon(Icons.work_rounded),
                      ),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue: selectedTeam,
                      decoration: const InputDecoration(
                        labelText: 'Team',
                        border: OutlineInputBorder(),
                        prefixIcon: Icon(Icons.groups_rounded),
                      ),
                      items: const [
                        DropdownMenuItem(
                          value: 'Team A',
                          child: Text('Team A'),
                        ),
                        DropdownMenuItem(
                          value: 'Team B',
                          child: Text('Team B'),
                        ),
                      ],
                      onChanged: (v) =>
                          setDialogState(() => selectedTeam = v ?? 'Team A'),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue: selectedRole,
                      decoration: const InputDecoration(
                        labelText: 'Role',
                        border: OutlineInputBorder(),
                        prefixIcon: Icon(Icons.badge_rounded),
                      ),
                      items: const [
                        DropdownMenuItem(value: 'staff', child: Text('Staff')),
                        DropdownMenuItem(
                          value: 'manager',
                          child: Text('Manager'),
                        ),
                      ],
                      onChanged: (v) =>
                          setDialogState(() => selectedRole = v ?? 'staff'),
                    ),
                  ],
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: isSaving ? null : () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton.icon(
              onPressed: isSaving
                  ? null
                  : () async {
                      if (!formKey.currentState!.validate()) return;
                      setDialogState(() => isSaving = true);
                      final success = await SupabaseService.instance
                          .updateEmployee(
                            id: emp['id']?.toString() ?? '',
                            fullName: fullNameCtrl.text.trim(),
                            team: selectedTeam,
                            role: selectedRole,
                            position: positionCtrl.text.trim(),
                          );
                      if (!ctx.mounted) return;
                      Navigator.pop(ctx);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            success
                                ? 'Employee updated successfully'
                                : 'Failed to update employee',
                          ),
                          backgroundColor: success
                              ? Colors.green
                              : AppTheme.error,
                        ),
                      );
                      if (success) _loadData();
                    },
              icon: const Icon(Icons.save_rounded, size: 16),
              label: Text(isSaving ? 'Saving...' : 'Save Changes'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primary,
                foregroundColor: Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── TOGGLE STATUS ────────────────────────────────────────────────────────
  Future<void> _toggleEmployeeStatus(Map<String, dynamic> emp) async {
    final isActive = emp['is_active'] == true;
    final name = emp['full_name']?.toString() ?? '';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          isActive ? 'Deactivate Employee' : 'Activate Employee',
          style: GoogleFonts.inter(fontWeight: FontWeight.w700),
        ),
        content: Text(
          isActive
              ? 'Deactivate $name? They will be removed from active reports.'
              : 'Activate $name? They will appear in reports and can log in.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: isActive ? Colors.orange : Colors.green,
              foregroundColor: Colors.white,
            ),
            child: Text(isActive ? 'Deactivate' : 'Activate'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      final success = await SupabaseService.instance.setEmployeeActiveStatus(
        id: emp['id']?.toString() ?? '',
        isActive: !isActive,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              success
                  ? 'Employee ${!isActive ? 'activated' : 'deactivated'}'
                  : 'Failed to update status',
            ),
            backgroundColor: success ? Colors.green : AppTheme.error,
          ),
        );
        if (success) _loadData();
      }
    }
  }

  // ── DELETE EMPLOYEE ──────────────────────────────────────────────────────
  Future<void> _confirmDeleteEmployee(
    BuildContext context,
    Map<String, dynamic> emp,
  ) async {
    final name = emp['full_name']?.toString() ?? '';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            const Icon(Icons.warning_rounded, color: Colors.red),
            const SizedBox(width: 8),
            Text(
              'Delete Employee',
              style: GoogleFonts.inter(fontWeight: FontWeight.w700),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Permanently delete $name from the branch?'),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.red.withAlpha(15),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.red.withAlpha(60)),
              ),
              child: Text(
                'Historical reports will be preserved for audit purposes.',
                style: GoogleFonts.inter(
                  fontSize: 11,
                  color: Colors.red.shade700,
                ),
              ),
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
      final success = await SupabaseService.instance.deleteEmployee(
        id: emp['id']?.toString() ?? '',
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              success ? 'Employee deleted' : 'Failed to delete employee',
            ),
            backgroundColor: success ? Colors.green : AppTheme.error,
          ),
        );
        if (success) _loadData();
      }
    }
  }
}
