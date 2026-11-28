import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:file_picker/file_picker.dart';
import '../../services/supabase_service.dart';
import '../../theme/app_theme.dart';

// Conditional imports for file saving and URL launching
import 'info_doc_viewer_stub.dart'
    if (dart.library.js_interop) 'info_doc_viewer_web.dart'
    if (dart.library.io) 'info_doc_viewer_io.dart';

class InfoMenuScreen extends StatefulWidget {
  const InfoMenuScreen({super.key});

  @override
  State<InfoMenuScreen> createState() => _InfoMenuScreenState();
}

class _InfoMenuScreenState extends State<InfoMenuScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  bool _isLoading = false;
  List<Map<String, dynamic>> _documents = [];
  List<Map<String, dynamic>> _branchEmployees = [];
  String? _error;

  // Manager review filters
  String? _filterEmployeeUsername;
  String? _filterStaffId;
  DateTime? _filterFromDate;
  DateTime? _filterToDate;
  final _staffIdFilterCtrl = TextEditingController();

  // Preview mode: manager sees what employee sees
  bool _previewAsEmployee = false;
  String? _previewEmployeeUsername;

  final _currentUser = SupabaseService.instance.currentUser;

  bool get _isManager =>
      (_currentUser?.isManager ?? false) ||
      (_currentUser?.isSuperAdmin ?? false) ||
      (_currentUser?.isDirector ?? false);

  @override
  void initState() {
    super.initState();
    // Tabs: Documents | Upload | Preview (manager only)
    _tabController = TabController(length: _isManager ? 3 : 1, vsync: this);
    _loadData();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _staffIdFilterCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final docs = await SupabaseService.instance.getInfoDocuments(
        filterEmployeeUsername: _filterEmployeeUsername,
        filterStaffId: _filterStaffId,
        filterFromDate: _filterFromDate != null
            ? '${_filterFromDate!.year}-${_filterFromDate!.month.toString().padLeft(2, '0')}-${_filterFromDate!.day.toString().padLeft(2, '0')}'
            : null,
        filterToDate: _filterToDate != null
            ? '${_filterToDate!.year}-${_filterToDate!.month.toString().padLeft(2, '0')}-${_filterToDate!.day.toString().padLeft(2, '0')}'
            : null,
      );
      final emps = _isManager
          ? await SupabaseService.instance.getEmployeesForBranch()
          : <Map<String, dynamic>>[];
      if (mounted) {
        setState(() {
          _documents = docs;
          _branchEmployees = emps;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = 'Failed to load documents: $e';
          _isLoading = false;
        });
      }
    }
  }

  void _clearFilters() {
    setState(() {
      _filterEmployeeUsername = null;
      _filterStaffId = null;
      _filterFromDate = null;
      _filterToDate = null;
      _staffIdFilterCtrl.clear();
    });
    _loadData();
  }

  bool get _hasActiveFilters =>
      _filterEmployeeUsername != null ||
      (_filterStaffId != null && _filterStaffId!.isNotEmpty) ||
      _filterFromDate != null ||
      _filterToDate != null;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.backgroundLight,
      appBar: AppBar(
        backgroundColor: const Color(0xFF0A1628),
        title: Text(
          'Info',
          style: GoogleFonts.inter(
            color: Colors.white,
            fontWeight: FontWeight.w700,
            fontSize: 18,
          ),
        ),
        iconTheme: const IconThemeData(color: Colors.white),
        bottom: _isManager
            ? TabBar(
                controller: _tabController,
                indicatorColor: const Color(0xFFFF8C00),
                labelColor: const Color(0xFFFF8C00),
                unselectedLabelColor: Colors.white70,
                labelStyle: GoogleFonts.inter(
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                ),
                tabs: const [
                  Tab(
                    text: 'Documents',
                    icon: Icon(Icons.folder_rounded, size: 16),
                  ),
                  Tab(
                    text: 'Upload',
                    icon: Icon(Icons.upload_file_rounded, size: 16),
                  ),
                  Tab(
                    text: 'Preview',
                    icon: Icon(Icons.preview_rounded, size: 16),
                  ),
                ],
              )
            : null,
        actions: [
          if (_isManager && _hasActiveFilters)
            IconButton(
              icon: const Icon(
                Icons.filter_alt_off_rounded,
                color: Colors.orange,
              ),
              tooltip: 'Clear Filters',
              onPressed: _clearFilters,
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
          ? _buildError()
          : _isManager
          ? TabBarView(
              controller: _tabController,
              children: [
                _buildDocumentsTab(),
                _buildUploadTab(),
                _buildPreviewTab(),
              ],
            )
          : _buildEmployeeDocumentsView(),
    );
  }

  Widget _buildError() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.error_outline, color: AppTheme.error, size: 48),
          const SizedBox(height: 12),
          Text(
            _error!,
            style: GoogleFonts.inter(color: AppTheme.error),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 12),
          ElevatedButton(onPressed: _loadData, child: const Text('Retry')),
        ],
      ),
    );
  }

  // ── EMPLOYEE VIEW ─────────────────────────────────────────────────────────
  Widget _buildEmployeeDocumentsView() {
    final myDocs = _documents;
    final user = _currentUser;

    return Column(
      children: [
        // Employee info header
        if (user != null)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [const Color(0xFF0A1628), const Color(0xFF1A2E4A)],
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: Colors.white.withAlpha(30),
                        borderRadius: BorderRadius.circular(22),
                      ),
                      child: const Icon(
                        Icons.person_rounded,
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
                            user.fullName,
                            style: GoogleFonts.inter(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
                            ),
                          ),
                          Text(
                            '${user.username}${user.branch.isNotEmpty ? ' · ${user.branch}' : ''}',
                            style: GoogleFonts.inter(
                              color: Colors.white70,
                              fontSize: 12,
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
                        color: Colors.white.withAlpha(20),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.white30),
                      ),
                      child: Text(
                        '${myDocs.length} doc${myDocs.length != 1 ? 's' : ''}',
                        style: GoogleFonts.inter(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        Expanded(
          child: myDocs.isEmpty
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.folder_open_rounded,
                        size: 64,
                        color: Colors.grey.shade400,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'No documents available',
                        style: GoogleFonts.inter(
                          color: Colors.grey.shade600,
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Your manager will upload documents for you.',
                        textAlign: TextAlign.center,
                        style: GoogleFonts.inter(
                          color: Colors.grey.shade500,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _loadData,
                  child: ListView.builder(
                    padding: const EdgeInsets.all(12),
                    itemCount: myDocs.length,
                    itemBuilder: (context, index) =>
                        _buildDocumentCard(myDocs[index], canManage: false),
                  ),
                ),
        ),
      ],
    );
  }

  // ── MANAGER DOCUMENTS TAB ─────────────────────────────────────────────────
  Widget _buildDocumentsTab() {
    return Column(
      children: [
        _buildFilterBar(),
        Expanded(
          child: _documents.isEmpty
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.folder_open_rounded,
                        size: 64,
                        color: Colors.grey.shade400,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        _hasActiveFilters
                            ? 'No documents match the filters'
                            : 'No documents uploaded yet',
                        style: GoogleFonts.inter(
                          color: Colors.grey.shade600,
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 8),
                      if (!_hasActiveFilters)
                        Text(
                          'Use the Upload tab to add documents for your branch employees.',
                          textAlign: TextAlign.center,
                          style: GoogleFonts.inter(
                            color: Colors.grey.shade500,
                            fontSize: 13,
                          ),
                        ),
                      if (_hasActiveFilters)
                        TextButton.icon(
                          onPressed: _clearFilters,
                          icon: const Icon(Icons.filter_alt_off_rounded),
                          label: const Text('Clear Filters'),
                        ),
                    ],
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _loadData,
                  child: ListView.builder(
                    padding: const EdgeInsets.all(12),
                    itemCount: _documents.length,
                    itemBuilder: (context, index) =>
                        _buildDocumentCard(_documents[index], canManage: true),
                  ),
                ),
        ),
      ],
    );
  }

  // ── PREVIEW TAB (Manager sees what employee sees) ─────────────────────────
  Widget _buildPreviewTab() {
    return Column(
      children: [
        Container(
          color: Colors.amber.shade50,
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.preview_rounded,
                    color: Colors.amber.shade800,
                    size: 18,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'Preview Employee View',
                    style: GoogleFonts.inter(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: Colors.amber.shade900,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: _previewEmployeeUsername,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: 'Select Employee to Preview',
                  labelStyle: GoogleFonts.inter(fontSize: 12),
                  border: const OutlineInputBorder(),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  isDense: true,
                  filled: true,
                  fillColor: Colors.white,
                ),
                style: GoogleFonts.inter(fontSize: 12, color: Colors.black87),
                items: [
                  const DropdownMenuItem(
                    value: null,
                    child: Text('— Select Employee —'),
                  ),
                  ..._branchEmployees.map(
                    (e) => DropdownMenuItem(
                      value: e['username']?.toString(),
                      child: Text(
                        '${e['full_name']} (${e['staff_id'] ?? e['username']})',
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.inter(fontSize: 12),
                      ),
                    ),
                  ),
                ],
                onChanged: (val) => setState(() {
                  _previewEmployeeUsername = val;
                  _previewAsEmployee = val != null;
                }),
              ),
            ],
          ),
        ),
        if (_previewAsEmployee && _previewEmployeeUsername != null)
          Expanded(child: _buildPreviewEmployeeView(_previewEmployeeUsername!))
        else
          Expanded(
            child: Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.person_search_rounded,
                    size: 56,
                    color: Colors.grey.shade400,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Select an employee above to preview their Info view',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.inter(
                      color: Colors.grey.shade500,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildPreviewEmployeeView(String empUsername) {
    final emp = _branchEmployees.firstWhere(
      (e) => e['username'] == empUsername,
      orElse: () => {},
    );
    final empName = emp['full_name']?.toString() ?? empUsername;
    final staffId = emp['staff_id']?.toString() ?? '';

    // Filter documents visible to this employee
    final empDocs = _documents.where((doc) {
      if (doc['employee_username'] == empUsername) return true;
      final sharedWith = doc['shared_with_usernames'];
      if (sharedWith != null) {
        final list = List<String>.from(sharedWith as List);
        if (list.contains(empUsername)) return true;
      }
      if (doc['is_multi_employee'] == true) {
        final multiUsernames = doc['multi_employee_usernames'];
        if (multiUsernames == null) return true;
        final list = List<String>.from(multiUsernames as List);
        return list.isEmpty || list.contains(empUsername);
      }
      return false;
    }).toList();

    return Column(
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          color: Colors.amber.shade100,
          child: Row(
            children: [
              Icon(
                Icons.visibility_rounded,
                color: Colors.amber.shade800,
                size: 16,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Previewing as: $empName${staffId.isNotEmpty ? ' (ID: $staffId)' : ''}',
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: Colors.amber.shade900,
                  ),
                ),
              ),
              Text(
                '${empDocs.length} doc(s)',
                style: GoogleFonts.inter(
                  fontSize: 11,
                  color: Colors.amber.shade800,
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: empDocs.isEmpty
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.folder_open_rounded,
                        size: 48,
                        color: Colors.grey.shade400,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'No documents shared with $empName',
                        style: GoogleFonts.inter(
                          color: Colors.grey.shade600,
                          fontSize: 14,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: empDocs.length,
                  itemBuilder: (context, index) => _buildDocumentCard(
                    empDocs[index],
                    canManage: false,
                    isPreview: true,
                  ),
                ),
        ),
      ],
    );
  }

  // ── FILTER BAR ────────────────────────────────────────────────────────────
  Widget _buildFilterBar() {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.filter_list_rounded,
                size: 16,
                color: AppTheme.primary,
              ),
              const SizedBox(width: 6),
              Text(
                'Filters',
                style: GoogleFonts.inter(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.primary,
                ),
              ),
              const Spacer(),
              if (_hasActiveFilters)
                GestureDetector(
                  onTap: _clearFilters,
                  child: Text(
                    'Clear All',
                    style: GoogleFonts.inter(
                      fontSize: 12,
                      color: AppTheme.error,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: _filterEmployeeUsername,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: 'Employee',
                    labelStyle: GoogleFonts.inter(fontSize: 11),
                    border: const OutlineInputBorder(),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 6,
                    ),
                    isDense: true,
                  ),
                  style: GoogleFonts.inter(fontSize: 12, color: Colors.black87),
                  items: [
                    const DropdownMenuItem(
                      value: null,
                      child: Text('All Employees'),
                    ),
                    ..._branchEmployees.map(
                      (e) => DropdownMenuItem(
                        value: e['username']?.toString(),
                        child: Text(
                          '${e['full_name']} (${e['staff_id'] ?? e['username']})',
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.inter(fontSize: 12),
                        ),
                      ),
                    ),
                  ],
                  onChanged: (val) {
                    setState(() {
                      _filterEmployeeUsername = val;
                      if (val != null) {
                        final emp = _branchEmployees.firstWhere(
                          (e) => e['username'] == val,
                          orElse: () => {},
                        );
                        _filterStaffId = emp['staff_id']?.toString() ?? '';
                        _staffIdFilterCtrl.text = _filterStaffId ?? '';
                      } else {
                        _filterStaffId = null;
                        _staffIdFilterCtrl.clear();
                      }
                    });
                    _loadData();
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _staffIdFilterCtrl,
                  decoration: InputDecoration(
                    labelText: 'Staff ID',
                    labelStyle: GoogleFonts.inter(fontSize: 11),
                    border: const OutlineInputBorder(),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 6,
                    ),
                    isDense: true,
                  ),
                  style: GoogleFonts.inter(fontSize: 12),
                  onSubmitted: (val) {
                    setState(
                      () => _filterStaffId = val.trim().isEmpty
                          ? null
                          : val.trim(),
                    );
                    _loadData();
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _datePickerField('From Date', _filterFromDate, (d) {
                  setState(() => _filterFromDate = d);
                  _loadData();
                }),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _datePickerField('To Date', _filterToDate, (d) {
                  setState(() => _filterToDate = d);
                  _loadData();
                }),
              ),
            ],
          ),
          if (_hasActiveFilters)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                '${_documents.length} document(s) found',
                style: GoogleFonts.inter(
                  fontSize: 11,
                  color: AppTheme.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _datePickerField(
    String label,
    DateTime? value,
    ValueChanged<DateTime?> onChanged,
  ) {
    return GestureDetector(
      onTap: () async {
        final picked = await showDatePicker(
          context: context,
          initialDate: value ?? DateTime.now(),
          firstDate: DateTime(2020),
          lastDate: DateTime.now().add(const Duration(days: 1)),
        );
        if (picked != null) onChanged(picked);
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        decoration: BoxDecoration(
          border: Border.all(color: Colors.grey.shade400),
          borderRadius: BorderRadius.circular(4),
        ),
        child: Row(
          children: [
            Icon(
              Icons.calendar_today_rounded,
              size: 13,
              color: Colors.grey.shade600,
            ),
            const SizedBox(width: 4),
            Expanded(
              child: Text(
                value != null
                    ? '${value.day}/${value.month}/${value.year}'
                    : label,
                style: GoogleFonts.inter(
                  fontSize: 11,
                  color: value != null ? Colors.black87 : Colors.grey.shade500,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (value != null)
              GestureDetector(
                onTap: () => onChanged(null),
                child: Icon(
                  Icons.close_rounded,
                  size: 13,
                  color: Colors.grey.shade600,
                ),
              ),
          ],
        ),
      ),
    );
  }

  // ── DOCUMENT CARD ─────────────────────────────────────────────────────────
  Widget _buildDocumentCard(
    Map<String, dynamic> doc, {
    required bool canManage,
    bool isPreview = false,
  }) {
    final title = doc['document_title']?.toString() ?? 'Untitled';
    final description = doc['document_description']?.toString() ?? '';
    final fileName = doc['file_name']?.toString() ?? '';
    final fileType = doc['file_type']?.toString() ?? '';
    final empName = doc['employee_name']?.toString() ?? '';
    final staffId = doc['staff_id']?.toString() ?? '';
    final branch = doc['branch']?.toString() ?? '';
    final status = doc['extraction_status']?.toString() ?? 'pending';
    final category = doc['document_category']?.toString() ?? 'general';
    final isMulti = doc['is_multi_employee'] == true;
    final uploadedBy = doc['uploaded_by_name']?.toString() ?? '';
    final createdAt = doc['created_at']?.toString() ?? '';
    final sharingStatus = doc['sharing_status']?.toString() ?? 'unshared';
    final sizeLabel = doc['file_size_label']?.toString() ?? '';
    final fileSizeBytes = doc['file_size_bytes'];
    final displaySize = sizeLabel.isNotEmpty
        ? sizeLabel
        : fileSizeBytes != null
        ? _formatSize(fileSizeBytes)
        : '';

    final sharedNames = doc['shared_with_names'];
    final sharedUsernames = doc['shared_with_usernames'];
    final sharedStaffIds = doc['shared_with_staff_ids'];
    final sharedNamesList = sharedNames != null
        ? List<String>.from(sharedNames as List)
        : <String>[];
    final sharedUsernamesList = sharedUsernames != null
        ? List<String>.from(sharedUsernames as List)
        : <String>[];
    final sharedStaffIdsList = sharedStaffIds != null
        ? List<String>.from(sharedStaffIds as List)
        : <String>[];

    Color statusColor;
    IconData statusIcon;
    switch (status) {
      case 'extracted':
        statusColor = Colors.green;
        statusIcon = Icons.check_circle_rounded;
        break;
      case 'needs_review':
        statusColor = Colors.orange;
        statusIcon = Icons.warning_rounded;
        break;
      case 'pending_review':
        statusColor = Colors.blue;
        statusIcon = Icons.pending_rounded;
        break;
      default:
        statusColor = Colors.grey;
        statusIcon = Icons.hourglass_empty_rounded;
    }

    Color sharingColor;
    IconData sharingIcon;
    String sharingLabel;
    switch (sharingStatus) {
      case 'shared':
        sharingColor = Colors.teal;
        sharingIcon = Icons.share_rounded;
        sharingLabel = 'Shared (${sharedUsernamesList.length})';
        break;
      case 'branch_wide':
        sharingColor = Colors.indigo;
        sharingIcon = Icons.people_rounded;
        sharingLabel = 'Branch Wide';
        break;
      default:
        sharingColor = Colors.grey;
        sharingIcon = Icons.lock_outline_rounded;
        sharingLabel = 'Not Shared';
    }

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header row: icon + title + status
            Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: AppTheme.primary.withAlpha(20),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    _fileIcon(fileName),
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
                        title,
                        style: GoogleFonts.inter(
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                          color: const Color(0xFF0A1628),
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Row(
                        children: [
                          Icon(
                            Icons.insert_drive_file_rounded,
                            size: 11,
                            color: Colors.grey.shade500,
                          ),
                          const SizedBox(width: 3),
                          Expanded(
                            child: Text(
                              fileName,
                              style: GoogleFonts.inter(
                                fontSize: 11,
                                color: AppTheme.textSecondary,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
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
                    color: statusColor.withAlpha(25),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: statusColor.withAlpha(80)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(statusIcon, size: 10, color: statusColor),
                      const SizedBox(width: 3),
                      Text(
                        _statusLabel(status),
                        style: GoogleFonts.inter(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: statusColor,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),

            // Description / Summary
            if (description.isNotEmpty) ...[
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.blue.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.blue.shade100),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.description_rounded,
                          size: 12,
                          color: Colors.blue.shade700,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'Summary',
                          style: GoogleFonts.inter(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: Colors.blue.shade700,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      description,
                      style: GoogleFonts.inter(
                        fontSize: 12,
                        color: Colors.blue.shade900,
                      ),
                      maxLines: 4,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],

            const SizedBox(height: 10),

            // Key info chips
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                if (branch.isNotEmpty && canManage)
                  _chip(Icons.business_rounded, branch, Colors.blue),
                if (empName.isNotEmpty && !isMulti)
                  _chip(Icons.person_rounded, empName, Colors.purple),
                if (staffId.isNotEmpty && !isMulti)
                  _chip(Icons.badge_rounded, 'ID: $staffId', Colors.teal),
                if (isMulti)
                  _chip(Icons.people_rounded, 'Multi-Employee', Colors.indigo),
                _chip(Icons.category_rounded, category, Colors.orange),
                if (fileType.isNotEmpty)
                  _chip(
                    Icons.file_present_rounded,
                    fileType.toUpperCase(),
                    Colors.deepPurple,
                  ),
                if (displaySize.isNotEmpty)
                  _chip(Icons.data_usage_rounded, displaySize, Colors.brown),
                _chip(
                  Icons.calendar_today_rounded,
                  _formatDate(createdAt),
                  Colors.grey.shade700,
                ),
                if (canManage) _chip(sharingIcon, sharingLabel, sharingColor),
              ],
            ),

            // Shared employees list (manager only)
            if (canManage && sharedNamesList.isNotEmpty) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.teal.withAlpha(15),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.teal.withAlpha(60)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.share_rounded,
                          size: 12,
                          color: Colors.teal,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'Shared with ${sharedNamesList.length} employee(s):',
                          style: GoogleFonts.inter(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: Colors.teal.shade700,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    ...List.generate(sharedNamesList.length, (i) {
                      final name = sharedNamesList[i];
                      final sid = i < sharedStaffIdsList.length
                          ? sharedStaffIdsList[i]
                          : '';
                      return Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          '• $name${sid.isNotEmpty ? ' (ID: $sid)' : ''}',
                          style: GoogleFonts.inter(
                            fontSize: 11,
                            color: Colors.teal.shade800,
                          ),
                        ),
                      );
                    }),
                  ],
                ),
              ),
            ],

            if (canManage && uploadedBy.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                'Uploaded by: $uploadedBy · ${_formatDate(createdAt)}',
                style: GoogleFonts.inter(
                  fontSize: 11,
                  color: AppTheme.textSecondary,
                ),
              ),
            ],

            const SizedBox(height: 10),

            // Action buttons
            Row(
              children: [
                Expanded(
                  child: _actionBtn(
                    icon: Icons.visibility_rounded,
                    label: 'View',
                    color: AppTheme.primary,
                    onTap: () => _viewDocument(doc),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _actionBtn(
                    icon: Icons.download_rounded,
                    label: 'Download',
                    color: Colors.green,
                    onTap: () => _downloadDocument(doc),
                  ),
                ),
                if (canManage && !isPreview) ...[
                  const SizedBox(width: 8),
                  Expanded(
                    child: _actionBtn(
                      icon: Icons.edit_rounded,
                      label: 'Edit',
                      color: Colors.blue,
                      onTap: () => _showEditDocumentDialog(doc),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _actionBtn(
                      icon: Icons.delete_rounded,
                      label: 'Delete',
                      color: AppTheme.error,
                      onTap: () => _confirmDeleteDocument(doc),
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

  // ── UPLOAD TAB ────────────────────────────────────────────────────────────
  Widget _buildUploadTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: _UploadForm(
        branchEmployees: _branchEmployees,
        currentUser: _currentUser,
        onUploaded: _loadData,
      ),
    );
  }

  // ── HELPERS ───────────────────────────────────────────────────────────────
  IconData _fileIcon(String fileName) {
    final ext = fileName.split('.').last.toLowerCase();
    switch (ext) {
      case 'pdf':
        return Icons.picture_as_pdf_rounded;
      case 'xls':
      case 'xlsx':
        return Icons.table_chart_rounded;
      case 'png':
      case 'jpg':
      case 'jpeg':
        return Icons.image_rounded;
      case 'doc':
      case 'docx':
        return Icons.description_rounded;
      case 'mp4':
      case 'mpeg':
      case 'mpg':
      case 'mov':
      case 'avi':
      case 'webm':
      case '3gp':
        return Icons.videocam_rounded;
      default:
        return Icons.insert_drive_file_rounded;
    }
  }

  String _statusLabel(String status) {
    switch (status) {
      case 'extracted':
        return 'Extracted';
      case 'needs_review':
        return 'Needs Review';
      case 'pending_review':
        return 'Pending Review';
      default:
        return 'Pending';
    }
  }

  String _formatDate(String dateStr) {
    try {
      final dt = DateTime.parse(dateStr).toLocal();
      return '${dt.day}/${dt.month}/${dt.year}';
    } catch (_) {
      return dateStr;
    }
  }

  String _formatSize(dynamic bytes) {
    final b = (bytes as num).toInt();
    if (b >= 1048576) return '${(b / 1048576).toStringAsFixed(1)} MB';
    return '${(b / 1024).toStringAsFixed(1)} KB';
  }

  Widget _chip(IconData icon, String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: color.withAlpha(20),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withAlpha(60)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 11, color: color),
          const SizedBox(width: 3),
          Text(
            label,
            style: GoogleFonts.inter(
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: color,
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
    return GestureDetector(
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
            Icon(icon, size: 13, color: color),
            const SizedBox(width: 3),
            Text(
              label,
              style: GoogleFonts.inter(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── VIEW DOCUMENT (signed URL, no raw storage URL exposed) ────────────────
  Future<void> _viewDocument(Map<String, dynamic> doc) async {
    final filePath = doc['file_path']?.toString() ?? '';
    final fileName = doc['file_name']?.toString() ?? 'Document';
    final fileType = doc['file_type']?.toString() ?? '';

    if (filePath.isEmpty) {
      _showSnack('No file path available', isError: true);
      return;
    }

    // Show loading
    if (!mounted) return;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => const AlertDialog(
        content: Row(
          children: [
            CircularProgressIndicator(),
            SizedBox(width: 16),
            Text('Opening document...'),
          ],
        ),
      ),
    );

    try {
      final signedUrl = await SupabaseService.instance.getInfoDocumentSignedUrl(
        filePath,
      );
      if (!mounted) return;
      Navigator.pop(context); // close loading dialog

      // Open the document using the appropriate viewer
      await openInfoDocument(
        context: context,
        signedUrl: signedUrl,
        fileName: fileName,
        fileType: fileType,
      );
    } catch (e) {
      if (mounted) {
        Navigator.pop(context);
        _showSnack('Failed to open document: $e', isError: true);
      }
    }
  }

  // ── DOWNLOAD DOCUMENT (actual file bytes, original filename) ──────────────
  Future<void> _downloadDocument(Map<String, dynamic> doc) async {
    final filePath = doc['file_path']?.toString() ?? '';
    final fileName = doc['file_name']?.toString() ?? 'document';
    final fileType = doc['file_type']?.toString() ?? '';

    if (filePath.isEmpty) {
      _showSnack('No file available for download', isError: true);
      return;
    }

    if (!mounted) return;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => const AlertDialog(
        content: Row(
          children: [
            CircularProgressIndicator(),
            SizedBox(width: 16),
            Text('Downloading...'),
          ],
        ),
      ),
    );

    try {
      final bytes = await SupabaseService.instance.downloadInfoDocumentBytes(
        filePath,
      );
      if (!mounted) return;
      Navigator.pop(context);

      await downloadInfoDocumentFile(
        context: context,
        bytes: bytes,
        fileName: fileName,
        fileType: fileType,
      );
      _showSnack('Downloaded: $fileName');
    } catch (e) {
      if (mounted) {
        Navigator.pop(context);
        _showSnack('Download failed: $e', isError: true);
      }
    }
  }

  void _showEditDocumentDialog(Map<String, dynamic> doc) {
    final titleCtrl = TextEditingController(
      text: doc['document_title']?.toString() ?? '',
    );
    final categoryCtrl = TextEditingController(
      text: doc['document_category']?.toString() ?? 'general',
    );
    final descCtrl = TextEditingController(
      text: doc['document_description']?.toString() ?? '',
    );
    String? selectedEmployeeUsername = doc['employee_username']?.toString();
    String? selectedEmployeeName = doc['employee_name']?.toString();
    String? selectedStaffId = doc['staff_id']?.toString();

    final existingSharedUsernames = doc['shared_with_usernames'] != null
        ? List<String>.from(doc['shared_with_usernames'] as List)
        : <String>[];
    final selectedSharedUsernames = List<String>.from(existingSharedUsernames);
    final selectedSharedNames = doc['shared_with_names'] != null
        ? List<String>.from(doc['shared_with_names'] as List)
        : <String>[];
    final selectedSharedStaffIds = doc['shared_with_staff_ids'] != null
        ? List<String>.from(doc['shared_with_staff_ids'] as List)
        : <String>[];

    bool saving = false;
    String? dialogError;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(
            'Edit Document',
            style: GoogleFonts.inter(fontWeight: FontWeight.w700, fontSize: 16),
          ),
          content: SizedBox(
            width: double.maxFinite,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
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
                  TextField(
                    controller: titleCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Document Title',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: descCtrl,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Summary / Description',
                      border: OutlineInputBorder(),
                      hintText: 'Brief description of document contents',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: categoryCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Category',
                      border: OutlineInputBorder(),
                      hintText: 'e.g. payslip, contract, notice',
                    ),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: selectedEmployeeUsername,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Primary Employee',
                      border: OutlineInputBorder(),
                    ),
                    items: [
                      const DropdownMenuItem(
                        value: null,
                        child: Text('None (Multi-Employee)'),
                      ),
                      ..._branchEmployees.map(
                        (e) => DropdownMenuItem(
                          value: e['username']?.toString(),
                          child: Text(
                            '${e['full_name']} (${e['username']})',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ],
                    onChanged: (val) {
                      setDialogState(() {
                        selectedEmployeeUsername = val;
                        if (val != null) {
                          final emp = _branchEmployees.firstWhere(
                            (e) => e['username'] == val,
                            orElse: () => {},
                          );
                          selectedEmployeeName =
                              emp['full_name']?.toString() ?? '';
                          selectedStaffId = emp['staff_id']?.toString() ?? '';
                        } else {
                          selectedEmployeeName = null;
                          selectedStaffId = null;
                        }
                      });
                    },
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Share with Employees (own branch only)',
                    style: GoogleFonts.inter(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  ..._branchEmployees.map((emp) {
                    final uname = emp['username']?.toString() ?? '';
                    final name = emp['full_name']?.toString() ?? '';
                    final sid = emp['staff_id']?.toString() ?? '';
                    final isChecked = selectedSharedUsernames.contains(uname);
                    return CheckboxListTile(
                      dense: true,
                      title: Text(
                        '$name${sid.isNotEmpty ? ' (ID: $sid)' : ''}',
                        style: GoogleFonts.inter(fontSize: 12),
                      ),
                      value: isChecked,
                      activeColor: AppTheme.primary,
                      onChanged: (val) {
                        setDialogState(() {
                          if (val == true) {
                            if (!selectedSharedUsernames.contains(uname)) {
                              selectedSharedUsernames.add(uname);
                              selectedSharedNames.add(name);
                              selectedSharedStaffIds.add(sid);
                            }
                          } else {
                            final idx = selectedSharedUsernames.indexOf(uname);
                            if (idx >= 0) {
                              selectedSharedUsernames.removeAt(idx);
                              if (idx < selectedSharedNames.length) {
                                selectedSharedNames.removeAt(idx);
                              }
                              if (idx < selectedSharedStaffIds.length) {
                                selectedSharedStaffIds.removeAt(idx);
                              }
                            }
                          }
                        });
                      },
                    );
                  }),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: saving
                  ? null
                  : () async {
                      setDialogState(() {
                        saving = true;
                        dialogError = null;
                      });
                      try {
                        await SupabaseService.instance.updateInfoDocument(
                          docId: doc['id']?.toString() ?? '',
                          title: titleCtrl.text.trim(),
                          category: categoryCtrl.text.trim(),
                          description: descCtrl.text.trim(),
                          employeeUsername: selectedEmployeeUsername,
                          employeeName: selectedEmployeeName,
                          staffId: selectedStaffId,
                          isMultiEmployee: selectedEmployeeUsername == null,
                          sharedWithUsernames: selectedSharedUsernames,
                          sharedWithNames: selectedSharedNames,
                          sharedWithStaffIds: selectedSharedStaffIds,
                        );
                        if (ctx.mounted) Navigator.pop(ctx);
                        _loadData();
                        _showSnack('Document updated successfully');
                      } catch (e) {
                        setDialogState(() {
                          dialogError = 'Update failed: $e';
                          saving = false;
                        });
                      }
                    },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primary,
                foregroundColor: Colors.white,
              ),
              child: saving
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }

  void _confirmDeleteDocument(Map<String, dynamic> doc) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          'Delete Document',
          style: GoogleFonts.inter(fontWeight: FontWeight.w700),
        ),
        content: Text(
          'Are you sure you want to delete "${doc['document_title']}"? This cannot be undone.',
          style: GoogleFonts.inter(fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(ctx);
              try {
                await SupabaseService.instance.deleteInfoDocument(
                  docId: doc['id']?.toString() ?? '',
                  filePath: doc['file_path']?.toString() ?? '',
                );
                _loadData();
                _showSnack('Document deleted');
              } catch (e) {
                _showSnack('Delete failed: $e', isError: true);
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.error,
              foregroundColor: Colors.white,
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }

  void _showSnack(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: isError ? AppTheme.error : AppTheme.primary,
        duration: const Duration(seconds: 3),
      ),
    );
  }
}

// ── UPLOAD FORM WIDGET ────────────────────────────────────────────────────────
class _UploadForm extends StatefulWidget {
  final List<Map<String, dynamic>> branchEmployees;
  final dynamic currentUser;
  final VoidCallback onUploaded;

  const _UploadForm({
    required this.branchEmployees,
    required this.currentUser,
    required this.onUploaded,
  });

  @override
  State<_UploadForm> createState() => _UploadFormState();
}

class _UploadFormState extends State<_UploadForm> {
  final _titleCtrl = TextEditingController();
  final _categoryCtrl = TextEditingController(text: 'general');
  final _descCtrl = TextEditingController();
  String? _selectedEmployeeUsername;
  String? _selectedEmployeeName;
  String? _selectedStaffId;
  bool _isMultiEmployee = false;

  final List<String> _sharedWithUsernames = [];
  final List<String> _sharedWithNames = [];
  final List<String> _sharedWithStaffIds = [];

  final List<PlatformFile> _selectedFiles = [];
  bool _uploading = false;
  String? _error;
  String? _success;
  int _uploadedCount = 0;

  static const List<String> _allowedExtensions = [
    'png',
    'jpg',
    'jpeg',
    'pdf',
    'xls',
    'xlsx',
    'doc',
    'docx',
    'mp4',
    'mpeg',
    'mpg',
    'mov',
    'avi',
    'webm',
    '3gp',
  ];

  @override
  void dispose() {
    _titleCtrl.dispose();
    _categoryCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickFiles() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: _allowedExtensions,
        withData: true,
        allowMultiple: true,
      );
      if (result != null && result.files.isNotEmpty) {
        final newFiles = <PlatformFile>[];
        final errors = <String>[];
        for (final f in result.files) {
          if (f.size < 1024) {
            errors.add('${f.name}: too small (min 1 KB)');
            continue;
          }
          if (f.size > 26214400) {
            errors.add('${f.name}: too large (max 25 MB)');
            continue;
          }
          if (_selectedFiles.any((existing) => existing.name == f.name)) {
            errors.add('${f.name}: already selected');
            continue;
          }
          newFiles.add(f);
        }
        setState(() {
          _selectedFiles.addAll(newFiles);
          _error = errors.isNotEmpty ? errors.join('\n') : null;
        });
      }
    } catch (e) {
      setState(() => _error = 'Failed to pick files: $e');
    }
  }

  void _removeFile(int index) => setState(() => _selectedFiles.removeAt(index));

  Future<void> _upload() async {
    if (_titleCtrl.text.trim().isEmpty) {
      setState(() => _error = 'Please enter a document title');
      return;
    }
    if (_selectedFiles.isEmpty) {
      setState(() => _error = 'Please select at least one file to upload');
      return;
    }
    if (!_isMultiEmployee &&
        _selectedEmployeeUsername == null &&
        _sharedWithUsernames.isEmpty) {
      setState(
        () => _error =
            'Please select an employee or enable multi-employee, or share with employees',
      );
      return;
    }

    setState(() {
      _uploading = true;
      _error = null;
      _success = null;
      _uploadedCount = 0;
    });

    final errors = <String>[];
    int successCount = 0;

    for (final file in _selectedFiles) {
      try {
        final fileBytes = file.bytes;
        if (fileBytes == null) {
          errors.add('${file.name}: could not read bytes');
          continue;
        }

        await SupabaseService.instance.uploadInfoDocument(
          fileBytes: fileBytes,
          fileName: file.name,
          title: _selectedFiles.length == 1
              ? _titleCtrl.text.trim()
              : '${_titleCtrl.text.trim()} - ${file.name}',
          category: _categoryCtrl.text.trim(),
          description: _descCtrl.text.trim(),
          employeeUsername: _isMultiEmployee ? null : _selectedEmployeeUsername,
          employeeName: _isMultiEmployee ? null : _selectedEmployeeName,
          staffId: _isMultiEmployee ? null : _selectedStaffId,
          isMultiEmployee: _isMultiEmployee,
          sharedWithUsernames: List.from(_sharedWithUsernames),
          sharedWithNames: List.from(_sharedWithNames),
          sharedWithStaffIds: List.from(_sharedWithStaffIds),
        );
        successCount++;
        if (mounted) setState(() => _uploadedCount = successCount);
      } catch (e) {
        errors.add('${file.name}: $e');
      }
    }

    if (mounted) {
      setState(() {
        _uploading = false;
        if (successCount > 0) {
          _success = '$successCount file(s) uploaded successfully!';
          _selectedFiles.clear();
          _titleCtrl.clear();
          _descCtrl.clear();
          _selectedEmployeeUsername = null;
          _selectedEmployeeName = null;
          _selectedStaffId = null;
          _isMultiEmployee = false;
          _sharedWithUsernames.clear();
          _sharedWithNames.clear();
          _sharedWithStaffIds.clear();
        }
        if (errors.isNotEmpty) _error = errors.join('\n');
      });
      if (successCount > 0) widget.onUploaded();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionHeader('Document Details'),
        const SizedBox(height: 12),
        TextField(
          controller: _titleCtrl,
          decoration: const InputDecoration(
            labelText: 'Document Title *',
            border: OutlineInputBorder(),
            hintText: 'e.g. January Payslip, Employment Contract',
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _descCtrl,
          maxLines: 3,
          decoration: const InputDecoration(
            labelText: 'Summary / Description',
            border: OutlineInputBorder(),
            hintText: 'Brief description of what this document contains',
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _categoryCtrl,
          decoration: const InputDecoration(
            labelText: 'Category',
            border: OutlineInputBorder(),
            hintText: 'payslip, contract, notice, general',
          ),
        ),
        const SizedBox(height: 20),
        _sectionHeader('Employee Assignment'),
        const SizedBox(height: 12),
        SwitchListTile(
          title: Text(
            'Multi-Employee / Branch-Wide',
            style: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w600),
          ),
          subtitle: Text(
            'Document applies to multiple or all branch employees',
            style: GoogleFonts.inter(fontSize: 12, color: Colors.grey.shade600),
          ),
          value: _isMultiEmployee,
          activeThumbColor: AppTheme.primary,
          onChanged: (val) => setState(() {
            _isMultiEmployee = val;
            if (val) {
              _selectedEmployeeUsername = null;
              _selectedEmployeeName = null;
              _selectedStaffId = null;
            }
          }),
          contentPadding: EdgeInsets.zero,
        ),
        if (!_isMultiEmployee) ...[
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            initialValue: _selectedEmployeeUsername,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Primary Employee',
              border: OutlineInputBorder(),
            ),
            items: [
              const DropdownMenuItem(value: null, child: Text('None')),
              ...widget.branchEmployees.map(
                (e) => DropdownMenuItem(
                  value: e['username']?.toString(),
                  child: Text(
                    '${e['full_name']} (${e['staff_id'] ?? e['username']})',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ],
            onChanged: (val) {
              setState(() {
                _selectedEmployeeUsername = val;
                if (val != null) {
                  final emp = widget.branchEmployees.firstWhere(
                    (e) => e['username'] == val,
                    orElse: () => {},
                  );
                  _selectedEmployeeName = emp['full_name']?.toString() ?? '';
                  _selectedStaffId = emp['staff_id']?.toString() ?? '';
                }
              });
            },
          ),
          if (_selectedEmployeeName != null &&
              _selectedEmployeeName!.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                children: [
                  Icon(
                    Icons.person_rounded,
                    size: 14,
                    color: Colors.grey.shade600,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'Name: $_selectedEmployeeName',
                    style: GoogleFonts.inter(
                      fontSize: 12,
                      color: Colors.grey.shade700,
                    ),
                  ),
                  if (_selectedStaffId != null &&
                      _selectedStaffId!.isNotEmpty) ...[
                    const SizedBox(width: 12),
                    Icon(
                      Icons.badge_rounded,
                      size: 14,
                      color: Colors.grey.shade600,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'Staff ID: $_selectedStaffId',
                      style: GoogleFonts.inter(
                        fontSize: 12,
                        color: Colors.grey.shade700,
                      ),
                    ),
                  ],
                ],
              ),
            ),
        ],
        const SizedBox(height: 16),
        _sectionHeader('Share with Employees (Own Branch Only)'),
        const SizedBox(height: 8),
        Container(
          decoration: BoxDecoration(
            border: Border.all(color: Colors.grey.shade300),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Column(
            children: widget.branchEmployees.map((emp) {
              final uname = emp['username']?.toString() ?? '';
              final name = emp['full_name']?.toString() ?? '';
              final sid = emp['staff_id']?.toString() ?? '';
              final isChecked = _sharedWithUsernames.contains(uname);
              return CheckboxListTile(
                dense: true,
                title: Text(
                  '$name${sid.isNotEmpty ? ' (ID: $sid)' : ''}',
                  style: GoogleFonts.inter(fontSize: 12),
                ),
                value: isChecked,
                activeColor: AppTheme.primary,
                onChanged: (val) {
                  setState(() {
                    if (val == true) {
                      if (!_sharedWithUsernames.contains(uname)) {
                        _sharedWithUsernames.add(uname);
                        _sharedWithNames.add(name);
                        _sharedWithStaffIds.add(sid);
                      }
                    } else {
                      final idx = _sharedWithUsernames.indexOf(uname);
                      if (idx >= 0) {
                        _sharedWithUsernames.removeAt(idx);
                        if (idx < _sharedWithNames.length) {
                          _sharedWithNames.removeAt(idx);
                        }
                        if (idx < _sharedWithStaffIds.length) {
                          _sharedWithStaffIds.removeAt(idx);
                        }
                      }
                    }
                  });
                },
              );
            }).toList(),
          ),
        ),
        if (_sharedWithUsernames.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              '${_sharedWithUsernames.length} employee(s) selected for sharing',
              style: GoogleFonts.inter(
                fontSize: 11,
                color: Colors.teal.shade700,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        const SizedBox(height: 20),
        _sectionHeader('Files (1 KB – 25 MB each)'),
        const SizedBox(height: 12),
        if (_selectedFiles.isNotEmpty) ...[
          Container(
            decoration: BoxDecoration(
              color: AppTheme.primary.withAlpha(8),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppTheme.primary.withAlpha(60)),
            ),
            child: Column(
              children: List.generate(_selectedFiles.length, (i) {
                final f = _selectedFiles[i];
                final sizeLabel = f.size >= 1048576
                    ? '${(f.size / 1048576).toStringAsFixed(1)} MB'
                    : '${(f.size / 1024).toStringAsFixed(1)} KB';
                return ListTile(
                  dense: true,
                  leading: Icon(
                    _fileIconFromName(f.name),
                    color: AppTheme.primary,
                    size: 20,
                  ),
                  title: Text(
                    f.name,
                    style: GoogleFonts.inter(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    sizeLabel,
                    style: GoogleFonts.inter(
                      fontSize: 11,
                      color: Colors.grey.shade600,
                    ),
                  ),
                  trailing: IconButton(
                    icon: Icon(
                      Icons.close_rounded,
                      size: 16,
                      color: AppTheme.error,
                    ),
                    onPressed: _uploading ? null : () => _removeFile(i),
                  ),
                );
              }),
            ),
          ),
          const SizedBox(height: 10),
        ],
        GestureDetector(
          onTap: _uploading ? null : _pickFiles,
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.grey.shade50,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.grey.shade300),
            ),
            child: Column(
              children: [
                Icon(
                  Icons.add_circle_outline_rounded,
                  size: 32,
                  color: Colors.grey.shade400,
                ),
                const SizedBox(height: 6),
                Text(
                  'Tap to add files',
                  style: GoogleFonts.inter(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Colors.grey.shade600,
                  ),
                ),
                Text(
                  'PNG, JPG, JPEG, PDF, XLS, XLSX, DOC, DOCX, MP4, MOV, AVI, WEBM',
                  style: GoogleFonts.inter(
                    fontSize: 10,
                    color: Colors.grey.shade400,
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),
        if (_uploading)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Column(
              children: [
                LinearProgressIndicator(
                  value: _selectedFiles.isNotEmpty
                      ? _uploadedCount / _selectedFiles.length
                      : null,
                  backgroundColor: Colors.grey.shade200,
                  color: AppTheme.primary,
                ),
                const SizedBox(height: 6),
                Text(
                  'Uploading $_uploadedCount / ${_selectedFiles.length} files...',
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    color: AppTheme.primary,
                  ),
                ),
              ],
            ),
          ),
        if (_error != null)
          Container(
            padding: const EdgeInsets.all(10),
            margin: const EdgeInsets.only(bottom: 12),
            decoration: BoxDecoration(
              color: AppTheme.error.withAlpha(20),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.error_outline, color: AppTheme.error, size: 16),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _error!,
                    style: GoogleFonts.inter(
                      color: AppTheme.error,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ),
          ),
        if (_success != null)
          Container(
            padding: const EdgeInsets.all(10),
            margin: const EdgeInsets.only(bottom: 12),
            decoration: BoxDecoration(
              color: Colors.green.withAlpha(20),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.check_circle_rounded,
                  color: Colors.green,
                  size: 16,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _success!,
                    style: GoogleFonts.inter(
                      color: Colors.green.shade700,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ),
          ),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            onPressed: _uploading ? null : _upload,
            icon: _uploading
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.cloud_upload_rounded),
            label: Text(
              _uploading
                  ? 'Uploading...'
                  : _selectedFiles.isEmpty
                  ? 'Upload Document'
                  : 'Upload ${_selectedFiles.length} File(s)',
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.primary,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
        ),
        const SizedBox(height: 20),
      ],
    );
  }

  IconData _fileIconFromName(String fileName) {
    final ext = fileName.split('.').last.toLowerCase();
    switch (ext) {
      case 'pdf':
        return Icons.picture_as_pdf_rounded;
      case 'xls':
      case 'xlsx':
        return Icons.table_chart_rounded;
      case 'png':
      case 'jpg':
      case 'jpeg':
        return Icons.image_rounded;
      case 'doc':
      case 'docx':
        return Icons.description_rounded;
      case 'mp4':
      case 'mpeg':
      case 'mpg':
      case 'mov':
      case 'avi':
      case 'webm':
      case '3gp':
        return Icons.videocam_rounded;
      default:
        return Icons.insert_drive_file_rounded;
    }
  }

  Widget _sectionHeader(String title) {
    return Text(
      title,
      style: GoogleFonts.inter(
        fontSize: 14,
        fontWeight: FontWeight.w700,
        color: const Color(0xFF0A1628),
      ),
    );
  }
}
