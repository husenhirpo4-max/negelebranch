import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../main.dart' show checkForAppUpdate;
import '../../routes/app_routes.dart';
import '../../services/supabase_service.dart';
import '../../theme/app_theme.dart';
import './widgets/home_recent_submissions_widget.dart';
import './widgets/task_alert_popup.dart';
import './widgets/task_notification_widget.dart';

// ── Menu item model ──────────────────────────────────────────────────────────
class _MenuItem {
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  const _MenuItem({
    required this.label,
    required this.icon,
    required this.color,
    required this.onTap,
  });
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  bool _isLoading = false;
  var _todayKpi = {};
  bool _hasSubmittedToday = false;
  int _pendingCount = 0;
  List<String> _submittedStaffNames = [];
  List<String> _notSubmittedStaffNames = [];
  int? _explicitSubmittedCount;
  int? _explicitNotSubmittedCount;
  String _submissionDebugNote = '';
  RealtimeChannel? _realtimeChannel;
  bool _alertShown = false;
  Map? _latestLetter;
  // Guard against concurrent duplicate _loadData calls triggered by realtime events
  bool _loadDataInProgress = false;

  // ── Employee menu permissions (for staff users) ───────────────────────────
  final List _grantedMenuPerms = [];

  StaffUser? get _user => SupabaseService.instance.currentUser;
  bool get _isManager => _user?.isManager ?? false;
  bool get _isDirector => _user?.isDirector ?? false;
  bool get _isAreaManager => _user?.isAreaManager ?? false;
  bool get _isSuperAdmin => _user?.isSuperAdmin ?? false;
  bool get _isManagerOrDirector => _isManager || _isDirector || _isSuperAdmin;
  bool get _canCreateTasks => _user?.canCreateTasks ?? false;
  bool get _isHussienh => (_user?.username ?? '').toLowerCase() == 'hussienh';
  bool get _isBusked => (_user?.username ?? '').toLowerCase() == 'busked';

  bool get _isArsiNegeleBranch {
    final b = (_user?.branch ?? '').toLowerCase();
    return b.contains('arsi negele') || b.contains('arsinegele');
  }

  bool get _isRelationshipOfficer {
    final roleText = (_user?.role ?? '').toLowerCase();
    return _isBusked || roleText.contains('relationship') || roleText == 'ro';
  }

  int get _submittedCount =>
      _explicitSubmittedCount ?? _submittedStaffNames.length;

  int get _notSubmittedCount =>
      _explicitNotSubmittedCount ?? _notSubmittedStaffNames.length;

  String get _appBarTitle {
    if (_isAreaManager) {
      return 'Habtamu Ambaye – Area Manager of Hawassa & Dilla Area';
    } else if (_isDirector) {
      return 'Director';
    } else if (_isSuperAdmin && _isHussienh) {
      return 'Super Admin & Arsi Negele Branch Manager';
    } else if (_isSuperAdmin) {
      return 'Super Administrator';
    } else if (_isManager) {
      return 'Branch Manager';
    }
    return _user?.fullName.split(' ').first ?? 'Staff';
  }

  String get _managerRoleLabel {
    if (_isAreaManager) return 'Area Manager – Hawassa & Dilla Area';
    if (_isDirector) return 'Director';
    if (_isSuperAdmin && _isHussienh) return 'Super Admin & Branch Manager';
    if (_isSuperAdmin) return 'Super Administrator';
    return 'Branch Manager';
  }

  String get _managerSubtitle {
    if (_isAreaManager) {
      final sel = SupabaseService.instance.directorSelectedBranch;
      return sel ?? 'Hawassa & Dilla Area';
    }
    if (_isDirector) {
      return SupabaseService.instance.directorSelectedBranch ?? 'All Branches';
    }
    if (_isSuperAdmin && _isHussienh) {
      return 'All Branches (Arsi Negele Home Branch)';
    }
    return _user?.branch ?? 'Branch';
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadData();
    _subscribeRealtime();
    _loadMenuPermissions();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _checkForUpdates();
      _showTaskAlertIfNeeded();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkForUpdates();
    }
  }

  Future<void> _checkForUpdates() async {
    if (!mounted) return;
    await checkForAppUpdate(context);
  }

  Future<void> _showTaskAlertIfNeeded() async {
    if (_alertShown) return;
    _alertShown = true;
    final username = _user?.username ?? '';
    if (username.isEmpty) return;
    if (!(_isManagerOrDirector) && mounted) {
      await TaskAlertPopup.showIfNeeded(context, username);
    }
  }

  @override
  void dispose() {
    _realtimeChannel?.unsubscribe();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _subscribeRealtime() {
    _realtimeChannel = SupabaseService.instance.subscribeToAllChanges(
      _loadData,
    );
  }

  void _extractSubmissionListsFromKpi(Map kpi) {
    final submitted = <String>[];
    final notSubmitted = <String>[];

    List<String> parseNames(dynamic raw) {
      if (raw is! Iterable) return const [];
      final out = <String>[];
      for (final item in raw) {
        if (item is String && item.trim().isNotEmpty) {
          out.add(item.trim());
        } else if (item is Map) {
          final name =
              (item['full_name'] ??
                      item['name'] ??
                      item['staff_name'] ??
                      item['username'] ??
                      '')
                  .toString()
                  .trim();
          if (name.isNotEmpty) out.add(name);
        }
      }
      return out;
    }

    for (final key in [
      'submitted_staff',
      'submitted_employees',
      'submitted_names',
      'submitted_list',
    ]) {
      final parsed = parseNames(kpi[key]);
      if (parsed.isNotEmpty) {
        submitted.addAll(parsed);
        break;
      }
    }

    for (final key in [
      'not_submitted_staff',
      'not_submitted_employees',
      'not_submitted_names',
      'pending_staff',
      'not_submitted_list',
    ]) {
      final parsed = parseNames(kpi[key]);
      if (parsed.isNotEmpty) {
        notSubmitted.addAll(parsed);
        break;
      }
    }

    int? parseCount(dynamic val) {
      if (val is int) return val;
      if (val is num) return val.toInt();
      if (val != null) return int.tryParse(val.toString());
      return null;
    }

    final subCount = parseCount(
      kpi['submitted_count'] ?? kpi['submitted'] ?? kpi['total_submitted'],
    );
    final notSubCount = parseCount(
      kpi['not_submitted_count'] ??
          kpi['not_submitted'] ??
          kpi['total_not_submitted'],
    );

    if (submitted.isNotEmpty) _submittedStaffNames = submitted;
    if (notSubmitted.isNotEmpty) _notSubmittedStaffNames = notSubmitted;
    if (subCount != null) _explicitSubmittedCount = subCount;
    if (notSubCount != null) _explicitNotSubmittedCount = notSubCount;
  }

  String? _resolveActiveBranchFilter() {
    if (_isDirector || _isAreaManager) {
      final sel = SupabaseService.instance.directorSelectedBranch;
      if (sel == null || sel.trim().isEmpty || sel == 'All Branches') {
        return null;
      }
      return sel.trim();
    }
    if (_isSuperAdmin && _isHussienh) {
      return null;
    }
    final branch = _user?.branch?.trim();
    return (branch == null || branch.isEmpty) ? null : branch;
  }

  String _extractDateKey(dynamic raw) {
    if (raw == null) return '';
    final str = raw.toString().trim();
    if (str.isEmpty) return '';
    if (str.length >= 10 && RegExp(r'^\d{4}-\d{2}-\d{2}').hasMatch(str)) {
      return str.substring(0, 10);
    }
    final parsed = DateTime.tryParse(str);
    if (parsed != null) {
      final local = parsed.toLocal();
      return '${local.year}-${local.month.toString().padLeft(2, '0')}-${local.day.toString().padLeft(2, '0')}';
    }
    return str;
  }

  bool _isExplicitlyUnsubmittedReport(Map report) {
    final status =
        (report['status'] ?? report['submission_status'] ?? report['state'] ?? '')
            .toString()
            .trim()
            .toLowerCase();
    if (status == 'draft' ||
        status == 'pending' ||
        status == 'not_submitted' ||
        status == 'unsubmitted') {
      return true;
    }
    if (report.containsKey('is_submitted') && report['is_submitted'] == false) {
      return true;
    }
    return false;
  }

  Future<List> _tryQueryTable(
    SupabaseClient client,
    List<String> candidates,
  ) async {
    Object? lastError;
    for (final table in candidates) {
      try {
        final raw = await client.from(table).select();
        if (raw is List) {
          return raw;
        }
      } catch (e) {
        lastError = e;
      }
    }
    throw Exception('Table query failed ($candidates): $lastError');
  }

  Future<void> _loadBranchSubmissionLists(String dateKey) async {
    try {
      final client = SupabaseService.instance.client;
      final branchFilter = _resolveActiveBranchFilter();

      final rawStaff = await _tryQueryTable(client, [
        'profiles',
        'staff',
        'users',
      ]);

      final staffMaps = rawStaff.map((e) => Map.from(e as Map)).toList();

      final filteredStaff = staffMaps.where((row) {
        if (row.containsKey('is_active') && row['is_active'] == false) {
          return false;
        }
        if (row.containsKey('active') && row['active'] == false) {
          return false;
        }
        if (branchFilter != null) {
          final rowBranch =
              (row['branch'] ?? row['branch_name'] ?? row['branch_id'] ?? '')
                  .toString()
                  .trim()
                  .toLowerCase();
          if (rowBranch.isNotEmpty &&
              !rowBranch.contains(branchFilter.toLowerCase()) &&
              !branchFilter.toLowerCase().contains(rowBranch)) {
            return false;
          }
        }
        return true;
      }).toList();

      final identifierToDisplayName = <String, String>{};
      final allStaffDisplayNames = <String, String>{};

      for (final staff in filteredStaff) {
        final displayName =
            (staff['full_name'] ??
                    staff['name'] ??
                    staff['staff_name'] ??
                    staff['username'] ??
                    '')
                .toString()
                .trim();
        if (displayName.isEmpty) continue;

        final canonicalKey =
            (staff['id'] ??
                    staff['user_id'] ??
                    staff['username'] ??
                    displayName)
                .toString()
                .trim()
                .toLowerCase();
        allStaffDisplayNames[canonicalKey] = displayName;

        for (final keyField in ['id', 'user_id', 'employee_id', 'username']) {
          final val = staff[keyField]?.toString().trim().toLowerCase();
          if (val != null && val.isNotEmpty) {
            identifierToDisplayName[val] = displayName;
          }
        }
      }

      final rawReports = await _tryQueryTable(client, [
        'daily_activity_reports',
        'daily_reports',
        'reports',
      ]);

      final submittedKeys = <String>{};
      final submittedNamesSet = <String>{};
      int matchingDateReports = 0;

      for (final rawRep in rawReports) {
        final report = Map.from(rawRep as Map);
        if (_isExplicitlyUnsubmittedReport(report)) continue;

        final rawDate =
            report['report_date'] ??
            report['date'] ??
            report['submitted_at'] ??
            report['created_at'];
        final reportDay = _extractDateKey(rawDate);
        if (reportDay != dateKey) continue;

        final repBranch =
            (report['branch'] ??
                    report['branch_name'] ??
                    report['branch_id'] ??
                    '')
                .toString()
                .trim()
                .toLowerCase();
        if (branchFilter != null &&
            repBranch.isNotEmpty &&
            !repBranch.contains(branchFilter.toLowerCase()) &&
            !branchFilter.toLowerCase().contains(repBranch)) {
          continue;
        }

        matchingDateReports++;

        for (final idField in [
          'staff_id',
          'user_id',
          'employee_id',
          'username',
          'submitted_by',
        ]) {
          final idVal = report[idField]?.toString().trim().toLowerCase();
          if (idVal != null && idVal.isNotEmpty) {
            submittedKeys.add(idVal);
            final matchedName = identifierToDisplayName[idVal];
            if (matchedName != null && matchedName.isNotEmpty) {
              submittedNamesSet.add(matchedName);
            }
          }
        }

        final directName =
            (report['full_name'] ??
                    report['staff_name'] ??
                    report['employee_name'] ??
                    report['name'] ??
                    '')
                .toString()
                .trim();
        if (directName.isNotEmpty) {
          submittedNamesSet.add(directName);
        }
      }

      if (allStaffDisplayNames.isEmpty && submittedNamesSet.isEmpty) {
        if (!mounted) return;
        setState(() {
          _submissionDebugNote =
              'Date: $dateKey · Staff rows: ${filteredStaff.length} · Matching reports: $matchingDateReports';
        });
        return;
      }

      final submittedList = <String>[];
      final notSubmittedList = <String>[];

      for (final entry in allStaffDisplayNames.entries) {
        final canonicalKey = entry.key;
        final displayName = entry.value;

        final isSubmitted =
            submittedNamesSet.contains(displayName) ||
            submittedKeys.contains(canonicalKey) ||
            filteredStaff.any((s) {
              if (((s['full_name'] ??
                          s['name'] ??
                          s['staff_name'] ??
                          s['username'] ??
                          '')
                      .toString()
                      .trim()) !=
                  displayName) {
                return false;
              }
              return ['id', 'user_id', 'employee_id', 'username'].any((k) {
                final v = s[k]?.toString().trim().toLowerCase();
                return v != null && v.isNotEmpty && submittedKeys.contains(v);
              });
            });

        if (isSubmitted) {
          submittedList.add(displayName);
        } else {
          notSubmittedList.add(displayName);
        }
      }

      for (final extraName in submittedNamesSet) {
        if (!submittedList.contains(extraName)) {
          submittedList.add(extraName);
        }
      }

      submittedList.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
      notSubmittedList.sort(
        (a, b) => a.toLowerCase().compareTo(b.toLowerCase()),
      );

      if (!mounted) return;
      setState(() {
        _submittedStaffNames = submittedList;
        _notSubmittedStaffNames = notSubmittedList;
        _explicitSubmittedCount = null;
        _explicitNotSubmittedCount = null;
        _submissionDebugNote =
            'Date: $dateKey · Staff rows: ${filteredStaff.length} · Matching reports: $matchingDateReports';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _submissionDebugNote = e.toString();
      });
    }
  }

  void _showStaffSubmissionSheet({
    required String title,
    required List<String> names,
    required Color accentColor,
    required IconData icon,
  }) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(icon, color: accentColor, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '$title (${names.length})',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              const Divider(height: 1),
              const SizedBox(height: 8),
              if (names.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'No staff names available for this status.',
                        style: TextStyle(
                          fontSize: 13,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                      if (_submissionDebugNote.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          _submissionDebugNote,
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppTheme.textSecondary,
                          ),
                        ),
                      ],
                    ],
                  ),
                )
              else
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 320),
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: names.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (_, index) => ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: CircleAvatar(
                        radius: 14,
                        backgroundColor: accentColor.withAlpha(24),
                        child: Text(
                          '${index + 1}',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: accentColor,
                          ),
                        ),
                      ),
                      title: Text(
                        names[index],
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSubmissionStatusBelowMore(ThemeData theme) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.primary.withAlpha(40)),
        boxShadow: [
          BoxShadow(
            color: AppTheme.cardShadowColor,
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => _showStaffSubmissionSheet(
                title: 'Submitted Activity Report',
                names: _submittedStaffNames,
                accentColor: Colors.green.shade700,
                icon: Icons.check_circle_rounded,
              ),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: Colors.green.withAlpha(18),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.green.withAlpha(70)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.check_circle_rounded,
                      size: 16,
                      color: Colors.green.shade700,
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        'Submitted: $_submittedCount',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: Colors.green.shade800,
                          fontWeight: FontWeight.w700,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => _showStaffSubmissionSheet(
                title: 'Not Submitted Activity Report',
                names: _notSubmittedStaffNames,
                accentColor: AppTheme.accentDark,
                icon: Icons.pending_actions_rounded,
              ),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: AppTheme.accent.withAlpha(20),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: AppTheme.accent.withAlpha(90)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
                      Icons.pending_actions_rounded,
                      size: 16,
                      color: AppTheme.accentDark,
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        'Not Submitted: $_notSubmittedCount',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: AppTheme.accentDark,
                          fontWeight: FontWeight.w700,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _loadData() async {
    if (!mounted) return;
    if (_loadDataInProgress) return;
    _loadDataInProgress = true;
    setState(() => _isLoading = true);
    try {
      final today = DateTime.now();
      final dateKey =
          '${today.year}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';

      if (_isManagerOrDirector) {
        final kpi = await SupabaseService.instance
            .getCumulativeKpiForDate(dateKey)
            .timeout(const Duration(seconds: 15), onTimeout: () => {});
        final count = await SupabaseService.instance.getPendingCount().timeout(
          const Duration(seconds: 10),
          onTimeout: () => 0,
        );
        if (mounted) {
          setState(() {
            _todayKpi = kpi;
            _pendingCount = count;
            if (kpi is Map) {
              _extractSubmissionListsFromKpi(kpi);
            }
          });
        }
        await _loadBranchSubmissionLists(dateKey);
      } else {
        final submitted = await SupabaseService.instance
            .hasSubmittedToday(_user?.username ?? '')
            .timeout(const Duration(seconds: 10), onTimeout: () => false);
        final letter = await SupabaseService.instance
            .getLatestLetterForEmployee()
            .timeout(const Duration(seconds: 10), onTimeout: () => null);
        if (mounted) {
          setState(() {
            _hasSubmittedToday = submitted;
            _latestLetter = letter is Map ? letter : null;
          });
        }
        await _loadMenuPermissions();
      }
    } catch (_) {}
    _loadDataInProgress = false;
    if (mounted) setState(() => _isLoading = false);
  }

  /// Load granted menu permissions from Supabase for the current staff user.
  /// Only runs for non-manager, non-director, non-admin users.
  Future<void> _loadMenuPermissions() async {
    final user = _user;
    if (user == null) return;
    if (user.isManager ||
        user.isDirector ||
        user.isAreaManager ||
        user.isSuperAdmin) {
      return;
    }
    try {
      final perms = await SupabaseService.instance
          .getEmployeeMenuPermissions(user.username)
          .timeout(const Duration(seconds: 10), onTimeout: () => []);
      if (mounted) {
        setState(() {
          _grantedMenuPerms.clear();
          if (perms is Iterable) {
            for (final p in perms) {
              if (p is Map && p['is_active'] == true) {
                _grantedMenuPerms.add(p);
              }
            }
          }
        });
      }
    } catch (_) {}
  }

  /// Check if the current staff user has been granted a specific menu permission.
  bool _hasGrantedMenu(String menuKey) {
    for (final p in _grantedMenuPerms) {
      if (p is Map && p['menu_key'] == menuKey && p['is_active'] == true) {
        return true;
      }
    }
    return false;
  }

  void _handleLogout() {
    SupabaseService.instance.logout();
    context.go(AppRoutes.initial);
  }

  Future<void> _showDirectorBranchSelector(ThemeData theme) async {
    final branches = [
      'All Branches',
      ...SupabaseService.instance.allKnownBranches,
    ];
    final currentBranch = SupabaseService.instance.directorSelectedBranch;
    final currentLabel = currentBranch ?? 'All Branches';

    final selected = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            Icon(
              Icons.account_tree_rounded,
              color: AppTheme.primary,
              size: 22,
            ),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'Select Branch',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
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
                  style: TextStyle(
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                    fontSize: 14,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                onTap: () => Navigator.pop(ctx, b),
              );
            }).toList(),
          ),
        ),
      ),
    );

    if (selected != null && mounted) {
      SupabaseService.instance.setDirectorBranch(
        selected == 'All Branches' ? null : selected,
      );
      setState(() {});
      _loadData();
    }
  }

  // ── Build authorized menu items per role ─────────────────────────────────
  List<_MenuItem> _buildMenuItems() {
    final items = <_MenuItem>[];

    if (_isHussienh) {
      items.addAll([
        _MenuItem(
          label: 'KPI Report',
          icon: Icons.bar_chart_rounded,
          color: AppTheme.accent,
          onTap: () => context.go(AppRoutes.branchKpiReportScreen),
        ),
        _MenuItem(
          label: 'Team Report',
          icon: Icons.groups_rounded,
          color: AppTheme.accentDark,
          onTap: () => context.go(AppRoutes.teamReportScreen),
        ),
        _MenuItem(
          label: 'Employees',
          icon: Icons.manage_accounts_rounded,
          color: AppTheme.primary,
          onTap: () => context.go(AppRoutes.employeesDataScreen),
        ),
        _MenuItem(
          label: 'Emp Report',
          icon: Icons.person_search_rounded,
          color: AppTheme.primaryLight,
          onTap: () => context.go(AppRoutes.employeeActivityReportScreen),
        ),
        _MenuItem(
          label: 'Rpt Details',
          icon: Icons.list_alt_rounded,
          color: AppTheme.primary,
          onTap: () => context.push(AppRoutes.reportDetailsScreen),
        ),
        _MenuItem(
          label: 'Tasks',
          icon: Icons.assignment_rounded,
          color: AppTheme.accent,
          onTap: () => context.go(AppRoutes.taskAssignmentScreen),
        ),
        _MenuItem(
          label: 'Req Reports',
          icon: Icons.assignment_turned_in_rounded,
          color: AppTheme.primaryLight,
          onTap: () => context.push(AppRoutes.managerRequestsScreen),
        ),
        _MenuItem(
          label: 'Branches',
          icon: Icons.account_balance_rounded,
          color: AppTheme.primary,
          onTap: () => context.push(AppRoutes.branchManagementScreen),
        ),
        _MenuItem(
          label: 'Activities',
          icon: Icons.category_rounded,
          color: AppTheme.primaryDark,
          onTap: () => context.push(AppRoutes.activityManagementScreen),
        ),
        _MenuItem(
          label: 'Actions',
          icon: Icons.admin_panel_settings_rounded,
          color: AppTheme.accentDark,
          onTap: () => context.push(AppRoutes.actionMenuScreen),
        ),
        _MenuItem(
          label: 'Plan',
          icon: Icons.assignment_turned_in_rounded,
          color: AppTheme.primary,
          onTap: () => context.push(AppRoutes.planScreen),
        ),
        _MenuItem(
          label: 'Scorecard',
          icon: Icons.leaderboard_rounded,
          color: AppTheme.primaryLight,
          onTap: () => context.push(AppRoutes.arsiNegeleScorecard),
        ),
        _MenuItem(
          label: 'Task Report',
          icon: Icons.assignment_turned_in_rounded,
          color: AppTheme.primary,
          onTap: () => context.push(AppRoutes.taskAssignmentReportScreen),
        ),
        _MenuItem(
          label: 'Loan Followup',
          icon: Icons.request_quote_rounded,
          color: AppTheme.accentDark,
          onTap: () => context.push(AppRoutes.loanFollowupScreen),
        ),
      ]);
    } else if (_isAreaManager) {
      items.addAll([
        _MenuItem(
          label: 'KPI Report',
          icon: Icons.bar_chart_rounded,
          color: AppTheme.accent,
          onTap: () => context.go(AppRoutes.branchKpiReportScreen),
        ),
        _MenuItem(
          label: 'Team Report',
          icon: Icons.groups_rounded,
          color: AppTheme.accentDark,
          onTap: () => context.go(AppRoutes.teamReportScreen),
        ),
        _MenuItem(
          label: 'Emp Report',
          icon: Icons.person_search_rounded,
          color: AppTheme.primaryLight,
          onTap: () => context.go(AppRoutes.employeeActivityReportScreen),
        ),
        _MenuItem(
          label: 'Rpt Details',
          icon: Icons.list_alt_rounded,
          color: AppTheme.primary,
          onTap: () => context.push(AppRoutes.reportDetailsScreen),
        ),
        _MenuItem(
          label: 'Tasks',
          icon: Icons.assignment_rounded,
          color: AppTheme.accent,
          onTap: () => context.go(AppRoutes.taskAssignmentScreen),
        ),
        _MenuItem(
          label: 'Requests',
          icon: Icons.inbox_rounded,
          color: AppTheme.primary,
          onTap: () => context.push(AppRoutes.areaManagerRequestsScreen),
        ),
        _MenuItem(
          label: 'Pending',
          icon: Icons.pending_actions_rounded,
          color: AppTheme.accent,
          onTap: () => context.push(AppRoutes.approvalDashboardScreen),
        ),
        _MenuItem(
          label: 'Report Mgmt',
          icon: Icons.admin_panel_settings_rounded,
          color: AppTheme.primaryDark,
          onTap: () => context.push(AppRoutes.branchManagerReportsScreen),
        ),
      ]);
    } else if (_isDirector) {
      items.addAll([
        _MenuItem(
          label: 'KPI Report',
          icon: Icons.bar_chart_rounded,
          color: AppTheme.accent,
          onTap: () => context.go(AppRoutes.branchKpiReportScreen),
        ),
        _MenuItem(
          label: 'Team Report',
          icon: Icons.groups_rounded,
          color: AppTheme.accentDark,
          onTap: () => context.go(AppRoutes.teamReportScreen),
        ),
        _MenuItem(
          label: 'Emp Report',
          icon: Icons.person_search_rounded,
          color: AppTheme.primaryLight,
          onTap: () => context.go(AppRoutes.employeeActivityReportScreen),
        ),
        _MenuItem(
          label: 'Rpt Details',
          icon: Icons.list_alt_rounded,
          color: AppTheme.primary,
          onTap: () => context.push(AppRoutes.reportDetailsScreen),
        ),
        _MenuItem(
          label: 'Tasks',
          icon: Icons.assignment_rounded,
          color: AppTheme.accent,
          onTap: () => context.go(AppRoutes.taskAssignmentScreen),
        ),
        _MenuItem(
          label: 'Pending',
          icon: Icons.pending_actions_rounded,
          color: AppTheme.accent,
          onTap: () => context.push(AppRoutes.approvalDashboardScreen),
        ),
        _MenuItem(
          label: 'Report Mgmt',
          icon: Icons.admin_panel_settings_rounded,
          color: AppTheme.primaryDark,
          onTap: () => context.push(AppRoutes.branchManagerReportsScreen),
        ),
        _MenuItem(
          label: 'Performer',
          icon: Icons.emoji_events_rounded,
          color: AppTheme.accent,
          onTap: () => context.push(AppRoutes.performerRankingReportScreen),
        ),
      ]);
    } else if (_isManager) {
      items.addAll([
        _MenuItem(
          label: 'KPI Report',
          icon: Icons.bar_chart_rounded,
          color: AppTheme.accent,
          onTap: () => context.go(AppRoutes.branchKpiReportScreen),
        ),
        _MenuItem(
          label: 'Team Report',
          icon: Icons.groups_rounded,
          color: AppTheme.accentDark,
          onTap: () => context.go(AppRoutes.teamReportScreen),
        ),
        _MenuItem(
          label: 'Employees',
          icon: Icons.manage_accounts_rounded,
          color: AppTheme.primary,
          onTap: () => context.go(AppRoutes.employeesDataScreen),
        ),
        _MenuItem(
          label: 'Emp Report',
          icon: Icons.person_search_rounded,
          color: AppTheme.primaryLight,
          onTap: () => context.go(AppRoutes.employeeActivityReportScreen),
        ),
        _MenuItem(
          label: 'Rpt Details',
          icon: Icons.list_alt_rounded,
          color: AppTheme.primary,
          onTap: () => context.push(AppRoutes.reportDetailsScreen),
        ),
        _MenuItem(
          label: 'Tasks',
          icon: Icons.assignment_rounded,
          color: AppTheme.accent,
          onTap: () => context.go(AppRoutes.taskAssignmentScreen),
        ),
        _MenuItem(
          label: 'Pending',
          icon: Icons.pending_actions_rounded,
          color: AppTheme.accent,
          onTap: () => context.push(AppRoutes.approvalDashboardScreen),
        ),
        _MenuItem(
          label: 'Report Mgmt',
          icon: Icons.admin_panel_settings_rounded,
          color: AppTheme.primaryDark,
          onTap: () => context.push(AppRoutes.branchManagerReportsScreen),
        ),
        _MenuItem(
          label: 'Actions',
          icon: Icons.gavel_rounded,
          color: AppTheme.accentDark,
          onTap: () => context.push(AppRoutes.actionMenuScreen),
        ),
        _MenuItem(
          label: 'Info',
          icon: Icons.folder_special_rounded,
          color: AppTheme.primary,
          onTap: () => context.push(AppRoutes.infoMenuScreen),
        ),
        _MenuItem(
          label: 'Plan',
          icon: Icons.assignment_turned_in_rounded,
          color: AppTheme.primaryLight,
          onTap: () => context.push(AppRoutes.planScreen),
        ),
        _MenuItem(
          label: 'Scorecard',
          icon: Icons.leaderboard_rounded,
          color: AppTheme.primary,
          onTap: () => context.push(AppRoutes.arsiNegeleScorecard),
        ),
        _MenuItem(
          label: 'Loan Followup',
          icon: Icons.request_quote_rounded,
          color: AppTheme.accentDark,
          onTap: () => context.push(AppRoutes.loanFollowupScreen),
        ),
      ]);
    } else {
      // Employee / Staff
      if (_canCreateTasks) {
        items.add(
          _MenuItem(
            label: 'Task Assign',
            icon: Icons.assignment_rounded,
            color: AppTheme.accent,
            onTap: () => context.go(AppRoutes.taskAssignmentScreen),
          ),
        );
      }
      items.addAll([
        _MenuItem(
          label: 'My Letters',
          icon: Icons.mail_rounded,
          color: AppTheme.primaryLight,
          onTap: () => context.push(AppRoutes.myLettersScreen),
        ),
        _MenuItem(
          label: 'Emp Report',
          icon: Icons.person_search_rounded,
          color: AppTheme.primaryLight,
          onTap: () => context.go(AppRoutes.employeeActivityReportScreen),
        ),
        _MenuItem(
          label: 'Info',
          icon: Icons.folder_special_rounded,
          color: AppTheme.primary,
          onTap: () => context.push(AppRoutes.infoMenuScreen),
        ),
      ]);

      if (_isArsiNegeleBranch) {
        items.add(
          _MenuItem(
            label: 'Plan',
            icon: Icons.assignment_turned_in_rounded,
            color: AppTheme.primaryLight,
            onTap: () => context.push(AppRoutes.planScreen),
          ),
        );
      }

      if (_hasGrantedMenu('scorecard') || _hasGrantedMenu('score_card')) {
        items.add(
          _MenuItem(
            label: 'Scorecard',
            icon: Icons.leaderboard_rounded,
            color: AppTheme.primary,
            onTap: () => context.push(AppRoutes.arsiNegeleScorecard),
          ),
        );
      }
      if (_hasGrantedMenu('kpi_report')) {
        items.add(
          _MenuItem(
            label: 'KPI Report',
            icon: Icons.bar_chart_rounded,
            color: AppTheme.accent,
            onTap: () => context.go(AppRoutes.branchKpiReportScreen),
          ),
        );
      }
      if (_hasGrantedMenu('team_report')) {
        items.add(
          _MenuItem(
            label: 'Team Report',
            icon: Icons.groups_rounded,
            color: AppTheme.accentDark,
            onTap: () => context.go(AppRoutes.teamReportScreen),
          ),
        );
      }
      if (_hasGrantedMenu('performance_metrics')) {
        items.add(
          _MenuItem(
            label: 'Performer',
            icon: Icons.emoji_events_rounded,
            color: AppTheme.accent,
            onTap: () => context.push(AppRoutes.performerRankingReportScreen),
          ),
        );
      }
      if (_hasGrantedMenu('ekub_collections') || _hasGrantedMenu('ekub')) {
        items.add(
          _MenuItem(
            label: 'Ekub',
            icon: Icons.savings_outlined,
            color: AppTheme.primaryLight,
            onTap: () => context.push(AppRoutes.ekubScreen),
          ),
        );
      }
      if ((_isRelationshipOfficer && _isArsiNegeleBranch) ||
          _hasGrantedMenu('loan_followup') ||
          _hasGrantedMenu('loan_follow_up')) {
        items.add(
          _MenuItem(
            label: 'Loan Followup',
            icon: Icons.request_quote_rounded,
            color: AppTheme.accentDark,
            onTap: () => context.push(AppRoutes.loanFollowupScreen),
          ),
        );
      }
      if (_hasGrantedMenu('submissions') || _hasGrantedMenu('rpt_details')) {
        items.add(
          _MenuItem(
            label: 'Rpt Details',
            icon: Icons.list_alt_rounded,
            color: AppTheme.primary,
            onTap: () => context.push(AppRoutes.reportDetailsScreen),
          ),
        );
      }
      if (_hasGrantedMenu('system_settings')) {
        items.add(
          _MenuItem(
            label: 'Settings',
            icon: Icons.settings_rounded,
            color: AppTheme.primaryDark,
            onTap: () => context.push(AppRoutes.telegramSettingsScreen),
          ),
        );
      }
    }

    if (!_isDirector && !_isAreaManager) {
      items.add(
        _MenuItem(
          label: 'Deposit',
          icon: Icons.account_balance_wallet_rounded,
          color: AppTheme.primary,
          onTap: _showDepositSubmenu,
        ),
      );
    }

    return items;
  }

  void _showDepositSubmenu() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18.0)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Deposit',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF26399A),
                ),
              ),
              const SizedBox(height: 8),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: const Color(0xFFFDF1E3),
                    borderRadius: BorderRadius.circular(10.0),
                  ),
                  child: const Icon(
                    Icons.insights_rounded,
                    color: Color(0xFFEA933E),
                  ),
                ),
                title: const Text(
                  'Deposit Performance',
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () {
                  Navigator.of(ctx).pop();
                  context.push(AppRoutes.depositPerformanceScreen);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hour = DateTime.now().hour;
    final greeting = hour < 12
        ? 'Good Morning'
        : hour < 17
        ? 'Good Afternoon'
        : 'Good Evening';

    return Scaffold(
      backgroundColor: AppTheme.backgroundLight,
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _loadData,
          color: AppTheme.accent,
          child: CustomScrollView(
            slivers: [
              SliverAppBar(
                backgroundColor: AppTheme.primary,
                elevation: 0,
                scrolledUnderElevation: 2,
                shadowColor: AppTheme.cardShadowColor,
                pinned: true,
                titleSpacing: 4,
                leading: Padding(
                  padding: const EdgeInsets.all(8.0),
                  child: Image.asset(
                    'assets/images/awash_logo-1784852610292.png',
                    fit: BoxFit.contain,
                    semanticLabel: 'Awash Bank official logo',
                  ),
                ),
                title: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '$greeting,',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: Colors.white.withAlpha(200),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      _appBarTitle,
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
                actions: [
                  PopupMenuButton<String>(
                    tooltip: 'More',
                    offset: const Offset(0, 48),
                    color: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 4,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'More',
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const Icon(
                            Icons.arrow_drop_down_rounded,
                            color: Colors.white,
                            size: 18,
                          ),
                        ],
                      ),
                    ),
                    itemBuilder: (ctx) {
                      final items = <PopupMenuEntry<String>>[];

                      if (_isManagerOrDirector || _isAreaManager) {
                        items.add(
                          PopupMenuItem<String>(
                            value: 'report_mgmt',
                            child: _moreMenuItem(
                              Icons.admin_panel_settings_rounded,
                              'Report Management',
                              AppTheme.primary,
                            ),
                          ),
                        );
                        items.add(
                          PopupMenuItem<String>(
                            value: 'password_activity',
                            child: _moreMenuItem(
                              Icons.lock_clock_rounded,
                              'Password Activity',
                              AppTheme.primaryLight,
                            ),
                          ),
                        );
                      }

                      if (_isManagerOrDirector ||
                          _isAreaManager ||
                          _canCreateTasks) {
                        items.add(
                          PopupMenuItem<String>(
                            value: 'task_report',
                            child: _moreMenuItem(
                              Icons.assignment_turned_in_rounded,
                              'Task Assignment Report',
                              AppTheme.primary,
                            ),
                          ),
                        );
                      }

                      if (_isManagerOrDirector || _isAreaManager) {
                        items.add(
                          PopupMenuItem<String>(
                            value: 'performer_ranking',
                            child: _moreMenuItem(
                              Icons.emoji_events_rounded,
                              'Performer Ranking Report',
                              AppTheme.accent,
                            ),
                          ),
                        );
                        items.add(
                          PopupMenuItem<String>(
                            value: 'comparison',
                            child: _moreMenuItem(
                              Icons.compare_arrows_rounded,
                              'Plan → Comparison',
                              AppTheme.primaryLight,
                            ),
                          ),
                        );
                        items.add(
                          PopupMenuItem<String>(
                            value: 'business_card',
                            child: _moreMenuItem(
                              Icons.badge_rounded,
                              'Business Card',
                              AppTheme.accent,
                            ),
                          ),
                        );
                      }

                      if (_isHussienh) {
                        items.add(
                          PopupMenuItem<String>(
                            value: 'app_version',
                            child: _moreMenuItem(
                              Icons.system_update_rounded,
                              'App Version Management',
                              AppTheme.primaryLight,
                            ),
                          ),
                        );
                        items.add(
                          PopupMenuItem<String>(
                            value: 'ekub_report',
                            child: _moreMenuItem(
                              Icons.savings_rounded,
                              'Ekub Report',
                              AppTheme.primary,
                            ),
                          ),
                        );
                      }

                      if (_isManagerOrDirector &&
                          !_isAreaManager &&
                          !_isDirector) {
                        items.add(
                          PopupMenuItem<String>(
                            value: 'daily_notes',
                            child: _moreMenuItem(
                              Icons.sticky_note_2_rounded,
                              'Daily Notes & Reminders',
                              AppTheme.accent,
                            ),
                          ),
                        );
                      }

                      return items;
                    },
                    onSelected: (value) {
                      switch (value) {
                        case 'report_mgmt':
                          context.push(AppRoutes.branchManagerReportsScreen);
                          break;
                        case 'password_activity':
                          context.push(AppRoutes.passwordChangeActivityScreen);
                          break;
                        case 'task_report':
                          context.push(AppRoutes.taskAssignmentReportScreen);
                          break;
                        case 'performer_ranking':
                          context.push(AppRoutes.performerRankingReportScreen);
                          break;
                        case 'comparison':
                          context.push(AppRoutes.comparisonScreen);
                          break;
                        case 'business_card':
                          context.push(AppRoutes.businessCardScreen);
                          break;
                        case 'app_version':
                          context.push(AppRoutes.adminVersionScreen);
                          break;
                        case 'ekub_report':
                          context.push(AppRoutes.ekubReportScreen);
                          break;
                        case 'daily_notes':
                          context.push(AppRoutes.dailyNotesScreen);
                          break;
                        case 'my_request':
                          if (_isAreaManager) {
                            context.push(AppRoutes.areaManagerRequestsScreen);
                          } else {
                            context.go(AppRoutes.myRequestScreen);
                          }
                          break;
                      }
                    },
                  ),
                  IconButton(
                    padding: const EdgeInsets.all(6),
                    constraints: const BoxConstraints(),
                    onPressed: () =>
                        context.push(AppRoutes.changePasswordScreen),
                    icon: const Icon(
                      Icons.lock_outline_rounded,
                      color: Colors.white,
                      size: 21,
                    ),
                    tooltip: 'Change Password',
                  ),
                  if (_isManagerOrDirector)
                    IconButton(
                      padding: const EdgeInsets.all(6),
                      constraints: const BoxConstraints(),
                      onPressed: () =>
                          context.push(AppRoutes.managerStaffPanelScreen),
                      icon: const Icon(
                        Icons.manage_accounts_rounded,
                        color: Colors.white,
                        size: 21,
                      ),
                      tooltip: 'Staff Credentials',
                    ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: CircleAvatar(
                      radius: 15,
                      backgroundColor: AppTheme.accent.withAlpha(220),
                      child: Text(
                        _isAreaManager
                            ? 'AM'
                            : _isDirector
                            ? 'DR'
                            : _isManager
                            ? 'BM'
                            : (_user?.username.length != null &&
                                      _user!.username.length >= 2
                                  ? _user!.username
                                        .substring(0, 2)
                                        .toUpperCase()
                                  : 'ST'),
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                          fontSize: 10,
                        ),
                      ),
                    ),
                  ),
                  IconButton(
                    padding: const EdgeInsets.fromLTRB(4, 6, 8, 6),
                    constraints: const BoxConstraints(),
                    onPressed: _handleLogout,
                    icon: const Icon(
                      Icons.logout_rounded,
                      color: Colors.white,
                      size: 20,
                    ),
                    tooltip: 'Logout',
                  ),
                ],
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                  child: _isLoading
                      ? const Center(
                          child: Padding(
                            padding: EdgeInsets.all(40),
                            child: CircularProgressIndicator(
                              color: AppTheme.accent,
                            ),
                          ),
                        )
                      : _isManagerOrDirector
                      ? _buildManagerContent(theme)
                      : _buildStaffContent(theme),
                ),
              ),
            ],
          ),
        ),
      ),
      floatingActionButton:
          (!_isManagerOrDirector && !_isAreaManager && !_hasSubmittedToday)
          ? FloatingActionButton.extended(
              onPressed: () => context.go(AppRoutes.dailyReportScreen),
              backgroundColor: AppTheme.accent,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.add_rounded),
              label: const Text(
                'Submit Report',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            )
          : null,
    );
  }

  // ── Quick Access Dropdown ─────────────────────────────────────────────────
  Widget _buildMenuGrid(ThemeData theme) {
    final items = _buildMenuItems();
    return _QuickAccessDropdown(items: items, theme: theme);
  }

  Widget _buildStaffContent(ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [AppTheme.primaryDark, AppTheme.primary],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: AppTheme.primaryDark.withAlpha(80),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Row(
            children: [
              CircleAvatar(
                radius: 24,
                backgroundColor: AppTheme.accent.withAlpha(200),
                child: Text(
                  _user?.username.length != null && _user!.username.length >= 2
                      ? _user!.username.substring(0, 2).toUpperCase()
                      : 'ST',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _user?.fullName ?? '',
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      '${_user?.team ?? ''} · ${_user?.username ?? ''}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: Colors.white.withAlpha(204),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: _hasSubmittedToday
                      ? Colors.green.withAlpha(200)
                      : AppTheme.accent.withAlpha(220),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  _hasSubmittedToday ? 'Submitted' : 'Pending',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (_hasSubmittedToday)
          _statusBanner(
            icon: Icons.check_circle_rounded,
            color: Colors.green,
            message: 'You have already submitted your report for today.',
          )
        else
          _statusBanner(
            icon: Icons.pending_actions_rounded,
            color: AppTheme.accent,
            message:
                'You have not submitted your daily report yet. Tap "Submit Report" below.',
          ),
        const SizedBox(height: 12),
        if (_latestLetter != null) _buildLatestLetterBanner(theme),
        if (_latestLetter != null) const SizedBox(height: 12),
        TaskNotificationWidget(
          username: _user?.username ?? '',
          onTap: () => context.push(AppRoutes.myTasksScreen),
        ),
        const SizedBox(height: 16),
        _buildMenuGrid(theme),
        const SizedBox(height: 12),
        _buildMoreMenuSection(theme),
        const SizedBox(height: 12),
        _buildSubmissionStatusBelowMore(theme),
        const SizedBox(height: 16),
        HomeRecentSubmissionsWidget(
          isManager: _isManager,
          currentUsername: _user?.username,
        ),
      ],
    );
  }

  Widget _statusBanner({
    required IconData icon,
    required Color color,
    required String message,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withAlpha(20),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withAlpha(80)),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                color: color.withAlpha(220),
                fontWeight: FontWeight.w500,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLatestLetterBanner(ThemeData theme) {
    final letter = _latestLetter!;
    final letterType = letter['letter_type']?.toString() ?? 'Letter';
    final managerName =
        letter['created_by_name']?.toString() ?? 'Branch Manager';
    final content = letter['letter_content']?.toString() ?? '';
    final isRead = letter['is_read'] as bool? ?? false;

    String dateStr = '';
    try {
      final rawDate =
          letter['letter_date']?.toString() ??
          letter['created_at']?.toString() ??
          '';
      if (rawDate.isNotEmpty) {
        final d = DateTime.parse(rawDate);
        const months = [
          'Jan',
          'Feb',
          'Mar',
          'Apr',
          'May',
          'Jun',
          'Jul',
          'Aug',
          'Sep',
          'Oct',
          'Nov',
          'Dec',
        ];
        dateStr = '${d.day} ${months[d.month - 1]} ${d.year}';
      }
    } catch (_) {}

    final preview = content.length > 120
        ? '${content.substring(0, 120)}...'
        : content;

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            AppTheme.primary.withAlpha(15),
            AppTheme.accent.withAlpha(10),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isRead ? AppTheme.primary.withAlpha(60) : AppTheme.accent,
          width: isRead ? 1 : 2,
        ),
        boxShadow: [
          BoxShadow(
            color: AppTheme.primary.withAlpha(20),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [AppTheme.primaryDark, AppTheme.primary],
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
              ),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(14),
              ),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: Colors.white.withAlpha(30),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(
                    Icons.mail_rounded,
                    color: Colors.white,
                    size: 16,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Latest Letter from Branch Manager',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: Colors.white.withAlpha(200),
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.5,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        letterType,
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                if (!isRead) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.accent,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: const Text(
                      'NEW',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.person_outline_rounded,
                      size: 13,
                      color: AppTheme.primary,
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        managerName,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppTheme.primary,
                          fontWeight: FontWeight.w600,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (dateStr.isNotEmpty) ...[
                      const SizedBox(width: 8),
                      Icon(
                        Icons.calendar_today_rounded,
                        size: 12,
                        color: AppTheme.textSecondary,
                      ),
                      const SizedBox(width: 3),
                      Text(
                        dateStr,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppTheme.textSecondary,
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 8),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppTheme.surfaceLight,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppTheme.primary.withAlpha(30)),
                  ),
                  child: Text(
                    preview,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppTheme.textPrimary,
                      height: 1.5,
                    ),
                    maxLines: 4,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () => _viewLatestLetter(letter),
                    icon: const Icon(Icons.open_in_new_rounded, size: 16),
                    label: Text(isRead ? 'Read Letter' : 'View Letter'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: isRead
                          ? AppTheme.primary
                          : AppTheme.accent,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                      textStyle: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _viewLatestLetter(Map letter) async {
    final letterId = letter['id']?.toString() ?? '';
    if (!(letter['is_read'] as bool? ?? false) && letterId.isNotEmpty) {
      await SupabaseService.instance.markLetterRead(letterId);
      if (mounted && _latestLetter != null) {
        setState(() {
          _latestLetter = {..._latestLetter!, 'is_read': true};
        });
      }
    }
    if (!mounted) return;
    context.push(AppRoutes.myLettersScreen);
  }

  Widget _buildManagerContent(ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [AppTheme.primaryDark, AppTheme.primary],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.white.withAlpha(60), width: 1),
            boxShadow: [
              BoxShadow(
                color: AppTheme.primaryDark.withAlpha(100),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(10),
                  boxShadow: [
                    BoxShadow(
                      color: AppTheme.accent.withAlpha(80),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                padding: const EdgeInsets.all(4),
                child: Image.asset(
                  'assets/images/awash_logo-1784852610292.png',
                  fit: BoxFit.contain,
                  semanticLabel: 'Awash Bank official logo',
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _managerRoleLabel,
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      _managerSubtitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: Colors.white.withAlpha(220),
                        fontWeight: FontWeight.w600,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              if (_isDirector || _isAreaManager) ...[
                const SizedBox(width: 6),
                TextButton.icon(
                  onPressed: () => _showDirectorBranchSelector(theme),
                  icon: const Icon(
                    Icons.filter_list_rounded,
                    color: Colors.white,
                    size: 16,
                  ),
                  label: const Text(
                    'Branch',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  style: TextButton.styleFrom(
                    backgroundColor: Colors.white.withAlpha(40),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 6,
                    ),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 8),
        _buildMenuGrid(theme),
        const SizedBox(height: 8),
        _buildMoreMenuSection(theme),
        const SizedBox(height: 8),
        _buildSubmissionStatusBelowMore(theme),
        const SizedBox(height: 8),
        _buildAwashLogoCard(),
        const SizedBox(height: 8),
        _buildDeveloperBadge(theme),
      ],
    );
  }

  Widget _buildAwashLogoCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(25),
            blurRadius: 12,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 140, maxHeight: 96),
          child: Image.asset(
            'assets/images/awash_logo-1784852610292.png',
            fit: BoxFit.contain,
            filterQuality: FilterQuality.high,
            semanticLabel: 'Awash Bank official logo',
          ),
        ),
      ),
    );
  }

  Widget _buildDeveloperBadge(ThemeData theme) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 14),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppTheme.primaryDark, AppTheme.primary],
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
        ),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withAlpha(60), width: 1),
        boxShadow: [
          BoxShadow(
            color: AppTheme.primaryDark.withAlpha(80),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(9),
              border: Border.all(
                color: Colors.white.withAlpha(180),
                width: 1.5,
              ),
              boxShadow: [
                BoxShadow(
                  color: AppTheme.accent.withAlpha(60),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(7.5),
              child: Image.asset(
                'assets/images/F140F368-AFAF-4C39-9C76-96687AAEF8F6-1789243320441.jpg',
                fit: BoxFit.cover,
                semanticLabel: 'Developer HHB profile photo',
              ),
            ),
          ),
          const SizedBox(width: 10),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Developed by HHB',
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.3,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  '${_user?.branch ?? 'Branch'} · Daily KPI System',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: Colors.white.withAlpha(190),
                    fontSize: 10,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _moreMenuItem(IconData icon, String label, Color color) {
    return Row(
      children: [
        Icon(icon, color: color, size: 20),
        const SizedBox(width: 10),
        Flexible(
          child: Text(
            label,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }

  /// Builds the More menu section shown directly below Quick Access.
  Widget _buildMoreMenuSection(ThemeData theme) {
    final moreItems = _buildMoreMenuItems();
    if (moreItems.isEmpty) return const SizedBox.shrink();
    return _MoreMenuDropdown(items: moreItems, theme: theme);
  }

  /// Builds the list of More menu items based on current user role/permissions.
  List<_MenuItem> _buildMoreMenuItems() {
    final items = <_MenuItem>[];

    if (_isManagerOrDirector || _isAreaManager) {
      items.addAll([
        _MenuItem(
          label: 'Report Management',
          icon: Icons.admin_panel_settings_rounded,
          color: AppTheme.primary,
          onTap: () => context.push(AppRoutes.branchManagerReportsScreen),
        ),
        _MenuItem(
          label: 'Password Activity',
          icon: Icons.lock_clock_rounded,
          color: AppTheme.primaryLight,
          onTap: () => context.push(AppRoutes.passwordChangeActivityScreen),
        ),
      ]);
    }

    if (_isManagerOrDirector || _isAreaManager || _canCreateTasks) {
      items.add(
        _MenuItem(
          label: 'Task Assignment Report',
          icon: Icons.assignment_turned_in_rounded,
          color: AppTheme.primary,
          onTap: () => context.push(AppRoutes.taskAssignmentReportScreen),
        ),
      );
    }

    if (_isManagerOrDirector || _isAreaManager) {
      items.addAll([
        _MenuItem(
          label: 'Performer Ranking Report',
          icon: Icons.emoji_events_rounded,
          color: AppTheme.accent,
          onTap: () => context.push(AppRoutes.performerRankingReportScreen),
        ),
        _MenuItem(
          label: 'Plan → Comparison',
          icon: Icons.compare_arrows_rounded,
          color: AppTheme.primaryLight,
          onTap: () => context.push(AppRoutes.comparisonScreen),
        ),
        _MenuItem(
          label: 'Business Card',
          icon: Icons.badge_rounded,
          color: AppTheme.accent,
          onTap: () => context.push(AppRoutes.businessCardScreen),
        ),
      ]);
    }

    if (_isHussienh) {
      items.addAll([
        _MenuItem(
          label: 'App Version Management',
          icon: Icons.system_update_rounded,
          color: AppTheme.primaryLight,
          onTap: () => context.push(AppRoutes.adminVersionScreen),
        ),
        _MenuItem(
          label: 'Ekub Report',
          icon: Icons.savings_rounded,
          color: AppTheme.primary,
          onTap: () => context.push(AppRoutes.ekubReportScreen),
        ),
      ]);
    }

    if (_isManagerOrDirector && !_isAreaManager && !_isDirector) {
      items.add(
        _MenuItem(
          label: 'Daily Notes & Reminders',
          icon: Icons.sticky_note_2_rounded,
          color: AppTheme.accent,
          onTap: () => context.push(AppRoutes.dailyNotesScreen),
        ),
      );
    }

    return items;
  }
}

// ── Quick Access Dropdown Widget ─────────────────────────────────────────────
class _QuickAccessDropdown extends StatefulWidget {
  final List<_MenuItem> items;
  final ThemeData theme;

  const _QuickAccessDropdown({required this.items, required this.theme});

  @override
  State<_QuickAccessDropdown> createState() => _QuickAccessDropdownState();
}

class _QuickAccessDropdownState extends State<_QuickAccessDropdown>
    with SingleTickerProviderStateMixin {
  bool _isExpanded = false;
  late AnimationController _animController;
  late Animation<double> _expandAnimation;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 250),
    );
    _expandAnimation = CurvedAnimation(
      parent: _animController,
      curve: Curves.easeInOut,
    );
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  void _toggleExpanded() {
    setState(() => _isExpanded = !_isExpanded);
    if (_isExpanded) {
      _animController.forward();
    } else {
      _animController.reverse();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GestureDetector(
          onTap: _toggleExpanded,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [AppTheme.primary, AppTheme.primaryLight],
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
              ),
              borderRadius: BorderRadius.circular(12),
              boxShadow: [
                BoxShadow(
                  color: AppTheme.primary.withAlpha(60),
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: Colors.white.withAlpha(30),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(
                    Icons.apps_rounded,
                    color: Colors.white,
                    size: 18,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Quick Access',
                        style: widget.theme.textTheme.titleSmall?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        '${widget.items.length} features available',
                        style: widget.theme.textTheme.bodySmall?.copyWith(
                          color: Colors.white.withAlpha(200),
                          fontSize: 11,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                AnimatedRotation(
                  turns: _isExpanded ? 0.5 : 0,
                  duration: const Duration(milliseconds: 250),
                  child: const Icon(
                    Icons.keyboard_arrow_down_rounded,
                    color: Colors.white,
                    size: 22,
                  ),
                ),
              ],
            ),
          ),
        ),
        SizeTransition(
          sizeFactor: _expandAnimation,
          child: Container(
            margin: const EdgeInsets.only(top: 4),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppTheme.primary.withAlpha(40)),
              boxShadow: [
                BoxShadow(
                  color: AppTheme.cardShadowColor,
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 4,
                          mainAxisSpacing: 10,
                          crossAxisSpacing: 8,
                          childAspectRatio: 0.78,
                        ),
                    itemCount: widget.items.length,
                    itemBuilder: (context, index) {
                      final item = widget.items[index];
                      return _DropdownMenuItem(
                        item: item,
                        onTap: () {
                          _toggleExpanded();
                          item.onTap();
                        },
                      );
                    },
                  ),
                ),
                GestureDetector(
                  onTap: _toggleExpanded,
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    decoration: BoxDecoration(
                      color: AppTheme.primary.withAlpha(10),
                      borderRadius: const BorderRadius.vertical(
                        bottom: Radius.circular(12),
                      ),
                      border: Border(
                        top: BorderSide(color: AppTheme.primary.withAlpha(30)),
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.keyboard_arrow_up_rounded,
                          color: AppTheme.primary,
                          size: 18,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'Close',
                          style: TextStyle(
                            color: AppTheme.primary,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _DropdownMenuItem extends StatelessWidget {
  final _MenuItem item;
  final VoidCallback onTap;

  const _DropdownMenuItem({required this.item, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: item.color.withAlpha(20),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: item.color.withAlpha(60), width: 1),
            ),
            child: Icon(item.icon, color: item.color, size: 22),
          ),
          const SizedBox(height: 4),
          Text(
            item.label,
            style: const TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: AppTheme.textPrimary,
            ),
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

// ── More Menu Dropdown Widget (shown below Quick Access) ─────────────────────
class _MoreMenuDropdown extends StatefulWidget {
  final List<_MenuItem> items;
  final ThemeData theme;

  const _MoreMenuDropdown({required this.items, required this.theme});

  @override
  State<_MoreMenuDropdown> createState() => _MoreMenuDropdownState();
}

class _MoreMenuDropdownState extends State<_MoreMenuDropdown>
    with SingleTickerProviderStateMixin {
  bool _isExpanded = false;
  late AnimationController _animController;
  late Animation<double> _expandAnimation;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 250),
    );
    _expandAnimation = CurvedAnimation(
      parent: _animController,
      curve: Curves.easeInOut,
    );
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  void _toggleExpanded() {
    setState(() => _isExpanded = !_isExpanded);
    if (_isExpanded) {
      _animController.forward();
    } else {
      _animController.reverse();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GestureDetector(
          onTap: _toggleExpanded,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF1A2E6B), AppTheme.primary],
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
              ),
              borderRadius: BorderRadius.circular(12),
              boxShadow: [
                BoxShadow(
                  color: AppTheme.primaryDark.withAlpha(60),
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: Colors.white.withAlpha(30),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(
                    Icons.more_horiz_rounded,
                    color: Colors.white,
                    size: 18,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'More',
                        style: widget.theme.textTheme.titleSmall?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        '${widget.items.length} additional features',
                        style: widget.theme.textTheme.bodySmall?.copyWith(
                          color: Colors.white.withAlpha(200),
                          fontSize: 11,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                AnimatedRotation(
                  turns: _isExpanded ? 0.5 : 0,
                  duration: const Duration(milliseconds: 250),
                  child: const Icon(
                    Icons.keyboard_arrow_down_rounded,
                    color: Colors.white,
                    size: 22,
                  ),
                ),
              ],
            ),
          ),
        ),
        SizeTransition(
          sizeFactor: _expandAnimation,
          child: Container(
            margin: const EdgeInsets.only(top: 4),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppTheme.primary.withAlpha(40)),
              boxShadow: [
                BoxShadow(
                  color: AppTheme.cardShadowColor,
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Column(
              children: [
                ...widget.items.asMap().entries.map((entry) {
                  final index = entry.key;
                  final item = entry.value;
                  final isLast = index == widget.items.length - 1;
                  return Column(
                    children: [
                      InkWell(
                        onTap: () {
                          _toggleExpanded();
                          item.onTap();
                        },
                        borderRadius: BorderRadius.circular(8),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 12,
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 38,
                                height: 38,
                                decoration: BoxDecoration(
                                  color: item.color.withAlpha(20),
                                  borderRadius: BorderRadius.circular(9),
                                  border: Border.all(
                                    color: item.color.withAlpha(60),
                                    width: 1,
                                  ),
                                ),
                                child: Icon(
                                  item.icon,
                                  color: item.color,
                                  size: 20,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  item.label,
                                  style: widget.theme.textTheme.bodyMedium
                                      ?.copyWith(
                                        fontWeight: FontWeight.w600,
                                        color: AppTheme.textPrimary,
                                      ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              Icon(
                                Icons.chevron_right_rounded,
                                color: item.color.withAlpha(160),
                                size: 18,
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (!isLast)
                        Divider(
                          height: 1,
                          indent: 66,
                          endIndent: 16,
                          color: AppTheme.primary.withAlpha(20),
                        ),
                    ],
                  );
                }),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
