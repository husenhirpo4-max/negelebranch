import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../services/supabase_service.dart';

class _TabSpec {
  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final int branchIndex;
  final bool managerOnly;
  final bool staffOnly;

  const _TabSpec({
    required this.label,
    required this.icon,
    required this.selectedIcon,
    required this.branchIndex,
    this.managerOnly = false,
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
      label: 'KPI Report',
      icon: Icons.bar_chart_rounded,
      selectedIcon: Icons.bar_chart_rounded,
      branchIndex: 3,
      managerOnly: true,
    ),
    _TabSpec(
      label: 'Team Report',
      icon: Icons.groups_rounded,
      selectedIcon: Icons.groups_rounded,
      branchIndex: 4,
      managerOnly: true,
    ),
    _TabSpec(
      label: 'Ekub',
      icon: Icons.savings_outlined,
      selectedIcon: Icons.savings_rounded,
      branchIndex: 5,
    ),
    _TabSpec(
      label: 'Employees',
      icon: Icons.manage_accounts_outlined,
      selectedIcon: Icons.manage_accounts_rounded,
      branchIndex: 6,
      managerOnly: true,
    ),
    _TabSpec(
      label: 'Alerts',
      icon: Icons.notifications_none_rounded,
      selectedIcon: Icons.notifications_rounded,
      branchIndex: 6,
      staffOnly: true,
    ),
    _TabSpec(
      label: 'Emp Report',
      icon: Icons.person_search_outlined,
      selectedIcon: Icons.person_search_rounded,
      branchIndex: 7,
    ),
    _TabSpec(
      label: 'Rpt Details',
      icon: Icons.list_alt_rounded,
      selectedIcon: Icons.list_alt_rounded,
      branchIndex: 8,
      managerOnly: true,
    ),
    _TabSpec(
      label: 'Tasks',
      icon: Icons.assignment_outlined,
      selectedIcon: Icons.assignment_rounded,
      branchIndex: 9,
      managerOnly: true,
    ),
    _TabSpec(
      label: 'My Tasks',
      icon: Icons.task_outlined,
      selectedIcon: Icons.task_rounded,
      branchIndex: 10,
      staffOnly: true,
    ),
    _TabSpec(
      label: 'Branch Info',
      icon: Icons.info_outline_rounded,
      selectedIcon: Icons.info_rounded,
      branchIndex: 11,
      managerOnly: true,
    ),
  ];

  List<_TabSpec> _getVisibleTabs(bool isManager) {
    final user = SupabaseService.instance.currentUser;
    final isGirdeg = user?.isGirdeg ?? false;
    final isHayter = user?.isHayter ?? false;
    final canCreateTasks = isGirdeg || isHayter;

    // Branches where Ekub is disabled
    final branch = user?.branch ?? '';
    final isEkubDisabledBranch =
        branch == 'Dilla Branch' || branch == 'Amaro Kele Branch';

    return _allTabs.where((tab) {
      if (tab.managerOnly && !isManager) {
        if (tab.branchIndex == 9 && canCreateTasks) return true;
        return false;
      }
      if (tab.staffOnly && isManager) return false;
      if (tab.branchIndex == 10 && canCreateTasks) return false;
      if (!isManager) {
        if (tab.branchIndex == 2) return false;
        if (tab.branchIndex == 5) return false;
      }
      // Hide Ekub tab for Dilla Branch and Amaro Kele Branch
      if (tab.label == 'Ekub' && isEkubDisabledBranch) return false;
      return true;
    }).toList();
  }

  @override
  void initState() {
    super.initState();
    _scrollController = ScrollController();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToSelected(int index, int totalCount) {
    if (!_scrollController.hasClients) return;
    // Each item is ~72px wide; scroll to keep selected item visible
    const itemWidth = 72.0;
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

  @override
  Widget build(BuildContext context) {
    final isManager = SupabaseService.instance.currentUser?.isManager ?? false;
    final visibleTabs = _getVisibleTabs(isManager);

    if (_selectedVisualIndex >= visibleTabs.length) {
      _selectedVisualIndex = 0;
    }

    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF0A1628),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(80),
            blurRadius: 12,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 64,
          child: ScrollConfiguration(
            behavior: _NoGlowScrollBehavior(),
            child: SingleChildScrollView(
              controller: _scrollController,
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              child: Row(
                children: visibleTabs.asMap().entries.map((entry) {
                  final index = entry.key;
                  final tab = entry.value;
                  final isSelected = index == _selectedVisualIndex;
                  return _NavItem(
                    tab: tab,
                    isSelected: isSelected,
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
                  );
                }).toList(),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  final _TabSpec tab;
  final bool isSelected;
  final VoidCallback onTap;

  const _NavItem({
    required this.tab,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    const selectedColor = Color(0xFFFF8C00);
    const unselectedColor = Color(0xFF8A9BB5);
    const indicatorColor = Color(0xFF1A3A6B);

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: 72,
        height: 64,
        decoration: BoxDecoration(
          color: isSelected ? indicatorColor : Colors.transparent,
          borderRadius: BorderRadius.circular(0),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              child: Icon(
                isSelected ? tab.selectedIcon : tab.icon,
                key: ValueKey(isSelected),
                color: isSelected ? selectedColor : unselectedColor,
                size: 22,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              tab.label,
              style: TextStyle(
                color: isSelected ? selectedColor : unselectedColor,
                fontSize: 9.5,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w400,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            if (isSelected)
              Container(
                margin: const EdgeInsets.only(top: 3),
                width: 20,
                height: 2,
                decoration: BoxDecoration(
                  color: selectedColor,
                  borderRadius: BorderRadius.circular(1),
                ),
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
