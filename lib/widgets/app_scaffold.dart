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

  /// Nav bar height for mobile web (compact) — must match AppNavigation._navHeight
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
      // index.html applies env(safe-area-inset-top) as padding on the <html>
      // element, so the Flutter canvas already starts below the notch.
      //
      // However MediaQuery.viewPadding.top reflects the OS-level status bar
      // height. We add a SizedBox spacer equal to viewPadding.top so the
      // app header is never hidden behind browser chrome on iOS Safari.
      //
      // For the bottom we add both the nav bar height AND viewPadding.bottom
      // (home indicator / Android gesture bar) so the last content row is
      // always reachable.

      final navH = _navBarHeight(context);
      // Use the larger of viewPadding.top and padding.top for safety
      final safeTop = mq.viewPadding.top > 0
          ? mq.viewPadding.top
          : mq.padding.top;
      final safeBottom = mq.viewPadding.bottom > 0
          ? mq.viewPadding.bottom
          : mq.padding.bottom;

      return Scaffold(
        resizeToAvoidBottomInset: true,
        backgroundColor: Colors.transparent,
        body: Column(
          children: [
            // ── TOP SAFE-AREA SPACER ─────────────────────────────────────
            // Reserves space for the browser status bar / notch so the app
            // header is never hidden behind browser chrome on iPhone.
            if (safeTop > 0) SizedBox(height: safeTop),

            // ── MIDDLE: only this area scrolls ──────────────────────────
            // Override MediaQuery padding so inner Scaffolds know the nav
            // bar height and add appropriate content padding automatically.
            Expanded(
              child: MediaQuery(
                data: mq.copyWith(
                  padding: mq.padding.copyWith(
                    top: 0, // already handled by SizedBox above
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

            // ── BOTTOM NAV: pinned, never scrolls vertically ─────────────
            AppNavigation(navigationShell: widget.navigationShell),

            // ── BOTTOM SAFE-AREA SPACER ──────────────────────────────────
            // Reserves space for the iOS home indicator / Android nav bar
            // below the bottom navigation bar itself.
            if (safeBottom > 0) SizedBox(height: safeBottom),
          ],
        ),
      );
    }

    // ── NATIVE MOBILE / TABLET / DESKTOP: original layout ────────────────
    // SafeArea top ensures content stays below notch/status bar on native.
    // bottomNavigationBar is handled by Scaffold (standard Flutter behavior).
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
