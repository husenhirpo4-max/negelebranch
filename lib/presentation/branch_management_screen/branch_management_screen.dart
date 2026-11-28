import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:sizer/sizer.dart';
import '../../services/supabase_service.dart';
import '../branch_management_screen/area_manager_management_screen.dart';

class BranchManagementScreen extends StatefulWidget {
  const BranchManagementScreen({super.key});

  @override
  State<BranchManagementScreen> createState() => _BranchManagementScreenState();
}

class _BranchManagementScreenState extends State<BranchManagementScreen>
    with SingleTickerProviderStateMixin {
  List<Map<String, dynamic>> _branches = [];
  List<Map<String, dynamic>> _exceptionUsers = [];
  bool _loading = true;
  String? _error;
  late TabController _tabController;

  bool get _isHussienh =>
      (SupabaseService.instance.currentUser?.username ?? '').toLowerCase() ==
      'hussienh';

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: _isHussienh ? 2 : 1, vsync: this);
    _loadData();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final branches = await SupabaseService.instance.getAllBranchesForAdmin();
      final exceptionUsers = await SupabaseService.instance
          .getAllBranchExceptionUsers();
      setState(() {
        _branches = branches;
        _exceptionUsers = exceptionUsers;
        _loading = false;
      });
    } catch (e) {
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  String _getExceptionUser(String branchName) {
    final eu = _exceptionUsers.firstWhere(
      (e) => e['branch_name'] == branchName,
      orElse: () => {},
    );
    if (eu.isEmpty) return '—';
    final username = eu['exception_username']?.toString() ?? '';
    final fullName = eu['exception_full_name']?.toString() ?? '';
    if (fullName.isNotEmpty) return '$fullName ($username)';
    return username.isNotEmpty ? username : '—';
  }

  /// Show dialog to create a Special Director User (hussienh only)
  void _showCreateDirectorUserDialog() {
    final usernameCtrl = TextEditingController();
    final fullNameCtrl = TextEditingController();
    final passCtrl = TextEditingController();
    final confirmPassCtrl = TextEditingController();
    bool saving = false;
    String? dialogError;
    bool showPass = false;
    bool showConfirmPass = false;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: Row(
            children: [
              const Icon(
                Icons.admin_panel_settings_rounded,
                color: Color(0xFF1565C0),
                size: 22,
              ),
              SizedBox(width: 2.w),
              Expanded(
                child: Text(
                  'Create Special Director User',
                  style: GoogleFonts.inter(
                    fontWeight: FontWeight.w700,
                    fontSize: 14.sp,
                    color: const Color(0xFF1565C0),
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
                  padding: EdgeInsets.all(3.w),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1565C0).withAlpha(15),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: const Color(0xFF1565C0).withAlpha(60),
                    ),
                  ),
                  child: Text(
                    '🔒 Director users have read-only access to all branches and all existing reports/data.\n\nDirectors cannot create, edit, delete, approve, amend, or submit any data.',
                    style: GoogleFonts.inter(
                      fontSize: 9.5.sp,
                      color: const Color(0xFF1565C0),
                    ),
                  ),
                ),
                SizedBox(height: 1.5.h),
                _buildField(
                  usernameCtrl,
                  'Director Username *',
                  'e.g. DIRECTORX',
                ),
                SizedBox(height: 1.h),
                _buildField(
                  fullNameCtrl,
                  'Director Full Name',
                  'e.g. John Director',
                ),
                SizedBox(height: 1.h),
                _buildPasswordField(
                  passCtrl,
                  'Password *',
                  showPass,
                  () => setDialogState(() => showPass = !showPass),
                ),
                SizedBox(height: 1.h),
                _buildPasswordField(
                  confirmPassCtrl,
                  'Confirm Password *',
                  showConfirmPass,
                  () =>
                      setDialogState(() => showConfirmPass = !showConfirmPass),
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
                backgroundColor: const Color(0xFF1565C0),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              onPressed: saving
                  ? null
                  : () async {
                      final username = usernameCtrl.text.trim();
                      final fullName = fullNameCtrl.text.trim();
                      final pass = passCtrl.text.trim();
                      final confirm = confirmPassCtrl.text.trim();

                      if (username.isEmpty) {
                        setDialogState(() {
                          dialogError = 'Username is required.';
                        });
                        return;
                      }
                      if (pass.isEmpty) {
                        setDialogState(() {
                          dialogError = 'Password is required.';
                        });
                        return;
                      }
                      if (pass.length < 4) {
                        setDialogState(() {
                          dialogError =
                              'Password must be at least 4 characters.';
                        });
                        return;
                      }
                      if (pass != confirm) {
                        setDialogState(() {
                          dialogError = 'Passwords do not match.';
                        });
                        return;
                      }

                      setDialogState(() {
                        saving = true;
                        dialogError = null;
                      });

                      final result = await SupabaseService.instance
                          .createDirectorUser(
                            username: username,
                            fullName: fullName,
                            password: pass,
                          );

                      if (!ctx.mounted) return;

                      if (result['success'] == true) {
                        Navigator.pop(ctx);
                        final dirUsername =
                            result['director_username']?.toString() ??
                            username.toUpperCase();
                        final isUpdated = result['updated'] == true;
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                isUpdated
                                    ? 'Director user "$dirUsername" updated successfully.'
                                    : 'Director user "$dirUsername" created successfully.\n\nThis user has read-only access to all branches.',
                                style: GoogleFonts.inter(color: Colors.white),
                              ),
                              backgroundColor: const Color(0xFF1565C0),
                              duration: const Duration(seconds: 5),
                            ),
                          );
                        }
                      } else {
                        setDialogState(() {
                          saving = false;
                          dialogError =
                              result['error']?.toString() ??
                              'Failed to create director user.';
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
                      'Create Director',
                      style: GoogleFonts.inter(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  void _showCreateBranchDialog() {
    final nameCtrl = TextEditingController();
    final codeCtrl = TextEditingController();
    final mgrNameCtrl = TextEditingController();
    final mgrUserCtrl = TextEditingController();
    final mgrPassCtrl = TextEditingController();
    final excNameCtrl = TextEditingController();
    final excUserCtrl = TextEditingController();
    final excPassCtrl = TextEditingController();
    final excTeamCtrl = TextEditingController(text: 'Team A');
    bool saving = false;
    String? dialogError;
    bool showMgrPass = false;
    bool showExcPass = false;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: Text(
            'Create New Branch',
            style: GoogleFonts.inter(
              fontWeight: FontWeight.w700,
              fontSize: 16.sp,
              color: const Color(0xFFFF8C00),
            ),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _sectionHeader('Branch Information'),
                SizedBox(height: 0.8.h),
                _buildField(nameCtrl, 'Branch Name *', 'e.g. New City Branch'),
                SizedBox(height: 1.5.h),
                _buildField(codeCtrl, 'Branch Code / ID *', 'e.g. NEWCITY'),
                SizedBox(height: 2.h),
                _sectionHeader('Branch Manager Account (Optional)'),
                SizedBox(height: 0.5.h),
                Text(
                  'Creates a manager login that can immediately access this branch.',
                  style: GoogleFonts.inter(
                    fontSize: 9.5.sp,
                    color: Colors.grey[600],
                  ),
                ),
                SizedBox(height: 1.h),
                _buildField(
                  mgrNameCtrl,
                  'Manager Full Name',
                  'e.g. Abebe Bekele',
                ),
                SizedBox(height: 1.h),
                _buildField(mgrUserCtrl, 'Manager Username', 'e.g. ABEBEK'),
                SizedBox(height: 1.h),
                _buildPasswordField(
                  mgrPassCtrl,
                  'Manager Password',
                  showMgrPass,
                  () => setDialogState(() => showMgrPass = !showMgrPass),
                ),
                SizedBox(height: 2.h),
                _sectionHeader('Exception User Account (Optional)'),
                SizedBox(height: 0.5.h),
                Text(
                  'This employee gets special Incremental Deposit / IFB Deposit access in the Cumulative Report for this branch only.',
                  style: GoogleFonts.inter(
                    fontSize: 9.5.sp,
                    color: Colors.grey[600],
                  ),
                ),
                SizedBox(height: 1.h),
                _buildField(
                  excNameCtrl,
                  'Exception User Full Name',
                  'e.g. Sara Ahmed',
                ),
                SizedBox(height: 1.h),
                _buildField(excUserCtrl, 'Exception Username', 'e.g. SARAHN'),
                SizedBox(height: 1.h),
                _buildPasswordField(
                  excPassCtrl,
                  'Exception User Password',
                  showExcPass,
                  () => setDialogState(() => showExcPass = !showExcPass),
                ),
                SizedBox(height: 1.h),
                _buildField(
                  excTeamCtrl,
                  'Exception User Team',
                  'Team A or Team B',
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
                backgroundColor: const Color(0xFFFF8C00),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              onPressed: saving
                  ? null
                  : () async {
                      final name = nameCtrl.text.trim();
                      final code = codeCtrl.text.trim();
                      if (name.isEmpty || code.isEmpty) {
                        setDialogState(() {
                          dialogError =
                              'Branch Name and Branch Code are required.';
                        });
                        return;
                      }
                      final mgrFilled =
                          mgrNameCtrl.text.trim().isNotEmpty ||
                          mgrUserCtrl.text.trim().isNotEmpty ||
                          mgrPassCtrl.text.trim().isNotEmpty;
                      if (mgrFilled &&
                          (mgrNameCtrl.text.trim().isEmpty ||
                              mgrUserCtrl.text.trim().isEmpty ||
                              mgrPassCtrl.text.trim().isEmpty)) {
                        setDialogState(() {
                          dialogError =
                              'Please fill in all Manager fields (Name, Username, Password).';
                        });
                        return;
                      }
                      final excFilled =
                          excNameCtrl.text.trim().isNotEmpty ||
                          excUserCtrl.text.trim().isNotEmpty ||
                          excPassCtrl.text.trim().isNotEmpty;
                      if (excFilled &&
                          (excNameCtrl.text.trim().isEmpty ||
                              excUserCtrl.text.trim().isEmpty ||
                              excPassCtrl.text.trim().isEmpty)) {
                        setDialogState(() {
                          dialogError =
                              'Please fill in all Exception User fields (Name, Username, Password).';
                        });
                        return;
                      }
                      setDialogState(() {
                        saving = true;
                        dialogError = null;
                      });
                      final result = await SupabaseService.instance
                          .createBranch(
                            branchName: name,
                            branchCode: code,
                            managerFullName: mgrNameCtrl.text.trim().isEmpty
                                ? null
                                : mgrNameCtrl.text.trim(),
                            managerUsername: mgrUserCtrl.text.trim().isEmpty
                                ? null
                                : mgrUserCtrl.text.trim(),
                            managerPassword: mgrPassCtrl.text.trim().isEmpty
                                ? null
                                : mgrPassCtrl.text.trim(),
                            excUserFullName: excNameCtrl.text.trim().isEmpty
                                ? null
                                : excNameCtrl.text.trim(),
                            excUserUsername: excUserCtrl.text.trim().isEmpty
                                ? null
                                : excUserCtrl.text.trim(),
                            excUserPassword: excPassCtrl.text.trim().isEmpty
                                ? null
                                : excPassCtrl.text.trim(),
                            excUserTeam: excTeamCtrl.text.trim().isEmpty
                                ? 'Team A'
                                : excTeamCtrl.text.trim(),
                          );
                      if (!ctx.mounted) return;
                      if (result['success'] == true) {
                        Navigator.pop(ctx);
                        _loadData();
                        if (mounted) {
                          final mgrUser = result['manager_username']
                              ?.toString();
                          final excUser = result['exception_username']
                              ?.toString();
                          final details = StringBuffer(
                            'Branch "${result['branch_name']}" created!',
                          );
                          if (mgrUser != null && mgrUser.isNotEmpty) {
                            details.write('\nManager: $mgrUser');
                          }
                          if (excUser != null && excUser.isNotEmpty) {
                            details.write('\nException User: $excUser');
                          }
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                details.toString(),
                                style: GoogleFonts.inter(color: Colors.white),
                              ),
                              backgroundColor: Colors.green[700],
                              duration: const Duration(seconds: 5),
                            ),
                          );
                        }
                      } else {
                        setDialogState(() {
                          saving = false;
                          dialogError =
                              result['error']?.toString() ??
                              'Failed to create branch.';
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
                      'Create Branch',
                      style: GoogleFonts.inter(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  void _showEditBranchDialog(Map<String, dynamic> branch) {
    final nameCtrl = TextEditingController(
      text: branch['branch_name']?.toString() ?? '',
    );
    final codeCtrl = TextEditingController(
      text: branch['branch_code']?.toString() ?? '',
    );
    bool isActive = branch['is_active'] == true;
    bool saving = false;
    String? dialogError;
    final originalName = branch['branch_name']?.toString() ?? '';
    final mgrNameCtrl = TextEditingController();
    final excNameCtrl = TextEditingController();
    final excPassCtrl = TextEditingController();
    bool showExcPass = false;
    final mgrAddressCtrl = TextEditingController(
      text: branch['manager_address']?.toString() ?? '',
    );
    final mgrPhoneCtrl = TextEditingController(
      text: branch['manager_phone']?.toString() ?? '',
    );
    final mgrEmailCtrl = TextEditingController(
      text: branch['manager_email']?.toString() ?? '',
    );
    final isSuperAdmin =
        SupabaseService.instance.currentUser?.isSuperAdmin ?? false;

    if (isSuperAdmin) {
      final mgrName = branch['manager_full_name']?.toString() ?? '';
      mgrNameCtrl.text = mgrName;
      final eu = _exceptionUsers.firstWhere(
        (e) => e['branch_name'] == originalName,
        orElse: () => {},
      );
      if (eu.isNotEmpty) {
        excNameCtrl.text = eu['exception_full_name']?.toString() ?? '';
      }
    }

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: Text(
            'Edit Branch',
            style: GoogleFonts.inter(
              fontWeight: FontWeight.w700,
              fontSize: 16.sp,
              color: const Color(0xFFFF8C00),
            ),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildField(nameCtrl, 'Branch Name *', ''),
                SizedBox(height: 1.5.h),
                _buildField(codeCtrl, 'Branch Code / ID', ''),
                SizedBox(height: 1.5.h),
                Row(
                  children: [
                    Switch(
                      value: isActive,
                      activeThumbColor: const Color(0xFFFF8C00),
                      onChanged: (v) => setDialogState(() => isActive = v),
                    ),
                    SizedBox(width: 2.w),
                    Text(
                      isActive ? 'Active' : 'Inactive',
                      style: GoogleFonts.inter(
                        fontSize: 11.sp,
                        color: isActive ? Colors.green[700] : Colors.red[600],
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                if (isSuperAdmin) ...[
                  SizedBox(height: 2.h),
                  _sectionHeader('Branch Manager'),
                  SizedBox(height: 1.h),
                  _buildField(
                    mgrNameCtrl,
                    'Manager Full Name',
                    'Leave blank to keep unchanged',
                  ),
                  SizedBox(height: 2.h),
                  _sectionHeader('Manager Contact Info'),
                  SizedBox(height: 0.5.h),
                  Text(
                    'Displayed at the bottom of every letter for this branch.',
                    style: GoogleFonts.inter(
                      fontSize: 9.5.sp,
                      color: Colors.grey[600],
                    ),
                  ),
                  SizedBox(height: 1.h),
                  _buildField(
                    mgrAddressCtrl,
                    'Manager Address',
                    'e.g. Arsi Negele Branch, Arsi Negele',
                  ),
                  SizedBox(height: 1.h),
                  _buildField(
                    mgrPhoneCtrl,
                    'Manager Phone / Contact',
                    'e.g. +251 911 123456',
                  ),
                  SizedBox(height: 1.h),
                  _buildField(
                    mgrEmailCtrl,
                    'Manager Email',
                    'e.g. manager@awashbank.com',
                  ),
                  SizedBox(height: 2.h),
                  _sectionHeader('Exception User'),
                  SizedBox(height: 1.h),
                  _buildField(
                    excNameCtrl,
                    'Exception User Full Name',
                    'Leave blank to keep unchanged',
                  ),
                  SizedBox(height: 1.h),
                  _buildPasswordField(
                    excPassCtrl,
                    'Exception User New Password',
                    showExcPass,
                    () => setDialogState(() => showExcPass = !showExcPass),
                  ),
                  SizedBox(height: 0.5.h),
                  Text(
                    'Leave password blank to keep unchanged.',
                    style: GoogleFonts.inter(
                      fontSize: 9.sp,
                      color: Colors.grey[500],
                    ),
                  ),
                ],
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
                backgroundColor: const Color(0xFFFF8C00),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              onPressed: saving
                  ? null
                  : () async {
                      final newName = nameCtrl.text.trim();
                      if (newName.isEmpty) {
                        setDialogState(() {
                          dialogError = 'Branch Name is required.';
                        });
                        return;
                      }
                      setDialogState(() {
                        saving = true;
                        dialogError = null;
                      });
                      final result = await SupabaseService.instance
                          .updateBranch(
                            currentBranchName: originalName,
                            newBranchName: newName != originalName
                                ? newName
                                : null,
                            branchCode: codeCtrl.text.trim().isEmpty
                                ? null
                                : codeCtrl.text.trim(),
                            isActive: isActive,
                          );
                      if (!ctx.mounted) return;
                      if (result['success'] != true) {
                        setDialogState(() {
                          saving = false;
                          dialogError =
                              result['error']?.toString() ??
                              'Failed to update branch.';
                        });
                        return;
                      }
                      if (isSuperAdmin) {
                        final mgrName = mgrNameCtrl.text.trim();
                        final exName = excNameCtrl.text.trim();
                        final exPass = excPassCtrl.text.trim();
                        if (mgrName.isNotEmpty ||
                            exName.isNotEmpty ||
                            exPass.isNotEmpty) {
                          final personnelResult = await SupabaseService.instance
                              .updateBranchManagerAndException(
                                branchName: newName.isNotEmpty
                                    ? newName
                                    : originalName,
                                newManagerFullName: mgrName.isNotEmpty
                                    ? mgrName
                                    : null,
                                exceptionUserFullName: exName.isNotEmpty
                                    ? exName
                                    : null,
                                exceptionUserNewPassword: exPass.isNotEmpty
                                    ? exPass
                                    : null,
                              );
                          if (!ctx.mounted) return;
                          if (personnelResult['success'] != true) {
                            setDialogState(() {
                              saving = false;
                              dialogError =
                                  personnelResult['error']?.toString() ??
                                  'Branch updated but personnel changes failed.';
                            });
                            return;
                          }
                        }
                        final contactResult = await SupabaseService.instance
                            .updateBranchManagerContact(
                              branchName: newName.isNotEmpty
                                  ? newName
                                  : originalName,
                              managerAddress: mgrAddressCtrl.text.trim(),
                              managerPhone: mgrPhoneCtrl.text.trim(),
                              managerEmail: mgrEmailCtrl.text.trim(),
                            );
                        if (!ctx.mounted) return;
                        if (contactResult['success'] != true) {
                          setDialogState(() {
                            saving = false;
                            dialogError =
                                contactResult['error']?.toString() ??
                                'Branch updated but contact info save failed.';
                          });
                          return;
                        }
                      }
                      if (!ctx.mounted) return;
                      Navigator.pop(ctx);
                      _loadData();
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              'Branch updated successfully.',
                              style: GoogleFonts.inter(color: Colors.white),
                            ),
                            backgroundColor: Colors.green[700],
                          ),
                        );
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
        ),
      ),
    );
  }

  void _showSetExceptionUserDialog(String branchName) {
    final usernameCtrl = TextEditingController();
    final fullNameCtrl = TextEditingController();
    bool saving = false;
    String? dialogError;

    final existing = _exceptionUsers.firstWhere(
      (e) => e['branch_name'] == branchName,
      orElse: () => {},
    );
    if (existing.isNotEmpty) {
      usernameCtrl.text = existing['exception_username']?.toString() ?? '';
      fullNameCtrl.text = existing['exception_full_name']?.toString() ?? '';
    }

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: Text(
            'Set Exception User',
            style: GoogleFonts.inter(
              fontWeight: FontWeight.w700,
              fontSize: 16.sp,
              color: const Color(0xFFFF8C00),
            ),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Branch: $branchName',
                  style: GoogleFonts.inter(
                    fontWeight: FontWeight.w600,
                    fontSize: 11.sp,
                    color: Colors.grey[700],
                  ),
                ),
                SizedBox(height: 1.h),
                Text(
                  'This employee will have special Incremental Deposit / IFB Deposit access in the Cumulative Report for this branch only.',
                  style: GoogleFonts.inter(
                    fontSize: 9.5.sp,
                    color: Colors.grey[600],
                  ),
                ),
                SizedBox(height: 1.5.h),
                _buildField(
                  usernameCtrl,
                  'Exception Username *',
                  'e.g. EMPXYZ',
                ),
                SizedBox(height: 1.h),
                _buildField(
                  fullNameCtrl,
                  'Exception User Full Name',
                  'e.g. John Doe',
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
                backgroundColor: const Color(0xFFFF8C00),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              onPressed: saving
                  ? null
                  : () async {
                      final username = usernameCtrl.text.trim();
                      if (username.isEmpty) {
                        setDialogState(() {
                          dialogError = 'Username is required.';
                        });
                        return;
                      }
                      setDialogState(() {
                        saving = true;
                        dialogError = null;
                      });
                      final result = await SupabaseService.instance
                          .setBranchExceptionUser(
                            branchName: branchName,
                            exceptionUsername: username,
                            exceptionFullName: fullNameCtrl.text.trim(),
                          );
                      if (!ctx.mounted) return;
                      if (result['success'] == true) {
                        Navigator.pop(ctx);
                        _loadData();
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                'Exception user set to $username for $branchName.',
                                style: GoogleFonts.inter(color: Colors.white),
                              ),
                              backgroundColor: Colors.green[700],
                            ),
                          );
                        }
                      } else {
                        setDialogState(() {
                          saving = false;
                          dialogError =
                              result['error']?.toString() ??
                              'Failed to set exception user.';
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
                color: Color(0xFFFF8C00),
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
                color: Color(0xFFFF8C00),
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
        color: const Color(0xFFFF8C00).withAlpha(20),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        title,
        style: GoogleFonts.inter(
          fontSize: 10.5.sp,
          fontWeight: FontWeight.w700,
          color: const Color(0xFFFF8C00),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F5),
      appBar: AppBar(
        backgroundColor: const Color(0xFFFF8C00),
        elevation: 0,
        title: Text(
          'Branch Management',
          style: GoogleFonts.inter(
            color: Colors.white,
            fontWeight: FontWeight.w700,
            fontSize: 15.sp,
          ),
        ),
        iconTheme: const IconThemeData(color: Colors.white),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded, color: Colors.white),
            onPressed: _loadData,
            tooltip: 'Refresh',
          ),
        ],
        bottom: _isHussienh
            ? TabBar(
                controller: _tabController,
                indicatorColor: Colors.white,
                labelColor: Colors.white,
                unselectedLabelColor: Colors.white.withAlpha(180),
                labelStyle: GoogleFonts.inter(
                  fontWeight: FontWeight.w700,
                  fontSize: 11.sp,
                ),
                tabs: const [
                  Tab(text: 'Branches'),
                  Tab(text: 'Area Managers'),
                ],
              )
            : null,
      ),
      floatingActionButton: _isHussienh
          ? null
          : FloatingActionButton.extended(
              backgroundColor: const Color(0xFFFF8C00),
              onPressed: _showCreateBranchDialog,
              icon: const Icon(Icons.add_business_rounded, color: Colors.white),
              label: Text(
                'New Branch',
                style: GoogleFonts.inter(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                  fontSize: 11.sp,
                ),
              ),
            ),
      body: _isHussienh
          ? TabBarView(
              controller: _tabController,
              children: [
                _buildBranchesTab(),
                const AreaManagerManagementScreen(),
              ],
            )
          : _buildBranchesTab(),
    );
  }

  Widget _buildBranchesTab() {
    if (_loading) {
      return const Center(
        child: CircularProgressIndicator(color: Color(0xFFFF8C00)),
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
                backgroundColor: const Color(0xFFFF8C00),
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
    if (_branches.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.business_outlined, size: 48, color: Colors.grey[400]),
            SizedBox(height: 1.h),
            Text(
              'No branches found.\nTap + to create the first branch.',
              style: GoogleFonts.inter(
                color: Colors.grey[500],
                fontSize: 11.sp,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      );
    }
    return Column(
      children: [
        if (SupabaseService.instance.currentUser?.isSuperAdmin == true)
          Padding(
            padding: EdgeInsets.fromLTRB(3.w, 2.h, 3.w, 0),
            child: Column(
              children: [
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: _showCreateDirectorUserDialog,
                    icon: const Icon(
                      Icons.admin_panel_settings_rounded,
                      size: 18,
                      color: Color(0xFF1565C0),
                    ),
                    label: Text(
                      'Create Special Director User',
                      style: GoogleFonts.inter(
                        fontSize: 11.sp,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF1565C0),
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(
                        color: Color(0xFF1565C0),
                        width: 1.5,
                      ),
                      padding: EdgeInsets.symmetric(vertical: 1.2.h),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                ),
                SizedBox(height: 1.h),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: _showCreateBranchDialog,
                    icon: const Icon(
                      Icons.add_business_rounded,
                      size: 18,
                      color: Colors.white,
                    ),
                    label: Text(
                      'New Branch',
                      style: GoogleFonts.inter(
                        fontSize: 11.sp,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFFF8C00),
                      padding: EdgeInsets.symmetric(vertical: 1.2.h),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        Expanded(
          child: ListView.builder(
            padding: EdgeInsets.fromLTRB(3.w, 2.h, 3.w, 12.h),
            itemCount: _branches.length,
            itemBuilder: (context, index) {
              final branch = _branches[index];
              final branchName = branch['branch_name']?.toString() ?? '';
              final branchCode = branch['branch_code']?.toString() ?? '';
              final isActive = branch['is_active'] == true;
              final exUser = _getExceptionUser(branchName);

              return Card(
                margin: EdgeInsets.only(bottom: 1.5.h),
                elevation: 2,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(
                    color: isActive
                        ? const Color(0xFFFF8C00).withAlpha(60)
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
                              isActive ? 'Active' : 'Inactive',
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
                          if (branchCode.isNotEmpty)
                            Container(
                              padding: EdgeInsets.symmetric(
                                horizontal: 2.w,
                                vertical: 0.4.h,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFF8C00).withAlpha(20),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                branchCode,
                                style: GoogleFonts.inter(
                                  fontSize: 9.sp,
                                  fontWeight: FontWeight.w700,
                                  color: const Color(0xFFFF8C00),
                                ),
                              ),
                            ),
                          const Spacer(),
                          PopupMenuButton<String>(
                            icon: const Icon(
                              Icons.more_vert_rounded,
                              color: Color(0xFFFF8C00),
                            ),
                            onSelected: (value) {
                              if (value == 'edit') {
                                _showEditBranchDialog(branch);
                              } else if (value == 'exception') {
                                _showSetExceptionUserDialog(branchName);
                              } else if (value == 'toggle') {
                                _toggleBranchActive(branchName, !isActive);
                              } else if (value == 'reset_mgr_pass') {
                                _showResetPasswordDialog(
                                  branchName,
                                  isManager: true,
                                );
                              } else if (value == 'reset_exc_pass') {
                                _showResetPasswordDialog(
                                  branchName,
                                  isManager: false,
                                );
                              } else if (value == 'delete') {
                                _showDeleteBranchDialog(branchName);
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
                                      color: Color(0xFFFF8C00),
                                    ),
                                    SizedBox(width: 2.w),
                                    Text(
                                      'Edit Branch',
                                      style: GoogleFonts.inter(fontSize: 11.sp),
                                    ),
                                  ],
                                ),
                              ),
                              PopupMenuItem(
                                value: 'exception',
                                child: Row(
                                  children: [
                                    const Icon(
                                      Icons.person_pin_outlined,
                                      size: 18,
                                      color: Color(0xFFFF8C00),
                                    ),
                                    SizedBox(width: 2.w),
                                    Text(
                                      'Set Exception User',
                                      style: GoogleFonts.inter(fontSize: 11.sp),
                                    ),
                                  ],
                                ),
                              ),
                              PopupMenuItem(
                                value: 'reset_mgr_pass',
                                child: Row(
                                  children: [
                                    const Icon(
                                      Icons.lock_reset_outlined,
                                      size: 18,
                                      color: Color(0xFF1565C0),
                                    ),
                                    SizedBox(width: 2.w),
                                    Text(
                                      'Reset Manager Password',
                                      style: GoogleFonts.inter(
                                        fontSize: 11.sp,
                                        color: const Color(0xFF1565C0),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              PopupMenuItem(
                                value: 'reset_exc_pass',
                                child: Row(
                                  children: [
                                    const Icon(
                                      Icons.manage_accounts_outlined,
                                      size: 18,
                                      color: Color(0xFF6A1B9A),
                                    ),
                                    SizedBox(width: 2.w),
                                    Text(
                                      'Reset Exception User Password',
                                      style: GoogleFonts.inter(
                                        fontSize: 11.sp,
                                        color: const Color(0xFF6A1B9A),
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
                                      isActive ? 'Deactivate' : 'Activate',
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
                                      'Delete Branch',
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
                        branchName,
                        style: GoogleFonts.inter(
                          fontWeight: FontWeight.w700,
                          fontSize: 13.sp,
                          color: const Color(0xFF1A1A2E),
                        ),
                        overflow: TextOverflow.ellipsis,
                        maxLines: 2,
                      ),
                      SizedBox(height: 0.8.h),
                      Row(
                        children: [
                          Icon(
                            Icons.person_pin_outlined,
                            size: 14,
                            color: Colors.grey[500],
                          ),
                          SizedBox(width: 1.w),
                          Expanded(
                            child: Text(
                              'Exception User: $exUser',
                              style: GoogleFonts.inter(
                                fontSize: 9.5.sp,
                                color: Colors.grey[600],
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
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

  Future<void> _toggleBranchActive(String branchName, bool newActive) async {
    final result = await SupabaseService.instance.updateBranch(
      currentBranchName: branchName,
      isActive: newActive,
    );
    if (result['success'] == true) {
      _loadData();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              newActive ? '$branchName activated.' : '$branchName deactivated.',
              style: GoogleFonts.inter(color: Colors.white),
            ),
            backgroundColor: newActive ? Colors.green[700] : Colors.orange[700],
          ),
        );
      }
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              result['error']?.toString() ?? 'Operation failed.',
              style: GoogleFonts.inter(color: Colors.white),
            ),
            backgroundColor: Colors.red[700],
          ),
        );
      }
    }
  }

  void _showDeleteBranchDialog(String branchName) {
    final confirmCtrl = TextEditingController();
    bool deleting = false;
    String? dialogError;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: Row(
            children: [
              Icon(Icons.warning_rounded, color: Colors.red[700], size: 24),
              SizedBox(width: 2.w),
              Expanded(
                child: Text(
                  'Delete Branch',
                  style: GoogleFonts.inter(
                    fontWeight: FontWeight.w700,
                    fontSize: 15.sp,
                    color: Colors.red[700],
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
                  padding: EdgeInsets.all(3.w),
                  decoration: BoxDecoration(
                    color: Colors.red[50],
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.red[200]!),
                  ),
                  child: Text(
                    '⚠️ This action is PERMANENT and cannot be undone.\n\nDeleting "$branchName" will remove:\n• All branch letters and recipients\n• All employee activity logs\n• All mapping requests\n• The exception user assignment\n• All branch staff accounts (deactivated)\n\nType the branch name below to confirm:',
                    style: GoogleFonts.inter(
                      fontSize: 10.sp,
                      color: Colors.red[800],
                    ),
                  ),
                ),
                SizedBox(height: 1.5.h),
                _buildField(
                  confirmCtrl,
                  'Type branch name to confirm *',
                  branchName,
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
                      if (confirmCtrl.text.trim() != branchName) {
                        setDialogState(() {
                          dialogError =
                              'Branch name does not match. Please type exactly: $branchName';
                        });
                        return;
                      }
                      setDialogState(() {
                        deleting = true;
                        dialogError = null;
                      });
                      final result = await SupabaseService.instance
                          .deleteBranch(branchName);
                      if (!ctx.mounted) return;
                      if (result['success'] == true) {
                        Navigator.pop(ctx);
                        _loadData();
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                'Branch "$branchName" has been permanently deleted.',
                                style: GoogleFonts.inter(color: Colors.white),
                              ),
                              backgroundColor: Colors.red[700],
                              duration: const Duration(seconds: 5),
                            ),
                          );
                        }
                      } else {
                        setDialogState(() {
                          deleting = false;
                          dialogError =
                              result['error']?.toString() ??
                              'Failed to delete branch.';
                        });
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
                      'Delete Permanently',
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

  void _showResetPasswordDialog(String branchName, {required bool isManager}) {
    final passCtrl = TextEditingController();
    final confirmPassCtrl = TextEditingController();
    bool saving = false;
    String? dialogError;
    bool showPass = false;
    bool showConfirmPass = false;

    final title = isManager
        ? 'Reset Manager Password'
        : 'Reset Exception User Password';
    final subtitle = isManager
        ? 'Sets a new password for the Branch Manager of "$branchName".'
        : 'Sets a new password for the Exception User of "$branchName".';

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: Row(
            children: [
              Icon(
                Icons.lock_reset_outlined,
                color: isManager
                    ? const Color(0xFF1565C0)
                    : const Color(0xFF6A1B9A),
                size: 22,
              ),
              SizedBox(width: 2.w),
              Expanded(
                child: Text(
                  title,
                  style: GoogleFonts.inter(
                    fontWeight: FontWeight.w700,
                    fontSize: 14.sp,
                    color: isManager
                        ? const Color(0xFF1565C0)
                        : const Color(0xFF6A1B9A),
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
                Text(
                  subtitle,
                  style: GoogleFonts.inter(
                    fontSize: 10.sp,
                    color: Colors.grey[600],
                  ),
                ),
                SizedBox(height: 0.5.h),
                Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: 2.w,
                    vertical: 0.8.h,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.amber[50],
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: Colors.amber[300]!),
                  ),
                  child: Text(
                    '🔒 The new password takes effect immediately. The current session will be invalidated.',
                    style: GoogleFonts.inter(
                      fontSize: 9.sp,
                      color: Colors.amber[900],
                    ),
                  ),
                ),
                SizedBox(height: 1.5.h),
                _buildPasswordField(
                  passCtrl,
                  'New Password *',
                  showPass,
                  () => setDialogState(() => showPass = !showPass),
                ),
                SizedBox(height: 1.h),
                _buildPasswordField(
                  confirmPassCtrl,
                  'Confirm New Password *',
                  showConfirmPass,
                  () =>
                      setDialogState(() => showConfirmPass = !showConfirmPass),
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
                backgroundColor: isManager
                    ? const Color(0xFF1565C0)
                    : const Color(0xFF6A1B9A),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              onPressed: saving
                  ? null
                  : () async {
                      final pass = passCtrl.text.trim();
                      final confirm = confirmPassCtrl.text.trim();
                      if (pass.isEmpty) {
                        setDialogState(() {
                          dialogError = 'Password is required.';
                        });
                        return;
                      }
                      if (pass.length < 4) {
                        setDialogState(() {
                          dialogError =
                              'Password must be at least 4 characters.';
                        });
                        return;
                      }
                      if (pass != confirm) {
                        setDialogState(() {
                          dialogError = 'Passwords do not match.';
                        });
                        return;
                      }
                      setDialogState(() {
                        saving = true;
                        dialogError = null;
                      });
                      final result = isManager
                          ? await SupabaseService.instance.resetManagerPassword(
                              branchName: branchName,
                              newPassword: pass,
                            )
                          : await SupabaseService.instance
                                .resetExceptionUserPassword(
                                  branchName: branchName,
                                  newPassword: pass,
                                );
                      if (!ctx.mounted) return;
                      if (result['success'] == true) {
                        Navigator.pop(ctx);
                        final who = isManager
                            ? (result['manager_username']?.toString() ??
                                  'Manager')
                            : (result['exception_username']?.toString() ??
                                  'Exception User');
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                'Password for $who has been reset successfully. Old password no longer works.',
                                style: GoogleFonts.inter(color: Colors.white),
                              ),
                              backgroundColor: Colors.green[700],
                              duration: const Duration(seconds: 5),
                            ),
                          );
                        }
                      } else {
                        setDialogState(() {
                          saving = false;
                          dialogError =
                              result['error']?.toString() ??
                              'Failed to reset password.';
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
                      'Set New Password',
                      style: GoogleFonts.inter(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
