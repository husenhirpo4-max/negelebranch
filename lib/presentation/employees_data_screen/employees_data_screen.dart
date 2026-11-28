import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../services/supabase_service.dart';
import '../../theme/app_theme.dart';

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
    final isHussienh = _currentUser?.isSuperAdmin ?? false;
    _tabController = TabController(length: isHussienh ? 2 : 1, vsync: this);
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
      // hussienh (super_admin) Employees tab: show ONLY Arsi Negele employees
      final emps = await SupabaseService.instance.getEmployeesForBranch();
      final isHussienh = _currentUser?.isSuperAdmin ?? false;
      final filteredEmps = isHussienh
          ? emps.where((e) {
              final branch = (e['branch']?.toString() ?? '').toLowerCase();
              return branch.contains('arsi negele') ||
                  branch.contains('arsinegele');
            }).toList()
          : emps;

      final creds = await SupabaseService.instance.getEmployeeCredentials();
      if (mounted) {
        setState(() {
          _employees = filteredEmps;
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
    final isManager =
        (_currentUser?.isManager ?? false) ||
        (_currentUser?.isDirector ?? false) ||
        (_currentUser?.isSuperAdmin ?? false);
    final isAdmin =
        _currentUser?.role == 'admin' ||
        _currentUser?.role == 'hr_admin' ||
        _currentUser?.role == 'system_admin';
    // Credentials tab only for hussienh
    final isHussienh = _currentUser?.isSuperAdmin ?? false;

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
          tabs: [
            const Tab(
              text: 'Employees',
              icon: Icon(Icons.people_rounded, size: 18),
            ),
            if (isHussienh)
              const Tab(
                text: 'Credentials',
                icon: Icon(Icons.key_rounded, size: 18),
              ),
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
      body: _isLoading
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
                if (isHussienh) _buildCredentialsTab(isHussienh),
              ],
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
    final staffId = emp['staff_id']?.toString() ?? '';
    final phone = emp['phone']?.toString() ?? '';
    final email = emp['email']?.toString() ?? '';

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
                        '@$username${staffId.isNotEmpty ? ' · ID: $staffId' : ''}',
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
            // Phone and Email contact info
            if (phone.isNotEmpty || email.isNotEmpty) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.teal.withAlpha(12),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.teal.withAlpha(50)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (phone.isNotEmpty)
                      Row(
                        children: [
                          Icon(
                            Icons.phone_rounded,
                            size: 13,
                            color: Colors.teal.shade700,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            phone,
                            style: GoogleFonts.inter(
                              fontSize: 12,
                              color: Colors.teal.shade800,
                            ),
                          ),
                        ],
                      ),
                    if (phone.isNotEmpty && email.isNotEmpty)
                      const SizedBox(height: 4),
                    if (email.isNotEmpty)
                      Row(
                        children: [
                          Icon(
                            Icons.email_rounded,
                            size: 13,
                            color: Colors.teal.shade700,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              email,
                              style: GoogleFonts.inter(
                                fontSize: 12,
                                color: Colors.teal.shade800,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ],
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
                    icon: Icons.contact_phone_rounded,
                    label: 'Contact',
                    color: Colors.teal,
                    onTap: () => _showEditContactDialog(context, emp),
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
    final staffIdCtrl = TextEditingController();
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
                      controller: staffIdCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Staff ID',
                        hintText: 'e.g. 12345',
                        border: OutlineInputBorder(),
                        prefixIcon: Icon(Icons.badge_outlined),
                      ),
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
                        labelText: 'Team *',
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
                        labelText: 'Role *',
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
                              'Username is auto-generated from name.\nDefault password: 1211\nEmployee will be added to the selected Team Report automatically.',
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
                            staffId: staffIdCtrl.text.trim(),
                          );
                      if (!ctx.mounted) return;
                      Navigator.pop(ctx);
                      if (result['success'] == true) {
                        await _loadData();
                        if (mounted) {
                          _showCredentialsCreatedDialog(
                            context,
                            username: result['username'] ?? '',
                            password: result['password'] ?? '1211',
                            fullName: fullNameCtrl.text.trim(),
                            team: selectedTeam,
                          );
                        }
                      } else {
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                result['error'] ?? 'Failed to add employee',
                              ),
                              backgroundColor: AppTheme.error,
                            ),
                          );
                        }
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
    String team = '',
  }) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            const Icon(Icons.check_circle_rounded, color: Colors.green),
            const SizedBox(width: 8),
            Text(
              'Employee Added Successfully!',
              style: GoogleFonts.inter(fontWeight: FontWeight.w700),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '$fullName has been added to your branch.',
              style: GoogleFonts.inter(fontSize: 13),
            ),
            if (team.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                'Team: $team — Team Report updated automatically.',
                style: GoogleFonts.inter(
                  fontSize: 12,
                  color: Colors.green.shade700,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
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
    final staffIdCtrl = TextEditingController(
      text: emp['staff_id']?.toString() ?? '',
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
                      controller: staffIdCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Staff ID',
                        border: OutlineInputBorder(),
                        prefixIcon: Icon(Icons.badge_outlined),
                      ),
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
                      final oldTeam = emp['team']?.toString() ?? '';
                      final success = await SupabaseService.instance
                          .updateEmployee(
                            id: emp['id']?.toString() ?? '',
                            fullName: fullNameCtrl.text.trim(),
                            team: selectedTeam,
                            role: selectedRole,
                            position: positionCtrl.text.trim(),
                            staffId: staffIdCtrl.text.trim(),
                          );
                      if (!ctx.mounted) return;
                      setDialogState(() => isSaving = false);
                      if (success) {
                        Navigator.pop(ctx);
                        await _loadData();
                        if (mounted) {
                          final teamChanged = oldTeam != selectedTeam;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                teamChanged
                                    ? 'Employee updated. Moved from $oldTeam → $selectedTeam. Team Reports updated.'
                                    : 'Employee updated successfully',
                              ),
                              backgroundColor: Colors.green,
                              duration: const Duration(seconds: 4),
                            ),
                          );
                        }
                      } else {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Failed to update employee. Check your connection and try again.',
                            ),
                            backgroundColor: Colors.red,
                            duration: Duration(seconds: 4),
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

  // ── EDIT CONTACT DIALOG (Phone + Email) ──────────────────────────────────
  void _showEditContactDialog(BuildContext context, Map<String, dynamic> emp) {
    final phoneCtrl = TextEditingController(
      text: emp['phone']?.toString() ?? '',
    );
    final emailCtrl = TextEditingController(
      text: emp['email']?.toString() ?? '',
    );
    bool isSaving = false;
    String? dialogError;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Row(
            children: [
              Icon(Icons.contact_phone_rounded, color: Colors.teal),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Edit Contact — ${emp['full_name'] ?? ''}',
                  style: GoogleFonts.inter(
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          content: SizedBox(
            width: double.maxFinite,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (dialogError != null)
                  Container(
                    padding: const EdgeInsets.all(8),
                    margin: const EdgeInsets.only(bottom: 12),
                    decoration: BoxDecoration(
                      color: AppTheme.error.withAlpha(20),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      dialogError!,
                      style: GoogleFonts.inter(
                        color: AppTheme.error,
                        fontSize: 12,
                      ),
                    ),
                  ),
                TextFormField(
                  controller: phoneCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                    labelText: 'Phone (optional)',
                    border: OutlineInputBorder(),
                    prefixIcon: Icon(Icons.phone_rounded),
                    hintText: 'e.g. +251911234567',
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: emailCtrl,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(
                    labelText: 'Email (optional)',
                    border: OutlineInputBorder(),
                    prefixIcon: Icon(Icons.email_rounded),
                    hintText: 'e.g. employee@awashbank.com',
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Both fields are optional. Leave blank to clear.',
                  style: GoogleFonts.inter(
                    fontSize: 11,
                    color: Colors.grey.shade600,
                  ),
                ),
              ],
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
                      setDialogState(() {
                        isSaving = true;
                        dialogError = null;
                      });
                      final success = await SupabaseService.instance
                          .updateEmployeeContact(
                            employeeId: emp['id']?.toString() ?? '',
                            phone: phoneCtrl.text.trim(),
                            email: emailCtrl.text.trim(),
                            allowedBranch: emp['branch']?.toString() ?? '',
                          );
                      if (!ctx.mounted) return;
                      setDialogState(() => isSaving = false);
                      if (success) {
                        Navigator.pop(ctx);
                        await _loadData();
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Contact information updated'),
                              backgroundColor: Colors.teal,
                            ),
                          );
                        }
                      } else {
                        setDialogState(
                          () => dialogError =
                              'Failed to update contact. You can only edit employees in your own branch.',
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
              label: Text(isSaving ? 'Saving...' : 'Save Contact'),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.teal,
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
              ? 'Deactivate $name? They will be removed from active reports and blocked from logging in.'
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
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  isActive
                      ? 'Deactivating employee...'
                      : 'Activating employee...',
                ),
              ],
            ),
            duration: const Duration(seconds: 10),
          ),
        );
      }
      final success = await SupabaseService.instance.setEmployeeActiveStatus(
        id: emp['id']?.toString() ?? '',
        isActive: !isActive,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        if (success) {
          await _loadData();
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  !isActive
                      ? '$name activated successfully'
                      : '$name deactivated — removed from active reports and login blocked',
                ),
                backgroundColor: Colors.green,
                duration: const Duration(seconds: 4),
              ),
            );
          }
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Failed to ${isActive ? 'deactivate' : 'activate'} $name. Please try again.',
              ),
              backgroundColor: AppTheme.error,
              duration: const Duration(seconds: 4),
            ),
          );
        }
      }
    }
  }

  // ── DELETE EMPLOYEE ──────────────────────────────────────────────────────
  Future<void> _confirmDeleteEmployee(
    BuildContext context,
    Map<String, dynamic> emp,
  ) async {
    final name = emp['full_name']?.toString() ?? '';
    final team = emp['team']?.toString() ?? '';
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
                color: Colors.orange.withAlpha(15),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.orange.withAlpha(60)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'This will:',
                    style: GoogleFonts.inter(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: Colors.orange.shade800,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '• Remove $name from the Employees list\n'
                    '• Remove from $team Report\n'
                    '• Block login and new activity submissions\n'
                    '• Preserve historical activity records',
                    style: GoogleFonts.inter(
                      fontSize: 11,
                      color: Colors.orange.shade800,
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
      // Show loading indicator
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Row(
              children: [
                SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                ),
                SizedBox(width: 12),
                Text('Deleting employee...'),
              ],
            ),
            duration: Duration(seconds: 10),
          ),
        );
      }

      final success = await SupabaseService.instance.deleteEmployee(
        id: emp['id']?.toString() ?? '',
      );

      if (mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        if (success) {
          await _loadData();
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  '$name deleted successfully. Removed from $team Report.',
                ),
                backgroundColor: Colors.green,
                duration: const Duration(seconds: 4),
              ),
            );
          }
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Failed to delete $name. Please try again.'),
              backgroundColor: AppTheme.error,
              duration: const Duration(seconds: 4),
            ),
          );
        }
      }
    }
  }
}
