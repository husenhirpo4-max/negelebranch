import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:sizer/sizer.dart';
import '../../services/supabase_service.dart';

/// Area Manager Management — visible only to hussienh inside Branch Management.
/// Allows creating, editing, enabling/disabling, removing Area Managers,
/// and assigning/removing/replacing multiple branches.
class AreaManagerManagementScreen extends StatefulWidget {
  const AreaManagerManagementScreen({super.key});

  @override
  State<AreaManagerManagementScreen> createState() =>
      _AreaManagerManagementScreenState();
}

class _AreaManagerManagementScreenState
    extends State<AreaManagerManagementScreen> {
  List<Map<String, dynamic>> _areaManagers = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final managers = await SupabaseService.instance.getAreaManagers();
      setState(() {
        _areaManagers = managers;
        _loading = false;
      });
    } catch (e) {
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  void _showCreateAreaManagerDialog() {
    final fullNameCtrl = TextEditingController();
    final usernameCtrl = TextEditingController();
    final passCtrl = TextEditingController();
    final staffIdCtrl = TextEditingController();
    List<String> selectedBranches = [];
    bool saving = false;
    String? dialogError;
    bool showPass = false;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) {
          final allBranches = SupabaseService.instance.allKnownBranches;
          return AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            title: Row(
              children: [
                const Icon(
                  Icons.supervisor_account_rounded,
                  color: Color(0xFF6A1B9A),
                  size: 22,
                ),
                SizedBox(width: 2.w),
                Expanded(
                  child: Text(
                    'Create Area Manager',
                    style: GoogleFonts.inter(
                      fontWeight: FontWeight.w700,
                      fontSize: 14.sp,
                      color: const Color(0xFF6A1B9A),
                    ),
                  ),
                ),
              ],
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildField(
                    fullNameCtrl,
                    'Full Name *',
                    'e.g. Habtamu Ambaye',
                  ),
                  SizedBox(height: 1.h),
                  _buildField(usernameCtrl, 'Username *', 'e.g. HABAMB'),
                  SizedBox(height: 1.h),
                  _buildField(staffIdCtrl, 'Staff ID *', 'e.g. EMP001'),
                  SizedBox(height: 1.h),
                  _buildPasswordField(
                    passCtrl,
                    'Password *',
                    showPass,
                    () => setS(() => showPass = !showPass),
                  ),
                  SizedBox(height: 1.5.h),
                  _sectionHeader('Assign Branches'),
                  SizedBox(height: 0.5.h),
                  Text(
                    'Select one or more branches to assign:',
                    style: GoogleFonts.inter(
                      fontSize: 9.5.sp,
                      color: Colors.grey[600],
                    ),
                  ),
                  SizedBox(height: 0.5.h),
                  ...allBranches.map(
                    (b) => CheckboxListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(b, style: GoogleFonts.inter(fontSize: 10.sp)),
                      value: selectedBranches.contains(b),
                      activeColor: const Color(0xFF6A1B9A),
                      onChanged: (v) => setS(() {
                        if (v == true) {
                          selectedBranches.add(b);
                        } else {
                          selectedBranches.remove(b);
                        }
                      }),
                    ),
                  ),
                  if (dialogError != null) ...[
                    SizedBox(height: 1.h),
                    Container(
                      padding: EdgeInsets.all(2.w),
                      decoration: BoxDecoration(
                        color: Colors.red[50],
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.red[200]!),
                      ),
                      child: Text(
                        dialogError!,
                        style: GoogleFonts.inter(
                          fontSize: 9.5.sp,
                          color: Colors.red[700],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: saving ? null : () => Navigator.pop(ctx),
                child: Text(
                  'Cancel',
                  style: GoogleFonts.inter(color: Colors.grey[600]),
                ),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF6A1B9A),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                onPressed: saving
                    ? null
                    : () async {
                        final fullName = fullNameCtrl.text.trim();
                        final username = usernameCtrl.text.trim();
                        final staffId = staffIdCtrl.text.trim();
                        final pass = passCtrl.text.trim();
                        if (fullName.isEmpty ||
                            username.isEmpty ||
                            staffId.isEmpty ||
                            pass.isEmpty) {
                          setS(() {
                            dialogError =
                                'Full Name, Username, Staff ID, and Password are required.';
                          });
                          return;
                        }
                        setS(() {
                          saving = true;
                          dialogError = null;
                        });
                        final result = await SupabaseService.instance
                            .createAreaManager(
                              fullName: fullName,
                              username: username,
                              staffId: staffId,
                              password: pass,
                              assignedBranches: selectedBranches,
                            );
                        if (!ctx.mounted) return;
                        if (result['success'] == true) {
                          Navigator.pop(ctx);
                          _loadData();
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  'Area Manager "${result['username']}" created successfully.',
                                  style: GoogleFonts.inter(color: Colors.white),
                                ),
                                backgroundColor: const Color(0xFF6A1B9A),
                                duration: const Duration(seconds: 4),
                              ),
                            );
                          }
                        } else {
                          setS(() {
                            saving = false;
                            dialogError =
                                result['error']?.toString() ??
                                'Failed to create Area Manager.';
                          });
                        }
                      },
                child: saving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Text(
                        'Create',
                        style: GoogleFonts.inter(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
              ),
            ],
          );
        },
      ),
    );
  }

  void _showEditAreaManagerDialog(Map<String, dynamic> manager) {
    final fullNameCtrl = TextEditingController(
      text: manager['full_name']?.toString() ?? '',
    );
    final staffIdCtrl = TextEditingController(
      text: manager['staff_id']?.toString() ?? '',
    );
    final username = manager['username']?.toString() ?? '';
    final currentBranches = List<String>.from(
      manager['assigned_branches'] ?? [],
    );
    List<String> selectedBranches = List.from(currentBranches);
    bool isActive = manager['is_active'] == true;
    bool saving = false;
    String? dialogError;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) {
          final allBranches = SupabaseService.instance.allKnownBranches;
          return AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            title: Row(
              children: [
                const Icon(
                  Icons.edit_rounded,
                  color: Color(0xFF6A1B9A),
                  size: 22,
                ),
                SizedBox(width: 2.w),
                Expanded(
                  child: Text(
                    'Edit Area Manager',
                    style: GoogleFonts.inter(
                      fontWeight: FontWeight.w700,
                      fontSize: 14.sp,
                      color: const Color(0xFF6A1B9A),
                    ),
                  ),
                ),
              ],
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: 3.w,
                      vertical: 0.8.h,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF6A1B9A).withAlpha(15),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      'Username: $username',
                      style: GoogleFonts.inter(
                        fontSize: 10.sp,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF6A1B9A),
                      ),
                    ),
                  ),
                  SizedBox(height: 1.h),
                  _buildField(
                    fullNameCtrl,
                    'Full Name',
                    'Leave blank to keep unchanged',
                  ),
                  SizedBox(height: 1.h),
                  _buildField(
                    staffIdCtrl,
                    'Staff ID',
                    'Leave blank to keep unchanged',
                  ),
                  SizedBox(height: 1.h),
                  Row(
                    children: [
                      Switch(
                        value: isActive,
                        activeThumbColor: const Color(0xFF6A1B9A),
                        onChanged: (v) => setS(() => isActive = v),
                      ),
                      SizedBox(width: 2.w),
                      Text(
                        isActive ? 'Active' : 'Disabled',
                        style: GoogleFonts.inter(
                          fontSize: 11.sp,
                          color: isActive ? Colors.green[700] : Colors.red[600],
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 1.5.h),
                  _sectionHeader('Assigned Branches'),
                  SizedBox(height: 0.5.h),
                  ...allBranches.map(
                    (b) => CheckboxListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(b, style: GoogleFonts.inter(fontSize: 10.sp)),
                      value: selectedBranches.contains(b),
                      activeColor: const Color(0xFF6A1B9A),
                      onChanged: (v) => setS(() {
                        if (v == true) {
                          selectedBranches.add(b);
                        } else {
                          selectedBranches.remove(b);
                        }
                      }),
                    ),
                  ),
                  if (dialogError != null) ...[
                    SizedBox(height: 1.h),
                    Container(
                      padding: EdgeInsets.all(2.w),
                      decoration: BoxDecoration(
                        color: Colors.red[50],
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.red[200]!),
                      ),
                      child: Text(
                        dialogError!,
                        style: GoogleFonts.inter(
                          fontSize: 9.5.sp,
                          color: Colors.red[700],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: saving ? null : () => Navigator.pop(ctx),
                child: Text(
                  'Cancel',
                  style: GoogleFonts.inter(color: Colors.grey[600]),
                ),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF6A1B9A),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                onPressed: saving
                    ? null
                    : () async {
                        setS(() {
                          saving = true;
                          dialogError = null;
                        });
                        final result = await SupabaseService.instance
                            .updateAreaManager(
                              username: username,
                              fullName: fullNameCtrl.text.trim().isEmpty
                                  ? null
                                  : fullNameCtrl.text.trim(),
                              staffId: staffIdCtrl.text.trim().isEmpty
                                  ? null
                                  : staffIdCtrl.text.trim(),
                              isActive: isActive,
                              assignedBranches: selectedBranches,
                            );
                        if (!ctx.mounted) return;
                        if (result['success'] == true) {
                          Navigator.pop(ctx);
                          _loadData();
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  'Area Manager "$username" updated.',
                                  style: GoogleFonts.inter(color: Colors.white),
                                ),
                                backgroundColor: Colors.green[700],
                              ),
                            );
                          }
                        } else {
                          setS(() {
                            saving = false;
                            dialogError =
                                result['error']?.toString() ??
                                'Failed to update.';
                          });
                        }
                      },
                child: saving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Text(
                        'Save',
                        style: GoogleFonts.inter(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
              ),
            ],
          );
        },
      ),
    );
  }

  void _showDeleteAreaManagerDialog(Map<String, dynamic> manager) {
    final username = manager['username']?.toString() ?? '';
    final fullName = manager['full_name']?.toString() ?? username;
    bool deleting = false;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: Row(
            children: [
              Icon(Icons.warning_rounded, color: Colors.red[700], size: 22),
              SizedBox(width: 2.w),
              Expanded(
                child: Text(
                  'Remove Area Manager',
                  style: GoogleFonts.inter(
                    fontWeight: FontWeight.w700,
                    fontSize: 14.sp,
                    color: Colors.red[700],
                  ),
                ),
              ),
            ],
          ),
          content: Text(
            'Remove "$fullName" ($username) as Area Manager?\n\nThis will deactivate their account and remove all branch assignments. This action cannot be undone.',
            style: GoogleFonts.inter(fontSize: 10.sp),
          ),
          actions: [
            TextButton(
              onPressed: deleting ? null : () => Navigator.pop(ctx),
              child: Text(
                'Cancel',
                style: GoogleFonts.inter(color: Colors.grey[600]),
              ),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red[700],
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              onPressed: deleting
                  ? null
                  : () async {
                      setS(() => deleting = true);
                      final result = await SupabaseService.instance
                          .deleteAreaManager(username: username);
                      if (!ctx.mounted) return;
                      if (result['success'] == true) {
                        Navigator.pop(ctx);
                        _loadData();
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                'Area Manager "$username" removed.',
                                style: GoogleFonts.inter(color: Colors.white),
                              ),
                              backgroundColor: Colors.red[700],
                            ),
                          );
                        }
                      } else {
                        setS(() => deleting = false);
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                result['error']?.toString() ??
                                    'Failed to remove.',
                                style: GoogleFonts.inter(color: Colors.white),
                              ),
                              backgroundColor: Colors.red[700],
                            ),
                          );
                        }
                      }
                    },
              child: deleting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Text(
                      'Remove',
                      style: GoogleFonts.inter(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildField(TextEditingController ctrl, String label, String hint) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: GoogleFonts.inter(
            fontSize: 10.sp,
            fontWeight: FontWeight.w600,
            color: Colors.grey[700],
          ),
        ),
        SizedBox(height: 0.5.h),
        TextField(
          controller: ctrl,
          style: GoogleFonts.inter(fontSize: 11.sp),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: GoogleFonts.inter(
              fontSize: 10.sp,
              color: Colors.grey[400],
            ),
            contentPadding: EdgeInsets.symmetric(
              horizontal: 3.w,
              vertical: 1.2.h,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: BorderSide(color: Colors.grey[300]!),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: const BorderSide(
                color: Color(0xFF6A1B9A),
                width: 1.5,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPasswordField(
    TextEditingController ctrl,
    String label,
    bool visible,
    VoidCallback onToggle,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: GoogleFonts.inter(
            fontSize: 10.sp,
            fontWeight: FontWeight.w600,
            color: Colors.grey[700],
          ),
        ),
        SizedBox(height: 0.5.h),
        TextField(
          controller: ctrl,
          obscureText: !visible,
          style: GoogleFonts.inter(fontSize: 11.sp),
          decoration: InputDecoration(
            hintText: 'Enter password',
            hintStyle: GoogleFonts.inter(
              fontSize: 10.sp,
              color: Colors.grey[400],
            ),
            contentPadding: EdgeInsets.symmetric(
              horizontal: 3.w,
              vertical: 1.2.h,
            ),
            suffixIcon: IconButton(
              icon: Icon(
                visible
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
                size: 18,
                color: Colors.grey[500],
              ),
              onPressed: onToggle,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: BorderSide(color: Colors.grey[300]!),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: const BorderSide(
                color: Color(0xFF6A1B9A),
                width: 1.5,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _sectionHeader(String title) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 2.w, vertical: 0.6.h),
      decoration: BoxDecoration(
        color: const Color(0xFF6A1B9A).withAlpha(20),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        title,
        style: GoogleFonts.inter(
          fontSize: 10.5.sp,
          fontWeight: FontWeight.w700,
          color: const Color(0xFF6A1B9A),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(
        child: CircularProgressIndicator(color: Color(0xFF6A1B9A)),
      );
    }
    if (_error != null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.error_outline, color: Colors.red[400], size: 40),
            SizedBox(height: 1.h),
            Text(
              _error!,
              style: GoogleFonts.inter(color: Colors.red[600], fontSize: 11.sp),
              textAlign: TextAlign.center,
            ),
            SizedBox(height: 2.h),
            ElevatedButton(
              onPressed: _loadData,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF6A1B9A),
              ),
              child: Text(
                'Retry',
                style: GoogleFonts.inter(color: Colors.white),
              ),
            ),
          ],
        ),
      );
    }

    return Column(
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(3.w, 2.h, 3.w, 0),
          child: SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: _showCreateAreaManagerDialog,
              icon: const Icon(
                Icons.person_add_rounded,
                size: 18,
                color: Colors.white,
              ),
              label: Text(
                'Create Area Manager',
                style: GoogleFonts.inter(
                  fontSize: 11.sp,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF6A1B9A),
                padding: EdgeInsets.symmetric(vertical: 1.2.h),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
          ),
        ),
        if (_areaManagers.isEmpty)
          Expanded(
            child: Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.supervisor_account_outlined,
                    size: 48,
                    color: Colors.grey[400],
                  ),
                  SizedBox(height: 1.h),
                  Text(
                    'No Area Managers found.\nTap "Create Area Manager" to add one.',
                    style: GoogleFonts.inter(
                      color: Colors.grey[500],
                      fontSize: 11.sp,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          )
        else
          Expanded(
            child: ListView.builder(
              padding: EdgeInsets.fromLTRB(3.w, 2.h, 3.w, 12.h),
              itemCount: _areaManagers.length,
              itemBuilder: (context, index) {
                final manager = _areaManagers[index];
                final fullName = manager['full_name']?.toString() ?? '';
                final username = manager['username']?.toString() ?? '';
                final staffId = manager['staff_id']?.toString() ?? '—';
                final isActive = manager['is_active'] == true;
                final branches = List<String>.from(
                  manager['assigned_branches'] ?? [],
                );

                return Card(
                  margin: EdgeInsets.only(bottom: 1.5.h),
                  elevation: 2,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(
                      color: isActive
                          ? const Color(0xFF6A1B9A).withAlpha(60)
                          : Colors.grey[300]!,
                      width: 1,
                    ),
                  ),
                  child: Padding(
                    padding: EdgeInsets.all(3.w),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: EdgeInsets.symmetric(
                                horizontal: 2.w,
                                vertical: 0.4.h,
                              ),
                              decoration: BoxDecoration(
                                color: isActive
                                    ? Colors.green[50]
                                    : Colors.red[50],
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                  color: isActive
                                      ? Colors.green[300]!
                                      : Colors.red[300]!,
                                ),
                              ),
                              child: Text(
                                isActive ? 'Active' : 'Disabled',
                                style: GoogleFonts.inter(
                                  fontSize: 9.sp,
                                  fontWeight: FontWeight.w600,
                                  color: isActive
                                      ? Colors.green[700]
                                      : Colors.red[600],
                                ),
                              ),
                            ),
                            SizedBox(width: 2.w),
                            Container(
                              padding: EdgeInsets.symmetric(
                                horizontal: 2.w,
                                vertical: 0.4.h,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFF6A1B9A).withAlpha(20),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                'Area Manager',
                                style: GoogleFonts.inter(
                                  fontSize: 9.sp,
                                  fontWeight: FontWeight.w700,
                                  color: const Color(0xFF6A1B9A),
                                ),
                              ),
                            ),
                            const Spacer(),
                            PopupMenuButton<String>(
                              icon: const Icon(
                                Icons.more_vert_rounded,
                                color: Color(0xFF6A1B9A),
                              ),
                              onSelected: (value) {
                                if (value == 'edit') {
                                  _showEditAreaManagerDialog(manager);
                                } else if (value == 'toggle') {
                                  _toggleAreaManagerActive(username, !isActive);
                                } else if (value == 'delete') {
                                  _showDeleteAreaManagerDialog(manager);
                                }
                              },
                              itemBuilder: (ctx) => [
                                PopupMenuItem(
                                  value: 'edit',
                                  child: Row(
                                    children: [
                                      const Icon(
                                        Icons.edit_outlined,
                                        size: 18,
                                        color: Color(0xFF6A1B9A),
                                      ),
                                      SizedBox(width: 2.w),
                                      Text(
                                        'Edit / Assign Branches',
                                        style: GoogleFonts.inter(
                                          fontSize: 11.sp,
                                        ),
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
                                            ? Icons.block_outlined
                                            : Icons.check_circle_outline,
                                        size: 18,
                                        color: isActive
                                            ? Colors.red[600]
                                            : Colors.green[600],
                                      ),
                                      SizedBox(width: 2.w),
                                      Text(
                                        isActive ? 'Disable' : 'Enable',
                                        style: GoogleFonts.inter(
                                          fontSize: 11.sp,
                                          color: isActive
                                              ? Colors.red[600]
                                              : Colors.green[600],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                PopupMenuItem(
                                  value: 'delete',
                                  child: Row(
                                    children: [
                                      Icon(
                                        Icons.delete_forever_outlined,
                                        size: 18,
                                        color: Colors.red[700],
                                      ),
                                      SizedBox(width: 2.w),
                                      Text(
                                        'Remove',
                                        style: GoogleFonts.inter(
                                          fontSize: 11.sp,
                                          color: Colors.red[700],
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                        SizedBox(height: 1.h),
                        Text(
                          fullName,
                          style: GoogleFonts.inter(
                            fontWeight: FontWeight.w700,
                            fontSize: 13.sp,
                            color: const Color(0xFF1A1A2E),
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                        SizedBox(height: 0.4.h),
                        Text(
                          'Username: $username  |  Staff ID: $staffId',
                          style: GoogleFonts.inter(
                            fontSize: 9.5.sp,
                            color: Colors.grey[600],
                          ),
                        ),
                        SizedBox(height: 0.8.h),
                        if (branches.isEmpty)
                          Text(
                            'No branches assigned',
                            style: GoogleFonts.inter(
                              fontSize: 9.5.sp,
                              color: Colors.orange[700],
                            ),
                          )
                        else
                          Wrap(
                            spacing: 4,
                            runSpacing: 4,
                            children: branches
                                .map(
                                  (b) => Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: const Color(
                                        0xFF6A1B9A,
                                      ).withAlpha(15),
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(
                                        color: const Color(
                                          0xFF6A1B9A,
                                        ).withAlpha(60),
                                      ),
                                    ),
                                    child: Text(
                                      b,
                                      style: GoogleFonts.inter(
                                        fontSize: 9.sp,
                                        color: const Color(0xFF6A1B9A),
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                )
                                .toList(),
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }

  Future<void> _toggleAreaManagerActive(String username, bool newActive) async {
    final result = await SupabaseService.instance.updateAreaManager(
      username: username,
      isActive: newActive,
    );
    if (result['success'] == true) {
      _loadData();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              newActive ? '$username enabled.' : '$username disabled.',
              style: GoogleFonts.inter(color: Colors.white),
            ),
            backgroundColor: newActive ? Colors.green[700] : Colors.orange[700],
          ),
        );
      }
    }
  }
}
