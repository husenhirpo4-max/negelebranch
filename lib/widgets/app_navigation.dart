import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../services/supabase_service.dart';
import '../theme/app_theme.dart';

class _TabSpec {
  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final int branchIndex;
  final bool managerOnly = false;
  final bool staffOnly;

  const _TabSpec({
    required this.label,
    required this.icon,
    required this.selectedIcon,
    required this.branchIndex,
    this.staffOnly = false,
  });
}

class AppNavigation extends StatefulWidget {
  final StatefulNavigationShell navigationShell;
  const AppNavigation({required this.navigationShell, super.key});

  @override
  State<AppNavigation> createState() => _AppNavigationState();
}

class _AppNavigationState extends State<AppNavigation> {
  int _selectedVisualIndex = 0;
  late ScrollController _scrollController;

  // Manager menu reorder state
  List<_TabSpec>? _customOrderedTabs;
  bool _isReorderMode = false;
  bool _isSavingOrder = false;

  static const List<_TabSpec> _allTabs = [
    _TabSpec(
      label: 'Home',
      icon: Icons.home_outlined,
      selectedIcon: Icons.home_rounded,
      branchIndex: 0,
    ),
    _TabSpec(
      label: 'Report',
      icon: Icons.edit_note_outlined,
      selectedIcon: Icons.edit_note_rounded,
      branchIndex: 1,
      staffOnly: true,
    ),
    _TabSpec(
      label: 'My Reports',
      icon: Icons.fact_check_outlined,
      selectedIcon: Icons.fact_check_rounded,
      branchIndex: 2,
      staffOnly: true,
    ),
    _TabSpec(
      label: 'Ekub',
      icon: Icons.savings_outlined,
      selectedIcon: Icons.savings_rounded,
      branchIndex: 5,
    ),
    _TabSpec(
      label: 'My Tasks',
      icon: Icons.task_outlined,
      selectedIcon: Icons.task_rounded,
      branchIndex: 10,
      staffOnly: true,
    ),
  ];

  List<_TabSpec> _getVisibleTabs(bool isManager) {
    final user = SupabaseService.instance.currentUser;

    // Restricted session: show ONLY Rpt Details
    if (user?.isRestrictedSession == true) {
      return _allTabs.where((tab) => tab.label == 'Rpt Details').toList();
    }

    final isGirdeg = user?.isGirdeg ?? false;
    final isHayter = user?.isHayter ?? false;
    final canCreateTasks = isGirdeg || isHayter;
    final isDirector = user?.isDirector ?? false;
    final isAreaManager = user?.isAreaManager ?? false;
    final isSuperAdmin = user?.isSuperAdmin ?? false;
    final isDirectorOrAreaManager = isDirector || isAreaManager;

    final branch = user?.branch ?? '';
    final isArsiNegele =
        branch.toLowerCase().contains('arsi negele') ||
        branch.toLowerCase().contains('arsinegele');

    return _allTabs.where((tab) {
      if (tab.managerOnly &&
          !isManager &&
          !isDirectorOrAreaManager &&
          !isSuperAdmin) {
        if (tab.branchIndex == 9 && canCreateTasks) return true;
        return false;
      }
      if (tab.staffOnly &&
          (isManager || isDirectorOrAreaManager || isSuperAdmin)) {
        return false;
      }
      if (tab.branchIndex == 10 && canCreateTasks) return false;

      if (tab.label == 'My Reports') {
        return false;
      }

      if (tab.label == 'Ekub') {
        if (isDirectorOrAreaManager || isSuperAdmin) return false;
        if (!isArsiNegele) return false;
        if (isManager) return true;
        final weekday = DateTime.now().weekday;
        final isWeekend =
            weekday == DateTime.saturday || weekday == DateTime.sunday;
        return isWeekend;
      }

      if (tab.label == 'Report' && isAreaManager) {
        return false;
      }
      if (tab.label == 'Employees' && isAreaManager) {
        return false;
      }
      // Mapping and My Request are removed for all users and all roles
      if (tab.label == 'Mapping') {
        return false;
      }
      if (tab.label == 'My Request') {
        return false;
      }
      return true;
    }).toList();
  }

  @override
  void initState() {
    super.initState();
    _scrollController = ScrollController();
    _loadSavedMenuOrder();
  }

  Future<void> _loadSavedMenuOrder() async {
    final user = SupabaseService.instance.currentUser;
    if (user == null) return;
    final isManager =
        (user.isManager) ||
        (user.isDirector) ||
        (user.isAreaManager) ||
        (user.isSuperAdmin);
    if (!isManager) return;

    try {
      final savedOrder = await SupabaseService.instance.getManagerMenuOrder(
        user.id,
      );
      if (savedOrder != null && mounted) {
        final visibleTabs = _getVisibleTabs(isManager);
        final reordered = <_TabSpec>[];
        for (final idx in savedOrder) {
          final tab = visibleTabs.where((t) => t.branchIndex == idx).toList();
          if (tab.isNotEmpty) reordered.add(tab.first);
        }
        for (final tab in visibleTabs) {
          if (!reordered.any((t) => t.branchIndex == tab.branchIndex)) {
            reordered.add(tab);
          }
        }
        if (mounted) {
          setState(() => _customOrderedTabs = reordered);
        }
      }
    } catch (e) {
      debugPrint('_loadSavedMenuOrder error: $e');
    }
  }

  Future<void> _saveMenuOrder(List<_TabSpec> tabs) async {
    final user = SupabaseService.instance.currentUser;
    if (user == null) return;
    setState(() => _isSavingOrder = true);
    final order = tabs.map((t) => t.branchIndex).toList();
    await SupabaseService.instance.saveManagerMenuOrder(
      userId: user.id,
      menuOrder: order,
    );
    if (mounted) {
      setState(() {
        _customOrderedTabs = tabs;
        _isReorderMode = false;
        _isSavingOrder = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Menu order saved'),
          backgroundColor: Color(0xFF2E7D32),
          behavior: SnackBarBehavior.floating,
          duration: Duration(seconds: 2),
        ),
      );
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToSelected(int index, int totalCount) {
    if (!_scrollController.hasClients) return;
    final itemWidth = _itemWidth(context);
    final screenWidth = MediaQuery.of(context).size.width;
    final targetOffset =
        (index * itemWidth) - (screenWidth / 2) + (itemWidth / 2);
    final clampedOffset = targetOffset.clamp(
      0.0,
      _scrollController.position.maxScrollExtent,
    );
    _scrollController.animateTo(
      clampedOffset,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeInOut,
    );
  }

  static double _navHeight(BuildContext context) {
    if (kIsWeb) {
      final width = MediaQuery.of(context).size.width;
      if (width < 600) return 52.0;
      if (width < 900) return 56.0;
    }
    return 64.0;
  }

  static double _itemWidth(BuildContext context) {
    if (kIsWeb && MediaQuery.of(context).size.width < 600) return 62.0;
    return 72.0;
  }

  @override
  Widget build(BuildContext context) {
    final user = SupabaseService.instance.currentUser;
    final isManager =
        (user?.isManager ?? false) ||
        (user?.isDirector ?? false) ||
        (user?.isAreaManager ?? false) ||
        (user?.isSuperAdmin ?? false);
    final visibleTabs = _customOrderedTabs ?? _getVisibleTabs(isManager);

    final shellBranchIndex = widget.navigationShell.currentIndex;
    final syncedVisualIndex = visibleTabs.indexWhere(
      (tab) => tab.branchIndex == shellBranchIndex,
    );
    if (syncedVisualIndex != -1 && syncedVisualIndex != _selectedVisualIndex) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _selectedVisualIndex != syncedVisualIndex) {
          setState(() => _selectedVisualIndex = syncedVisualIndex);
        }
      });
    }

    if (_selectedVisualIndex >= visibleTabs.length) {
      _selectedVisualIndex = 0;
    }

    final navHeight = _navHeight(context);
    final itemWidth = _itemWidth(context);
    final isCompactWeb = kIsWeb && MediaQuery.of(context).size.width < 600;
    final safeBottom = MediaQuery.of(context).padding.bottom;

    if (_isReorderMode && isManager) {
      return _buildReorderBar(
        visibleTabs,
        navHeight,
        itemWidth,
        isCompactWeb,
        safeBottom,
        user,
        context,
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: AppTheme.primary,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(100),
            blurRadius: 12,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: isCompactWeb
          ? Padding(
              padding: EdgeInsets.only(bottom: safeBottom),
              child: SizedBox(
                height: navHeight,
                child: _buildScrollRow(
                  visibleTabs,
                  navHeight,
                  itemWidth,
                  isCompactWeb,
                  user,
                  context,
                  isManager,
                ),
              ),
            )
          : SafeArea(
              top: false,
              child: SizedBox(
                height: navHeight,
                child: _buildScrollRow(
                  visibleTabs,
                  navHeight,
                  itemWidth,
                  isCompactWeb,
                  user,
                  context,
                  isManager,
                ),
              ),
            ),
    );
  }

  Widget _buildReorderBar(
    List<_TabSpec> visibleTabs,
    double navHeight,
    double itemWidth,
    bool isCompactWeb,
    double safeBottom,
    dynamic user,
    BuildContext context,
  ) {
    final reorderList = List<_TabSpec>.from(visibleTabs);

    return StatefulBuilder(
      builder: (ctx, setReorderState) {
        return Container(
          decoration: BoxDecoration(
            color: AppTheme.primary,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withAlpha(100),
                blurRadius: 12,
                offset: const Offset(0, -2),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                color: Colors.black.withAlpha(40),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 4,
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.drag_indicator_rounded,
                      color: Colors.white70,
                      size: 14,
                    ),
                    const SizedBox(width: 6),
                    const Expanded(
                      child: Text(
                        'Drag to reorder menu items',
                        style: TextStyle(
                          color: Colors.white70,
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    if (_isSavingOrder)
                      const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    else ...[
                      GestureDetector(
                        onTap: () => setState(() => _isReorderMode = false),
                        child: const Text(
                          'Cancel',
                          style: TextStyle(
                            color: Colors.white70,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      GestureDetector(
                        onTap: () => _saveMenuOrder(reorderList),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: AppTheme.accent,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Text(
                            'Save Order',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              SizedBox(
                height: navHeight,
                child: ReorderableListView.builder(
                  scrollDirection: Axis.horizontal,
                  buildDefaultDragHandles: false,
                  itemCount: reorderList.length,
                  onReorder: (oldIndex, newIndex) {
                    setReorderState(() {
                      if (newIndex > oldIndex) newIndex--;
                      final item = reorderList.removeAt(oldIndex);
                      reorderList.insert(newIndex, item);
                    });
                  },
                  itemBuilder: (ctx, index) {
                    final tab = reorderList[index];
                    return ReorderableDragStartListener(
                      key: ValueKey(tab.branchIndex),
                      index: index,
                      child: Container(
                        width: itemWidth,
                        height: navHeight,
                        decoration: BoxDecoration(
                          border: Border(
                            right: BorderSide(
                              color: Colors.white.withAlpha(30),
                              width: 0.5,
                            ),
                          ),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              tab.icon,
                              color: Colors.white70,
                              size: isCompactWeb ? 19.0 : 22.0,
                            ),
                            SizedBox(height: isCompactWeb ? 2.0 : 3.0),
                            Text(
                              tab.label,
                              style: TextStyle(
                                color: Colors.white70,
                                fontSize: isCompactWeb ? 8.5 : 9.5,
                                fontWeight: FontWeight.w400,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 2),
                            Icon(
                              Icons.drag_handle_rounded,
                              color: Colors.white38,
                              size: 12,
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildScrollRow(
    List<_TabSpec> visibleTabs,
    double navHeight,
    double itemWidth,
    bool isCompactWeb,
    dynamic user,
    BuildContext context,
    bool isManager,
  ) {
    return ScrollConfiguration(
      behavior: _NoGlowScrollBehavior(),
      child: SingleChildScrollView(
        controller: _scrollController,
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        child: Row(
          children: [
            ...visibleTabs.asMap().entries.map((entry) {
              final index = entry.key;
              final tab = entry.value;
              final isSelected = index == _selectedVisualIndex;
              return GestureDetector(
                onLongPress: isManager
                    ? () {
                        setState(() => _isReorderMode = true);
                      }
                    : null,
                child: _NavItem(
                  tab: tab,
                  isSelected: isSelected,
                  navHeight: navHeight,
                  itemWidth: itemWidth,
                  isCompact: isCompactWeb,
                  onTap: () {
                    setState(() => _selectedVisualIndex = index);
                    _scrollToSelected(index, visibleTabs.length);
                    widget.navigationShell.goBranch(
                      tab.branchIndex,
                      initialLocation:
                          tab.branchIndex ==
                          widget.navigationShell.currentIndex,
                    );
                  },
                ),
              );
            }),
          ],
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  final _TabSpec tab;
  final bool isSelected;
  final VoidCallback onTap;
  final double navHeight;
  final double itemWidth;
  final bool isCompact;

  const _NavItem({
    required this.tab,
    required this.isSelected,
    required this.onTap,
    required this.navHeight,
    required this.itemWidth,
    required this.isCompact,
  });

  @override
  Widget build(BuildContext context) {
    const selectedColor = Colors.white;
    const unselectedColor = Color(0xFFB0BEC5);
    const indicatorColor = AppTheme.accent;

    final iconSize = isCompact ? 19.0 : 22.0;
    final labelSize = isCompact ? 8.5 : 9.5;
    final spacing = isCompact ? 2.0 : 3.0;

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: itemWidth,
        height: navHeight,
        decoration: BoxDecoration(
          color: isSelected ? Colors.white.withAlpha(20) : Colors.transparent,
          borderRadius: BorderRadius.circular(0),
          border: isSelected
              ? const Border(
                  top: BorderSide(color: AppTheme.accent, width: 2.5),
                )
              : null,
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              child: Icon(
                isSelected ? tab.selectedIcon : tab.icon,
                key: ValueKey(isSelected),
                color: isSelected ? indicatorColor : unselectedColor,
                size: iconSize,
              ),
            ),
            SizedBox(height: spacing),
            Text(
              tab.label,
              style: TextStyle(
                color: isSelected ? selectedColor : unselectedColor,
                fontSize: labelSize,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w400,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}

class _NoGlowScrollBehavior extends ScrollBehavior {
  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) {
    return child;
  }
}

class _BranchMgmtNavItem extends StatelessWidget {
  final VoidCallback onTap;
  final double navHeight;
  final double itemWidth;
  final bool isCompact;
  const _BranchMgmtNavItem({
    required this.onTap,
    required this.navHeight,
    required this.itemWidth,
    required this.isCompact,
  });

  @override
  Widget build(BuildContext context) {
    final iconSize = isCompact ? 19.0 : 22.0;
    final labelSize = isCompact ? 8.5 : 9.5;
    final spacing = isCompact ? 2.0 : 3.0;

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        width: itemWidth,
        height: navHeight,
        color: Colors.transparent,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.account_balance_rounded,
              color: const Color(0xFFB0BEC5),
              size: iconSize,
            ),
            SizedBox(height: spacing),
            Text(
              'Branches',
              style: TextStyle(
                color: const Color(0xFFB0BEC5),
                fontSize: labelSize,
                fontWeight: FontWeight.w400,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}

class _ActionNavItem extends StatelessWidget {
  final VoidCallback onTap;
  final double navHeight;
  final double itemWidth;
  final bool isCompact;
  const _ActionNavItem({
    required this.onTap,
    required this.navHeight,
    required this.itemWidth,
    required this.isCompact,
  });

  @override
  Widget build(BuildContext context) {
    final iconSize = isCompact ? 19.0 : 22.0;
    final labelSize = isCompact ? 8.5 : 9.5;
    final spacing = isCompact ? 2.0 : 3.0;

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        width: itemWidth,
        height: navHeight,
        color: Colors.transparent,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.admin_panel_settings_rounded,
              color: const Color(0xFFB0BEC5),
              size: iconSize,
            ),
            SizedBox(height: spacing),
            Text(
              'Action',
              style: TextStyle(
                color: const Color(0xFFB0BEC5),
                fontSize: labelSize,
                fontWeight: FontWeight.w400,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}

class _InfoNavItem extends StatelessWidget {
  final VoidCallback onTap;
  final double navHeight;
  final double itemWidth;
  final bool isCompact;
  const _InfoNavItem({
    required this.onTap,
    required this.navHeight,
    required this.itemWidth,
    required this.isCompact,
  });

  @override
  Widget build(BuildContext context) {
    final iconSize = isCompact ? 19.0 : 22.0;
    final labelSize = isCompact ? 8.5 : 9.5;
    final spacing = isCompact ? 2.0 : 3.0;

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        width: itemWidth,
        height: navHeight,
        color: Colors.transparent,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.folder_special_rounded,
              color: const Color(0xFFB0BEC5),
              size: iconSize,
            ),
            SizedBox(height: spacing),
            Text(
              'Info',
              style: TextStyle(
                color: const Color(0xFFB0BEC5),
                fontSize: labelSize,
                fontWeight: FontWeight.w400,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}

class _ActivityMgmtNavItem extends StatelessWidget {
  final VoidCallback onTap;
  final double navHeight;
  final double itemWidth;
  final bool isCompact;
  const _ActivityMgmtNavItem({
    required this.onTap,
    required this.navHeight,
    required this.itemWidth,
    required this.isCompact,
  });

  @override
  Widget build(BuildContext context) {
    final iconSize = isCompact ? 19.0 : 22.0;
    final labelSize = isCompact ? 8.5 : 9.5;
    final spacing = isCompact ? 2.0 : 3.0;

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        width: itemWidth,
        height: navHeight,
        color: Colors.transparent,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.category_rounded,
              color: const Color(0xFFB0BEC5),
              size: iconSize,
            ),
            SizedBox(height: spacing),
            Text(
              'Activities',
              style: TextStyle(
                color: const Color(0xFFB0BEC5),
                fontSize: labelSize,
                fontWeight: FontWeight.w400,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}
