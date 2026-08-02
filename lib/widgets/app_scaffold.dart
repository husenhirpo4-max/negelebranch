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
    SupabaseService.instance.onSessionInvalidated = () {
      if (!mounted) return;
      context.go(AppRoutes.initial);
    };
  }

  @override
  void dispose() {
    SupabaseService.instance.onSessionInvalidated = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mediaQuery = MediaQuery.of(context);
    // Respect top safe area (status bar + notch + browser chrome on mobile)
    final topPadding = mediaQuery.padding.top;
    final bottomPadding = mediaQuery.padding.bottom;

    return Scaffold(
      backgroundColor: Colors.white,
      body: Column(
        children: [
          // Top safe area spacer — ensures content never hides behind status bar or browser bar
          SizedBox(height: topPadding),
          Expanded(child: WatermarkBackground(child: widget.navigationShell)),
        ],
      ),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppNavigation(navigationShell: widget.navigationShell),
          // Bottom safe area spacer for home indicator / gesture bar
          SizedBox(height: bottomPadding),
        ],
      ),
    );
  }
}
