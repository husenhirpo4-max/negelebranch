import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

class AppBarWidget extends StatelessWidget implements PreferredSizeWidget {
  final String title;
  final List<Widget>? actions;
  final Widget? leading;
  final bool showBackButton;
  final Color? backgroundColor;
  final bool centerTitle;

  const AppBarWidget({
    super.key,
    required this.title,
    this.actions,
    this.leading,
    this.showBackButton = false,
    this.backgroundColor,
    this.centerTitle = false,
  });

  /// Returns a compact height on mobile web, standard height otherwise.
  static double _barHeight(BuildContext context) {
    if (kIsWeb) {
      final width = MediaQuery.of(context).size.width;
      if (width < 600) return 48.0;
      if (width < 900) return 52.0;
    }
    return kToolbarHeight;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final canPop = Navigator.of(context).canPop();
    final shouldShowBack = showBackButton || canPop;
    final isCompact = kIsWeb && MediaQuery.of(context).size.width < 600;

    return AppBar(
      backgroundColor: backgroundColor ?? AppTheme.primary,
      elevation: 0,
      scrolledUnderElevation: 2,
      shadowColor: AppTheme.cardShadowColor,
      centerTitle: centerTitle,
      toolbarHeight: _barHeight(context),
      iconTheme: const IconThemeData(color: AppTheme.accent),
      leading: shouldShowBack
          ? IconButton(
              onPressed: () {
                Navigator.of(context).maybePop();
              },
              icon: const Icon(Icons.arrow_back_rounded),
              color: AppTheme.accent,
              iconSize: isCompact ? 20.0 : 24.0,
              tooltip: 'Back',
            )
          : leading ??
                Padding(
                  padding: EdgeInsets.all(isCompact ? 6.0 : 8.0),
                  child: Image.asset(
                    'assets/images/awash_logo-1784852610292.png',
                    fit: BoxFit.contain,
                    semanticLabel: 'Awash Bank official logo',
                  ),
                ),
      title: Text(
        title,
        style: theme.textTheme.headlineSmall?.copyWith(
          color: Colors.white,
          fontWeight: FontWeight.w700,
          fontSize: isCompact ? 14.0 : null,
        ),
        overflow: TextOverflow.ellipsis,
        maxLines: 1,
      ),
      actions: actions,
    );
  }

  @override
  Size get preferredSize {
    return const Size.fromHeight(kToolbarHeight);
  }
}
