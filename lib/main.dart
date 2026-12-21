import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:sizer/sizer.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import './services/app_version_service.dart';
import './services/notification_service.dart';
import './services/supabase_service.dart';
import './widgets/custom_error_widget.dart';
import './widgets/update_dialog_widget.dart';
import 'core/app_export.dart';

typedef JsonMap = Map<String, dynamic>;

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

/// Service for calculating individual staff targets from uploaded branch plans,
/// position cascade rules, and daily report submission counts.
class PlanService {
  PlanService({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  Future<int> getActiveCsoCount(String branchName) async {
    final response = await _client
        .from('employees')
        .select('id, position, role')
        .eq('branch_name', branchName)
        .eq('is_active', true);

    final list = List<JsonMap>.from(response as List);
    final csoList = list.where((row) {
      final pos = (row['position'] ?? row['role'] ?? '').toString();
      return _isCsoPosition(pos);
    }).toList();

    return csoList.isNotEmpty ? csoList.length : list.length;
  }

  String _monthToColumn(String month) {
    switch (month.trim().toLowerCase()) {
      case 'jan':
      case 'january':
        return 'jan_target';
      case 'feb':
      case 'february':
        return 'feb_target';
      case 'mar':
      case 'march':
        return 'mar_target';
      case 'apr':
      case 'april':
        return 'apr_target';
      case 'may':
        return 'may_target';
      case 'jun':
      case 'june':
        return 'jun_target';
      case 'jul':
      case 'july':
        return 'jul_target';
      case 'aug':
      case 'august':
        return 'aug_target';
      case 'sep':
      case 'sept':
      case 'september':
        return 'sep_target';
      case 'oct':
      case 'october':
        return 'oct_target';
      case 'nov':
      case 'november':
        return 'nov_target';
      case 'dec':
      case 'december':
        return 'dec_target';
      default:
        return 'monthly_target';
    }
  }

  bool _isCsoPosition(String position) {
    final p = position.trim().toLowerCase();
    return p == 'cso' || p.contains('customer service officer');
  }

  double _getIndicatorCsoPoolPct(String indicatorKey) {
    switch (indicatorKey.trim().toLowerCase()) {
      case 'deposit':
      case 'total_deposit':
      case 'cash_collection':
      case 'digital_banking':
      case 'awash_birr_pro':
        return 100.0;
      default:
        return 0.0;
    }
  }

  bool _indicatorKeyMatches(String indicatorName, String indicatorKey) {
    if (indicatorKey.isEmpty || indicatorName.isEmpty) return false;
    final normName =
        indicatorName.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_');
    final normKey =
        indicatorKey.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_');
    return normName == normKey ||
        normName.contains(normKey) ||
        normKey.contains(normName);
  }

  bool _isCanonicalDepositName(String indicatorName) {
    final lower = indicatorName.toLowerCase();
    return !lower.contains('variance') &&
        !lower.contains('achievement') &&
        !lower.contains('growth %');
  }

  bool isAccountIndicator(String indicatorName) {
    final lower = indicatorName.toLowerCase();
    return lower.contains('account') || lower.contains('acct');
  }

  double applyAccountDivRule(double value, String indicatorName) {
    return isAccountIndicator(indicatorName) ? value / 100.0 : value;
  }

  Future<JsonMap> buildIndividualPlanFromUploadedDocs({
    required JsonMap empData,
    required String employeeBranch,
    required String normalizedPosition,
    required String month,
    required String planPeriod,
    required List<JsonMap> positionCascadeRows,
    List<JsonMap> branchPlan = const [],
    Map<String, double> monthlyOverrides = const {},
  }) async {
    try {
      final isCsoPos = _isCsoPosition(normalizedPosition);
      int activeCsoCount = 0;
      if (isCsoPos) {
        activeCsoCount = await getActiveCsoCount(employeeBranch);
      }

      List<JsonMap> uploadedPlanRows = [];
      if (branchPlan.isEmpty) {
        final planResp = await _client
            .from('uploaded_branch_plan_rows')
            .select()
            .eq('branch_name', employeeBranch)
            .eq('plan_period', planPeriod)
            .eq('is_active', true);
        uploadedPlanRows = List<JsonMap>.from(planResp as List);
      }

      final monthCol = _monthToColumn(month);
      final rows = <JsonMap>[];

      for (final rule in positionCascadeRows) {
        final applicableMonth = rule['applicable_month']?.toString();
        if (applicableMonth != null &&
            applicableMonth.isNotEmpty &&
            applicableMonth.toLowerCase() != month.toLowerCase()) {
          continue;
        }

        final indicatorKey = rule['indicator_key']?.toString() ?? '';
        final ruleIndicatorName = rule['indicator_display_name']?.toString() ??
            rule['indicator_name']?.toString() ??
            indicatorKey;

        double cascadePct;
        double? originalCsoPct;
        int? csoCountUsed;

        if (isCsoPos) {
          final uploadedPct =
              (rule['original_cso_percentage'] as num?)?.toDouble() ??
                  (rule['cascade_percentage'] as num?)?.toDouble() ??
                  _getIndicatorCsoPoolPct(indicatorKey);
          originalCsoPct = uploadedPct;
          csoCountUsed = activeCsoCount;
          cascadePct =
              activeCsoCount > 0 ? (uploadedPct / activeCsoCount) : 0.0;
        } else {
          cascadePct = (rule['cascade_percentage'] as num?)?.toDouble() ?? 0.0;
          originalCsoPct =
              (rule['original_cso_percentage'] as num?)?.toDouble();
        }

        if (cascadePct == 0 && originalCsoPct == null) continue;

        final sourcePlanList =
            branchPlan.isNotEmpty ? branchPlan : uploadedPlanRows;

        final matchingPlanRows = sourcePlanList.where((bp) {
          final bpKey = bp['cascade_indicator_key']?.toString() ?? '';
          final bpName = bp['indicator_name']?.toString() ?? '';
          return (indicatorKey.isNotEmpty && bpKey == indicatorKey) ||
              _indicatorKeyMatches(bpName, indicatorKey) ||
              (bpName.isNotEmpty &&
                  bpName.toLowerCase() == ruleIndicatorName.toLowerCase());
        }).toList();

        if (matchingPlanRows.isEmpty) continue;

        for (final planRow in matchingPlanRows) {
          final cat =
              (planRow['indicator_category'] as String? ?? '').toLowerCase();
          final indName = planRow['indicator_name'] as String? ?? '';
          if (cat == 'deposit' && !_isCanonicalDepositName(indName)) continue;

          final rawMonthly = (planRow[monthCol] as num?)?.toDouble() ??
              (planRow['monthly_target'] as num?)?.toDouble() ??
              0.0;
          final rawActual = (planRow['actual_value'] as num?)?.toDouble() ?? 0.0;

          final overrideKey = '$indName|$month';
          final effectiveMonthly = monthlyOverrides.containsKey(overrideKey)
              ? monthlyOverrides[overrideKey]!
              : rawMonthly;

          final normalizedMonthly =
              applyAccountDivRule(effectiveMonthly, indName);
          final normalizedActual = applyAccountDivRule(rawActual, indName);

          final individualTarget = normalizedMonthly * cascadePct / 100.0;
          final individualActual = normalizedActual * cascadePct / 100.0;

          rows.add({
            'indicator_key': indicatorKey,
            'indicator_name': indName,
            'indicator_display_name': ruleIndicatorName,
            'indicator_category': planRow['indicator_category'] ?? '',
            'branch_monthly_target': normalizedMonthly,
            'branch_actual': normalizedActual,
            'cascade_percentage': cascadePct,
            'original_cso_percentage': originalCsoPct,
            'cso_count_at_calculation': csoCountUsed,
            'individual_target': individualTarget,
            'individual_actual': individualActual,
            'is_percentage': planRow['is_percentage'] ?? false,
            'indicator_order': planRow['indicator_order'] ?? 99,
            'is_account_amount_indicator': false,
            'account_div100_applied': isAccountIndicator(indName),
            'source': 'uploaded_docs_fallback',
          });
        }
      }

      rows.sort(
        (a, b) => (a['indicator_order'] as int).compareTo(
          b['indicator_order'] as int,
        ),
      );

      return {
        'employee': empData,
        'position': normalizedPosition,
        'month': month,
        'plan_period': planPeriod,
        'rows': rows,
        'source': 'uploaded_docs_fallback',
      };
    } catch (e) {
      debugPrint('buildIndividualPlanFromUploadedDocs error: $e');
      return {
        'error': e.toString(),
        'rows': [],
        'source': 'uploaded_docs_fallback',
      };
    }
  }

  Future<JsonMap> getDailySubmissionSummary({
    required String branchName,
    required DateTime reportDate,
    String employeesTable = 'employees',
    String reportsTable = 'daily_reports',
    String dateColumn = 'report_date',
  }) async {
    try {
      final dateStr = reportDate.toIso8601String().split('T').first;

      final staffResp = await _client
          .from(employeesTable)
          .select('id, full_name, name, position, role, is_active')
          .eq('branch_name', branchName)
          .eq('is_active', true);

      final reportsResp = await _client
          .from(reportsTable)
          .select('employee_id, staff_id, employee_name')
          .eq('branch_name', branchName)
          .eq(dateColumn, dateStr);

      final activeStaff = List<JsonMap>.from(staffResp as List);
      final submissions = List<JsonMap>.from(reportsResp as List);

      final submittedIds = <String>{};
      final submittedNames = <String>{};

      for (final sub in submissions) {
        final id =
            (sub['employee_id'] ?? sub['staff_id'] ?? '').toString().trim();
        final name =
            (sub['employee_name'] ?? '').toString().trim().toLowerCase();
        if (id.isNotEmpty) submittedIds.add(id);
        if (name.isNotEmpty) submittedNames.add(name);
      }

      final submittedStaff = <JsonMap>[];
      final notSubmittedStaff = <JsonMap>[];

      for (final emp in activeStaff) {
        final empId = (emp['id'] ?? '').toString().trim();
        final empName = (emp['full_name'] ?? emp['name'] ?? '')
            .toString()
            .trim()
            .toLowerCase();

        final isSubmitted = (empId.isNotEmpty && submittedIds.contains(empId)) ||
            (empName.isNotEmpty && submittedNames.contains(empName));

        if (isSubmitted) {
          submittedStaff.add(emp);
        } else {
          notSubmittedStaff.add(emp);
        }
      }

      return {
        'date': dateStr,
        'total_active_staff': activeStaff.length,
        'submitted_count': submittedStaff.length,
        'not_submitted_count': notSubmittedStaff.length,
        'submitted_staff': submittedStaff,
        'not_submitted_staff': notSubmittedStaff,
      };
    } catch (e) {
      debugPrint('getDailySubmissionSummary error: $e');
      return {
        'error': e.toString(),
        'total_active_staff': 0,
        'submitted_count': 0,
        'not_submitted_count': 0,
        'submitted_staff': <JsonMap>[],
        'not_submitted_staff': <JsonMap>[],
      };
    }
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

/// Normalizes any date string or DateTime to 'YYYY-MM-DD' so '12/21/2026'
/// and '2026-12-21' match reliably.
String normalizeReportDateKey(dynamic rawDate, {DateTime? fallbackDate}) {
  if (rawDate is DateTime) {
    final y = rawDate.year.toString().padLeft(4, '0');
    final m = rawDate.month.toString().padLeft(2, '0');
    final d = rawDate.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  final s = (rawDate ?? '').toString().trim();
  if (s.isNotEmpty) {
    final isoMatch = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})').firstMatch(s);
    if (isoMatch != null) {
      final y = isoMatch.group(1)!.padLeft(4, '0');
      final m = isoMatch.group(2)!.padLeft(2, '0');
      final d = isoMatch.group(3)!.padLeft(2, '0');
      return '$y-$m-$d';
    }

    final slashMatch = RegExp(r'^(\d{1,2})/(\d{1,2})/(\d{4})').firstMatch(s);
    if (slashMatch != null) {
      final m = slashMatch.group(1)!.padLeft(2, '0');
      final d = slashMatch.group(2)!.padLeft(2, '0');
      final y = slashMatch.group(3)!.padLeft(4, '0');
      return '$y-$m-$d';
    }

    final parsed = DateTime.tryParse(s);
    if (parsed != null) {
      final y = parsed.year.toString().padLeft(4, '0');
      final m = parsed.month.toString().padLeft(2, '0');
      final d = parsed.day.toString().padLeft(2, '0');
      return '$y-$m-$d';
    }
  }

  final fb = fallbackDate ?? DateTime.now();
  final y = fb.year.toString().padLeft(4, '0');
  final m = fb.month.toString().padLeft(2, '0');
  final d = fb.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
}

class TeamReportModel {
  TeamReportModel({
    required this.branchName,
    required this.dateLabel,
    required this.teamAMembers,
    required this.teamBMembers,
    required this.submittedCount,
    required this.notSubmittedCount,
  });

  final String branchName;
  final String dateLabel;
  final List<JsonMap> teamAMembers;
  final List<JsonMap> teamBMembers;
  final int submittedCount;
  final int notSubmittedCount;

  int get totalStaff => teamAMembers.length + teamBMembers.length;

  String get subUnsubHeader =>
      'Sub: $submittedCount | Unsub: $notSubmittedCount';

  JsonMap _sumTeam(List<JsonMap> rows) {
    double deposit = 0;
    double collection = 0;
    double cBase = 0;
    double aBirrRec = 0;
    double aBirrAct = 0;
    double cardRec = 0;
    double cardAct = 0;
    double billerRec = 0;
    double billerAct = 0;
    double agentRec = 0;
    double agentAct = 0;
    double pos = 0;
    double eSchool = 0;

    for (final r in rows) {
      deposit += (r['deposit'] as num?)?.toDouble() ?? 0;
      collection += (r['collection'] as num?)?.toDouble() ?? 0;
      cBase += (r['c_base'] as num?)?.toDouble() ?? 0;
      aBirrRec += (r['a_birr_rec'] as num?)?.toDouble() ?? 0;
      aBirrAct += (r['a_birr_act'] as num?)?.toDouble() ?? 0;
      cardRec += (r['card_rec'] as num?)?.toDouble() ?? 0;
      cardAct += (r['card_act'] as num?)?.toDouble() ?? 0;
      billerRec += (r['biller_rec'] as num?)?.toDouble() ?? 0;
      billerAct += (r['biller_act'] as num?)?.toDouble() ?? 0;
      agentRec += (r['agent_rec'] as num?)?.toDouble() ?? 0;
      agentAct += (r['agent_act'] as num?)?.toDouble() ?? 0;
      pos += (r['pos'] as num?)?.toDouble() ?? 0;
      eSchool += (r['e_school'] as num?)?.toDouble() ?? 0;
    }

    return {
      'deposit': deposit,
      'collection': collection,
      'c_base': cBase,
      'a_birr_rec': aBirrRec,
      'a_birr_act': aBirrAct,
      'card_rec': cardRec,
      'card_act': cardAct,
      'biller_rec': billerRec,
      'biller_act': billerAct,
      'agent_rec': agentRec,
      'agent_act': agentAct,
      'pos': pos,
      'e_school': eSchool,
    };
  }

  JsonMap get teamATotals => _sumTeam(teamAMembers);
  JsonMap get teamBTotals => _sumTeam(teamBMembers);

  JsonMap get branchTotals {
    final a = teamATotals;
    final b = teamBTotals;
    final keys = a.keys.toList();
    final out = <String, dynamic>{};
    for (final k in keys) {
      out[k] = ((a[k] as double?) ?? 0) + ((b[k] as double?) ?? 0);
    }
    return out;
  }

  static TeamReportModel fromRows({
    required String branchName,
    required DateTime reportDate,
    required List<JsonMap> staffRows,
    required List<JsonMap> reportRows,
  }) {
    final targetDateKey = normalizeReportDateKey(reportDate);
    final submittedKeys = <String>{};
    final latestByKey = <String, JsonMap>{};

    for (final rep in reportRows) {
      final rowDateRaw = rep['report_date'] ??
          rep['date'] ??
          rep['submission_date'] ??
          rep['created_at'];
      if (rowDateRaw != null && rowDateRaw.toString().trim().isNotEmpty) {
        final rowDateKey = normalizeReportDateKey(rowDateRaw);
        if (rowDateKey != targetDateKey) {
          continue;
        }
      }

      final statusVal = (rep['status'] ?? rep['submission_status'] ?? '')
          .toString()
          .trim()
          .toLowerCase();
      if (statusVal == 'draft' ||
          statusVal == 'unsubmitted' ||
          statusVal == 'none' ||
          statusVal == 'pending') {
        continue;
      }

      final id = (rep['employee_id'] ?? rep['staff_id'] ?? rep['user_id'] ?? '')
          .toString()
          .trim()
          .toLowerCase();
      final name = (rep['employee_name'] ??
              rep['staff_name'] ??
              rep['full_name'] ??
              rep['name'] ??
              '')
          .toString()
          .trim()
          .toLowerCase();
      final key = id.isNotEmpty ? id : name;
      if (key.isEmpty) continue;

      submittedKeys.add(key);
      latestByKey[key] = rep;
    }

    final teamA = <JsonMap>[];
    final teamB = <JsonMap>[];
    int matchedSubmitted = 0;

    for (final emp in staffRows) {
      final empId = (emp['id'] ?? emp['employee_id'] ?? emp['staff_id'] ?? '')
          .toString()
          .trim()
          .toLowerCase();
      final empName =
          (emp['full_name'] ?? emp['name'] ?? emp['staff_name'] ?? '')
              .toString()
              .trim();
      final empNameKey = empName.toLowerCase();
      final teamLabel = (emp['team'] ?? 'Team A').toString().trim();

      final matchKey = (empId.isNotEmpty && submittedKeys.contains(empId))
          ? empId
          : ((empNameKey.isNotEmpty && submittedKeys.contains(empNameKey))
              ? empNameKey
              : '');

      final bool isSubmitted = matchKey.isNotEmpty;
      if (isSubmitted) {
        matchedSubmitted++;
      }

      final rep = isSubmitted
          ? (latestByKey[matchKey] ?? <String, dynamic>{})
          : <String, dynamic>{};

      final mergedRow = <String, dynamic>{
        'name': empName.isNotEmpty ? empName : 'Staff',
        'team': teamLabel,
        'submitted': isSubmitted,
        'deposit': (rep['deposit'] as num?)?.toDouble() ?? 0,
        'collection':
            (rep['cash_collection'] ?? rep['collection'] as num?)?.toDouble() ?? 0,
        'c_base':
            (rep['c_base'] ?? rep['customer_base'] as num?)?.toDouble() ?? 0,
        'a_birr_rec':
            (rep['a_birr_recruitment'] ?? rep['a_birr_rec'] as num?)?.toDouble() ??
                0,
        'a_birr_act':
            (rep['a_birr_activation'] ?? rep['a_birr_act'] as num?)?.toDouble() ??
                0,
        'card_rec':
            (rep['card_recruitment'] ?? rep['card_rec'] as num?)?.toDouble() ?? 0,
        'card_act':
            (rep['card_activation'] ?? rep['card_act'] as num?)?.toDouble() ?? 0,
        'biller_rec':
            (rep['biller_recruitment'] ?? rep['biller_rec'] as num?)?.toDouble() ??
                0,
        'biller_act':
            (rep['biller_activation'] ?? rep['biller_act'] as num?)?.toDouble() ??
                0,
        'agent_rec':
            (rep['agent_recruitment'] ?? rep['agent_rec'] as num?)?.toDouble() ?? 0,
        'agent_act':
            (rep['agent_activation'] ?? rep['agent_act'] as num?)?.toDouble() ?? 0,
        'pos': (rep['pos'] as num?)?.toDouble() ?? 0,
        'e_school':
            (rep['e_school'] ?? rep['school'] as num?)?.toDouble() ?? 0,
      };

      if (teamLabel.toLowerCase().contains('b')) {
        teamB.add(mergedRow);
      } else {
        teamA.add(mergedRow);
      }
    }

    final total = teamA.length + teamB.length;
    final notSub = (total - matchedSubmitted) < 0 ? 0 : (total - matchedSubmitted);
    final mm = reportDate.month.toString().padLeft(2, '0');
    final dd = reportDate.day.toString().padLeft(2, '0');
    final yyyy = reportDate.year.toString().padLeft(4, '0');

    return TeamReportModel(
      branchName: branchName,
      dateLabel: '$mm/$dd/$yyyy',
      teamAMembers: teamA,
      teamBMembers: teamB,
      submittedCount: matchedSubmitted,
      notSubmittedCount: notSub,
    );
  }
}

class TeamReportScreen extends StatelessWidget {
  const TeamReportScreen({super.key, required this.report});

  final TeamReportModel report;

  String _fmt(double v) {
    if (v == v.roundToDouble()) {
      return v.toInt().toString();
    }
    return v.toStringAsFixed(2);
  }

  Widget _totalsRow(String label, JsonMap t, {Color? bgColor}) {
    return Container(
      color: bgColor ?? const Color(0xFFF1F5F9),
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
      child: Row(
        children: [
          SizedBox(
            width: 170,
            child: Text(
              label,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
            ),
          ),
          _cell(_fmt(t['deposit'] as double? ?? 0)),
          _cell(_fmt(t['collection'] as double? ?? 0)),
          _cell(_fmt(t['c_base'] as double? ?? 0)),
          _cell(_fmt(t['a_birr_rec'] as double? ?? 0)),
          _cell(_fmt(t['a_birr_act'] as double? ?? 0)),
          _cell(_fmt(t['card_rec'] as double? ?? 0)),
          _cell(_fmt(t['card_act'] as double? ?? 0)),
          _cell(_fmt(t['biller_rec'] as double? ?? 0)),
          _cell(_fmt(t['biller_act'] as double? ?? 0)),
          _cell(_fmt(t['agent_rec'] as double? ?? 0)),
          _cell(_fmt(t['agent_act'] as double? ?? 0)),
          _cell(_fmt(t['pos'] as double? ?? 0)),
          _cell(_fmt(t['e_school'] as double? ?? 0)),
        ],
      ),
    );
  }

  Widget _cell(String text, {bool bold = true}) {
    return SizedBox(
      width: 78,
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 12,
          fontWeight: bold ? FontWeight.w600 : FontWeight.normal,
        ),
      ),
    );
  }

  Widget _memberRow(JsonMap m) {
    final submitted = m['submitted'] == true;
    return Container(
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: Color(0xFFE2E8F0))),
      ),
      padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 8),
      child: Row(
        children: [
          SizedBox(
            width: 170,
            child: Row(
              children: [
                Icon(
                  submitted ? Icons.check_circle : Icons.radio_button_unchecked,
                  size: 14,
                  color: submitted ? Colors.green : Colors.orange,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    m['name']?.toString() ?? '',
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
              ],
            ),
          ),
          _cell(_fmt(m['deposit'] as double? ?? 0), bold: false),
          _cell(_fmt(m['collection'] as double? ?? 0), bold: false),
          _cell(_fmt(m['c_base'] as double? ?? 0), bold: false),
          _cell(_fmt(m['a_birr_rec'] as double? ?? 0), bold: false),
          _cell(_fmt(m['a_birr_act'] as double? ?? 0), bold: false),
          _cell(_fmt(m['card_rec'] as double? ?? 0), bold: false),
          _cell(_fmt(m['card_act'] as double? ?? 0), bold: false),
          _cell(_fmt(m['biller_rec'] as double? ?? 0), bold: false),
          _cell(_fmt(m['biller_act'] as double? ?? 0), bold: false),
          _cell(_fmt(m['agent_rec'] as double? ?? 0), bold: false),
          _cell(_fmt(m['agent_act'] as double? ?? 0), bold: false),
          _cell(_fmt(m['pos'] as double? ?? 0), bold: false),
          _cell(_fmt(m['e_school'] as double? ?? 0), bold: false),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Team Report'),
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            color: const Color(0xFF0F294A),
            child: Wrap(
              spacing: 12,
              runSpacing: 8,
              alignment: WrapAlignment.spaceBetween,
              children: [
                Text(
                  report.subUnsubHeader,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  'Branch: ${report.branchName}',
                  style: const TextStyle(color: Colors.white),
                ),
                Text(
                  'Date: ${report.dateLabel}',
                  style: const TextStyle(color: Colors.white),
                ),
                Text(
                  'Staff Size: ${report.totalStaff}',
                  style: const TextStyle(color: Colors.white),
                ),
              ],
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: SizedBox(
                width: 170 + (78 * 13) + 16,
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        color: const Color(0xFFE2E8F0),
                        padding: const EdgeInsets.symmetric(
                          vertical: 8,
                          horizontal: 8,
                        ),
                        child: Row(
                          children: [
                            const SizedBox(
                              width: 170,
                              child: Text(
                                'Staff Name',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                            _cell('Deposit'),
                            _cell('Collection'),
                            _cell('C/Base'),
                            _cell('A-Birr R'),
                            _cell('A-Birr A'),
                            _cell('Card R'),
                            _cell('Card A'),
                            _cell('Billers R'),
                            _cell('Billers A'),
                            _cell('Agent R'),
                            _cell('Agent A'),
                            _cell('POS'),
                            _cell('E-School'),
                          ],
                        ),
                      ),
                      ...report.teamAMembers.map(_memberRow),
                      _totalsRow('Total Team A', report.teamATotals),
                      ...report.teamBMembers.map(_memberRow),
                      _totalsRow('Total Team B', report.teamBTotals),
                      _totalsRow(
                        'Total Branch',
                        report.branchTotals,
                        bgColor: const Color(0xFFDBEAFE),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
