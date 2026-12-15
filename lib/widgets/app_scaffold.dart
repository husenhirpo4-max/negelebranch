import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import './app_navigation.dart';
import './watermark_background.dart';
import '../services/supabase_service.dart';
import '../routes/app_routes.dart';

class AppScaffold extends StatefulWidget {
  final StatefulNavigationShell navigationShell;
  const AppScaffold({required this.navigationShell, super.key});

  @override
  State<AppScaffold> createState() => _AppScaffoldState();
}

class _AppScaffoldState extends State<AppScaffold> {
  @override
  void initState() {
    super.initState();
    // Listen for session invalidation (another device logged in)
    SupabaseService.instance.onSessionInvalidated = () {
      if (!mounted) return;
      context.go(AppRoutes.initial);
    };
  }

  @override
  void dispose() {
    // Clear the callback when scaffold is disposed
    SupabaseService.instance.onSessionInvalidated = null;
    super.dispose();
  }

  /// Nav bar height by viewport — must stay in sync with AppNavigation._navHeight
  static double _navBarHeight(BuildContext context) {
    if (kIsWeb) {
      final width = MediaQuery.of(context).size.width;
      if (width < 600) return 52.0;
      if (width < 900) return 56.0;
    }
    return 64.0;
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final isWeb = kIsWeb;
    final isCompactWeb = isWeb && mq.size.width < 600;

    if (isCompactWeb) {
      // ── MOBILE WEB: three-area fixed layout ──────────────────────────────
      //
      // Top spacer reserves clearance for mobile browser chrome / status bar.
      // Middle Expanded region scrolls independently with bottom clearance
      // equal to the nav bar height plus bottom safe area.
      // Bottom AppNavigation renders once and applies safeBottom internally.

      final navH = _navBarHeight(context);
      final safeTop = mq.viewPadding.top > 0
          ? mq.viewPadding.top
          : mq.padding.top;
      final safeBottom = mq.viewPadding.bottom > 0
          ? mq.viewPadding.bottom
          : mq.padding.bottom;

      return Scaffold(
        resizeToAvoidBottomInset: true,
        backgroundColor: Colors.transparent,
        body: SizedBox.expand(
          child: Column(
            children: [
              // ── TOP SAFE-AREA SPACER ─────────────────────────────────────
              if (safeTop > 0) SizedBox(height: safeTop),

              // ── MIDDLE: scrollable / active route area ───────────────────
              Expanded(
                child: MediaQuery(
                  data: mq.copyWith(
                    padding: mq.padding.copyWith(
                      top: 0,
                      bottom: navH + safeBottom,
                    ),
                    viewPadding: mq.viewPadding.copyWith(
                      top: 0,
                      bottom: navH + safeBottom,
                    ),
                    viewInsets: mq.viewInsets,
                  ),
                  child: WatermarkBackground(child: widget.navigationShell),
                ),
              ),

              // ── BOTTOM NAV: pinned at bottom, handles safeBottom once ────
              AppNavigation(navigationShell: widget.navigationShell),
            ],
          ),
        ),
      );
    }

    // ── NATIVE MOBILE / TABLET / DESKTOP LAYOUT ──────────────────────────
    return Scaffold(
      resizeToAvoidBottomInset: true,
      body: SafeArea(
        top: true,
        bottom: false,
        child: WatermarkBackground(child: widget.navigationShell),
      ),
      bottomNavigationBar: AppNavigation(
        navigationShell: widget.navigationShell,
      ),
    );
  }
}
