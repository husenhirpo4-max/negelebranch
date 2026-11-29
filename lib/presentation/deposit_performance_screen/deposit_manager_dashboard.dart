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
  List> _reports = [];
  List> _allRows = [];
  List> get _rows => _employee == null
      ? _allRows
      : _allRows.where((r) => _rowKey(r) == _employee).toList();
  List> _employees = [];

  String? _employee;

  /// Employee ID + Branch from the report row (never the name alone).
  static String _rowKey(Map<String, dynamic> r) {
    final id = (r['employee_staff_id'] ?? '').toString().trim().toUpperCase();
    final br = (r['branch_raw'] ?? '').toString().trim().toUpperCase();
    return id.isEmpty
        ? 'NAME:${(r['employee_name'] ?? r['employee_username'] ?? '').toString().trim().toUpperCase()}\vert{}$br'
        : '$id\vert{}$br';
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
      final mergedRows = List>.from(
        results[2] as List,
      );
      // Employees present in the customer file but missing from the published
      // overview (e.g. Hussien Hirpo Boke, the branch manager) are appended,
      // never duplicated. Dedupe on Employee ID alone (fallback: name).
      try {
        final extra = await _svc.overviewMissingEmployees();
        String idOnly(Map<String, dynamic> r) {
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
        _reports = results[1] as List>;
        _allRows = mergedRows;
        // Employee dropdown comes from the latest published report plus any
        // employee found only in its customer file.
        final seen = <String>{};
        _employees = [
          for (final r in _allRows)
            if (seen.add(_rowKey(r))) r,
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
        depSnack(context, DepositPerformanceService.friendly(e),
