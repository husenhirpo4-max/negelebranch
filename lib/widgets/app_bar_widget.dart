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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // Auto-detect if we can pop (universal back button for all users)
    final canPop = Navigator.of(context).canPop();
    final shouldShowBack = showBackButton || canPop;

    return AppBar(
      backgroundColor: backgroundColor ?? const Color(0xFF0A1628),
      elevation: 0,
      scrolledUnderElevation: 2,
      shadowColor: AppTheme.cardShadowColor,
      centerTitle: centerTitle,
      iconTheme: const IconThemeData(color: Color(0xFFFF8C00)),
      leading: shouldShowBack
          ? IconButton(
              onPressed: () {
                if (Navigator.of(context).canPop()) {
                  Navigator.of(context).pop();
                }
              },
              icon: const Icon(Icons.arrow_back_rounded),
              color: const Color(0xFFFF8C00),
              tooltip: 'Back',
            )
          : leading ??
                Padding(
                  padding: const EdgeInsets.all(8.0),
                  child: Image.asset(
                    'assets/images/awash_logo-1784852610292.png',
                    fit: BoxFit.contain,
                    semanticLabel: 'Daily Activity official logo',
                  ),
                ),
      title: Text(
        title,
        style: theme.textTheme.headlineSmall?.copyWith(
          color: Colors.white,
          fontWeight: FontWeight.w700,
        ),
      ),
      actions: actions,
    );
  }

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);
}
