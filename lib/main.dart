import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:sizer/sizer.dart';

import './services/app_version_service.dart';
import './services/notification_service.dart';
import './services/supabase_service.dart';
import './widgets/custom_error_widget.dart';
import './widgets/update_dialog_widget.dart';
import 'core/app_export.dart';

void main() {
  // Wrap entire startup in a zone to catch all uncaught exceptions
  runZonedGuarded(
    () async {
      WidgetsFlutterBinding.ensureInitialized();

      // 🚨 CRITICAL: Custom error handling - set FIRST before any async work
      ErrorWidget.builder = (FlutterErrorDetails details) {
        debugPrint('Flutter error caught: ${details.exception}');
        debugPrint('Stack trace: ${details.stack}');
        return CustomErrorWidget(errorDetails: details);
      };

      if (kIsWeb) {
        usePathUrlStrategy();
      }

      // Read the actual installed app version from the platform via
      // package_info_plus. This is the single source of truth for the
      // update-check logic downstream — no more env.json/pubspec drift.
      await AppVersionService.initialize();

      // Initialize Supabase safely — never crash if it fails
      await _initializeSupabaseWithRetry();

      // Restore a persisted "Remember Me" session, if any, so the router
      // can send the user straight to the home screen instead of the
      // login screen on the very first frame. Safe if Supabase failed to
      // initialize — the call will simply return false.
      await SupabaseService.instance.restoreSession().timeout(
        const Duration(seconds: 8),
        onTimeout: () {
          debugPrint('restoreSession timed out — proceeding to login screen');
          return false;
        },
      );

      if (!kIsWeb) {
        try {
          await SystemChrome.setPreferredOrientations([
            DeviceOrientation.portraitUp,
          ]);
        } catch (e) {
          debugPrint('setPreferredOrientations failed (non-fatal): $e');
        }
      }

      GoRouter.optionURLReflectsImperativeAPIs = true;

      // Initialize notification service for real device notifications
      await NotificationService.instance.initialize();

      runApp(const MyApp());
    },
    (error, stack) {
      // Catch any uncaught async errors — prevents "App has stopped" crash
      debugPrint('Uncaught error in main zone: $error');
      debugPrint('Stack: $stack');
      // Attempt to show the app even after a zone error
      try {
        runApp(
          MaterialApp(
            home: Scaffold(
              backgroundColor: Colors.white,
              body: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24.0),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(
                        Icons.warning_amber_rounded,
                        size: 64,
                        color: Colors.orange,
                      ),
                      const SizedBox(height: 16),
                      const Text(
                        'Daily Activity',
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Starting up... Please wait or restart the app.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 14, color: Colors.grey),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      } catch (_) {
        // Last resort — nothing more we can do
      }
    },
  );
}

Future<void> _initializeSupabaseWithRetry() async {
  const maxAttempts = 2;
  for (int attempt = 1; attempt <= maxAttempts; attempt++) {
    try {
      await SupabaseService.initialize().timeout(
        const Duration(seconds: 12),
        onTimeout: () {
          debugPrint('Supabase init attempt $attempt timed out after 12s');
        },
      );
      if (SupabaseService.isInitialized) {
        debugPrint('Supabase initialized successfully on attempt $attempt');
        return;
      }
    } catch (e, stack) {
      debugPrint('Supabase init attempt $attempt failed: $e');
      debugPrint('Stack: $stack');
    }

    if (attempt < maxAttempts) {
      await Future.delayed(const Duration(milliseconds: 800));
    }
  }
  debugPrint(
    'Supabase initialization failed after $maxAttempts attempts — '
    'app will run in offline mode.',
  );
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return Sizer(
      builder: (context, orientation, screenType) {
        return MaterialApp.router(
          title: 'Daily Activity',
          theme: AppTheme.lightTheme,
          themeMode: ThemeMode.light,
          // 🚨 CRITICAL: NEVER REMOVE OR MODIFY
          builder: (context, child) {
            final mq = MediaQuery.of(context);
            return MediaQuery(
              data: mq.copyWith(textScaler: const TextScaler.linear(1.0)),
              child: ClipRect(child: child ?? const SizedBox.shrink()),
            );
          },
          // 🚨 END CRITICAL SECTION
          debugShowCheckedModeBanner: false,
          routerConfig: appRouter,
        );
      },
    );
  }
}

/// Master switch for the in-app update prompt.
///
/// While the app is still in development / not yet published to the
/// Play Store or App Store, keep this `false` so the update dialog is
/// completely hidden regardless of what's in the Supabase `app_versions`
/// table.
///
/// ─────────────────────────────────────────────────────────────────────
/// TODO(release): flip this to `true` right before shipping to the
/// Play Store / App Store so real users receive the update dialog.
/// ─────────────────────────────────────────────────────────────────────
const bool _enableInAppUpdateCheck = false;

/// Checks for app updates and shows dialog if a newer version exists.
/// Call this after successful authentication.
/// - Disabled entirely while [_enableInAppUpdateCheck] is false
/// - Skips on web (APK updates are Android-only)
/// - Skips if offline (Supabase not reachable)
/// - Shows force-update dialog (non-dismissible) when required
/// - Shows optional update dialog with "Later" button otherwise
Future<void> checkForAppUpdate(BuildContext context) async {
  // Master kill-switch — see [_enableInAppUpdateCheck] above.
  if (!_enableInAppUpdateCheck) return;

  // Skip version check on web — APK updates are Android-only
  if (kIsWeb) return;

  // Skip if Supabase is not initialized (offline mode)
  if (!SupabaseService.isInitialized) return;

  try {
    final versionInfo = await AppVersionService.instance.fetchLatestVersion();
    if (versionInfo == null) return;

    // Primary gate: compare by semantic version name. This is the value
    // shown in the dialog, bumped in pubspec.yaml, and read from the
    // installed APK at runtime via package_info_plus. If our name is
    // greater than or equal to the server's latest, there is nothing
    // to update to — regardless of any `force_update` flag set on that
    // server row (which only means "when this version IS newer than the
    // user's, don't let them dismiss the dialog").
    final hasNewerName = AppVersionService.instance.isUpdateAvailableByName(
      versionInfo.versionName,
    );

    // Secondary gate: hard minimum-supported-code floor. Only relevant
    // when semver says we're OK but the server explicitly declares our
    // build too old (e.g. an incompatible client). Uses version_code
    // rather than the semantic name.
    final belowMinimumCode =
        AppVersionService.currentVersionCode <
        versionInfo.minimumSupportedVersion;

    if (!hasNewerName && !belowMinimumCode) {
      return; // Already on latest by name AND above the minimum floor.
    }

    if (!context.mounted) return;
    await showUpdateDialog(context, versionInfo: versionInfo);
  } catch (e) {
    // Offline or network error — skip silently, allow normal usage
    debugPrint('checkForAppUpdate error (skipped): $e');
  }
}
