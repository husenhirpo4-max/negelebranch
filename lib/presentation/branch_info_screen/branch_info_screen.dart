import 'package:flutter/material.dart';
import '../../services/supabase_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/watermark_background.dart';

class BranchInfoScreen extends StatefulWidget {
  const BranchInfoScreen({super.key});

  @override
  State<BranchInfoScreen> createState() => _BranchInfoScreenState();
}

class _BranchInfoScreenState extends State<BranchInfoScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    // 4 tabs: Staff, Ekub, Activities, Branch Info Management
    _tabController = TabController(length: 4, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final branch =
        SupabaseService.instance.currentUser?.branch ?? 'Arsi Negele Branch';

    return WatermarkBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: Column(
            children: [
              // ── Header ──────────────────────────────────────────────────
              Container(
                color: AppTheme.surfaceLight,
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        // Back button
                        if (Navigator.of(context).canPop())
                          IconButton(
                            icon: const Icon(
                              Icons.arrow_back_rounded,
                              color: AppTheme.primary,
                            ),
                            onPressed: () => Navigator.of(context).pop(),
                            tooltip: 'Back',
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(),
                          ),
                        if (Navigator.of(context).canPop())
                          const SizedBox(width: 8),
                        Image.asset(
                          'assets/images/awash_logo-1784852610292.png',
                          height: 34,
                          semanticLabel: 'Daily Activity logo',
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Branch Info Hub',
                                style: theme.textTheme.titleLarge?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: AppTheme.textPrimary,
                                ),
                              ),
                              Text(
                                branch,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: AppTheme.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    TabBar(
                      controller: _tabController,
                      labelColor: AppTheme.primary,
                      unselectedLabelColor: AppTheme.textSecondary,
                      indicatorColor: AppTheme.primary,
                      isScrollable: true,
                      tabAlignment: TabAlignment.start,
                      tabs: const [
                        Tab(
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.people_rounded, size: 16),
                              SizedBox(width: 6),
                              Text('Staff'),
                            ],
                          ),
                        ),
                        Tab(
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.savings_rounded, size: 16),
                              SizedBox(width: 6),
                              Text('Ekub'),
                            ],
                          ),
                        ),
                        Tab(
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.local_activity_rounded, size: 16),
                              SizedBox(width: 6),
                              Text('Activities'),
                            ],
                          ),
                        ),
                        Tab(
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.business_rounded, size: 16),
                              SizedBox(width: 6),
                              Text('Branch Mgmt'),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              // ── Tab Content ─────────────────────────────────────────────
              Expanded(
                child: TabBarView(
                  controller: _tabController,
                  children: [
                    _LiveStaffTab(branch: branch),
                    _LiveEkubTab(branch: branch),
                    _LiveActivityTab(branch: branch),
                    _BranchManagementTab(branch: branch),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── LIVE STAFF TAB (from staff_users table) ─────────────────────────────────

class _LiveStaffTab extends StatefulWidget {
  final String branch;
  const _LiveStaffTab({required this.branch});

  @override
  State<_LiveStaffTab> createState() => _LiveStaffTabState();
}

class _LiveStaffTabState extends State<_LiveStaffTab> {
  List<StaffUser> _allStaff = [];
  List<StaffUser> _filtered = [];
  bool _isLoading = false;
  String _searchQuery = '';
  String _roleFilter = 'All';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _isLoading = true);
    try {
      final staff = await SupabaseService.instance.getAllStaffUsersOrdered();
      if (mounted) {
        setState(() {
          _allStaff = staff;
          _applyFilter();
        });
      }
    } catch (_) {}
    if (mounted) setState(() => _isLoading = false);
  }

  void _applyFilter() {
    _filtered = _allStaff.where((s) {
      final matchSearch =
          _searchQuery.isEmpty ||
          s.fullName.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          s.username.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          s.team.toLowerCase().contains(_searchQuery.toLowerCase());
      final matchRole =
          _roleFilter == 'All' ||
          (_roleFilter == 'Manager' && s.isManager) ||
          (_roleFilter == 'Staff' && !s.isManager);
      return matchSearch && matchRole;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  decoration: InputDecoration(
                    hintText: 'Search staff...',
                    prefixIcon: const Icon(Icons.search, size: 20),
                    isDense: true,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                  ),
                  onChanged: (v) => setState(() {
                    _searchQuery = v;
                    _applyFilter();
                  }),
                ),
              ),
              const SizedBox(width: 8),
              DropdownButton<String>(
                value: _roleFilter,
                isDense: true,
                items: ['All', 'Manager', 'Staff']
                    .map((r) => DropdownMenuItem(value: r, child: Text(r)))
                    .toList(),
                onChanged: (v) => setState(() {
                  _roleFilter = v ?? 'All';
                  _applyFilter();
                }),
              ),
              const SizedBox(width: 8),
              IconButton(
                icon: const Icon(
                  Icons.refresh_rounded,
                  color: AppTheme.primary,
                ),
                onPressed: _load,
                tooltip: 'Refresh',
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              Text(
                '${_filtered.length} staff member${_filtered.length == 1 ? '' : 's'}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppTheme.textSecondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        Expanded(
          child: _isLoading
              ? const Center(
                  child: CircularProgressIndicator(color: AppTheme.primary),
                )
              : _filtered.isEmpty
              ? _emptyState(
                  theme,
                  Icons.people_outline_rounded,
                  'No staff found',
                  'No staff members match your search',
                )
              : RefreshIndicator(
                  onRefresh: _load,
                  color: AppTheme.primary,
                  child: ListView.builder(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 4,
                    ),
                    itemCount: _filtered.length,
                    itemBuilder: (_, i) {
                      final staff = _filtered[i];
                      return Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: ListTile(
                          leading: CircleAvatar(
                            backgroundColor: staff.isManager
                                ? Colors.orange.withAlpha(30)
                                : AppTheme.primary.withAlpha(30),
                            child: Text(
                              staff.fullName.isNotEmpty
                                  ? staff.fullName[0].toUpperCase()
                                  : '?',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: staff.isManager
                                    ? Colors.orange
                                    : AppTheme.primary,
                              ),
                            ),
                          ),
                          title: Text(
                            staff.fullName,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Username: ${staff.username}',
                                style: theme.textTheme.bodySmall,
                              ),
                              if (staff.team.isNotEmpty)
                                Text(
                                  'Team: ${staff.team}',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: AppTheme.textSecondary,
                                  ),
                                ),
                              Row(
                                children: [
                                  _roleBadge(
                                    staff.isManager ? 'Manager' : 'Staff',
                                    staff.isManager
                                        ? Colors.orange
                                        : AppTheme.primary,
                                  ),
                                ],
                              ),
                            ],
                          ),
                          isThreeLine: true,
                        ),
                      );
                    },
                  ),
                ),
        ),
      ],
    );
  }
}

// ─── LIVE EKUB TAB (from ekub_collections + branch_ekub_info) ────────────────

class _LiveEkubTab extends StatefulWidget {
  final String branch;
  const _LiveEkubTab({required this.branch});

  @override
  State<_LiveEkubTab> createState() => _LiveEkubTabState();
}

class _LiveEkubTabState extends State<_LiveEkubTab> {
  List<Map<String, dynamic>> _ekubNames = [];
  List<Map<String, dynamic>> _branchEkubInfo = [];
  bool _isLoading = false;
  bool _showManaged = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _isLoading = true);
    try {
      final results = await Future.wait([
        SupabaseService.instance.getEkubNames(),
        SupabaseService.instance.getBranchEkubInfo(widget.branch),
      ]);
      if (mounted) {
        setState(() {
          _ekubNames = results[0];
          _branchEkubInfo = results[1];
        });
      }
    } catch (_) {}
    if (mounted) setState(() => _isLoading = false);
  }

  void _showAddEditDialog([Map<String, dynamic>? existing]) {
    showDialog(
      context: context,
      builder: (_) => _EkubInfoDialog(
        branch: widget.branch,
        existing: existing,
        onSaved: _load,
      ),
    );
  }

  Future<void> _delete(Map<String, dynamic> item) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Delete Ekub Info'),
        content: Text('Delete "${item['ekub_name']}"?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
    if (confirm == true) {
      await SupabaseService.instance.deleteBranchEkubInfo(item['id']);
      _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
          child: Row(
            children: [
              Expanded(
                child: Row(
                  children: [
                    ChoiceChip(
                      label: const Text('Live Ekub'),
                      selected: !_showManaged,
                      onSelected: (_) => setState(() => _showManaged = false),
                      selectedColor: AppTheme.primary.withAlpha(40),
                    ),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      label: const Text('Managed'),
                      selected: _showManaged,
                      onSelected: (_) => setState(() => _showManaged = true),
                      selectedColor: AppTheme.primary.withAlpha(40),
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(
                  Icons.refresh_rounded,
                  color: AppTheme.primary,
                ),
                onPressed: _load,
                tooltip: 'Refresh',
              ),
              if (_showManaged)
                FloatingActionButton.small(
                  heroTag: 'add_ekub_info',
                  onPressed: () => _showAddEditDialog(),
                  backgroundColor: AppTheme.primary,
                  child: const Icon(Icons.add, color: Colors.white),
                ),
            ],
          ),
        ),
        Expanded(
          child: _isLoading
              ? const Center(
                  child: CircularProgressIndicator(color: AppTheme.primary),
                )
              : _showManaged
              ? _buildManagedEkubList(theme)
              : _buildLiveEkubList(theme),
        ),
      ],
    );
  }

  Widget _buildLiveEkubList(ThemeData theme) {
    if (_ekubNames.isEmpty) {
      return _emptyState(
        theme,
        Icons.savings_outlined,
        'No Ekub records found',
        'No Ekub data available for this branch',
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      itemCount: _ekubNames.length,
      itemBuilder: (_, i) {
        final item = _ekubNames[i];
        final name = item['ekub_name']?.toString() ?? '';
        return Card(
          margin: const EdgeInsets.only(bottom: 8),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          child: ListTile(
            leading: CircleAvatar(
              backgroundColor: AppTheme.primary.withAlpha(30),
              child: const Icon(
                Icons.savings_rounded,
                color: AppTheme.primary,
                size: 20,
              ),
            ),
            title: Text(
              name,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            subtitle: Text(
              'Active Ekub',
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppTheme.success,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildManagedEkubList(ThemeData theme) {
    if (_branchEkubInfo.isEmpty) {
      return _emptyState(
        theme,
        Icons.savings_outlined,
        'No managed Ekub info found',
        'Tap + to add Ekub information',
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      color: AppTheme.primary,
      child: ListView.builder(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        itemCount: _branchEkubInfo.length,
        itemBuilder: (_, i) {
          final item = _branchEkubInfo[i];
          final status = item['status'] ?? 'Active';
          final assignedStaff = (item['assigned_staff'] as List<dynamic>? ?? [])
              .cast<String>();
          return Card(
            margin: const EdgeInsets.only(bottom: 8),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            child: ListTile(
              leading: CircleAvatar(
                backgroundColor: AppTheme.primary.withAlpha(30),
                child: const Icon(
                  Icons.savings_rounded,
                  color: AppTheme.primary,
                  size: 20,
                ),
              ),
              title: Text(
                item['ekub_name'] ?? '',
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if ((item['ekub_details'] ?? '').isNotEmpty)
                    Text(
                      item['ekub_details'],
                      style: theme.textTheme.bodySmall,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  if (assignedStaff.isNotEmpty)
                    Text(
                      'Staff: ${assignedStaff.join(', ')}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppTheme.primary,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  _roleBadge(
                    status,
                    status == 'Active' ? AppTheme.success : Colors.grey,
                  ),
                ],
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    icon: const Icon(
                      Icons.edit_rounded,
                      size: 18,
                      color: AppTheme.primary,
                    ),
                    onPressed: () => _showAddEditDialog(item),
                  ),
                  IconButton(
                    icon: const Icon(
                      Icons.delete_rounded,
                      size: 18,
                      color: Colors.red,
                    ),
                    onPressed: () => _delete(item),
                  ),
                ],
              ),
              isThreeLine: true,
            ),
          );
        },
      ),
    );
  }
}

// ─── LIVE ACTIVITY TAB (from branch_activity_info) ───────────────────────────

class _LiveActivityTab extends StatefulWidget {
  final String branch;
  const _LiveActivityTab({required this.branch});

  @override
  State<_LiveActivityTab> createState() => _LiveActivityTabState();
}

class _LiveActivityTabState extends State<_LiveActivityTab> {
  List<Map<String, dynamic>> _items = [];
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _isLoading = true);
    try {
      final data = await SupabaseService.instance.getBranchActivityInfo(
        widget.branch,
      );
      if (mounted) setState(() => _items = data);
    } catch (_) {}
    if (mounted) setState(() => _isLoading = false);
  }

  void _showAddEditDialog([Map<String, dynamic>? existing]) {
    showDialog(
      context: context,
      builder: (_) => _ActivityInfoDialog(
        branch: widget.branch,
        existing: existing,
        onSaved: _load,
      ),
    );
  }

  Future<void> _delete(Map<String, dynamic> item) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Delete Activity Info'),
        content: Text('Delete "${item['activity_name']}"?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
    if (confirm == true) {
      await SupabaseService.instance.deleteBranchActivityInfo(item['id']);
      _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '${_items.length} Activities',
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: AppTheme.textSecondary,
                ),
              ),
              Row(
                children: [
                  IconButton(
                    icon: const Icon(
                      Icons.refresh_rounded,
                      color: AppTheme.primary,
                    ),
                    onPressed: _load,
                    tooltip: 'Refresh',
                  ),
                  FloatingActionButton.small(
                    heroTag: 'add_activity_info',
                    onPressed: () => _showAddEditDialog(),
                    backgroundColor: AppTheme.primary,
                    child: const Icon(Icons.add, color: Colors.white),
                  ),
                ],
              ),
            ],
          ),
        ),
        Expanded(
          child: _isLoading
              ? const Center(
                  child: CircularProgressIndicator(color: AppTheme.primary),
                )
              : _items.isEmpty
              ? _emptyState(
                  theme,
                  Icons.local_activity_outlined,
                  'No activity info found',
                  'Tap + to add activity information',
                )
              : RefreshIndicator(
                  onRefresh: _load,
                  color: AppTheme.primary,
                  child: ListView.builder(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 4,
                    ),
                    itemCount: _items.length,
                    itemBuilder: (_, i) {
                      final item = _items[i];
                      final isActive = item['is_active'] != false;
                      return Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: ListTile(
                          leading: CircleAvatar(
                            backgroundColor: isActive
                                ? Colors.orange.withAlpha(30)
                                : Colors.grey.withAlpha(30),
                            child: Icon(
                              Icons.local_activity_rounded,
                              color: isActive ? Colors.orange : Colors.grey,
                              size: 20,
                            ),
                          ),
                          title: Text(
                            item['activity_name'] ?? '',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if ((item['activity_category'] ?? '').isNotEmpty)
                                Text(
                                  item['activity_category'],
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: AppTheme.primary,
                                  ),
                                ),
                              if ((item['activity_description'] ?? '')
                                  .isNotEmpty)
                                Text(
                                  item['activity_description'],
                                  style: theme.textTheme.bodySmall,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              if ((item['activity_rules'] ?? '').isNotEmpty)
                                Text(
                                  'Rules: ${item['activity_rules']}',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: AppTheme.textSecondary,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                            ],
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                icon: const Icon(
                                  Icons.edit_rounded,
                                  size: 18,
                                  color: AppTheme.primary,
                                ),
                                onPressed: () => _showAddEditDialog(item),
                              ),
                              IconButton(
                                icon: const Icon(
                                  Icons.delete_rounded,
                                  size: 18,
                                  color: Colors.red,
                                ),
                                onPressed: () => _delete(item),
                              ),
                            ],
                          ),
                          isThreeLine: true,
                        ),
                      );
                    },
                  ),
                ),
        ),
      ],
    );
  }
}

// ─── BRANCH MANAGEMENT TAB (Staff Info + Branch Details) ─────────────────────

class _BranchManagementTab extends StatefulWidget {
  final String branch;
  const _BranchManagementTab({required this.branch});

  @override
  State<_BranchManagementTab> createState() => _BranchManagementTabState();
}

class _BranchManagementTabState extends State<_BranchManagementTab>
    with SingleTickerProviderStateMixin {
  late TabController _innerTabController;

  @override
  void initState() {
    super.initState();
    _innerTabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _innerTabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        TabBar(
          controller: _innerTabController,
          labelColor: AppTheme.primary,
          unselectedLabelColor: AppTheme.textSecondary,
          indicatorColor: AppTheme.primary,
          tabs: const [
            Tab(text: 'Staff Records'),
            Tab(text: 'Branch Details'),
          ],
        ),
        Expanded(
          child: TabBarView(
            controller: _innerTabController,
            children: [
              _StaffInfoTab(branch: widget.branch),
              _BranchDetailsTab(branch: widget.branch),
            ],
          ),
        ),
      ],
    );
  }
}

// ─── BRANCH DETAILS TAB ──────────────────────────────────────────────────────

class _BranchDetailsTab extends StatelessWidget {
  final String branch;
  const _BranchDetailsTab({required this.branch});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final user = SupabaseService.instance.currentUser;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionCard(
            theme,
            title: 'Branch Information',
            icon: Icons.business_rounded,
            children: [
              _infoRow(theme, 'Branch Name', branch),
              _infoRow(theme, 'Manager', user?.fullName ?? 'N/A'),
              _infoRow(theme, 'Username', user?.username ?? 'N/A'),
              _infoRow(theme, 'Role', user?.role ?? 'N/A'),
              _infoRow(theme, 'Team', user?.team ?? 'N/A'),
            ],
          ),
          const SizedBox(height: 16),
          _sectionCard(
            theme,
            title: 'System Information',
            icon: Icons.info_outline_rounded,
            children: [
              _infoRow(theme, 'Application', 'Daily Activity KPI System'),
              _infoRow(theme, 'Version', '2.0'),
              _infoRow(theme, 'Developer', 'Hussien.H'),
              _infoRow(theme, 'Status', 'Active'),
            ],
          ),
          const SizedBox(height: 16),
          _sectionCard(
            theme,
            title: 'Quick Reference',
            icon: Icons.bookmark_rounded,
            children: [
              _infoRow(theme, 'Staff Tab', 'View all live staff from system'),
              _infoRow(theme, 'Ekub Tab', 'View live & managed Ekub data'),
              _infoRow(theme, 'Activities Tab', 'Manage activity definitions'),
              _infoRow(theme, 'Staff Records', 'Add/edit/delete staff records'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _sectionCard(
    ThemeData theme, {
    required String title,
    required IconData icon,
    required List<Widget> children,
  }) {
    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: AppTheme.primary, size: 20),
                const SizedBox(width: 8),
                Text(
                  title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: AppTheme.primary,
                  ),
                ),
              ],
            ),
            const Divider(height: 16),
            ...children,
          ],
        ),
      ),
    );
  }

  Widget _infoRow(ThemeData theme, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppTheme.textSecondary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: theme.textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── STAFF INFO TAB (manual records) ─────────────────────────────────────────

class _StaffInfoTab extends StatefulWidget {
  final String branch;
  const _StaffInfoTab({required this.branch});

  @override
  State<_StaffInfoTab> createState() => _StaffInfoTabState();
}

class _StaffInfoTabState extends State<_StaffInfoTab> {
  List<Map<String, dynamic>> _items = [];
  List<Map<String, dynamic>> _filtered = [];
  bool _isLoading = false;
  String _searchQuery = '';
  bool _showActiveOnly = false;
  final _searchCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _isLoading = true);
    try {
      final data = await SupabaseService.instance.getBranchStaffInfo(
        widget.branch,
      );
      if (mounted) {
        setState(() {
          _items = data;
          _applyFilter();
        });
      }
    } catch (_) {}
    if (mounted) setState(() => _isLoading = false);
  }

  void _applyFilter() {
    _filtered = _items.where((item) {
      final name = (item['staff_name'] ?? '').toString().toLowerCase();
      final id = (item['staff_id'] ?? '').toString().toLowerCase();
      final matchSearch =
          _searchQuery.isEmpty ||
          name.contains(_searchQuery.toLowerCase()) ||
          id.contains(_searchQuery.toLowerCase());
      final matchActive = !_showActiveOnly || (item['is_active'] == true);
      return matchSearch && matchActive;
    }).toList();
  }

  void _showAddEditDialog([Map<String, dynamic>? existing]) {
    showDialog(
      context: context,
      builder: (_) => _StaffInfoDialog(
        branch: widget.branch,
        existing: existing,
        onSaved: _load,
      ),
    );
  }

  Future<void> _delete(Map<String, dynamic> item) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Delete Staff Info'),
        content: Text('Delete "${item['staff_name']}"? This cannot be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
    if (confirm == true) {
      await SupabaseService.instance.deleteBranchStaffInfo(item['id']);
      _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _searchCtrl,
                  decoration: InputDecoration(
                    hintText: 'Search staff records...',
                    prefixIcon: const Icon(Icons.search, size: 20),
                    isDense: true,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                  ),
                  onChanged: (v) => setState(() {
                    _searchQuery = v;
                    _applyFilter();
                  }),
                ),
              ),
              const SizedBox(width: 8),
              FilterChip(
                label: const Text('Active'),
                selected: _showActiveOnly,
                onSelected: (v) => setState(() {
                  _showActiveOnly = v;
                  _applyFilter();
                }),
                selectedColor: AppTheme.primary.withAlpha(40),
              ),
              const SizedBox(width: 8),
              FloatingActionButton.small(
                heroTag: 'add_staff_info_mgmt',
                onPressed: () => _showAddEditDialog(),
                backgroundColor: AppTheme.primary,
                child: const Icon(Icons.add, color: Colors.white),
              ),
            ],
          ),
        ),
        Expanded(
          child: _isLoading
              ? const Center(
                  child: CircularProgressIndicator(color: AppTheme.primary),
                )
              : _filtered.isEmpty
              ? _emptyState(
                  theme,
                  Icons.people_outline_rounded,
                  'No staff records found',
                  'Tap + to add staff information',
                )
              : RefreshIndicator(
                  onRefresh: _load,
                  color: AppTheme.primary,
                  child: ListView.builder(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 4,
                    ),
                    itemCount: _filtered.length,
                    itemBuilder: (_, i) {
                      final item = _filtered[i];
                      final isActive = item['is_active'] == true;
                      return Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: ListTile(
                          leading: CircleAvatar(
                            backgroundColor: isActive
                                ? AppTheme.primary.withAlpha(30)
                                : Colors.grey.withAlpha(30),
                            child: Icon(
                              Icons.person_rounded,
                              color: isActive ? AppTheme.primary : Colors.grey,
                              size: 20,
                            ),
                          ),
                          title: Text(
                            item['staff_name'] ?? '',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if ((item['staff_id'] ?? '').isNotEmpty)
                                Text(
                                  'ID: ${item['staff_id']}',
                                  style: theme.textTheme.bodySmall,
                                ),
                              if ((item['position'] ?? '').isNotEmpty)
                                Text(
                                  item['position'],
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: AppTheme.textSecondary,
                                  ),
                                ),
                              _roleBadge(
                                isActive ? 'Active' : 'Inactive',
                                isActive ? AppTheme.success : Colors.grey,
                              ),
                            ],
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                icon: const Icon(
                                  Icons.edit_rounded,
                                  size: 18,
                                  color: AppTheme.primary,
                                ),
                                onPressed: () => _showAddEditDialog(item),
                                tooltip: 'Edit',
                              ),
                              IconButton(
                                icon: const Icon(
                                  Icons.delete_rounded,
                                  size: 18,
                                  color: Colors.red,
                                ),
                                onPressed: () => _delete(item),
                                tooltip: 'Delete',
                              ),
                            ],
                          ),
                          isThreeLine: true,
                        ),
                      );
                    },
                  ),
                ),
        ),
      ],
    );
  }
}

// ─── DIALOGS ─────────────────────────────────────────────────────────────────

class _StaffInfoDialog extends StatefulWidget {
  final String branch;
  final Map<String, dynamic>? existing;
  final VoidCallback onSaved;

  const _StaffInfoDialog({
    required this.branch,
    this.existing,
    required this.onSaved,
  });

  @override
  State<_StaffInfoDialog> createState() => _StaffInfoDialogState();
}

class _StaffInfoDialogState extends State<_StaffInfoDialog> {
  final _nameCtrl = TextEditingController();
  final _idCtrl = TextEditingController();
  final _posCtrl = TextEditingController();
  final _contactCtrl = TextEditingController();
  final _assignCtrl = TextEditingController();
  final _otherCtrl = TextEditingController();
  String _role = 'staff';
  bool _isActive = true;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    if (widget.existing != null) {
      final e = widget.existing!;
      _nameCtrl.text = e['staff_name'] ?? '';
      _idCtrl.text = e['staff_id'] ?? '';
      _posCtrl.text = e['position'] ?? '';
      _contactCtrl.text = e['contact_info'] ?? '';
      _assignCtrl.text = e['assignment_info'] ?? '';
      _otherCtrl.text = e['other_details'] ?? '';
      _role = e['role'] ?? 'staff';
      _isActive = e['is_active'] ?? true;
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _idCtrl.dispose();
    _posCtrl.dispose();
    _contactCtrl.dispose();
    _assignCtrl.dispose();
    _otherCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_nameCtrl.text.trim().isEmpty) return;
    setState(() => _isSaving = true);
    try {
      final now = DateTime.now();
      final id = widget.existing?['id'] ?? 'BSI-${now.millisecondsSinceEpoch}';
      final data = {
        'id': id,
        'branch': widget.branch,
        'staff_name': _nameCtrl.text.trim(),
        'staff_id': _idCtrl.text.trim(),
        'position': _posCtrl.text.trim(),
        'role': _role,
        'contact_info': _contactCtrl.text.trim(),
        'is_active': _isActive,
        'assignment_info': _assignCtrl.text.trim(),
        'other_details': _otherCtrl.text.trim(),
        'updated_at': now.toIso8601String(),
        'updated_by':
            SupabaseService.instance.currentUser?.username ?? 'manager',
      };
      if (widget.existing == null) {
        data['created_at'] = now.toIso8601String();
        data['created_by'] =
            SupabaseService.instance.currentUser?.username ?? 'manager';
      }
      await SupabaseService.instance.upsertBranchStaffInfo(data);
      if (mounted) {
        Navigator.pop(context);
        widget.onSaved();
      }
    } catch (_) {}
    if (mounted) setState(() => _isSaving = false);
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.existing != null;
    return AlertDialog(
      title: Text(isEdit ? 'Edit Staff Record' : 'Add Staff Record'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _field(_nameCtrl, 'Staff Name *'),
            const SizedBox(height: 10),
            _field(_idCtrl, 'Staff ID'),
            const SizedBox(height: 10),
            _field(_posCtrl, 'Position'),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              initialValue: _role,
              decoration: _dec('Role'),
              items: [
                'staff',
                'manager',
                'admin',
              ].map((r) => DropdownMenuItem(value: r, child: Text(r))).toList(),
              onChanged: (v) => setState(() => _role = v ?? _role),
            ),
            const SizedBox(height: 10),
            _field(_contactCtrl, 'Contact Info'),
            const SizedBox(height: 10),
            _field(_assignCtrl, 'Assignment Info'),
            const SizedBox(height: 10),
            _field(_otherCtrl, 'Other Details', maxLines: 2),
            const SizedBox(height: 10),
            SwitchListTile(
              title: const Text('Active'),
              value: _isActive,
              onChanged: (v) => setState(() => _isActive = v),
              activeThumbColor: AppTheme.primary,
              contentPadding: EdgeInsets.zero,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primary),
          onPressed: _isSaving ? null : _save,
          child: Text(
            _isSaving ? 'Saving...' : (isEdit ? 'Update' : 'Add'),
            style: const TextStyle(color: Colors.white),
          ),
        ),
      ],
    );
  }

  Widget _field(TextEditingController ctrl, String label, {int maxLines = 1}) {
    return TextField(
      controller: ctrl,
      maxLines: maxLines,
      decoration: _dec(label),
    );
  }

  InputDecoration _dec(String label) => InputDecoration(
    labelText: label,
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
    isDense: true,
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
  );
}

class _EkubInfoDialog extends StatefulWidget {
  final String branch;
  final Map<String, dynamic>? existing;
  final VoidCallback onSaved;

  const _EkubInfoDialog({
    required this.branch,
    this.existing,
    required this.onSaved,
  });

  @override
  State<_EkubInfoDialog> createState() => _EkubInfoDialogState();
}

class _EkubInfoDialogState extends State<_EkubInfoDialog> {
  final _nameCtrl = TextEditingController();
  final _detailsCtrl = TextEditingController();
  final _staffCtrl = TextEditingController();
  final _otherCtrl = TextEditingController();
  String _status = 'Active';
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    if (widget.existing != null) {
      final e = widget.existing!;
      _nameCtrl.text = e['ekub_name'] ?? '';
      _detailsCtrl.text = e['ekub_details'] ?? '';
      final staff = (e['assigned_staff'] as List<dynamic>? ?? [])
          .cast<String>();
      _staffCtrl.text = staff.join(', ');
      _otherCtrl.text = e['other_info'] ?? '';
      _status = e['status'] ?? 'Active';
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _detailsCtrl.dispose();
    _staffCtrl.dispose();
    _otherCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_nameCtrl.text.trim().isEmpty) return;
    setState(() => _isSaving = true);
    try {
      final now = DateTime.now();
      final id = widget.existing?['id'] ?? 'BEI-${now.millisecondsSinceEpoch}';
      final staffList = _staffCtrl.text
          .split(',')
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .toList();
      final data = {
        'id': id,
        'branch': widget.branch,
        'ekub_name': _nameCtrl.text.trim(),
        'ekub_details': _detailsCtrl.text.trim(),
        'assigned_staff': staffList,
        'status': _status,
        'other_info': _otherCtrl.text.trim(),
        'updated_at': now.toIso8601String(),
        'updated_by':
            SupabaseService.instance.currentUser?.username ?? 'manager',
      };
      if (widget.existing == null) {
        data['created_at'] = now.toIso8601String();
        data['created_by'] =
            SupabaseService.instance.currentUser?.username ?? 'manager';
        data['creation_date'] =
            '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
      }
      await SupabaseService.instance.upsertBranchEkubInfo(data);
      if (mounted) {
        Navigator.pop(context);
        widget.onSaved();
      }
    } catch (_) {}
    if (mounted) setState(() => _isSaving = false);
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.existing != null;
    return AlertDialog(
      title: Text(isEdit ? 'Edit Ekub Info' : 'Add Ekub Info'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _field(_nameCtrl, 'Ekub Name *'),
            const SizedBox(height: 10),
            _field(_detailsCtrl, 'Ekub Details', maxLines: 2),
            const SizedBox(height: 10),
            _field(_staffCtrl, 'Assigned Staff (comma separated)'),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              initialValue: _status,
              decoration: _dec('Status'),
              items: [
                'Active',
                'Inactive',
                'Completed',
              ].map((s) => DropdownMenuItem(value: s, child: Text(s))).toList(),
              onChanged: (v) => setState(() => _status = v ?? _status),
            ),
            const SizedBox(height: 10),
            _field(_otherCtrl, 'Other Info', maxLines: 2),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primary),
          onPressed: _isSaving ? null : _save,
          child: Text(
            _isSaving ? 'Saving...' : (isEdit ? 'Update' : 'Add'),
            style: const TextStyle(color: Colors.white),
          ),
        ),
      ],
    );
  }

  Widget _field(TextEditingController ctrl, String label, {int maxLines = 1}) {
    return TextField(
      controller: ctrl,
      maxLines: maxLines,
      decoration: _dec(label),
    );
  }

  InputDecoration _dec(String label) => InputDecoration(
    labelText: label,
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
    isDense: true,
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
  );
}

class _ActivityInfoDialog extends StatefulWidget {
  final String branch;
  final Map<String, dynamic>? existing;
  final VoidCallback onSaved;

  const _ActivityInfoDialog({
    required this.branch,
    this.existing,
    required this.onSaved,
  });

  @override
  State<_ActivityInfoDialog> createState() => _ActivityInfoDialogState();
}

class _ActivityInfoDialogState extends State<_ActivityInfoDialog> {
  final _nameCtrl = TextEditingController();
  final _catCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _rulesCtrl = TextEditingController();
  final _otherCtrl = TextEditingController();
  bool _isActive = true;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    if (widget.existing != null) {
      final e = widget.existing!;
      _nameCtrl.text = e['activity_name'] ?? '';
      _catCtrl.text = e['activity_category'] ?? '';
      _descCtrl.text = e['activity_description'] ?? '';
      _rulesCtrl.text = e['activity_rules'] ?? '';
      _otherCtrl.text = e['other_info'] ?? '';
      _isActive = e['is_active'] != false;
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _catCtrl.dispose();
    _descCtrl.dispose();
    _rulesCtrl.dispose();
    _otherCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_nameCtrl.text.trim().isEmpty) return;
    setState(() => _isSaving = true);
    try {
      final now = DateTime.now();
      final id = widget.existing?['id'] ?? 'BAI-${now.millisecondsSinceEpoch}';
      final data = {
        'id': id,
        'branch': widget.branch,
        'activity_name': _nameCtrl.text.trim(),
        'activity_category': _catCtrl.text.trim(),
        'activity_description': _descCtrl.text.trim(),
        'activity_rules': _rulesCtrl.text.trim(),
        'other_info': _otherCtrl.text.trim(),
        'is_active': _isActive,
        'updated_at': now.toIso8601String(),
        'updated_by':
            SupabaseService.instance.currentUser?.username ?? 'manager',
      };
      if (widget.existing == null) {
        data['created_at'] = now.toIso8601String();
        data['created_by'] =
            SupabaseService.instance.currentUser?.username ?? 'manager';
      }
      await SupabaseService.instance.upsertBranchActivityInfo(data);
      if (mounted) {
        Navigator.pop(context);
        widget.onSaved();
      }
    } catch (_) {}
    if (mounted) setState(() => _isSaving = false);
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.existing != null;
    return AlertDialog(
      title: Text(isEdit ? 'Edit Activity Info' : 'Add Activity Info'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _field(_nameCtrl, 'Activity Name *'),
            const SizedBox(height: 10),
            _field(_catCtrl, 'Category'),
            const SizedBox(height: 10),
            _field(_descCtrl, 'Description', maxLines: 2),
            const SizedBox(height: 10),
            _field(_rulesCtrl, 'Rules / Details', maxLines: 2),
            const SizedBox(height: 10),
            _field(_otherCtrl, 'Other Info', maxLines: 2),
            const SizedBox(height: 10),
            SwitchListTile(
              title: const Text('Active'),
              value: _isActive,
              onChanged: (v) => setState(() => _isActive = v),
              activeThumbColor: AppTheme.primary,
              contentPadding: EdgeInsets.zero,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primary),
          onPressed: _isSaving ? null : _save,
          child: Text(
            _isSaving ? 'Saving...' : (isEdit ? 'Update' : 'Add'),
            style: const TextStyle(color: Colors.white),
          ),
        ),
      ],
    );
  }

  Widget _field(TextEditingController ctrl, String label, {int maxLines = 1}) {
    return TextField(
      controller: ctrl,
      maxLines: maxLines,
      decoration: _dec(label),
    );
  }

  InputDecoration _dec(String label) => InputDecoration(
    labelText: label,
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
    isDense: true,
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
  );
}

// ─── SHARED HELPERS ──────────────────────────────────────────────────────────

Widget _roleBadge(String label, Color color) {
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    decoration: BoxDecoration(
      color: color.withAlpha(30),
      borderRadius: BorderRadius.circular(8),
    ),
    child: Text(
      label,
      style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: color),
    ),
  );
}

Widget _emptyState(
  ThemeData theme,
  IconData icon,
  String title,
  String subtitle,
) {
  return Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 64, color: AppTheme.textSecondary.withAlpha(80)),
        const SizedBox(height: 12),
        Text(
          title,
          style: theme.textTheme.titleMedium?.copyWith(
            color: AppTheme.textSecondary,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          subtitle,
          style: theme.textTheme.bodySmall?.copyWith(
            color: AppTheme.textSecondary,
          ),
        ),
      ],
    ),
  );
}
