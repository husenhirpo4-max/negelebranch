import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../services/deposit_performance_service.dart';
import '../../services/supabase_service.dart';
import './deposit_tracking_dashboard.dart';
import './deposit_extraction_review_sheet.dart';
import './deposit_ui.dart';

class DepositManagerDashboard extends StatefulWidget {
  const DepositManagerDashboard({super.key});

  @override
  State<DepositManagerDashboard> createState() =>
      _DepositManagerDashboardState();
}

class _DepositManagerDashboardState extends State<DepositManagerDashboard>
    with SingleTickerProviderStateMixin {
  final _svc = DepositPerformanceService.instance;
  late final TabController _tabs = TabController(length: 2, vsync: this);

  bool _loading = true;
  bool _busy = false;
  String _busyLabel = '';
  String? _error;
  Map<String, dynamic> _active = {};
  List _reports = [];
  List _allRows = [];
  List get _rows => _employee == null
      ? _allRows
      : _allRows.where((r) => _rowKey(r as Map<String, dynamic>) == _employee).toList();
  List _employees = [];

  String? _employee;

  /// Employee ID + Branch from the report row (never the name alone).
  static String _rowKey(Map<String, dynamic> r) {
    final id = (r['employee_staff_id'] ?? '').toString().trim().toUpperCase();
    final br = (r['branch_raw'] ?? '').toString().trim().toUpperCase();
    return id.isEmpty
        ? 'NAME:${(r['employee_name'] ?? r['employee_username'] ?? '').toString().trim().toUpperCase()}|$br'
        : '$id|$br';
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Widget buildMatchedSummaryStack({
    required String totalOutstandingDepositsToday,
    required String totalMappedAccounts,
    required String netDepositDiff,
    required String avgMappedAccounts,
    double depositProgress = 0.24,
    double mappedProgress = 0.22,
    double diffProgress = 0.26,
    double avgProgress = 0.20,
  }) {
    const orange = Color(0xFFEA7A1E);
    const navy = Color(0xFF1E3A8A);
    const gap = 10.0;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ReferenceKpiCard(
          title: 'TOTAL OUTSTANDING DEPOSITS TODAY',
          value: totalOutstandingDepositsToday,
          icon: Icons.savings_rounded,
          headerColor: orange,
          valueColor: orange,
          progress: depositProgress,
        ),
        const SizedBox(height: gap),
        ReferenceKpiCard(
          title: 'TOTAL MAPPED ACCOUNTS',
          value: totalMappedAccounts,
          icon: Icons.groups_rounded,
          headerColor: navy,
          valueColor: navy,
          progress: mappedProgress,
        ),
        const SizedBox(height: gap),
        ReferenceKpiCard(
          title: 'NET DEPOSIT DIFF (VS JUNE 30)',
          value: netDepositDiff,
          icon: Icons.trending_up_rounded,
          headerColor: orange,
          valueColor: orange,
          progress: diffProgress,
        ),
        const SizedBox(height: gap),
        ReferenceKpiCard(
          title: 'AVG MAPPED ACCOUNTS',
          value: avgMappedAccounts,
          icon: Icons.badge_rounded,
          headerColor: navy,
          valueColor: navy,
          progress: avgProgress,
        ),
      ],
    );
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        _svc.activeReference(),
        _svc.listReports(),
        _svc.activeReportOverviewFull(),
      ]);
      if (!mounted) return;
      final mergedRows = [...(results[2] as List)];
      // Employees present in the customer file but missing from the published
      // overview (e.g. Hussien Hirpo Boke, the branch manager) are appended,
      // never duplicated. Dedupe on Employee ID alone (fallback: name).
      try {
        final extra = await _svc.overviewMissingEmployees();
        String idOnly(dynamic raw) {
          final r = raw as Map<String, dynamic>;
          final id = (r['employee_staff_id'] ?? '')
              .toString()
              .replaceAll(RegExp(r'[^A-Za-z0-9]'), '')
              .toUpperCase();
          if (id.isNotEmpty) return 'ID:$id';
          final nm = (r['employee_name'] ?? r['employee_username'] ?? '')
              .toString()
              .replaceAll(RegExp(r'[^A-Za-z0-9]'), '')
              .toUpperCase();
          return 'NAME:$nm';
        }

        final have = mergedRows.map(idOnly).toSet();
        for (final e in extra) {
          if (have.add(idOnly(e))) mergedRows.add(e);
        }
      } catch (_) {
        // Function not available: keep the existing list unchanged.
      }
      if (!mounted) return;
      setState(() {
        _active = results[0] as Map<String, dynamic>;
        _reports = results[1] as List;
        _allRows = mergedRows;
        // Employee dropdown comes from the latest published report plus any
        // employee found only in its customer file.
        final seen = <String>{};
        _employees = [
          for (final r in _allRows)
            if (seen.add(_rowKey(r as Map<String, dynamic>))) r,
        ];
        if (_employee != null && !seen.contains(_employee)) _employee = null;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = DepositPerformanceService.friendly(e);
        _loading = false;
      });
    }
  }

  // ── Upload → save (draft) → optionally confirm as active reference ────────
  Future<void> _pickAndUpload() async {
    final res = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const [
        'xlsx',
        'xls',
        'csv',
        'pdf',
        'png',
        'jpg',
        'jpeg',
      ],
      withData: true,
    );
    if (res == null || res.files.isEmpty) return;
    final f = res.files.first;
    final bytes = f.bytes;
    if (bytes == null) {
      depSnack(context, 'Could not read the selected file.', error: true);
      return;
    }
    final problem = DepositExtractor.validate(f.name, f.size, bytes);
    if (problem != null) {
      depSnack(context, problem, error: true);
      return;
    }
    final details = await _askDetails(f.name, bytes.length);
    if (details == null || !mounted) return;

    setState(() {
      _busy = true;
      _busyLabel = 'Uploading and saving securely…';
    });
    try {
      final reg = await _svc.uploadReference(
        filename: f.name,
        bytes: bytes,
        performanceDate: details.date,
        financialYear: details.fy,
      );
      final id = reg['report_id'].toString();
      final status = (reg['reference_status'] ?? 'draft').toString();
      var message = 'Document saved securely as a draft.';
      if (reg['duplicate'] == true) {
        message = status == 'active'
            ? 'This exact document is already the active reference.'
            : 'This exact document was already saved. Using the existing copy.';
      }
      bool activated = false;
      if (details.activate && status != 'active') {
        if (mounted) setState(() => _busyLabel = 'Setting active reference…');
        await _svc.setActiveReference(
          id,
          performanceDate: details.date,
          financialYear: details.fy,
        );
        message = 'Deposit performance reference saved successfully.';
        activated = true;
      } else if (status == 'active') {
        activated = true;
      }
      if (!mounted) return;
      setState(() => _busy = false);
      if (activated) {
        // The REAL file type (detected from the bytes) drives reading, so
        // .xls / .csv / images are never pushed through the .xlsx reader.
        final realType =
            DepositExtractor.detectType(bytes, filename: f.name) ?? 'xlsx';
        _active = {..._active, 'id': id, 'file_type': realType};
        await _processActive(
          message: message,
          reportId: id,
          filename: f.name,
          fileType: realType,
        );
        return;
      }
      depSnack(context, message);
      _tabs.animateTo(0);
      _load();
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      depSnack(
        context,
        'Upload failed. ${DepositPerformanceService.friendly(e)}',
        error: true,
      );
    }
  }

  Future<_UploadDetails?> _askDetails(String filename, int size) {
    DateTime? date;
    final fy = TextEditingController();
    bool activate = true;
    return showModalBottomSheet<_UploadDetails>(
      context: context,
      isScrollControlled: true,
      backgroundColor: DepColors.bg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18.0)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Padding(
          padding: EdgeInsets.fromLTRB(
            16,
            16,
            16,
            16 + MediaQuery.of(ctx).viewInsets.bottom,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Save reference document', style: DepText.h2),
                const SizedBox(height: 4),
                Text(
                  '$filename • ${(size / (1024 * 1024)).toStringAsFixed(2)} MB',
                  style: DepText.muted,
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  style: depSecondaryButton(),
                  onPressed: () async {
                    final d = await showDatePicker(
                      context: ctx,
                      initialDate: date ?? DateTime.now(),
                      firstDate: DateTime(2020),
                      lastDate: DateTime(2100),
                    );
                    if (d != null) setS(() => date = d);
                  },
                  icon: const Icon(Icons.event_rounded, size: 18),
                  label: Text(
                    date == null
                        ? 'Performance date (optional)'
                        : 'Performance: ${depFormatDate(date!.toIso8601String())}',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: fy,
                  decoration: InputDecoration(
                    labelText: 'Financial year (optional, e.g. 2026/2027)',
                    isDense: true,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10.0),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  activeThumbColor: DepColors.orange,
                  title: Text(
                    'Set as active reference now',
                    style: DepText.body.copyWith(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    activate
                        ? 'Replaces the current active reference for this financial year. The old document stays in history.'
                        : 'Saved as a draft. The current active reference is not changed.',
                    style: DepText.muted,
                  ),
                  value: activate,
                  onChanged: (v) => setS(() => activate = v),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        style: depSecondaryButton(),
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('Cancel'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ElevatedButton.icon(
                        style: depPrimaryButton(),
                        onPressed: () => Navigator.pop(
                          ctx,
                          _UploadDetails(date, fy.text.trim(), activate),
                        ),
                        icon: const Icon(Icons.cloud_upload_rounded),
                        label: Text(activate ? 'Save & activate' : 'Save'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _useAsActive(Map<String, dynamic> r) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Use as active reference?'),
        content: Text(
          '"${r['original_filename']}" will become the active deposit performance reference. The current active reference in the same financial year is kept in history as replaced.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: depPrimaryButton(),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    setState(() {
      _busy = true;
      _busyLabel = 'Setting active reference…';
    });
    try {
      await _svc.setActiveReference(r['id'].toString());
      if (!mounted) return;
      setState(() => _busy = false);
      await _openDashboard('Deposit performance reference saved successfully.');
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      depSnack(context, DepositPerformanceService.friendly(e), error: true);
    }
  }

  /// Opens the dashboard (which re-reads the active reference and records from
  /// Supabase), then refreshes this page when the manager comes back.
  Future<void> _openDashboard([String? successMessage]) async {
    if (successMessage != null) depSnack(context, successMessage);
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const DepositTrackingDashboard()),
    );
    if (!mounted) return;
    _tabs.animateTo(0);
    _load();
  }

  Future<void> _openOriginal(String id) async {
    try {
      final url = await _svc.signedUrl(id);
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (e) {
      if (mounted) {
        depSnack(context, DepositPerformanceService.friendly(e), error: true);
      }
    }
  }

  Future<void> _archive(String id) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Archive document?'),
        content: const Text(
          'Archiving removes this document from active use. The original file and its history are kept.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: depPrimaryButton(),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Archive'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await _svc.archive(id);
      if (mounted) depSnack(context, 'Document archived.');
      _load();
    } catch (e) {
      if (mounted) {
        depSnack(context, DepositPerformanceService.friendly(e), error: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final branch = SupabaseService.instance.currentUser?.branch ?? '';
    return Scaffold(
      backgroundColor: DepColors.bg,
      body: Column(
        children: [
          DepHeader(
            title: 'Deposit Performance',
            subtitle: '$branch • Reference document',
            actions: [
              IconButton(
                icon: const Icon(Icons.refresh_rounded, color: Colors.white),
                onPressed: _load,
              ),
            ],
          ),
          Container(
            color: DepColors.surface,
            child: TabBar(
              controller: _tabs,
              labelColor: DepColors.navy,
              unselectedLabelColor: DepColors.muted,
              indicatorColor: DepColors.orange,
              indicatorWeight: 3,
              tabs: const [
                Tab(text: 'Reference'),
                Tab(text: 'Report history'),
              ],
            ),
          ),
          if (_busy)
            Container(
              width: double.infinity,
              color: DepColors.orangeSoft,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Row(
                children: [
                  const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: DepColors.orange,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(child: Text(_busyLabel, style: DepText.body)),
                ],
              ),
            ),
          Expanded(
            child: _loading
                ? const Center(
                    child: CircularProgressIndicator(color: DepColors.orange),
                  )
                : _error != null
                ? Center(
                    child: DepEmpty(
                      icon: Icons.error_outline_rounded,
                      message: _error!,
                    ),
                  )
                : TabBarView(
                    controller: _tabs,
                    children: [_referenceTab(), _historyTab()],
                  ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: DepColors.orange,
        foregroundColor: Colors.white,
        onPressed: _busy ? null : _pickAndUpload,
        icon: const Icon(Icons.upload_file_rounded),
        label: Text(_active['exists'] == true ? 'Upload new' : 'Upload'),
      ),
    );
  }

  // ── Reference tab ─────────────────────────────────────────────────────────
  Widget _referenceTab() {
    final exists = _active['exists'] == true;
    final drafts = _reports
        .where((r) => (r as Map<String, dynamic>)['reference_status'] == 'draft')
        .toList();
    return RefreshIndicator(
      color: DepColors.orange,
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
        children: [
          exists ? _activeCard() : _noReferenceCard(),
          if (drafts.isNotEmpty) ...[
            const SizedBox(height: 10),
            DepCard(
              color: DepColors.orangeSoft,
              child: Row(
                children: [
                  const Icon(
                    Icons.pending_actions_rounded,
                    color: DepColors.orange,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      '${drafts.length} saved ${drafts.length == 1 ? 'document is' : 'documents are'} waiting to be confirmed. Open Report history to use one as the active reference.',
                      style: DepText.body,
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 10),
          _structuredSection(exists),
        ],
      ),
    );
  }

  Widget _noReferenceCard() {
    return DepCard(
      child: Column(
        children: [
          const DepEmpty(
            icon: Icons.description_outlined,
            message:
                'No deposit performance reference document has been uploaded for this branch yet.',
          ),
          ElevatedButton.icon(
            style: depPrimaryButton(),
            onPressed: _busy ? null : _pickAndUpload,
            icon: const Icon(Icons.upload_file_rounded),
            label: const Text('Upload reference document'),
          ),
          const SizedBox(height: 6),
          Text('Excel report (.xlsx) • up to 30 MB', style: DepText.muted),
        ],
      ),
    );
  }

  Widget _activeCard() {
    final a = _active;
    final type = (a['file_type'] ?? '').toString();
    return DepCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('ACTIVE REFERENCE', style: DepText.label),
              const Spacer(),
              _pill('Active', DepColors.positive),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: DepColors.navySoft,
                  borderRadius: BorderRadius.circular(12.0),
                ),
                child: Icon(_fileIcon(type), color: DepColors.navy),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  (a['original_filename'] ?? '').toString(),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: DepText.body.copyWith(
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _kv('Uploaded', depFormatDateTime(a['uploaded_at'])),
          _kv('Uploaded by', (a['uploaded_by'] ?? '—').toString()),
          _kv(
            'Performance date',
            a['performance_date'] == null
                ? 'Not specified'
                : depFormatDate(a['performance_date']),
          ),
          _kv(
            'Financial year',
            (a['financial_year'] ?? '').toString().isEmpty
                ? 'Not specified'
                : a['financial_year'].toString(),
          ),
          _kv('Confirmed', depFormatDateTime(a['confirmed_at'])),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              ElevatedButton.icon(
                style: depPrimaryButton(),
                onPressed: () => _openOriginal(a['id'].toString()),
                icon: const Icon(Icons.open_in_new_rounded, size: 18),
                label: const Text('View / download'),
              ),
              OutlinedButton.icon(
                style: depSecondaryButton(),
                onPressed: _busy ? null : _pickAndUpload,
                icon: const Icon(Icons.swap_horiz_rounded, size: 18),
                label: const Text('Upload replacement'),
              ),
              OutlinedButton.icon(
                style: depSecondaryButton(),
                onPressed: () => _openDashboard(),
                icon: const Icon(Icons.dashboard_rounded, size: 18),
                label: const Text('Open dashboard'),
              ),
              ElevatedButton.icon(
                style: depPrimaryButton(),
                onPressed: _busy ? null : _processActive,
                icon: const Icon(Icons.document_scanner_rounded, size: 18),
                label: Text(
                  (a['structured_rows'] ?? 0) is num &&
                          (a['structured_rows'] as num) > 0
                      ? 'Review & re-save employee rows'
                      : 'Read report & publish employee rows',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _structuredSection(bool hasReference) {
    if (_allRows.isEmpty) {
      return DepCard(
        color: DepColors.navySoft,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.info_outline_rounded, color: DepColors.navy),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Structured employee details',
                    style: DepText.body.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    hasReference
                        ? 'The active report has no employee rows saved yet, so employees see "Not available". Tap "Read report & publish employee rows": Excel (.xlsx) and CSV files are read automatically; for a picture or PDF, enter each row from the document and confirm.'
                        : 'Employee-level balances appear here once a report is uploaded and its employee rows are published.',
                    style: DepText.muted,
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _summaryStats(),
        const SizedBox(height: 10),
        _filters(),
        const SizedBox(height: 10),
        _table(),
      ],
    );
  }

  Widget _summaryStats() {
    Money totalDeposit = Money.zero;
    var hasDeposit = false;
    Money totalDiff = Money.zero;
    var hasDiff = false;
    var totalMappedAccounts = 0;
    var hasMapped = false;

    for (final rawRow in _rows) {
      final r = rawRow as Map<String, dynamic>;
      final dep = Money.fromJson(r['deposit_balance']);
      if (dep != null) {
        totalDeposit = totalDeposit + dep;
        hasDeposit = true;
      }

      final diff = depDifference(
        r['deposit_balance'],
        r['june30_balance'],
        r['diff_vs_june30'] ?? r['difference'],
      );
      if (diff != null) {
        totalDiff = totalDiff + diff;
        hasDiff = true;
      }

      final rawMapped =
          r['mapped_accounts_count'] ??
          r['mapped_accounts'] ??
          r['mapped_no'] ??
          r['accounts_count'];
      final mapped = rawMapped is num
          ? rawMapped.toInt()
          : int.tryParse('${rawMapped ?? ''}');
      if (mapped != null) {
        totalMappedAccounts += mapped;
        hasMapped = true;
      }
    }

    final empCount =
        _rows.map((rawRow) => _rowKey(rawRow as Map<String, dynamic>)).toSet().length;
    final denominator = empCount > 0 ? empCount : 1;

    final depositText = hasDeposit ? totalDeposit.format() : 'Unavailable';
    final mappedText = hasMapped ? '$totalMappedAccounts' : 'Unavailable';
    final diffText = hasDiff ? totalDiff.format() : 'Unavailable';
    final avgMappedText = hasMapped
        ? (totalMappedAccounts / denominator).toStringAsFixed(1)
        : 'Unavailable';

    return buildMatchedSummaryStack(
      totalOutstandingDepositsToday: depositText,
      totalMappedAccounts: mappedText,
      netDepositDiff: diffText,
      avgMappedAccounts: avgMappedText,
    );
  }

  Widget _filters() {
    return DepCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('EMPLOYEE', style: DepText.label),
          const SizedBox(height: 8),
          DropdownButtonFormField<String?>(
            isExpanded: true,
            initialValue: _employee,
            decoration: InputDecoration(
              labelText: 'Employee',
              isDense: true,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10.0),
              ),
            ),
            items: [
              const DropdownMenuItem<String?>(
                value: null,
                child: Text('All employees'),
              ),
              ..._employees.map((rawE) {
                final e = rawE as Map<String, dynamic>;
                return DropdownMenuItem<String?>(
                  value: _rowKey(e),
                  child: Text(
                    '${e['employee_name'] ?? e['employee_username'] ?? ''}${(e['employee_staff_id'] ?? '').toString().isEmpty ? '' : ' (${e['employee_staff_id']})'}',
                    overflow: TextOverflow.ellipsis,
                  ),
                );
              }),
            ],
            onChanged: (v) => setState(() => _employee = v),
          ),
        ],
      ),
    );
  }

  Widget _table() {
    final headStyle = DepText.label.copyWith(color: Colors.white);
    return DepCard(
      padding: EdgeInsets.zero,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14.0),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 760),
            child: Column(
              children: [
                Container(
                  color: DepColors.navy,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 12,
                  ),
                  child: Row(
                    children: [
                      SizedBox(width: 40, child: Text('NO.', style: headStyle)),
                      SizedBox(
                        width: 190,
                        child: Text('EMPLOYEE NAME', style: headStyle),
                      ),
                      SizedBox(
                        width: 110,
                        child: Text('PERFORMANCE DATE', style: headStyle),
                      ),
                      SizedBox(
                        width: 130,
                        child: Text('DEPOSIT BALANCE', style: headStyle),
                      ),
                      SizedBox(
                        width: 130,
                        child: Text('JUNE 30 BALANCE', style: headStyle),
                      ),
                      SizedBox(
                        width: 160,
                        child: Text('DIFF. TODAY VS JUNE 30', style: headStyle),
                      ),
                    ],
                  ),
                ),
                ...List.generate(_rows.length, (i) {
                  final r = _rows[i] as Map<String, dynamic>;
                  final diff = depDifference(
                    r['deposit_balance'],
                    r['june30_balance'],
                    r['diff_vs_june30'] ?? r['difference'],
                  );
                  final neg = diff?.isNegative ?? false;
                  final cur = (r['currency'] ?? 'ETB').toString();
                  final dep = Money.fromJson(r['deposit_balance']);
                  final base = Money.fromJson(r['june30_balance']);
                  return Container(
                    decoration: BoxDecoration(
                      color: i.isEven ? Colors.white : const Color(0xFFFAFBFE),
                      border: const Border(
                        bottom: BorderSide(color: DepColors.line),
                      ),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 12,
                    ),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 40,
                          child: Text('${i + 1}', style: DepText.muted),
                        ),
                        SizedBox(
                          width: 190,
                          child: Text(
                            (r['employee_name'] ?? r['employee_username'] ?? '')
                                .toString(),
                            overflow: TextOverflow.ellipsis,
                            style: DepText.body.copyWith(
                              fontWeight: FontWeight.w700,
                              color: neg ? DepColors.negative : DepColors.text,
                            ),
                          ),
                        ),
                        SizedBox(
                          width: 110,
                          child: Text(
                            depFormatDate(r['performance_date']),
                            style: DepText.body,
                          ),
                        ),
                        SizedBox(
                          width: 130,
                          child: Text(
                            dep == null
                                ? 'Unavailable'
                                : '${dep.format()} $cur',
                            style: DepText.number,
                          ),
                        ),
                        SizedBox(
                          width: 130,
                          child: Text(
                            base == null
                                ? 'Unavailable'
                                : '${base.format()} $cur',
                            style: DepText.number,
                          ),
                        ),
                        SizedBox(
                          width: 160,
                          child: DepDifferenceText(diff: diff, currency: cur),
                        ),
                      ],
                    ),
                  );
                }),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ── History tab ───────────────────────────────────────────────────────────
  Widget _historyTab() {
    if (_reports.isEmpty) {
      return const DepEmpty(
        icon: Icons.folder_open_rounded,
        message: 'No documents uploaded yet.',
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 96),
      itemCount: _reports.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (_, i) {
        final r = _reports[i] as Map<String, dynamic>;
        final status = (r['reference_status'] ?? 'draft').toString();
        final color = switch (status) {
          'active' => DepColors.positive,
          'draft' => DepColors.orange,
          'replaced' => DepColors.navy,
          _ => DepColors.muted,
        };
        final label = switch (status) {
          'active' => 'Active',
          'draft' => 'Draft',
          'replaced' => 'Replaced',
          _ => 'Archived',
        };
        return DepCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    _fileIcon((r['file_type'] ?? '').toString()),
                    color: DepColors.navy,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      r['original_filename'].toString(),
                      overflow: TextOverflow.ellipsis,
                      style: DepText.body.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                  _pill(label, color),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'Uploaded ${depFormatDateTime(r['uploaded_at'])} by ${r['uploaded_by']}',
                style: DepText.muted,
              ),
              Text(
                'Performance date: ${r['performance_date'] == null ? 'not specified' : depFormatDate(r['performance_date'])}'
                ' • FY: ${(r['financial_year'] ?? '').toString().isEmpty ? 'not specified' : r['financial_year']}',
                style: DepText.muted,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  if (status == 'draft')
                    ElevatedButton.icon(
                      style: depPrimaryButton(),
                      onPressed: _busy ? null : () => _useAsActive(r),
                      icon: const Icon(Icons.verified_rounded, size: 18),
                      label: const Text('Use as active reference'),
                    ),
                  OutlinedButton.icon(
                    style: depSecondaryButton(),
                    onPressed: () => _openOriginal(r['id'].toString()),
                    icon: const Icon(Icons.download_rounded, size: 18),
                    label: const Text('View / download'),
                  ),
                  if (status == 'draft' || status == 'active')
                    TextButton.icon(
                      onPressed: () => _archive(r['id'].toString()),
                      icon: const Icon(
                        Icons.archive_rounded,
                        size: 18,
                        color: DepColors.muted,
                      ),
                      label: const Text(
                        'Archive',
                        style: TextStyle(color: DepColors.muted),
                      ),
                    ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  // ── helpers ───────────────────────────────────────────────────────────────
  IconData _fileIcon(String type) {
    if (type == 'pdf') return Icons.picture_as_pdf_rounded;
    if (type == 'xlsx' || type == 'xls') return Icons.table_chart_rounded;
    return Icons.image_rounded;
  }

  Widget _pill(String text, Color color) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(20.0),
    ),
    child: Text(text, style: DepText.label.copyWith(color: color)),
  );

  Widget _kv(String k, String v) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(width: 120, child: Text(k, style: DepText.muted)),
        Expanded(child: Text(v, style: DepText.body)),
      ],
    ),
  );

  /// Reads the already-saved active document (no re-upload), lets the manager
  /// review the values, then links them to branch employees in Supabase.
  Future<void> _processActive({
    String? message,
    String? reportId,
    String? filename,
    String? fileType,
  }) async {
    final id = reportId ?? _active['id']?.toString();
    if (id == null) return;
    final ftype = fileType ?? (_active['file_type'] ?? '').toString();
    final fname = filename ?? (_active['original_filename'] ?? '').toString();
    setState(() {
      _busy = true;
      _busyLabel = 'Reading the report…';
    });
    DepositExtraction ex;
    try {
      ex = await _svc.extractFromReport(reportId: id, fileType: ftype);
    } on DepositExtractionException catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Report could not be read'),
          content: Text(e.message),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('OK'),
            ),
          ],
        ),
      );
      _load();
      return;
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      depSnack(context, 'Could not read the report: $e', error: true);
      _load();
      return;
    }
    if (!mounted) return;
    setState(() => _busy = false);
    final reviewed = await showDepositExtractionReview(
      context,
      filename: fname,
      extraction: ex,
    );
    if (reviewed == null || !mounted) {
      _load();
      return;
    }
    setState(() {
      _busy = true;
      _busyLabel = 'Saving employee records…';
    });
    try {
      final res = await _svc.saveActiveRows(
        reportId: id,
        rows: reviewed.rows,
        performanceDate:
            reviewed.performanceDate ??
            DateTime.tryParse(_active['performance_date']?.toString() ?? ''),
      );
      String custNote = '';
      String? custError;
      if (ex.customers.isNotEmpty) {
        try {
          final cres = await _svc.saveCustomerRows(
            reportId: id,
            rows: ex.customers,
          );
          final saved = cres['rows'] ?? 0;
          final dupes = cres['duplicates'] ?? 0;
          custNote =
              ' $saved customer records saved'
              '${(dupes is num && dupes > 0) ? ' ($dupes duplicates skipped)' : ''}.';
        } catch (e) {
          custError = DepositPerformanceService.friendly(e);
        }
      }
      if (!mounted) return;
      setState(() => _busy = false);
      final pub = res['published'] ?? 0;
      final flagged = res['flagged'] ?? 0;
      depSnack(
        context,
        custError != null
            ? 'Employee rows saved, but customer records were NOT saved: $custError'
            : '$pub employee records are now live on the dashboard'
                  '${(flagged is num && flagged > 0) ? '; $flagged rows need attention (unmatched or missing deposit).' : '.'}'
                  '$custNote',
        error: custError != null,
      );
      await _openDashboard(message);
      _load();
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      depSnack(context, DepositPerformanceService.friendly(e), error: true);
    }
  }
}

class _UploadDetails {
  final DateTime? date;
  final String fy;
  final bool activate;
  _UploadDetails(this.date, this.fy, this.activate);
}

class ReferenceKpiCard extends StatelessWidget {
  final String title;
  final String value;
  final IconData icon;
  final Color headerColor;
  final Color valueColor;
  final double progress;

  const ReferenceKpiCard({
    super.key,
    required this.title,
    required this.value,
    required this.icon,
    required this.headerColor,
    required this.valueColor,
    this.progress = 0.25,
  });

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.of(context).size.width;
    final isCompact = width < 420;
    final clampedProgress = progress.clamp(0.05, 1.0);
    final trackColor = headerColor.withValues(alpha: 0.14);

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            color: headerColor,
            padding: EdgeInsets.symmetric(
              horizontal: isCompact ? 10 : 14,
              vertical: isCompact ? 7 : 9,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  icon,
                  color: Colors.white,
                  size: isCompact ? 15 : 17,
                ),
                const SizedBox(width: 7),
                Flexible(
                  child: Text(
                    title.toUpperCase(),
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: isCompact ? 10.5 : 12,
                      letterSpacing: 0.4,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Container(
            color: Colors.white,
            padding: EdgeInsets.fromLTRB(
              isCompact ? 12 : 16,
              isCompact ? 7 : 8,
              isCompact ? 12 : 16,
              0,
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: SizedBox(
                height: 4.5,
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    return Stack(
                      children: [
                        Container(
                          width: constraints.maxWidth,
                          color: trackColor,
                        ),
                        Container(
                          width: constraints.maxWidth * clampedProgress,
                          color: headerColor,
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
          Container(
            color: Colors.white,
            padding: EdgeInsets.fromLTRB(
              isCompact ? 10 : 14,
              isCompact ? 6 : 8,
              isCompact ? 10 : 14,
              isCompact ? 10 : 12,
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                value,
                textAlign: TextAlign.center,
                maxLines: 1,
                style: TextStyle(
                  color: valueColor,
                  fontWeight: FontWeight.w800,
                  fontSize: isCompact ? 20 : 24,
                  height: 1.15,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
