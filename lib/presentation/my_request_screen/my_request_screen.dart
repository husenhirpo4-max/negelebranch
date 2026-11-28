import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../routes/app_routes.dart';
import '../../services/supabase_service.dart';
import '../../theme/app_theme.dart';

/// My Request screen — employees can submit General, Loan, and Leave requests.
/// Branch Managers see Employee Inbox tab for their branch's requests.
class MyRequestScreen extends StatefulWidget {
  const MyRequestScreen({super.key});

  @override
  State<MyRequestScreen> createState() => _MyRequestScreenState();
}

class _MyRequestScreenState extends State<MyRequestScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  bool _isLoading = false;

  // Data
  List<Map<String, dynamic>> _myRequests = [];
  List<Map<String, dynamic>> _myLoanRequests = [];
  List<Map<String, dynamic>> _myLeaveRequests = [];
  List<Map<String, dynamic>> _employeeInbox = [];

  StaffUser? get _user => SupabaseService.instance.currentUser;
  bool get _isManager =>
      (_user?.isManager ?? false) || (_user?.isSuperAdmin ?? false);
  bool get _isAreaManager => _user?.isAreaManager ?? false;

  int get _tabCount => _isManager
      ? 4
      : 4; // New Req, Loan, Leave, My History (+ Inbox for manager)

  @override
  void initState() {
    super.initState();
    if (_isAreaManager) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) context.go(AppRoutes.areaManagerRequestsScreen);
      });
      _tabController = TabController(length: 1, vsync: this);
      return;
    }
    _tabController = TabController(length: _isManager ? 5 : 4, vsync: this);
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
        SupabaseService.instance.getMyRequests(),
        SupabaseService.instance.getMyLoanRequests(),
        SupabaseService.instance.getMyLeaveRequests(),
        if (_isManager) SupabaseService.instance.getBranchEmployeeRequests(),
      ]);
      if (mounted) {
        setState(() {
          _myRequests = results[0];
          _myLoanRequests = results[1];
          _myLeaveRequests = results[2];
          if (_isManager && results.length > 3) _employeeInbox = results[3];
        });
      }
    } catch (_) {}
    if (mounted) setState(() => _isLoading = false);
  }

  @override
  Widget build(BuildContext context) {
    if (_isAreaManager) {
      return Scaffold(
        backgroundColor: AppTheme.backgroundLight,
        body: const Center(
          child: CircularProgressIndicator(color: AppTheme.primary),
        ),
      );
    }

    final tabs = _isManager
        ? const [
            Tab(text: 'General'),
            Tab(text: 'Loan'),
            Tab(text: 'Leave'),
            Tab(text: 'My History'),
            Tab(text: 'Inbox'),
          ]
        : const [
            Tab(text: 'General'),
            Tab(text: 'Loan'),
            Tab(text: 'Leave'),
            Tab(text: 'My History'),
          ];

    return Scaffold(
      backgroundColor: AppTheme.backgroundLight,
      appBar: AppBar(
        backgroundColor: AppTheme.primary,
        elevation: 0,
        leading: IconButton(
          onPressed: () => context.go(AppRoutes.homeScreen),
          icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
        ),
        title: Text(
          'My Request',
          style: const TextStyle(
            fontWeight: FontWeight.w700,
            color: Colors.white,
            fontSize: 18,
          ),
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
          unselectedLabelColor: Colors.white.withAlpha(180),
          labelStyle: const TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 11,
          ),
          isScrollable: true,
          tabs: tabs,
        ),
      ),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(color: AppTheme.primary),
            )
          : TabBarView(
              controller: _tabController,
              children: [
                _GeneralRequestTab(onSubmitted: _loadData),
                _LoanRequestTab(onSubmitted: _loadData),
                _LeaveRequestTab(onSubmitted: _loadData),
                _MyHistoryTab(
                  generalRequests: _myRequests,
                  loanRequests: _myLoanRequests,
                  leaveRequests: _myLeaveRequests,
                  onRefresh: _loadData,
                ),
                if (_isManager)
                  _EmployeeInboxTab(
                    requests: _employeeInbox,
                    onRefresh: _loadData,
                  ),
              ],
            ),
    );
  }
}

// ─── General Request Tab ──────────────────────────────────────────────────────
class _GeneralRequestTab extends StatefulWidget {
  final VoidCallback onSubmitted;
  const _GeneralRequestTab({required this.onSubmitted});

  @override
  State<_GeneralRequestTab> createState() => _GeneralRequestTabState();
}

class _GeneralRequestTabState extends State<_GeneralRequestTab> {
  final _formKey = GlobalKey<FormState>();
  final _detailsCtrl = TextEditingController();
  String? _selectedCategory;
  PlatformFile? _selectedFile;
  bool _isSubmitting = false;
  bool _isPickingFile = false;

  StaffUser? get _user => SupabaseService.instance.currentUser;
  bool get _isManager =>
      (_user?.isManager ?? false) || (_user?.isSuperAdmin ?? false);

  List<String> get _categories => _isManager
      ? ['Personal', 'HR', 'Credit', 'Audit', 'Other Operational']
      : ['Personal', 'Special Case'];

  @override
  void dispose() {
    _detailsCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickFile() async {
    if (_isPickingFile) return;
    setState(() => _isPickingFile = true);
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: [
          'jpg',
          'jpeg',
          'png',
          'pdf',
          'doc',
          'docx',
          'xls',
          'xlsx',
        ],
        withData: true,
      );
      if (result != null && result.files.isNotEmpty) {
        final file = result.files.first;
        if ((file.size) > 25 * 1024 * 1024) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('File exceeds 25 MB limit.'),
                backgroundColor: AppTheme.error,
              ),
            );
          }
        } else {
          setState(() => _selectedFile = file);
        }
      }
    } catch (_) {}
    if (mounted) setState(() => _isPickingFile = false);
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_selectedCategory == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please select a request type'),
          backgroundColor: AppTheme.error,
        ),
      );
      return;
    }
    setState(() => _isSubmitting = true);
    try {
      String? managerUsername;
      if (!_isManager) {
        managerUsername = await SupabaseService.instance
            .getBranchManagerUsername(_user?.branch ?? '');
      }
      String? uploadedFilePath, uploadedFileName, uploadedFileType;
      int? uploadedFileSize;
      if (_selectedFile != null) {
        final file = _selectedFile!;
        final fileBytes = file.bytes;
        if (fileBytes != null) {
          final uploadResult = await SupabaseService.instance.uploadRequestFile(
            fileBytes: fileBytes,
            fileName: file.name,
            fileExtension: file.extension ?? 'bin',
          );
          if (uploadResult != null) {
            uploadedFilePath = uploadResult['path'];
            uploadedFileName = file.name;
            uploadedFileSize = file.size;
            uploadedFileType = file.extension;
          }
        }
      }
      final errorMsg = await SupabaseService.instance.submitRequestWithFile(
        requestCategory: _selectedCategory!,
        requestDetails: _detailsCtrl.text.trim(),
        routedToManager: managerUsername,
        filePath: uploadedFilePath,
        fileName: uploadedFileName,
        fileSize: uploadedFileSize,
        fileType: uploadedFileType,
      );
      if (!mounted) return;
      if (errorMsg == null) {
        _detailsCtrl.clear();
        setState(() {
          _selectedCategory = null;
          _selectedFile = null;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Request submitted successfully.'),
            backgroundColor: AppTheme.success,
          ),
        );
        widget.onSubmitted();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(errorMsg), backgroundColor: AppTheme.error),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error: ${e.toString()}'),
            backgroundColor: AppTheme.error,
          ),
        );
      }
    }
    if (mounted) setState(() => _isSubmitting = false);
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _SectionCard(
              title: 'Request Type',
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _categories.map((cat) {
                  final isSelected = _selectedCategory == cat;
                  return GestureDetector(
                    onTap: () => setState(() => _selectedCategory = cat),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? AppTheme.primary
                            : Colors.grey.shade100,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: isSelected
                              ? AppTheme.primary
                              : Colors.grey.shade300,
                          width: isSelected ? 2 : 1,
                        ),
                      ),
                      child: Text(
                        cat,
                        style: TextStyle(
                          color: isSelected
                              ? Colors.white
                              : AppTheme.textPrimary,
                          fontWeight: isSelected
                              ? FontWeight.w700
                              : FontWeight.w400,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 12),
            _SectionCard(
              title: 'Request Details',
              child: TextFormField(
                controller: _detailsCtrl,
                maxLines: 4,
                decoration: const InputDecoration(
                  hintText: 'Describe your request...',
                  border: OutlineInputBorder(),
                ),
                validator: (v) => (v == null || v.trim().isEmpty)
                    ? 'Please enter request details'
                    : null,
              ),
            ),
            const SizedBox(height: 12),
            _SectionCard(
              title: 'Attachment (optional, max 25 MB)',
              child: _selectedFile == null
                  ? OutlinedButton.icon(
                      onPressed: _isPickingFile ? null : _pickFile,
                      icon: const Icon(Icons.attach_file_rounded),
                      label: Text(
                        _isPickingFile ? 'Selecting...' : 'Attach File',
                      ),
                    )
                  : _FileChip(
                      file: _selectedFile!,
                      onRemove: () => setState(() => _selectedFile = null),
                    ),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: FilledButton(
                onPressed: _isSubmitting ? null : _submit,
                style: FilledButton.styleFrom(
                  backgroundColor: AppTheme.primary,
                ),
                child: _isSubmitting
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text(
                        'Submit Request',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Loan Request Tab ─────────────────────────────────────────────────────────
class _LoanRequestTab extends StatefulWidget {
  final VoidCallback onSubmitted;
  const _LoanRequestTab({required this.onSubmitted});

  @override
  State<_LoanRequestTab> createState() => _LoanRequestTabState();
}

class _LoanRequestTabState extends State<_LoanRequestTab> {
  final _formKey = GlobalKey<FormState>();
  final _amountCtrl = TextEditingController();
  final _detailsCtrl = TextEditingController();
  final _guarantorCtrl = TextEditingController();
  final _monthlyRepaymentCtrl = TextEditingController();
  String? _selectedLoanType;
  PlatformFile? _selectedFile;
  bool _isSubmitting = false;
  bool _isPickingFile = false;

  static const List<String> _loanTypes = [
    'Housing Loan',
    'Car/Vehicle Loan',
    'Emergency Staff Loan',
  ];

  bool get _isEmergency => _selectedLoanType == 'Emergency Staff Loan';

  @override
  void dispose() {
    _amountCtrl.dispose();
    _detailsCtrl.dispose();
    _guarantorCtrl.dispose();
    _monthlyRepaymentCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickFile() async {
    if (_isPickingFile) return;
    setState(() => _isPickingFile = true);
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: [
          'jpg',
          'jpeg',
          'png',
          'pdf',
          'doc',
          'docx',
          'xls',
          'xlsx',
        ],
        withData: true,
      );
      if (result != null && result.files.isNotEmpty) {
        final file = result.files.first;
        if (file.size > 25 * 1024 * 1024) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('File exceeds 25 MB limit.'),
                backgroundColor: AppTheme.error,
              ),
            );
          }
        } else {
          setState(() => _selectedFile = file);
        }
      }
    } catch (_) {}
    if (mounted) setState(() => _isPickingFile = false);
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_selectedLoanType == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please select a loan type'),
          backgroundColor: AppTheme.error,
        ),
      );
      return;
    }
    setState(() => _isSubmitting = true);
    try {
      String? uploadedFilePath, uploadedFileName, uploadedFileType;
      int? uploadedFileSize;
      if (_selectedFile != null) {
        final file = _selectedFile!;
        final fileBytes = file.bytes;
        if (fileBytes != null) {
          final uploadResult = await SupabaseService.instance.uploadRequestFile(
            fileBytes: fileBytes,
            fileName: file.name,
            fileExtension: file.extension ?? 'bin',
          );
          if (uploadResult != null) {
            uploadedFilePath = uploadResult['path'];
            uploadedFileName = file.name;
            uploadedFileSize = file.size;
            uploadedFileType = file.extension;
          }
        }
      }
      final amount = double.tryParse(_amountCtrl.text.trim()) ?? 0;
      final monthlyRepayment = _isEmergency
          ? double.tryParse(_monthlyRepaymentCtrl.text.trim())
          : null;
      final errorMsg = await SupabaseService.instance.submitLoanRequest(
        loanType: _selectedLoanType!,
        loanAmount: amount,
        requestDetails: _detailsCtrl.text.trim().isEmpty
            ? null
            : _detailsCtrl.text.trim(),
        guarantor: _isEmergency ? _guarantorCtrl.text.trim() : null,
        monthlyRepaymentAmount: monthlyRepayment,
        filePath: uploadedFilePath,
        fileName: uploadedFileName,
        fileSize: uploadedFileSize,
        fileType: uploadedFileType,
      );
      if (!mounted) return;
      if (errorMsg == null) {
        _amountCtrl.clear();
        _detailsCtrl.clear();
        _guarantorCtrl.clear();
        _monthlyRepaymentCtrl.clear();
        setState(() {
          _selectedLoanType = null;
          _selectedFile = null;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Loan request submitted successfully.'),
            backgroundColor: AppTheme.success,
          ),
        );
        widget.onSubmitted();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(errorMsg), backgroundColor: AppTheme.error),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error: ${e.toString()}'),
            backgroundColor: AppTheme.error,
          ),
        );
      }
    }
    if (mounted) setState(() => _isSubmitting = false);
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _SectionCard(
              title: 'Loan Type',
              child: Column(
                children: _loanTypes.map((type) {
                  final isSelected = _selectedLoanType == type;
                  return GestureDetector(
                    onTap: () => setState(() => _selectedLoanType = type),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? AppTheme.primary.withAlpha(20)
                            : Colors.grey.shade50,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: isSelected
                              ? AppTheme.primary
                              : Colors.grey.shade300,
                          width: isSelected ? 2 : 1,
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            isSelected
                                ? Icons.radio_button_checked_rounded
                                : Icons.radio_button_unchecked_rounded,
                            color: isSelected ? AppTheme.primary : Colors.grey,
                            size: 20,
                          ),
                          const SizedBox(width: 10),
                          Text(
                            type,
                            style: TextStyle(
                              color: isSelected
                                  ? AppTheme.primary
                                  : AppTheme.textPrimary,
                              fontWeight: isSelected
                                  ? FontWeight.w700
                                  : FontWeight.w400,
                              fontSize: 14,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 12),
            _SectionCard(
              title: 'Loan Amount *',
              child: TextFormField(
                controller: _amountCtrl,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  hintText: 'Enter loan amount',
                  prefixText: 'ETB ',
                  border: OutlineInputBorder(),
                ),
                validator: (v) {
                  if (v == null || v.trim().isEmpty) {
                    return 'Loan amount is required';
                  }
                  if (double.tryParse(v.trim()) == null) {
                    return 'Enter a valid amount';
                  }
                  if ((double.tryParse(v.trim()) ?? 0) <= 0) {
                    return 'Amount must be greater than 0';
                  }
                  return null;
                },
              ),
            ),
            if (_isEmergency) ...[
              const SizedBox(height: 12),
              _SectionCard(
                title: 'Guarantor *',
                child: TextFormField(
                  controller: _guarantorCtrl,
                  decoration: const InputDecoration(
                    hintText: 'Enter guarantor name',
                    border: OutlineInputBorder(),
                  ),
                  validator: (v) =>
                      _isEmergency && (v == null || v.trim().isEmpty)
                      ? 'Guarantor is required for Emergency Staff Loan'
                      : null,
                ),
              ),
              const SizedBox(height: 12),
              _SectionCard(
                title: 'Monthly Repayment Amount *',
                child: TextFormField(
                  controller: _monthlyRepaymentCtrl,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    hintText: 'Enter monthly repayment amount',
                    prefixText: 'ETB ',
                    border: OutlineInputBorder(),
                  ),
                  validator: (v) {
                    if (!_isEmergency) return null;
                    if (v == null || v.trim().isEmpty) {
                      return 'Monthly repayment is required';
                    }
                    if (double.tryParse(v.trim()) == null) {
                      return 'Enter a valid amount';
                    }
                    return null;
                  },
                ),
              ),
            ],
            const SizedBox(height: 12),
            _SectionCard(
              title: 'Request Details (optional)',
              child: TextFormField(
                controller: _detailsCtrl,
                maxLines: 3,
                decoration: const InputDecoration(
                  hintText: 'Additional details about your loan request...',
                  border: OutlineInputBorder(),
                ),
              ),
            ),
            const SizedBox(height: 12),
            _SectionCard(
              title: 'Document (optional, max 25 MB)',
              child: _selectedFile == null
                  ? OutlinedButton.icon(
                      onPressed: _isPickingFile ? null : _pickFile,
                      icon: const Icon(Icons.attach_file_rounded),
                      label: Text(
                        _isPickingFile ? 'Selecting...' : 'Attach Document',
                      ),
                    )
                  : _FileChip(
                      file: _selectedFile!,
                      onRemove: () => setState(() => _selectedFile = null),
                    ),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: FilledButton(
                onPressed: _isSubmitting ? null : _submit,
                style: FilledButton.styleFrom(
                  backgroundColor: AppTheme.primary,
                ),
                child: _isSubmitting
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text(
                        'Submit Loan Request',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Leave Request Tab ────────────────────────────────────────────────────────
class _LeaveRequestTab extends StatefulWidget {
  final VoidCallback onSubmitted;
  const _LeaveRequestTab({required this.onSubmitted});

  @override
  State<_LeaveRequestTab> createState() => _LeaveRequestTabState();
}

class _LeaveRequestTabState extends State<_LeaveRequestTab> {
  final _formKey = GlobalKey<FormState>();
  final _detailsCtrl = TextEditingController();
  DateTime? _fromDate;
  DateTime? _toDate;
  PlatformFile? _selectedFile;
  bool _isSubmitting = false;
  bool _isPickingFile = false;

  int get _totalLeaveDays {
    if (_fromDate == null || _toDate == null) return 0;
    return _toDate!.difference(_fromDate!).inDays + 1;
  }

  @override
  void dispose() {
    _detailsCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDate({required bool isFrom}) async {
    final initial = isFrom
        ? (_fromDate ?? DateTime.now())
        : (_toDate ?? (_fromDate ?? DateTime.now()));
    final firstDate = isFrom ? DateTime.now() : (_fromDate ?? DateTime.now());
    final picked = await showDatePicker(
      context: context,
      initialDate: initial.isBefore(firstDate) ? firstDate : initial,
      firstDate: firstDate,
      lastDate: DateTime.now().add(const Duration(days: 365)),
      builder: (ctx, child) => Theme(
        data: Theme.of(
          ctx,
        ).copyWith(colorScheme: ColorScheme.light(primary: AppTheme.primary)),
        child: child!,
      ),
    );
    if (picked != null) {
      setState(() {
        if (isFrom) {
          _fromDate = picked;
          if (_toDate != null && _toDate!.isBefore(picked)) _toDate = null;
        } else {
          _toDate = picked;
        }
      });
    }
  }

  String _fmtDate(DateTime? d) {
    if (d == null) return 'Select Date';
    return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
  }

  Future<void> _pickFile() async {
    if (_isPickingFile) return;
    setState(() => _isPickingFile = true);
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: [
          'jpg',
          'jpeg',
          'png',
          'pdf',
          'doc',
          'docx',
          'xls',
          'xlsx',
        ],
        withData: true,
      );
      if (result != null && result.files.isNotEmpty) {
        final file = result.files.first;
        if (file.size > 25 * 1024 * 1024) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('File exceeds 25 MB limit.'),
                backgroundColor: AppTheme.error,
              ),
            );
          }
        } else {
          setState(() => _selectedFile = file);
        }
      }
    } catch (_) {}
    if (mounted) setState(() => _isPickingFile = false);
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_fromDate == null || _toDate == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please select From Date and To Date'),
          backgroundColor: AppTheme.error,
        ),
      );
      return;
    }
    if (_toDate!.isBefore(_fromDate!)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('To Date cannot be before From Date'),
          backgroundColor: AppTheme.error,
        ),
      );
      return;
    }
    setState(() => _isSubmitting = true);
    try {
      String? uploadedFilePath, uploadedFileName, uploadedFileType;
      int? uploadedFileSize;
      if (_selectedFile != null) {
        final file = _selectedFile!;
        final fileBytes = file.bytes;
        if (fileBytes != null) {
          final uploadResult = await SupabaseService.instance.uploadRequestFile(
            fileBytes: fileBytes,
            fileName: file.name,
            fileExtension: file.extension ?? 'bin',
          );
          if (uploadResult != null) {
            uploadedFilePath = uploadResult['path'];
            uploadedFileName = file.name;
            uploadedFileSize = file.size;
            uploadedFileType = file.extension;
          }
        }
      }
      final errorMsg = await SupabaseService.instance.submitLeaveRequest(
        fromDate: _fromDate!,
        toDate: _toDate!,
        totalLeaveDays: _totalLeaveDays,
        requestDetails: _detailsCtrl.text.trim().isEmpty
            ? null
            : _detailsCtrl.text.trim(),
        filePath: uploadedFilePath,
        fileName: uploadedFileName,
        fileSize: uploadedFileSize,
        fileType: uploadedFileType,
      );
      if (!mounted) return;
      if (errorMsg == null) {
        _detailsCtrl.clear();
        setState(() {
          _fromDate = null;
          _toDate = null;
          _selectedFile = null;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Leave request submitted successfully.'),
            backgroundColor: AppTheme.success,
          ),
        );
        widget.onSubmitted();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(errorMsg), backgroundColor: AppTheme.error),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error: ${e.toString()}'),
            backgroundColor: AppTheme.error,
          ),
        );
      }
    }
    if (mounted) setState(() => _isSubmitting = false);
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _SectionCard(
              title: 'Leave Dates',
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'From Date *',
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 13,
                              ),
                            ),
                            const SizedBox(height: 6),
                            OutlinedButton.icon(
                              onPressed: () => _pickDate(isFrom: true),
                              icon: const Icon(
                                Icons.calendar_today_rounded,
                                size: 16,
                              ),
                              label: Text(
                                _fmtDate(_fromDate),
                                style: const TextStyle(fontSize: 13),
                              ),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: _fromDate != null
                                    ? AppTheme.primary
                                    : Colors.grey,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'To Date *',
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 13,
                              ),
                            ),
                            const SizedBox(height: 6),
                            OutlinedButton.icon(
                              onPressed: () => _pickDate(isFrom: false),
                              icon: const Icon(
                                Icons.calendar_today_rounded,
                                size: 16,
                              ),
                              label: Text(
                                _fmtDate(_toDate),
                                style: const TextStyle(fontSize: 13),
                              ),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: _toDate != null
                                    ? AppTheme.primary
                                    : Colors.grey,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (_fromDate != null && _toDate != null) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: AppTheme.primary.withAlpha(20),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: AppTheme.primary.withAlpha(60),
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(
                            Icons.event_available_rounded,
                            color: AppTheme.primary,
                            size: 18,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'Total Leave Requested: $_totalLeaveDays day${_totalLeaveDays == 1 ? '' : 's'}',
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              color: AppTheme.primary,
                              fontSize: 14,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
            _SectionCard(
              title: 'Reason/Details (optional)',
              child: TextFormField(
                controller: _detailsCtrl,
                maxLines: 3,
                decoration: const InputDecoration(
                  hintText: 'Reason for leave...',
                  border: OutlineInputBorder(),
                ),
              ),
            ),
            const SizedBox(height: 12),
            _SectionCard(
              title: 'Document (optional, max 25 MB)',
              child: _selectedFile == null
                  ? OutlinedButton.icon(
                      onPressed: _isPickingFile ? null : _pickFile,
                      icon: const Icon(Icons.attach_file_rounded),
                      label: Text(
                        _isPickingFile ? 'Selecting...' : 'Attach Document',
                      ),
                    )
                  : _FileChip(
                      file: _selectedFile!,
                      onRemove: () => setState(() => _selectedFile = null),
                    ),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: FilledButton(
                onPressed: _isSubmitting ? null : _submit,
                style: FilledButton.styleFrom(
                  backgroundColor: AppTheme.primary,
                ),
                child: _isSubmitting
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text(
                        'Submit Leave Request',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── My History Tab ───────────────────────────────────────────────────────────
class _MyHistoryTab extends StatelessWidget {
  final List<Map<String, dynamic>> generalRequests;
  final List<Map<String, dynamic>> loanRequests;
  final List<Map<String, dynamic>> leaveRequests;
  final VoidCallback onRefresh;

  const _MyHistoryTab({
    required this.generalRequests,
    required this.loanRequests,
    required this.leaveRequests,
    required this.onRefresh,
  });

  @override
  Widget build(BuildContext context) {
    final allEmpty =
        generalRequests.isEmpty &&
        loanRequests.isEmpty &&
        leaveRequests.isEmpty;
    if (allEmpty) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.inbox_rounded, size: 48, color: Colors.grey),
            SizedBox(height: 12),
            Text(
              'No requests submitted yet.',
              style: TextStyle(color: Colors.grey),
            ),
          ],
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (loanRequests.isNotEmpty) ...[
          _SectionHeader(title: 'Loan Requests (${loanRequests.length})'),
          ...loanRequests.map((r) => _LoanRequestCard(request: r)),
          const SizedBox(height: 8),
        ],
        if (leaveRequests.isNotEmpty) ...[
          _SectionHeader(title: 'Leave Requests (${leaveRequests.length})'),
          ...leaveRequests.map((r) => _LeaveRequestCard(request: r)),
          const SizedBox(height: 8),
        ],
        if (generalRequests.isNotEmpty) ...[
          _SectionHeader(title: 'General Requests (${generalRequests.length})'),
          ...generalRequests.map((r) => _GeneralRequestCard(request: r)),
        ],
      ],
    );
  }
}

// ─── Employee Inbox Tab (Manager only) ───────────────────────────────────────
class _EmployeeInboxTab extends StatefulWidget {
  final List<Map<String, dynamic>> requests;
  final VoidCallback onRefresh;

  const _EmployeeInboxTab({required this.requests, required this.onRefresh});

  @override
  State<_EmployeeInboxTab> createState() => _EmployeeInboxTabState();
}

class _EmployeeInboxTabState extends State<_EmployeeInboxTab> {
  Future<void> _confirmDelete(
    BuildContext context,
    Map<String, dynamic> request,
  ) async {
    final requestId = request['id']?.toString() ?? '';
    final requesterName = request['requester_name']?.toString() ?? 'Employee';
    final category = request['request_category']?.toString() ?? 'Request';

    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Icon(Icons.warning_rounded, color: Colors.red[700], size: 22),
            const SizedBox(width: 8),
            const Expanded(
              child: Text(
                'Delete Request History',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
              ),
            ),
          ],
        ),
        content: Text(
          'Delete this employee request history?\n\n"$category" from $requesterName\n\nThis action cannot be undone.',
          style: const TextStyle(fontSize: 14),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red[700],
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text(
              'Delete',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );

    if (confirmed == true && requestId.isNotEmpty) {
      final error = await SupabaseService.instance.deleteStaffRequest(
        requestId,
      );
      if (!context.mounted) return;
      if (error == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Request history deleted successfully.'),
            backgroundColor: Colors.green,
          ),
        );
        widget.onRefresh();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error), backgroundColor: Colors.red[700]),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.requests.isEmpty) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.inbox_rounded, size: 48, color: Colors.grey),
            SizedBox(height: 12),
            Text('No employee requests.', style: TextStyle(color: Colors.grey)),
          ],
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: widget.requests.length,
      itemBuilder: (ctx, i) {
        final req = widget.requests[i];
        return Stack(
          children: [
            _GeneralRequestCard(
              request: req,
              isManagerView: true,
              onRefresh: widget.onRefresh,
            ),
            Positioned(
              top: 4,
              right: 4,
              child: IconButton(
                icon: Icon(
                  Icons.delete_outline_rounded,
                  color: Colors.red[400],
                  size: 20,
                ),
                tooltip: 'Delete request history',
                onPressed: () => _confirmDelete(context, req),
              ),
            ),
          ],
        );
      },
    );
  }
}

// ─── Request Cards ────────────────────────────────────────────────────────────
class _LoanRequestCard extends StatelessWidget {
  final Map<String, dynamic> request;
  const _LoanRequestCard({required this.request});

  @override
  Widget build(BuildContext context) {
    final status = request['status']?.toString() ?? 'Pending';
    final loanType = request['loan_type']?.toString() ?? '';
    final amount = request['loan_amount'];
    final createdAt = request['created_at']?.toString() ?? '';
    final rejectionReason = request['rejection_reason']?.toString() ?? '';
    final managerBy = request['manager_decision_by']?.toString() ?? '';

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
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
                  size: 18,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    loanType,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                    ),
                  ),
                ),
                _StatusBadge(status: status),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Amount: ETB ${amount?.toString() ?? '-'}',
              style: const TextStyle(fontSize: 13),
            ),
            if (request['guarantor'] != null &&
                request['guarantor'].toString().isNotEmpty)
              Text(
                'Guarantor: ${request['guarantor']}',
                style: const TextStyle(fontSize: 12, color: Colors.grey),
              ),
            if (request['monthly_repayment_amount'] != null)
              Text(
                'Monthly Repayment: ETB ${request['monthly_repayment_amount']}',
                style: const TextStyle(fontSize: 12, color: Colors.grey),
              ),
            if (createdAt.isNotEmpty)
              Text(
                'Submitted: ${_fmtDateTime(createdAt)}',
                style: const TextStyle(fontSize: 11, color: Colors.grey),
              ),
            if (status == 'Rejected' && rejectionReason.isNotEmpty) ...[
              const SizedBox(height: 6),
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
            if (status == 'Approved' && managerBy.isNotEmpty)
              Text(
                'Approved by: $managerBy',
                style: const TextStyle(fontSize: 11, color: Colors.green),
              ),
          ],
        ),
      ),
    );
  }
}

class _LeaveRequestCard extends StatelessWidget {
  final Map<String, dynamic> request;
  const _LeaveRequestCard({required this.request});

  @override
  Widget build(BuildContext context) {
    final status = request['status']?.toString() ?? 'Pending';
    final fromDate = request['from_date']?.toString() ?? '';
    final toDate = request['to_date']?.toString() ?? '';
    final totalDays = request['total_leave_days']?.toString() ?? '';
    final createdAt = request['created_at']?.toString() ?? '';
    final rejectionReason = request['rejection_reason']?.toString() ?? '';
    final managerBy = request['manager_decision_by']?.toString() ?? '';

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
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
                  size: 18,
                ),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Leave Request',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                  ),
                ),
                _StatusBadge(status: status),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'From: $fromDate  →  To: $toDate',
              style: const TextStyle(fontSize: 13),
            ),
            Text(
              'Total: $totalDays day${totalDays == '1' ? '' : 's'}',
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: Colors.teal,
              ),
            ),
            if (createdAt.isNotEmpty)
              Text(
                'Submitted: ${_fmtDateTime(createdAt)}',
                style: const TextStyle(fontSize: 11, color: Colors.grey),
              ),
            if (status == 'Rejected' && rejectionReason.isNotEmpty) ...[
              const SizedBox(height: 6),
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
            if (status == 'Approved' && managerBy.isNotEmpty)
              Text(
                'Approved by: $managerBy',
                style: const TextStyle(fontSize: 11, color: Colors.green),
              ),
          ],
        ),
      ),
    );
  }
}

class _GeneralRequestCard extends StatefulWidget {
  final Map<String, dynamic> request;
  final bool isManagerView;
  final VoidCallback? onRefresh;

  const _GeneralRequestCard({
    required this.request,
    this.isManagerView = false,
    this.onRefresh,
  });

  @override
  State<_GeneralRequestCard> createState() => _GeneralRequestCardState();
}

class _GeneralRequestCardState extends State<_GeneralRequestCard> {
  bool _isResponding = false;

  Future<void> _respond() async {
    final responseCtrl = TextEditingController();
    String selectedStatus = 'Under Review';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: const Text(
            'Respond to Request',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.request['requester_name']?.toString() ?? '',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                Text(
                  widget.request['request_category']?.toString() ?? '',
                  style: TextStyle(color: AppTheme.primary, fontSize: 12),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Status:',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  children:
                      ['Under Review', 'Forwarded', 'Resolved', 'Rejected']
                          .map(
                            (s) => ChoiceChip(
                              label: Text(
                                s,
                                style: const TextStyle(fontSize: 11),
                              ),
                              selected: selectedStatus == s,
                              onSelected: (_) => setS(() => selectedStatus = s),
                              selectedColor: s == 'Rejected'
                                  ? AppTheme.error
                                  : AppTheme.primary,
                              labelStyle: TextStyle(
                                color: selectedStatus == s
                                    ? Colors.white
                                    : AppTheme.textPrimary,
                              ),
                            ),
                          )
                          .toList(),
                ),
                const SizedBox(height: 12),
                Text(
                  selectedStatus == 'Rejected'
                      ? 'Rejection Reason (required):'
                      : 'Response:',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: responseCtrl,
                  maxLines: 3,
                  decoration: InputDecoration(
                    hintText: selectedStatus == 'Rejected'
                        ? 'Provide reason...'
                        : 'Write response...',
                    border: const OutlineInputBorder(),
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
                if (selectedStatus == 'Rejected' &&
                    responseCtrl.text.trim().isEmpty) {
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
              style: FilledButton.styleFrom(
                backgroundColor: selectedStatus == 'Rejected'
                    ? AppTheme.error
                    : AppTheme.primary,
              ),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    if (confirmed == true) {
      setState(() => _isResponding = true);
      final err = await SupabaseService.instance.respondToRequest(
        requestId: widget.request['id']?.toString() ?? '',
        responseText: '',
        newStatus: '',
        isAreaManagerResponding: false,
      );
      if (mounted) {
        setState(() => _isResponding = false);
        widget.onRefresh?.call();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final req = widget.request;
    final status = req['status']?.toString() ?? 'Submitted';
    final category = req['request_category']?.toString() ?? '';
    final details = req['request_details']?.toString() ?? '';
    final createdAt = req['created_at']?.toString() ?? '';
    final managerNote = req['manager_note']?.toString() ?? '';
    final hasFile = (req['file_path']?.toString() ?? '').isNotEmpty;

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.inbox_rounded, color: Colors.indigo, size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    category,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                    ),
                  ),
                ),
                _StatusBadge(status: status),
              ],
            ),
            if (widget.isManagerView) ...[
              const SizedBox(height: 4),
              Text(
                'From: ${req['requester_name'] ?? ''} (${req['requester_username'] ?? ''})',
                style: const TextStyle(fontSize: 12, color: Colors.grey),
              ),
            ],
            if (details.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(details, style: const TextStyle(fontSize: 13)),
            ],
            if (createdAt.isNotEmpty)
              Text(
                'Submitted: ${_fmtDateTime(createdAt)}',
                style: const TextStyle(fontSize: 11, color: Colors.grey),
              ),
            if (hasFile) ...[
              const SizedBox(height: 6),
              Row(
                children: [
                  const Icon(
                    Icons.attach_file_rounded,
                    size: 14,
                    color: Colors.grey,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    req['file_name']?.toString() ?? 'Attachment',
                    style: const TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                ],
              ),
            ],
            if (managerNote.isNotEmpty) ...[
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.blue.shade50,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'Manager: $managerNote',
                  style: const TextStyle(fontSize: 12),
                ),
              ),
            ],
            if (widget.isManagerView && status == 'Submitted') ...[
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (_isResponding)
                    const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  else
                    FilledButton.icon(
                      onPressed: _respond,
                      icon: const Icon(Icons.reply_rounded, size: 16),
                      label: const Text('Respond'),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppTheme.primary,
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

// ─── Shared Widgets ───────────────────────────────────────────────────────────
class _SectionCard extends StatelessWidget {
  final String title;
  final Widget child;
  const _SectionCard({required this.title, required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 13,
              color: AppTheme.textPrimary,
            ),
          ),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  const _SectionHeader({required this.title});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8, top: 4),
      child: Text(
        title,
        style: const TextStyle(
          fontWeight: FontWeight.w700,
          fontSize: 14,
          color: AppTheme.primary,
        ),
      ),
    );
  }
}

class _FileChip extends StatelessWidget {
  final PlatformFile file;
  final VoidCallback onRemove;
  const _FileChip({required this.file, required this.onRemove});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AppTheme.primary.withAlpha(15),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppTheme.primary.withAlpha(60)),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.attach_file_rounded,
            size: 16,
            color: AppTheme.primary,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              file.name,
              style: const TextStyle(fontSize: 12),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          IconButton(
            onPressed: onRemove,
            icon: const Icon(Icons.close_rounded, size: 16),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
          ),
        ],
      ),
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
