import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class StaffUser {
  final String id;
  final String username;
  final String fullName;
  final String team;
  final String role;
  final String branch;

  const StaffUser({
    required this.id,
    required this.username,
    required this.fullName,
    required this.team,
    required this.role,
    this.branch = 'Arsi Negele Branch',
  });

  bool get isManager => role == 'manager';

  /// GIRDEG identification by username (case-insensitive) — spec §5
  bool get isGirdeg => username.toUpperCase() == 'GIRDEG';

  /// REDGIR identification by username (case-insensitive) — Dilla branch incremental deposit
  bool get isRedgir => username.toUpperCase() == 'REDGIR';

  /// BINMAR identification by username (case-insensitive) — Amaro Kele branch deposit exception
  bool get isBinmar => username.toUpperCase() == 'BINMAR';

  /// HAYTER identification by username (case-insensitive)
  bool get isHayter => username.toUpperCase() == 'HAYTER';

  /// Can create tasks: Branch Manager, Girdeg, or Hayter
  bool get canCreateTasks => isManager || isGirdeg || isHayter;

  factory StaffUser.fromJson(Map<String, dynamic> json) {
    return StaffUser(
      id: json['id']?.toString() ?? '',
      username: json['username']?.toString() ?? '',
      fullName: json['full_name']?.toString() ?? '',
      team: json['team']?.toString() ?? '',
      role: json['role']?.toString() ?? 'staff',
      branch: json['branch']?.toString() ?? 'Arsi Negele Branch',
    );
  }
}

class SupabaseService {
  static SupabaseService? _instance;
  static SupabaseService get instance => _instance ??= SupabaseService._();

  SupabaseService._();

  static const String supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: '',
  );
  static const String supabaseAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue: '',
  );

  // In-memory session (custom username/password auth — no Supabase Auth)
  StaffUser? _currentUser;
  StaffUser? get currentUser => _currentUser;
  bool get isLoggedIn => _currentUser != null;

  // Active session token for single-session enforcement
  String? _sessionToken;
  String? get sessionToken => _sessionToken;

  // Realtime subscription for session invalidation
  RealtimeChannel? _sessionChannel;

  // Callback invoked when this session is invalidated by another login
  void Function()? onSessionInvalidated;

  // Flag: was this session invalidated by another device? Used to show security message on login screen.
  bool sessionWasInvalidated = false;

  static Future<void> initialize() async {
    if (supabaseUrl.isEmpty || supabaseAnonKey.isEmpty) {
      // Log warning but do NOT throw — prevents immediate crash on launch
      // when env vars are not injected (e.g. debug APK without --dart-define)
      debugPrint(
        'WARNING: SUPABASE_URL or SUPABASE_ANON_KEY is empty. '
        'Supabase features will be unavailable until env vars are set.',
      );
      return;
    }
    await Supabase.initialize(url: supabaseUrl, anonKey: supabaseAnonKey);
  }

  SupabaseClient get client => Supabase.instance.client;

  // ─── FIXED EMPLOYEE ORDER (spec §3) ─────────────────────────────────────
  // Exact order from reference image — do NOT sort alphabetically or by ID
  static const List<String> _teamAOrder = [
    'ABUBEG', // Abush Begna Edo
    'ASEBEL', // Asegid Belihu Weldemariam
    'HAYTER', // Haymanot Terefe Mamo
    'ROBSAM', // Robel Samuel Bekele
    'SAMTES', // Samuel Teshita Wata
    'TEMJAL', // Temam Jaldo Ilmayo
    'YONNEM', // Yonas Nemero Naramo
    'BIRTIF', // Birra Tifiyo Beriso
  ];

  static const List<String> _teamBOrder = [
    'GIRDEG', // Girma Deggefa Robi
    'ABDNUR', // Abdella Nuro Hussien
    'BESHAD', // Beshadu Husen Mendu
    'BIRHAB', // Birhan Habtie Wolde
    'BUSKED', // Bushura Kedir Dido
    'ELKBUS', // Elka Bushura Shuka
    'SISBAS', // Sisay Basha Adugna
    'ADUKAS', // Adugna Kassahun Legesse Chala
  ];

  // ─── DILLA BRANCH FIXED EMPLOYEE ORDER ──────────────────────────────────
  // Team A: first 8 employees in exact order from reference image
  static const List<String> _dillaTeamAOrder = [
    'REDGIR', // Rediet Girma Bekele
    'HENKIF', // Henock Kifle Tesemma
    'TSIADI', // Tsion Adisu Birhanu
    'EMETAB', // Emebet Tabor Fita
    'WOLHAB', // Woldeab Habte Woldesenbet
    'TENZEW', // Tenagne Zewude Shenekute
    'MESAGA', // Meselech Aga Geleta
    'GESGENE', // Gesese Genene Shemena
  ];

  // Team B: remaining 7 employees in exact order from reference image
  static const List<String> _dillaTeamBOrder = [
    'TISJAR', // Tise Jara Wako
    'SINKIF', // Sintayehu Kifle Nigbo
    'TSITES', // Tsion Teshome Naba
    'HANJEM', // Hanan Jemal Shore
    'CHAGAR', // Chala Garomsa Korbu
    'FITGEZ', // Fitsum Gezahegn Kenate
    'FERFEK', // Fereja Fekadu Woldgiorgis
  ];

  // ─── AMARO KELE BRANCH FIXED EMPLOYEE ORDER ──────────────────────────────
  // Team A: first 6 employees
  static const List<String> _amaroKeleTeamAOrder = [
    'MELSHU', // Melka Shumi Katur
    'DESLEM', // Desalegn Lemma Feisa
    'MARSHO', // Marta Shoke Yanda
    'BINMAR', // Binalf Maru Dejene
    'ESAAGE', // Esrael Ageze Andeba
    'AHMDAR', // Ahmed Daryos Buchullo
  ];

  // Team B: remaining 6 employees
  static const List<String> _amaroKeleTeamBOrder = [
    'DEYDEJ', // Deyemu Deju Derza
    'ABDAMA', // Abdo Aman Geleto
    'TEMTEN', // Temelash Tenbele Tekara
    'AMTES', // Amare Tesfaye Areru
    'TAMESH', // Tamirat Eshene Gelo
    'MELDAY', // Melkamu Daye Dadi
  ];

  // ─── AUTH ────────────────────────────────────────────────────────────────

  /// Generate a cryptographically random session token
  String _generateSessionToken() {
    final rand = Random.secure();
    final bytes = List<int>.generate(32, (_) => rand.nextInt(256));
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  /// Login with username + password — case-insensitive username matching (spec §13)
  Future<StaffUser?> login(String username, String password) async {
    try {
      final response = await client
          .from('staff_users')
          .select('id, username, full_name, team, role, is_active, branch')
          .eq('is_active', true);

      final List<dynamic> rows = response as List<dynamic>;
      // Case-insensitive username match
      final match = rows.cast<Map<String, dynamic>>().where((row) {
        final storedUsername = row['username']?.toString() ?? '';
        return storedUsername.toUpperCase() == username.trim().toUpperCase();
      }).toList();

      if (match.isEmpty) return null;

      final userRow = match.first;
      // Verify password — never expose hash in response
      final pwCheck = await client
          .from('staff_users')
          .select('id, username, full_name, team, role, branch')
          .eq('id', userRow['id'])
          .eq('password_hash', password.trim())
          .maybeSingle();

      if (pwCheck == null) return null;

      // Merge branch from the initial query if pwCheck doesn't include it
      final mergedData = Map<String, dynamic>.from(pwCheck);
      if ((mergedData['branch'] == null ||
          mergedData['branch'].toString().isEmpty)) {
        mergedData['branch'] =
            userRow['branch']?.toString() ?? 'Arsi Negele Branch';
      }

      _currentUser = StaffUser.fromJson(mergedData);

      // ── Single-session enforcement ──────────────────────────────────────
      // Generate a new unique session token for this login
      final newToken = _generateSessionToken();
      _sessionToken = newToken;

      // Delete all previous sessions for this user, then insert the new one
      try {
        await client
            .from('active_sessions')
            .delete()
            .eq('user_id', _currentUser!.id);

        await client.from('active_sessions').insert({
          'user_id': _currentUser!.id,
          'session_token': newToken,
          'created_at': DateTime.now().toIso8601String(),
          'updated_at': DateTime.now().toIso8601String(),
        });
      } catch (_) {
        // Session table may not exist yet — proceed without blocking login
      }

      // Start monitoring this session for invalidation by another device
      _startSessionMonitoring(_currentUser!.id, newToken);

      return _currentUser;
    } catch (e) {
      return null;
    }
  }

  /// Start realtime monitoring: if the session token for this user changes,
  /// it means another device logged in — invalidate this session.
  void _startSessionMonitoring(String userId, String token) {
    _sessionChannel?.unsubscribe();
    _sessionChannel = client
        .channel('session_monitor_$userId')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'active_sessions',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'user_id',
            value: userId,
          ),
          callback: (payload) async {
            // Check if our token is still the active one
            try {
              final result = await client
                  .from('active_sessions')
                  .select('session_token')
                  .eq('user_id', userId)
                  .maybeSingle();

              if (result == null) {
                // Session was deleted — another device logged in and cleared it
                _handleSessionInvalidated();
              } else {
                final activeToken = result['session_token']?.toString() ?? '';
                if (activeToken != token) {
                  _handleSessionInvalidated();
                }
              }
            } catch (_) {}
          },
        )
        .subscribe();
  }

  void _handleSessionInvalidated() {
    _currentUser = null;
    _sessionToken = null;
    sessionWasInvalidated = true;
    _sessionChannel?.unsubscribe();
    _sessionChannel = null;
    onSessionInvalidated?.call();
  }

  void logout() {
    final userId = _currentUser?.id;
    _currentUser = null;
    _sessionToken = null;
    _sessionChannel?.unsubscribe();
    _sessionChannel = null;
    // Clean up session record on explicit logout
    if (userId != null) {
      try {
        client.from('active_sessions').delete().eq('user_id', userId);
      } catch (_) {}
    }
  }

  // ─── ACTIVITY LOGS ───────────────────────────────────────────────────────

  /// Submit daily report for a staff member and auto-create a pending approval record.
  /// Multiple submissions per day are allowed — each is saved as a separate record.
  Future<bool> submitDailyReport(Map<String, dynamic> reportData) async {
    try {
      // Automatically inject the user's branch into the report
      final branch = _currentUser?.branch ?? 'Arsi Negele Branch';
      final enrichedReport = Map<String, dynamic>.from(reportData);
      enrichedReport['branch'] = branch;

      await client.from('activity_logs').insert(enrichedReport);

      // Auto-create pending approval record for Branch Manager workflow (enhancement §4)
      final now = DateTime.now();
      final logId = reportData['id']?.toString() ?? '';
      final username = reportData['username']?.toString() ?? '';
      final employeeName = reportData['employee_name']?.toString() ?? '';
      final date = reportData['date']?.toString() ?? '';
      final submittedAt =
          reportData['submitted_at']?.toString() ?? now.toIso8601String();

      // Always create a new approval record for each submission (multiple per day allowed)
      await client.from('activity_approvals').insert({
        'activity_log_id': logId,
        'employee_name': employeeName,
        'employee_id': username,
        'username': username,
        'report_date': date,
        'submission_time': submittedAt,
        'approval_status': 'pending',
        'branch': branch,
        'created_at': now.toIso8601String(),
        'updated_at': now.toIso8601String(),
      });

      return true;
    } catch (e) {
      return false;
    }
  }

  /// Get reports for a specific staff member ONLY (privacy enforced — spec §9)
  Future<List<Map<String, dynamic>>> getMyReports(String username) async {
    try {
      final branch = _currentUser?.branch ?? 'Arsi Negele Branch';
      final response = await client
          .from('activity_logs')
          .select()
          .ilike('username', username)
          .eq('branch', branch)
          .order('created_at', ascending: false);
      final logs = List<Map<String, dynamic>>.from(response);

      // Enrich each log with approval_status from activity_approvals
      if (logs.isEmpty) return logs;
      final logIds = logs
          .map((l) => l['id']?.toString() ?? '')
          .where((id) => id.isNotEmpty)
          .toList();
      List<Map<String, dynamic>> approvals = [];
      try {
        final appResponse = await client
            .from('activity_approvals')
            .select('activity_log_id, approval_status')
            .inFilter('activity_log_id', logIds);
        approvals = List<Map<String, dynamic>>.from(appResponse);
      } catch (_) {}

      final approvalMap = <String, String>{};
      for (final a in approvals) {
        final lid = a['activity_log_id']?.toString() ?? '';
        approvalMap[lid] = a['approval_status']?.toString() ?? 'pending';
      }

      return logs.map((log) {
        final lid = log['id']?.toString() ?? '';
        return {...log, 'approval_status': approvalMap[lid] ?? 'pending'};
      }).toList();
    } catch (e) {
      return [];
    }
  }

  /// Get only approved/rejected reports for a staff member (Recent Reports display)
  Future<List<Map<String, dynamic>>> getMyApprovedRejectedReports(
    String username,
  ) async {
    try {
      final branch = _currentUser?.branch ?? 'Arsi Negele Branch';
      // Fetch approvals for this user that are approved or rejected
      final appResponse = await client
          .from('activity_approvals')
          .select('activity_log_id, approval_status, report_date')
          .ilike('username', username)
          .eq('branch', branch)
          .inFilter('approval_status', ['approved', 'rejected'])
          .order('created_at', ascending: false)
          .limit(10);
      final approvals = List<Map<String, dynamic>>.from(appResponse);
      if (approvals.isEmpty) return [];

      final logIds = approvals
          .map((a) => a['activity_log_id']?.toString() ?? '')
          .where((id) => id.isNotEmpty)
          .toList();
      final logsResponse = await client
          .from('activity_logs')
          .select()
          .inFilter('id', logIds);
      final logs = List<Map<String, dynamic>>.from(logsResponse);

      final logMap = <String, Map<String, dynamic>>{};
      for (final log in logs) {
        logMap[log['id']?.toString() ?? ''] = log;
      }

      final result = <Map<String, dynamic>>[];
      for (final a in approvals) {
        final lid = a['activity_log_id']?.toString() ?? '';
        final log = logMap[lid];
        if (log != null) {
          result.add({
            ...log,
            'approval_status': a['approval_status']?.toString() ?? 'pending',
          });
        }
      }
      return result.take(5).toList();
    } catch (e) {
      return [];
    }
  }

  /// Check if staff already submitted for a given date (case-insensitive)
  /// NOTE: Multiple submissions per day are now allowed — this method is kept
  /// for backward compatibility but always returns false.
  Future<bool> hasSubmittedToday(String username) async {
    // Multiple submissions per day are now supported — never block submission
    return false;
  }

  // ─── BRANCH MANAGER REPORTS ──────────────────────────────────────────────

  /// Get all activity logs for a specific date (BM only)
  /// Returns ALL submissions (multiple per employee per day are preserved)
  /// Filtered to the current user's branch for complete isolation.
  Future<List<Map<String, dynamic>>> getAllReportsForDate(String date) async {
    try {
      final branch = _currentUser?.branch ?? 'Arsi Negele Branch';
      final response = await client
          .from('activity_logs')
          .select()
          .eq('date', date)
          .eq('branch', branch);

      return (response as List<dynamic>).cast<Map<String, dynamic>>();
    } catch (e) {
      return [];
    }
  }

  /// Aggregate all submissions for a given date by summing per-employee per-day.
  /// Returns one aggregated row per employee.
  Future<List<Map<String, dynamic>>> getAggregatedReportsForDate(
    String date,
  ) async {
    try {
      final rows = await getAllReportsForDate(date);
      if (rows.isEmpty) return [];

      // Group by username (case-insensitive)
      final Map<String, List<Map<String, dynamic>>> grouped = {};
      for (final row in rows) {
        final uname = (row['username']?.toString() ?? '').toUpperCase();
        grouped.putIfAbsent(uname, () => []).add(row);
      }

      // Sum all numeric fields per employee
      final List<Map<String, dynamic>> aggregated = [];
      for (final entry in grouped.entries) {
        final submissions = entry.value;
        // Use the first submission as the base record (for non-numeric fields)
        final base = Map<String, dynamic>.from(submissions.first);

        // Sum all numeric activity fields across all submissions
        double incDeposit = 0,
            incIfbDeposit = 0,
            cashCollection = 0,
            customerBase = 0;
        double aBirrRec = 0, aBirrAct = 0, cardRec = 0, cardAct = 0;
        double billerActivation = 0, billerRecruitment = 0;
        double agentActivation = 0,
            agentRecruitment = 0,
            posActivation = 0,
            dailyIncremental = 0,
            signatureCaptured = 0;
        double eSchool = 0;

        for (final sub in submissions) {
          incDeposit += (sub['incremental_deposit'] ?? 0).toDouble();
          incIfbDeposit += (sub['incremental_ifb_deposit'] ?? 0).toDouble();
          cashCollection += (sub['cash_collection'] ?? 0).toDouble();
          customerBase += (sub['customer_base'] ?? 0).toDouble();
          // A-Birr: recruitment stored in a_birr_pro_activation, activation in a_birr_activation
          aBirrRec += (sub['a_birr_pro_activation'] ?? 0).toDouble();
          aBirrAct += (sub['a_birr_activation'] ?? 0).toDouble();
          // Card: recruitment stored in atm_card_activation, activation in card_activation
          cardRec += (sub['atm_card_activation'] ?? 0).toDouble();
          cardAct += (sub['card_activation'] ?? 0).toDouble();
          billerActivation += (sub['biller_activation'] ?? 0).toDouble();
          billerRecruitment += (sub['biller_recruitment'] ?? 0).toDouble();
          agentActivation += (sub['agent_activation'] ?? 0).toDouble();
          agentRecruitment += (sub['agent_recruitment'] ?? 0).toDouble();
          posActivation += (sub['pos_activation'] ?? 0).toDouble();
          dailyIncremental += (sub['daily_incremental'] ?? 0).toDouble();
          signatureCaptured += (sub['signature_captured'] ?? 0).toDouble();
          eSchool += (sub['e_school'] ?? 0).toDouble();
        }

        base['incremental_deposit'] = incDeposit;
        base['incremental_ifb_deposit'] = incIfbDeposit;
        base['cash_collection'] = cashCollection;
        base['customer_base'] = customerBase;
        base['a_birr_pro_activation'] = aBirrRec;
        base['a_birr_activation'] = aBirrAct;
        base['atm_card_activation'] = cardRec;
        base['card_activation'] = cardAct;
        base['biller_activation'] = billerActivation;
        base['biller_recruitment'] = billerRecruitment;
        base['agent_activation'] = agentActivation;
        base['agent_recruitment'] = agentRecruitment;
        base['pos_activation'] = posActivation;
        base['daily_incremental'] = dailyIncremental;
        base['signature_captured'] = signatureCaptured;
        base['e_school'] = eSchool;
        base['submission_count'] = submissions.length;

        aggregated.add(base);
      }

      return aggregated;
    } catch (e) {
      return [];
    }
  }

  /// Aggregate all submissions for a date range by summing per-employee.
  /// Returns one aggregated row per employee across the date range.
  Future<List<Map<String, dynamic>>> getAggregatedReportsForDateRange({
    required String fromDate,
    required String toDate,
  }) async {
    try {
      final branch = _currentUser?.branch ?? 'Arsi Negele Branch';
      final response = await client
          .from('activity_logs')
          .select()
          .gte('date', fromDate)
          .lte('date', toDate)
          .eq('branch', branch);

      final rows = (response as List<dynamic>).cast<Map<String, dynamic>>();
      if (rows.isEmpty) return [];

      // Group by username (case-insensitive)
      final Map<String, List<Map<String, dynamic>>> grouped = {};
      for (final row in rows) {
        final uname = (row['username']?.toString() ?? '').toUpperCase();
        grouped.putIfAbsent(uname, () => []).add(row);
      }

      final List<Map<String, dynamic>> aggregated = [];
      for (final entry in grouped.entries) {
        final submissions = entry.value;
        final base = Map<String, dynamic>.from(submissions.first);

        double incDeposit = 0,
            incIfbDeposit = 0,
            cashCollection = 0,
            customerBase = 0;
        double aBirrRec = 0, aBirrAct = 0, cardRec = 0, cardAct = 0;
        double billerActivation = 0, billerRecruitment = 0;
        double agentActivation = 0,
            agentRecruitment = 0,
            posActivation = 0,
            dailyIncremental = 0,
            signatureCaptured = 0;
        double eSchool = 0;

        for (final sub in submissions) {
          incDeposit += (sub['incremental_deposit'] ?? 0).toDouble();
          incIfbDeposit += (sub['incremental_ifb_deposit'] ?? 0).toDouble();
          cashCollection += (sub['cash_collection'] ?? 0).toDouble();
          customerBase += (sub['customer_base'] ?? 0).toDouble();
          aBirrRec += (sub['a_birr_pro_activation'] ?? 0).toDouble();
          aBirrAct += (sub['a_birr_activation'] ?? 0).toDouble();
          cardRec += (sub['atm_card_activation'] ?? 0).toDouble();
          cardAct += (sub['card_activation'] ?? 0).toDouble();
          billerActivation += (sub['biller_activation'] ?? 0).toDouble();
          billerRecruitment += (sub['biller_recruitment'] ?? 0).toDouble();
          agentActivation += (sub['agent_activation'] ?? 0).toDouble();
          agentRecruitment += (sub['agent_recruitment'] ?? 0).toDouble();
          posActivation += (sub['pos_activation'] ?? 0).toDouble();
          dailyIncremental += (sub['daily_incremental'] ?? 0).toDouble();
          signatureCaptured += (sub['signature_captured'] ?? 0).toDouble();
          eSchool += (sub['e_school'] ?? 0).toDouble();
        }

        base['incremental_deposit'] = incDeposit;
        base['incremental_ifb_deposit'] = incIfbDeposit;
        base['cash_collection'] = cashCollection;
        base['customer_base'] = customerBase;
        base['a_birr_pro_activation'] = aBirrRec;
        base['a_birr_activation'] = aBirrAct;
        base['atm_card_activation'] = cardRec;
        base['card_activation'] = cardAct;
        base['biller_activation'] = billerActivation;
        base['biller_recruitment'] = billerRecruitment;
        base['agent_activation'] = agentActivation;
        base['agent_recruitment'] = agentRecruitment;
        base['pos_activation'] = posActivation;
        base['daily_incremental'] = dailyIncremental;
        base['signature_captured'] = signatureCaptured;
        base['e_school'] = eSchool;
        base['submission_count'] = submissions.length;

        aggregated.add(base);
      }

      return aggregated;
    } catch (e) {
      return [];
    }
  }

  /// Get all staff users in FIXED ORDER (spec §3)
  Future<List<StaffUser>> getAllStaffUsersOrdered() async {
    try {
      final branch = _currentUser?.branch ?? 'Arsi Negele Branch';
      final response = await client
          .from('staff_users')
          .select('id, username, full_name, team, role, branch')
          .neq('role', 'manager')
          .eq('is_active', true)
          .eq('branch', branch);

      final allStaff = (response as List)
          .map((e) => StaffUser.fromJson(e as Map<String, dynamic>))
          .toList();

      // Choose the correct order list based on branch
      final List<String> allOrder;
      final bool isDilla = branch.toLowerCase().contains('dilla');
      final bool isAmaroKele = branch.toLowerCase().contains('amaro kele');
      if (isDilla) {
        allOrder = [..._dillaTeamAOrder, ..._dillaTeamBOrder];
      } else if (isAmaroKele) {
        allOrder = [..._amaroKeleTeamAOrder, ..._amaroKeleTeamBOrder];
      } else {
        allOrder = [..._teamAOrder, ..._teamBOrder];
      }

      // Sort by fixed order from reference image
      final orderedList = <StaffUser>[];

      for (final username in allOrder) {
        final match = allStaff.where(
          (s) => s.username.toUpperCase() == username.toUpperCase(),
        );
        if (match.isNotEmpty) {
          final staff = match.first;
          // For Dilla branch, override team assignment to 'Team A' or 'Team B'
          // based on which order list the employee belongs to
          if (isDilla) {
            final isTeamA = _dillaTeamAOrder.any(
              (u) => u.toUpperCase() == staff.username.toUpperCase(),
            );
            final correctedTeam = isTeamA ? 'Team A' : 'Team B';
            orderedList.add(
              StaffUser(
                id: staff.id,
                username: staff.username,
                fullName: staff.fullName,
                team: correctedTeam,
                role: staff.role,
                branch: staff.branch,
              ),
            );
          } else if (isAmaroKele) {
            final isTeamA = _amaroKeleTeamAOrder.any(
              (u) => u.toUpperCase() == staff.username.toUpperCase(),
            );
            final correctedTeam = isTeamA ? 'Team A' : 'Team B';
            orderedList.add(
              StaffUser(
                id: staff.id,
                username: staff.username,
                fullName: staff.fullName,
                team: correctedTeam,
                role: staff.role,
                branch: staff.branch,
              ),
            );
          } else {
            orderedList.add(staff);
          }
        }
      }

      // Add any staff not in the predefined order at the end
      for (final staff in allStaff) {
        final alreadyAdded = orderedList.any(
          (s) => s.username.toUpperCase() == staff.username.toUpperCase(),
        );
        if (!alreadyAdded) {
          orderedList.add(staff);
        }
      }

      return orderedList;
    } catch (e) {
      return [];
    }
  }

  /// Get cumulative KPI totals for a date (BM cumulative report)
  /// Sums ALL submissions per employee per day, then totals across all employees.
  /// GIRDEG's incremental_ifb_deposit IS included here (cumulative only — spec §5)
  Future<Map<String, dynamic>> getCumulativeKpiForDate(String date) async {
    try {
      // Use aggregated rows (sums all submissions per employee)
      final rows = await getAggregatedReportsForDate(date);
      if (rows.isEmpty) return {'no_data': true};

      double incDeposit = 0, incIfbDeposit = 0, cashCollection = 0;
      double customerBase = 0, aBirrRec = 0, aBirrAct = 0;
      double cardRec = 0, cardAct = 0;
      double billerActivation = 0, billerRecruitment = 0, agentActivation = 0;
      double posActivation = 0, dailyIncremental = 0, signatureCaptured = 0;
      double eSchool = 0;

      final isDillaBranch = (_currentUser?.branch ?? '').toLowerCase().contains(
        'dilla',
      );
      final isAmaroKeleBranch = (_currentUser?.branch ?? '')
          .toLowerCase()
          .contains('amaro kele');
      for (final row in rows) {
        final uname = (row['username']?.toString() ?? '').toUpperCase();
        final isGirdeg = uname == 'GIRDEG';
        final isRedgir = uname == 'REDGIR';
        final isBinmar = uname == 'BINMAR';
        // Arsi Negele: Incremental Deposit only from GIRDEG (spec §5 + enhancement §2)
        // Dilla branch: Incremental Deposit only from REDGIR
        // Amaro Kele branch: Incremental Deposit from all employees EXCEPT binmar's deposit
        //   is included in cumulative (binmar deposit IS included in cumulative)
        if (isDillaBranch) {
          if (isRedgir) {
            incDeposit += (row['incremental_deposit'] ?? 0).toDouble();
            incIfbDeposit += (row['incremental_ifb_deposit'] ?? 0).toDouble();
          }
        } else if (isAmaroKeleBranch) {
          // For Amaro Kele: all employees contribute deposit to cumulative (including binmar)
          incDeposit += (row['incremental_deposit'] ?? 0).toDouble();
          incIfbDeposit += (row['incremental_ifb_deposit'] ?? 0).toDouble();
        } else {
          if (isGirdeg) {
            incDeposit += (row['incremental_deposit'] ?? 0).toDouble();
            incIfbDeposit += (row['incremental_ifb_deposit'] ?? 0).toDouble();
          }
        }
        cashCollection += (row['cash_collection'] ?? 0).toDouble();
        customerBase += (row['customer_base'] ?? 0).toDouble();
        // A-Birr: recruitment and activation are independent
        aBirrRec += (row['a_birr_pro_activation'] ?? 0).toDouble();
        aBirrAct += (row['a_birr_activation'] ?? 0).toDouble();
        // Card: recruitment and activation are independent
        cardRec += (row['atm_card_activation'] ?? 0).toDouble();
        cardAct += (row['card_activation'] ?? 0).toDouble();
        billerActivation += (row['biller_activation'] ?? 0).toDouble();
        billerRecruitment += (row['biller_recruitment'] ?? 0).toDouble();
        agentActivation += (row['agent_activation'] ?? 0).toDouble();
        posActivation += (row['pos_activation'] ?? 0).toDouble();
        dailyIncremental += (row['daily_incremental'] ?? 0).toDouble();
        signatureCaptured += (row['signature_captured'] ?? 0).toDouble();
        eSchool += (row['e_school'] ?? 0).toDouble();
      }

      return {
        'incremental_deposit': incDeposit,
        'incremental_ifb_deposit': incIfbDeposit,
        'cash_collection': cashCollection,
        'customer_base': customerBase,
        'a_birr_pro_activation': aBirrRec,
        'a_birr_activation': aBirrAct,
        'atm_card_activation': cardRec,
        'card_activation': cardAct,
        'biller_activation': billerActivation,
        'biller_recruitment': billerRecruitment,
        'agent_activation': agentActivation,
        'pos_activation': posActivation,
        'daily_incremental': dailyIncremental,
        'signature_captured': signatureCaptured,
        'e_school': eSchool,
        'total_staff_submitted': rows.length,
        'no_data': false,
      };
    } catch (e) {
      return {'no_data': true};
    }
  }

  /// Get team report data in FIXED ORDER with GIRDEG IFB excluded (spec §3, §5)
  /// Aggregates ALL submissions per employee per day before building the report.
  Future<List<Map<String, dynamic>>> getTeamReportForDate(String date) async {
    try {
      final staffList = await getAllStaffUsersOrdered();
      // Use aggregated logs — sums all submissions per employee for the date
      final logs = await getAggregatedReportsForDate(date);

      final logMap = <String, Map<String, dynamic>>{};
      for (final log in logs) {
        final uname = (log['username']?.toString() ?? '').toUpperCase();
        logMap[uname] = log;
      }

      final isDillaBranch = (_currentUser?.branch ?? '').toLowerCase().contains(
        'dilla',
      );
      final isAmaroKeleBranch = (_currentUser?.branch ?? '')
          .toLowerCase()
          .contains('amaro kele');

      return staffList.map((staff) {
        final uname = staff.username.toUpperCase();
        final log = logMap[uname];
        final isGirdeg = uname == 'GIRDEG';
        // REDGIR's Incremental Deposit & IFB Deposit are excluded from Dilla Team Report
        // (they appear only in the Dilla Cumulative Report)
        final isRedgirInDilla = isDillaBranch && uname == 'REDGIR';
        // BINMAR's Deposit is excluded from Amaro Kele Team Report
        // (it appears only in the Amaro Kele Cumulative Report)
        final isBinmarInAmaroKele = isAmaroKeleBranch && uname == 'BINMAR';

        // GIRDEG: ALL data excluded from Team Report (spec §5)
        // REDGIR (Dilla): Incremental Deposit & IFB excluded from Team Report
        // BINMAR (Amaro Kele): Deposit excluded from Team Report
        return {
          'username': staff.username,
          'full_name': staff.fullName,
          'team': staff.team,
          'is_girdeg': isGirdeg,
          'has_submission': log != null,
          // Deposit: shown for all employees EXCEPT Girdeg, Redgir (Dilla), and Binmar (Amaro Kele) in team report
          'incremental_deposit': isGirdeg
              ? null
              : isRedgirInDilla
              ? null
              : isBinmarInAmaroKele
              ? null
              : (log?['incremental_deposit'] ?? 0).toDouble(),
          'cash_collection': isGirdeg
              ? null
              : (log?['cash_collection'] ?? 0).toDouble(),
          'customer_base': isGirdeg
              ? null
              : (log?['customer_base'] ?? 0).toDouble(),
          // A-Birr Recruitment (a_birr_pro_activation) — independent from activation
          'a_birr_pro_activation': isGirdeg
              ? null
              : (log?['a_birr_pro_activation'] ?? 0).toDouble(),
          // A-Birr Activation (a_birr_activation) — independent from recruitment
          'a_birr_activation': isGirdeg
              ? null
              : (log?['a_birr_activation'] ?? 0).toDouble(),
          // Card Recruitment (atm_card_activation) — independent from card activation
          'atm_card_activation': isGirdeg
              ? null
              : (log?['atm_card_activation'] ?? 0).toDouble(),
          // Card Activation (card_activation) — independent from card recruitment
          'card_activation': isGirdeg
              ? null
              : (log?['card_activation'] ?? 0).toDouble(),
          'biller_recruitment': isGirdeg
              ? null
              : (log?['biller_recruitment'] ?? 0).toDouble(),
          'biller_activation': isGirdeg
              ? null
              : (log?['biller_activation'] ?? 0).toDouble(),
          'agent_recruitment': isGirdeg
              ? null
              : (log?['agent_recruitment'] ?? 0).toDouble(),
          'agent_activation': isGirdeg
              ? null
              : (log?['agent_activation'] ?? 0).toDouble(),
          'pos_activation': isGirdeg
              ? null
              : (log?['pos_activation'] ?? 0).toDouble(),
          'e_school': isGirdeg ? null : (log?['e_school'] ?? 0).toDouble(),
        };
      }).toList();
    } catch (e) {
      return [];
    }
  }

  // ─── MANAGER ACTIONS ─────────────────────────────────────────────────────

  /// Manager: get a single activity log by ID
  Future<Map<String, dynamic>?> getActivityLogById(String id) async {
    try {
      final response = await client
          .from('activity_logs')
          .select()
          .eq('id', id)
          .maybeSingle();
      return response;
    } catch (e) {
      return null;
    }
  }

  /// Manager: edit an activity log and write audit trail (spec §10, §11)
  Future<bool> managerEditReport({
    required String logId,
    required Map<String, dynamic> updates,
    required String reason,
  }) async {
    try {
      final manager = _currentUser;
      if (manager == null || !manager.isManager) return false;

      final original = await getActivityLogById(logId);
      if (original == null) return false;

      await client.from('activity_logs').update(updates).eq('id', logId);

      await client.from('audit_log').insert({
        'action': 'edit',
        'table_name': 'activity_logs',
        'record_id': logId,
        'manager_username': manager.username,
        'manager_name': manager.fullName,
        'branch_name': manager.branch,
        'employee_name':
            original['employee_name']?.toString() ??
            original['username']?.toString() ??
            '',
        'original_values': original,
        'new_values': updates,
        'reason': reason,
      });

      return true;
    } catch (e) {
      return false;
    }
  }

  /// Manager: delete an activity log and write audit trail (spec §10, §11)
  Future<bool> managerDeleteReport({
    required String logId,
    required String reason,
  }) async {
    try {
      final manager = _currentUser;
      if (manager == null || !manager.isManager) return false;

      final original = await getActivityLogById(logId);
      if (original == null) return false;

      await client.from('activity_logs').delete().eq('id', logId);

      await client.from('audit_log').insert({
        'action': 'delete',
        'table_name': 'activity_logs',
        'record_id': logId,
        'manager_username': manager.username,
        'manager_name': manager.fullName,
        'branch_name': manager.branch,
        'employee_name':
            original['employee_name']?.toString() ??
            original['username']?.toString() ??
            '',
        'original_values': original,
        'new_values': null,
        'reason': reason,
      });

      return true;
    } catch (e) {
      return false;
    }
  }

  /// Manager: approve a report (spec §10)
  Future<bool> approveReport(String approvalId, String remark) async {
    try {
      final manager = _currentUser;
      if (manager == null || !manager.isManager) return false;

      final now = DateTime.now();
      await client
          .from('activity_approvals')
          .update({
            'approval_status': 'approved',
            'approved_by': manager.username,
            'standard_remark': remark,
            'approval_date':
                '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}',
            'approval_time':
                '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}',
            'updated_at': now.toIso8601String(),
          })
          .eq('id', approvalId);

      await client.from('audit_log').insert({
        'action': 'approve',
        'table_name': 'activity_approvals',
        'record_id': approvalId,
        'manager_username': manager.username,
        'manager_name': manager.fullName,
        'branch_name': manager.branch,
        'employee_name': '',
        'original_values': {'approval_status': 'pending'},
        'new_values': {'approval_status': 'approved', 'remark': remark},
        'reason': remark,
      });

      return true;
    } catch (e) {
      return false;
    }
  }

  /// Manager: reject a report (spec §10)
  Future<bool> rejectReport(String approvalId, String remark) async {
    try {
      final manager = _currentUser;
      if (manager == null || !manager.isManager) return false;

      final now = DateTime.now();
      await client
          .from('activity_approvals')
          .update({
            'approval_status': 'rejected',
            'approved_by': manager.username,
            'custom_remark': remark,
            'approval_date':
                '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}',
            'approval_time':
                '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}',
            'updated_at': now.toIso8601String(),
          })
          .eq('id', approvalId);

      await client.from('audit_log').insert({
        'action': 'reject',
        'table_name': 'activity_approvals',
        'record_id': approvalId,
        'manager_username': manager.username,
        'manager_name': manager.fullName,
        'branch_name': manager.branch,
        'employee_name': '',
        'original_values': {'approval_status': 'pending'},
        'new_values': {'approval_status': 'rejected', 'remark': remark},
        'reason': remark,
      });

      return true;
    } catch (e) {
      return false;
    }
  }

  /// Manager: filter reports by date, employee, branch, and team (spec §4)
  Future<List<Map<String, dynamic>>> getFilteredReports({
    String? date,
    String? employeeUsername,
    String? team,
  }) async {
    try {
      final branch = _currentUser?.branch ?? 'Arsi Negele Branch';
      var query = client.from('activity_logs').select().eq('branch', branch);

      if (date != null && date.isNotEmpty) {
        query = query.eq('date', date);
      }
      if (employeeUsername != null && employeeUsername.isNotEmpty) {
        query = query.ilike('username', employeeUsername);
      }
      if (team != null && team.isNotEmpty) {
        // Filter by team via staff_users join — use username list
        final staffInTeam = await client
            .from('staff_users')
            .select('username')
            .eq('team', team)
            .eq('branch', branch);
        final usernames = (staffInTeam as List)
            .map((e) => e['username']?.toString() ?? '')
            .where((u) => u.isNotEmpty)
            .toList();
        if (usernames.isNotEmpty) {
          query = query.inFilter('username', usernames);
        }
      }

      final response = await query.order('created_at', ascending: false);
      return List<Map<String, dynamic>>.from(response);
    } catch (e) {
      return [];
    }
  }

  /// Manager: get historical reports across all dates
  Future<List<Map<String, dynamic>>> getHistoricalReports({
    int limit = 100,
    String? employeeUsername,
  }) async {
    try {
      final branch = _currentUser?.branch ?? 'Arsi Negele Branch';
      var query = client.from('activity_logs').select().eq('branch', branch);
      if (employeeUsername != null && employeeUsername.isNotEmpty) {
        query = query.ilike('username', employeeUsername);
      }
      final response = await query.order('date', ascending: false).limit(limit);
      return List<Map<String, dynamic>>.from(response);
    } catch (e) {
      return [];
    }
  }

  /// Manager: amend (update) a report field with audit trail — recorded as 'amend' action
  Future<bool> managerAmendReport({
    required String logId,
    required Map<String, dynamic> amendments,
    required String reason,
  }) async {
    try {
      final manager = _currentUser;
      if (manager == null || !manager.isManager) return false;

      final original = await getActivityLogById(logId);
      if (original == null) return false;

      await client.from('activity_logs').update(amendments).eq('id', logId);

      await client.from('audit_log').insert({
        'action': 'amend',
        'table_name': 'activity_logs',
        'record_id': logId,
        'manager_username': manager.username,
        'manager_name': manager.fullName,
        'branch_name': manager.branch,
        'employee_name':
            original['employee_name']?.toString() ??
            original['username']?.toString() ??
            '',
        'original_values': original,
        'new_values': amendments,
        'reason': reason,
      });

      return true;
    } catch (e) {
      return false;
    }
  }

  /// Get all pending approvals for manager dashboard (real data — spec §10)
  Future<List<Map<String, dynamic>>> getPendingApprovals() async {
    try {
      final branch = _currentUser?.branch ?? 'Arsi Negele Branch';
      final response = await client
          .from('activity_approvals')
          .select()
          .eq('approval_status', 'pending')
          .eq('branch', branch)
          .order('created_at', ascending: false);
      final approvals = List<Map<String, dynamic>>.from(response);

      // Enrich with cash_collection_account_numbers from activity_logs
      final enriched = <Map<String, dynamic>>[];
      for (final approval in approvals) {
        final logId = approval['activity_log_id']?.toString() ?? '';
        final enrichedApproval = Map<String, dynamic>.from(approval);
        if (logId.isNotEmpty) {
          try {
            final log = await client
                .from('activity_logs')
                .select('cash_collection_account_numbers')
                .eq('id', logId)
                .maybeSingle();
            if (log != null && log['cash_collection_account_numbers'] != null) {
              enrichedApproval['cash_collection_account_numbers'] =
                  log['cash_collection_account_numbers'];
            }
          } catch (_) {}
        }
        enriched.add(enrichedApproval);
      }
      return enriched;
    } catch (e) {
      return [];
    }
  }

  /// Get count of truly pending approvals (for dashboard counter)
  Future<int> getPendingCount() async {
    try {
      final branch = _currentUser?.branch ?? 'Arsi Negele Branch';
      final response = await client
          .from('activity_approvals')
          .select('id')
          .eq('approval_status', 'pending')
          .eq('branch', branch);
      return (response as List).length;
    } catch (e) {
      return 0;
    }
  }

  /// Get all approvals for manager dashboard (real data), enriched with activity summary
  Future<List<Map<String, dynamic>>> getAllApprovals() async {
    try {
      final branch = _currentUser?.branch ?? 'Arsi Negele Branch';
      final response = await client
          .from('activity_approvals')
          .select()
          .eq('branch', branch)
          .order('created_at', ascending: false);
      final approvals = List<Map<String, dynamic>>.from(response);

      // Enrich with activity summary from activity_logs
      final enriched = <Map<String, dynamic>>[];
      for (final approval in approvals) {
        final logId = approval['activity_log_id']?.toString() ?? '';
        Map<String, dynamic> enrichedApproval = Map<String, dynamic>.from(
          approval,
        );
        if (logId.isNotEmpty) {
          try {
            final log = await client
                .from('activity_logs')
                .select(
                  'incremental_deposit, cash_collection, customer_base, '
                  'a_birr_pro_activation, atm_card_activation, biller_activation, '
                  'biller_recruitment, agent_activation, pos_activation, '
                  'transaction_count, daily_summary, cash_collection_account_numbers',
                )
                .eq('id', logId)
                .maybeSingle();
            if (log != null) {
              enrichedApproval['activity_summary'] = _buildActivitySummary(log);
              // Include cash collection account numbers for manager review
              if (log['cash_collection_account_numbers'] != null) {
                enrichedApproval['cash_collection_account_numbers'] =
                    log['cash_collection_account_numbers'];
              }
            }
          } catch (_) {}
        }
        enriched.add(enrichedApproval);
      }
      return enriched;
    } catch (e) {
      return [];
    }
  }

  /// Build a concise activity summary string from an activity_log row
  String _buildActivitySummary(Map<String, dynamic> log) {
    final parts = <String>[];
    final deposit = (log['incremental_deposit'] ?? 0).toDouble();
    final cash = (log['cash_collection'] ?? 0).toDouble();
    final customers = (log['customer_base'] ?? 0).toDouble();
    final aBirrRec = (log['a_birr_pro_activation'] ?? 0).toDouble();
    final aBirrAct = (log['a_birr_activation'] ?? 0).toDouble();
    final cardRec = (log['atm_card_activation'] ?? 0).toDouble();
    final cardAct = (log['card_activation'] ?? 0).toDouble();
    final billerRec = (log['biller_recruitment'] ?? 0).toDouble();
    final billerAct = (log['biller_activation'] ?? 0).toDouble();
    final agent = (log['agent_activation'] ?? 0).toDouble();
    final pos = (log['pos_activation'] ?? 0).toDouble();
    final txn = (log['transaction_count'] ?? 0).toDouble();
    final summary = (log['daily_summary'] ?? '').toString().trim();

    if (deposit > 0) parts.add('Deposit: ${_fmtNum(deposit)}');
    if (cash > 0) parts.add('Cash: ${_fmtNum(cash)}');
    if (customers > 0) parts.add('Customers: ${customers.toInt()}');
    if (aBirrRec > 0) parts.add('A-Birr Rec: ${aBirrRec.toInt()}');
    if (aBirrAct > 0) parts.add('A-Birr Act: ${aBirrAct.toInt()}');
    if (cardRec > 0) parts.add('Card Rec: ${cardRec.toInt()}');
    if (cardAct > 0) parts.add('Card Act: ${cardAct.toInt()}');
    if (billerRec > 0) parts.add('Biller Rec: ${billerRec.toInt()}');
    if (billerAct > 0) parts.add('Biller Act: ${billerAct.toInt()}');
    if (agent > 0) parts.add('Agent: ${agent.toInt()}');
    if (pos > 0) parts.add('POS: ${pos.toInt()}');
    if (txn > 0) parts.add('Txn: ${txn.toInt()}');
    if (summary.isNotEmpty && parts.isEmpty) return summary;
    return parts.isEmpty ? 'No activity data' : parts.join(' · ');
  }

  String _fmtNum(double v) {
    if (v >= 1000000) return '${(v / 1000000).toStringAsFixed(1)}M';
    if (v >= 1000) return '${(v / 1000).toStringAsFixed(1)}K';
    return v.toInt().toString();
  }

  /// Get audit log (admin/manager only — spec §11)
  Future<List<Map<String, dynamic>>> getAuditLog({int limit = 50}) async {
    try {
      final response = await client
          .from('audit_log')
          .select()
          .order('performed_at', ascending: false)
          .limit(limit);
      return List<Map<String, dynamic>>.from(response);
    } catch (e) {
      return [];
    }
  }

  /// Get Ekub collection records from activity_logs
  /// Staff: only their own records; Manager: all records with optional filters
  Future<List<Map<String, dynamic>>> getEkubCollections({
    String? username,
    String? ekubName,
    String? date,
  }) async {
    try {
      final branch = _currentUser?.branch ?? 'Arsi Negele Branch';
      var query = client
          .from('activity_logs')
          .select()
          .not('ekub_name', 'is', null)
          .eq('branch', branch);

      if (username != null && username.isNotEmpty) {
        query = query.ilike('username', username);
      }
      if (ekubName != null && ekubName.isNotEmpty) {
        query = query.eq('ekub_name', ekubName);
      }
      if (date != null && date.isNotEmpty) {
        query = query.eq('date', date);
      }

      final response = await query.order('date', ascending: false);
      return List<Map<String, dynamic>>.from(response);
    } catch (e) {
      return [];
    }
  }

  /// Change password for a staff user — verifies current password first
  Future<bool> changePassword({
    required String userId,
    required String currentPassword,
    required String newPassword,
  }) async {
    try {
      // Verify current password
      final check = await client
          .from('staff_users')
          .select('id')
          .eq('id', userId)
          .eq('password_hash', currentPassword.trim())
          .maybeSingle();
      if (check == null) return false;

      // Update to new password — old password immediately invalidated
      await client
          .from('staff_users')
          .update({'password_hash': newPassword.trim()})
          .eq('id', userId);
      return true;
    } catch (e) {
      return false;
    }
  }

  /// Record password change event for Branch Manager visibility (security audit)
  /// NEVER stores or exposes actual passwords — only records the event
  Future<void> recordPasswordChangeEvent({
    required String userId,
    required String username,
    required String fullName,
  }) async {
    try {
      await client.from('password_change_events').insert({
        'user_id': userId,
        'username': username,
        'full_name': fullName,
        'changed_at': DateTime.now().toIso8601String(),
        'status': 'Password Changed Successfully',
      });
    } catch (_) {
      // Non-critical — do not throw
    }
  }

  /// Branch Manager: get all password change events (activity log only — no passwords)
  Future<List<Map<String, dynamic>>> getPasswordChangeEvents() async {
    try {
      final branch = _currentUser?.branch ?? 'Arsi Negele Branch';
      // Get usernames for this branch
      final staffResponse = await client
          .from('staff_users')
          .select('username')
          .eq('branch', branch)
          .eq('is_active', true);
      final branchUsernames = (staffResponse as List)
          .map((e) => e['username']?.toString() ?? '')
          .where((u) => u.isNotEmpty)
          .toList();

      if (branchUsernames.isEmpty) return [];

      final response = await client
          .from('password_change_events')
          .select('id, username, full_name, changed_at, status')
          .inFilter('username', branchUsernames)
          .order('changed_at', ascending: false);
      return List<Map<String, dynamic>>.from(response);
    } catch (e) {
      return [];
    }
  }

  // ─── BULK APPROVAL ───────────────────────────────────────────────────────

  /// Branch Manager: bulk approve multiple pending reports
  Future<Map<String, dynamic>> bulkApproveReports({
    required List<String> approvalIds,
    required String remark,
  }) async {
    final manager = _currentUser;
    if (manager == null || !manager.isManager) {
      return {'success': false, 'approved': 0, 'failed': 0};
    }

    int approved = 0;
    int failed = 0;
    final now = DateTime.now();
    final dateStr =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    final timeStr =
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';

    for (final approvalId in approvalIds) {
      try {
        await client
            .from('activity_approvals')
            .update({
              'approval_status': 'approved',
              'approved_by': manager.username,
              'approved_by_name': manager.fullName,
              'standard_remark': remark,
              'approval_date': dateStr,
              'approval_time': timeStr,
              'updated_at': now.toIso8601String(),
            })
            .eq('id', approvalId);

        // Audit trail for each approval
        await client.from('audit_log').insert({
          'action': 'bulk_approve',
          'table_name': 'activity_approvals',
          'record_id': approvalId,
          'manager_username': manager.username,
          'manager_name': manager.fullName,
          'branch_name': manager.branch,
          'employee_name': '',
          'original_values': {'approval_status': 'pending'},
          'new_values': {
            'approval_status': 'approved',
            'remark': remark,
            'approval_date': dateStr,
            'approval_time': timeStr,
          },
          'reason': remark,
        });
        approved++;
      } catch (_) {
        failed++;
      }
    }

    return {'success': approved > 0, 'approved': approved, 'failed': failed};
  }

  // ─── NOTIFICATION SETTINGS ───────────────────────────────────────────────

  /// Get notification settings (reminder time, enabled, message)
  Future<Map<String, dynamic>> getNotificationSettings() async {
    try {
      final response = await client
          .from('notification_settings')
          .select()
          .eq('setting_key', 'daily_reminder')
          .maybeSingle();
      if (response == null) {
        return {
          'reminder_enabled': true,
          'reminder_time': '19:30',
          'reminder_message':
              'Reminder: Please complete and submit your daily activity report before the reporting deadline.',
        };
      }
      return Map<String, dynamic>.from(response);
    } catch (e) {
      return {
        'reminder_enabled': true,
        'reminder_time': '19:30',
        'reminder_message':
            'Reminder: Please complete and submit your daily activity report before the reporting deadline.',
      };
    }
  }

  /// Save notification settings
  Future<bool> saveNotificationSettings({
    required bool reminderEnabled,
    required String reminderTime,
    required String reminderMessage,
  }) async {
    try {
      final existing = await client
          .from('notification_settings')
          .select('id')
          .eq('setting_key', 'daily_reminder')
          .maybeSingle();

      if (existing != null) {
        await client
            .from('notification_settings')
            .update({
              'reminder_enabled': reminderEnabled,
              'reminder_time': reminderTime,
              'reminder_message': reminderMessage,
              'updated_at': DateTime.now().toIso8601String(),
            })
            .eq('setting_key', 'daily_reminder');
      } else {
        await client.from('notification_settings').insert({
          'setting_key': 'daily_reminder',
          'reminder_enabled': reminderEnabled,
          'reminder_time': reminderTime,
          'reminder_message': reminderMessage,
          'updated_at': DateTime.now().toIso8601String(),
        });
      }
      return true;
    } catch (e) {
      return false;
    }
  }

  /// Send reminder notification to all active employees (in-app)
  Future<void> sendReminderNotification({
    required String message,
    bool isTest = false,
  }) async {
    try {
      final now = DateTime.now();
      final todayStr =
          '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';

      if (!isTest) {
        // Check for duplicate — only send once per day
        final existing = await client
            .from('notification_log')
            .select('id')
            .eq('notification_type', 'daily_reminder')
            .eq('sent_date', todayStr)
            .maybeSingle();
        if (existing != null) return; // Already sent today
      }

      // Get all active staff (non-manager) for this branch
      final branch = _currentUser?.branch ?? 'Arsi Negele Branch';
      final staff = await client
          .from('staff_users')
          .select('id, username, full_name')
          .eq('is_active', true)
          .neq('role', 'manager')
          .eq('branch', branch);

      final staffList = (staff as List).cast<Map<String, dynamic>>();

      // Insert in-app notifications for each staff member
      for (final user in staffList) {
        await client.from('in_app_notifications').insert({
          'target_user_id': user['id'],
          'target_username': user['username'],
          'title': 'Daily Report Reminder',
          'body': message,
          'notification_type': 'reminder',
          'is_read': false,
          'sent_at': now.toIso8601String(),
        });
      }

      // Log the notification send event
      if (!isTest) {
        await client.from('notification_log').insert({
          'notification_type': 'daily_reminder',
          'sent_date': todayStr,
          'sent_at': now.toIso8601String(),
          'recipient_count': staffList.length,
          'message': message,
        });
      }
    } catch (_) {
      // Non-critical
    }
  }

  /// Get in-app notifications for the current user
  Future<List<Map<String, dynamic>>> getInAppNotifications() async {
    try {
      final user = _currentUser;
      if (user == null) return [];
      final response = await client
          .from('in_app_notifications')
          .select()
          .eq('target_username', user.username)
          .order('sent_at', ascending: false)
          .limit(50);
      return List<Map<String, dynamic>>.from(response);
    } catch (e) {
      return [];
    }
  }

  /// Mark in-app notification as read
  Future<void> markNotificationRead(String notificationId) async {
    try {
      await client
          .from('in_app_notifications')
          .update({'is_read': true})
          .eq('id', notificationId);
    } catch (_) {}
  }

  /// Manager: get all staff users with their password_hash (PIN) visible
  Future<List<Map<String, dynamic>>> getAllStaffWithPasswords() async {
    try {
      final branch = _currentUser?.branch ?? 'Arsi Negele Branch';
      final response = await client
          .from('staff_users')
          .select('id, username, full_name, team, role, password_hash, branch')
          .neq('role', 'manager')
          .eq('is_active', true)
          .eq('branch', branch)
          .order('team')
          .order('full_name');
      return List<Map<String, dynamic>>.from(response as List);
    } catch (e) {
      return [];
    }
  }

  // ─── EMPLOYEE MANAGEMENT ─────────────────────────────────────────────────

  /// Get all employees for the current user's branch
  Future<List<Map<String, dynamic>>> getEmployeesForBranch() async {
    try {
      final branch = _currentUser?.branch ?? 'Arsi Negele Branch';
      final isAdmin =
          _currentUser?.role == 'admin' ||
          _currentUser?.role == 'hr_admin' ||
          _currentUser?.role == 'system_admin';

      var query = client
          .from('staff_users')
          .select(
            'id, username, full_name, team, role, branch, is_active, position',
          );

      if (!isAdmin) {
        query = query.eq('branch', branch);
      }

      final response = await query.order('full_name', ascending: true);
      return List<Map<String, dynamic>>.from(response);
    } catch (e) {
      return [];
    }
  }

  /// Get employee credentials for the current user's branch (manager/admin only)
  Future<List<Map<String, dynamic>>> getEmployeeCredentials() async {
    try {
      final branch = _currentUser?.branch ?? 'Arsi Negele Branch';
      final isAdmin =
          _currentUser?.role == 'admin' ||
          _currentUser?.role == 'hr_admin' ||
          _currentUser?.role == 'system_admin';

      var query = client.from('employee_credentials').select();

      if (!isAdmin) {
        query = query.eq('branch', branch);
      }

      final response = await query.order('full_name', ascending: true);
      return List<Map<String, dynamic>>.from(response);
    } catch (e) {
      return [];
    }
  }

  /// Generate username from full name using StaffTrack naming convention:
  /// First 3 letters of first name + first 3 letters of last name (uppercase)
  /// e.g. "Abebe Bekele Tadesse" → "ABEBEK"
  String _generateUsername(String fullName) {
    final parts = fullName.trim().split(RegExp(r'\s+'));
    String first = '';
    String last = '';
    if (parts.isNotEmpty) {
      first = parts.first.replaceAll(RegExp(r'[^a-zA-Z]'), '');
      first = first.length >= 3 ? first.substring(0, 3) : first;
    }
    if (parts.length >= 2) {
      last = parts.last.replaceAll(RegExp(r'[^a-zA-Z]'), '');
      last = last.length >= 3 ? last.substring(0, 3) : last;
    } else if (parts.length == 1 && first.length < 6) {
      last = first.length > 3 ? first.substring(3) : '';
    }
    return (first + last).toUpperCase();
  }

  /// Ensure username is unique by appending a number if needed
  Future<String> _ensureUniqueUsername(String base) async {
    String candidate = base;
    int suffix = 1;
    while (true) {
      final existing = await client
          .from('staff_users')
          .select('id')
          .ilike('username', candidate)
          .maybeSingle();
      if (existing == null) return candidate;
      candidate = '$base$suffix';
      suffix++;
    }
  }

  /// Add a new employee with auto-generated credentials
  Future<Map<String, dynamic>> addEmployeeWithCredentials({
    required String fullName,
    required String team,
    required String role,
    String position = '',
  }) async {
    try {
      final manager = _currentUser;
      if (manager == null) return {'success': false, 'error': 'Not logged in'};

      final branch = manager.branch;
      final baseUsername = _generateUsername(fullName);
      final username = await _ensureUniqueUsername(baseUsername);
      const password = '1211';

      // Insert into staff_users
      await client.from('staff_users').insert({
        'username': username,
        'full_name': fullName,
        'team': team,
        'role': role,
        'branch': branch,
        'is_active': true,
        'password_hash': password,
        'position': position,
        'created_at': DateTime.now().toIso8601String(),
        'updated_at': DateTime.now().toIso8601String(),
      });

      // Save credentials in employee_credentials table
      try {
        await client.from('employee_credentials').upsert({
          'username': username,
          'plain_password': password,
          'full_name': fullName,
          'branch': branch,
          'team': team,
          'position': position,
          'role': role,
          'status': 'active',
          'created_by': manager.username,
          'created_at': DateTime.now().toIso8601String(),
          'updated_at': DateTime.now().toIso8601String(),
        });
      } catch (_) {
        // Credentials table may not exist yet — non-blocking
      }

      return {'success': true, 'username': username, 'password': password};
    } catch (e) {
      return {'success': false, 'error': e.toString()};
    }
  }

  /// Update employee details
  Future<bool> updateEmployee({
    required String id,
    required String fullName,
    required String team,
    required String role,
    String position = '',
  }) async {
    try {
      await client
          .from('staff_users')
          .update({
            'full_name': fullName,
            'team': team,
            'role': role,
            'position': position,
            'updated_at': DateTime.now().toIso8601String(),
          })
          .eq('id', id);

      // Also update credentials table
      try {
        final emp = await client
            .from('staff_users')
            .select('username')
            .eq('id', id)
            .maybeSingle();
        if (emp != null) {
          await client
              .from('employee_credentials')
              .update({
                'full_name': fullName,
                'team': team,
                'role': role,
                'position': position,
                'updated_at': DateTime.now().toIso8601String(),
              })
              .eq('username', emp['username']?.toString() ?? '');
        }
      } catch (_) {}

      return true;
    } catch (e) {
      return false;
    }
  }

  /// Set employee active/inactive status
  Future<bool> setEmployeeActiveStatus({
    required String id,
    required bool isActive,
  }) async {
    try {
      await client
          .from('staff_users')
          .update({
            'is_active': isActive,
            'updated_at': DateTime.now().toIso8601String(),
          })
          .eq('id', id);

      // Update credentials status
      try {
        final emp = await client
            .from('staff_users')
            .select('username')
            .eq('id', id)
            .maybeSingle();
        if (emp != null) {
          await client
              .from('employee_credentials')
              .update({
                'status': isActive ? 'active' : 'inactive',
                'updated_at': DateTime.now().toIso8601String(),
              })
              .eq('username', emp['username']?.toString() ?? '');
        }
      } catch (_) {}

      return true;
    } catch (e) {
      return false;
    }
  }

  /// Delete employee (marks as inactive and removes from active lists)
  /// Historical reports are preserved for audit purposes
  Future<bool> deleteEmployee({required String id}) async {
    try {
      // Soft delete: deactivate rather than hard delete to preserve history
      await client
          .from('staff_users')
          .update({
            'is_active': false,
            'updated_at': DateTime.now().toIso8601String(),
          })
          .eq('id', id);

      return true;
    } catch (e) {
      return false;
    }
  }

  // ─── REALTIME SUBSCRIPTIONS (spec §14) ──────────────────────────────────

  RealtimeChannel subscribeToActivityLogs(void Function() onUpdate) {
    return client
        .channel(
          'activity_logs_changes_${DateTime.now().millisecondsSinceEpoch}',
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'activity_logs',
          callback: (_) => onUpdate(),
        )
        .subscribe();
  }

  RealtimeChannel subscribeToApprovals(void Function() onUpdate) {
    return client
        .channel('approvals_changes_${DateTime.now().millisecondsSinceEpoch}')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'activity_approvals',
          callback: (_) => onUpdate(),
        )
        .subscribe();
  }

  RealtimeChannel subscribeToAllChanges(void Function() onUpdate) {
    return client
        .channel('all_changes_${DateTime.now().millisecondsSinceEpoch}')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'activity_logs',
          callback: (_) => onUpdate(),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'activity_approvals',
          callback: (_) => onUpdate(),
        )
        .subscribe();
  }

  // ─── EMPLOYEE ACTIVITY DATE FILTER REPORT ───────────────────────────────

  /// Get activity logs for a specific employee within a date range.
  /// Staff can only query their own username; managers can query any employee.
  Future<List<Map<String, dynamic>>> getEmployeeActivityReport({
    required String employeeUsername,
    required String fromDate,
    required String toDate,
  }) async {
    try {
      final branch = _currentUser?.branch ?? 'Arsi Negele Branch';
      final response = await client
          .from('activity_logs')
          .select()
          .ilike('username', employeeUsername)
          .gte('date', fromDate)
          .lte('date', toDate)
          .eq('branch', branch)
          .order('date', ascending: true);
      return List<Map<String, dynamic>>.from(response);
    } catch (e) {
      return [];
    }
  }

  /// Get aggregated activity logs for ALL active employees in the branch (Total Branch report).
  /// Returns one row per date, with all KPI fields summed across all employees.
  Future<List<Map<String, dynamic>>> getEmployeeActivityReportForBranch({
    required String fromDate,
    required String toDate,
  }) async {
    try {
      final branch = _currentUser?.branch ?? 'Arsi Negele Branch';
      final response = await client
          .from('activity_logs')
          .select()
          .gte('date', fromDate)
          .lte('date', toDate)
          .eq('branch', branch)
          .order('date', ascending: true);
      final rows = List<Map<String, dynamic>>.from(response);
      if (rows.isEmpty) return [];

      // Group by date and sum all numeric KPI fields
      final Map<String, Map<String, dynamic>> byDate = {};
      for (final row in rows) {
        final date = row['date']?.toString() ?? '';
        if (!byDate.containsKey(date)) {
          byDate[date] = {
            'date': date,
            'username': 'TOTAL_BRANCH',
            'employee_name': 'Total Branch',
            'branch': branch,
            'incremental_deposit': 0.0,
            'incremental_ifb_deposit': 0.0,
            'cash_collection': 0.0,
            'customer_base': 0.0,
            'a_birr_pro_activation': 0.0,
            'a_birr_activation': 0.0,
            'atm_card_activation': 0.0,
            'card_activation': 0.0,
            'biller_recruitment': 0.0,
            'biller_activation': 0.0,
            'agent_activation': 0.0,
            'agent_recruitment': 0.0,
            'pos_activation': 0.0,
            'daily_incremental': 0.0,
            'e_school': 0.0,
          };
        }
        final agg = byDate[date]!;
        for (final key in [
          'incremental_deposit',
          'incremental_ifb_deposit',
          'cash_collection',
          'customer_base',
          'a_birr_pro_activation',
          'a_birr_activation',
          'atm_card_activation',
          'card_activation',
          'biller_recruitment',
          'biller_activation',
          'agent_activation',
          'agent_recruitment',
          'pos_activation',
          'daily_incremental',
          'e_school',
        ]) {
          agg[key] = (agg[key] as double) + (row[key] ?? 0).toDouble();
        }
      }
      return byDate.values.toList();
    } catch (e) {
      return [];
    }
  }

  /// Get all active non-manager staff users (for employee dropdown in report filter)
  Future<List<StaffUser>> getActiveStaffList() async {
    try {
      final branch = _currentUser?.branch ?? 'Arsi Negele Branch';
      final response = await client
          .from('staff_users')
          .select('id, username, full_name, team, role, branch')
          .neq('role', 'manager')
          .eq('is_active', true)
          .eq('branch', branch)
          .order('full_name');
      return (response as List)
          .map((e) => StaffUser.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (e) {
      return [];
    }
  }

  // ─── TASK ASSIGNMENT MODULE ──────────────────────────────────────────────

  /// Get distinct Ekub names from ekub_collections for the Ekub selector
  Future<List<Map<String, dynamic>>> getEkubNames() async {
    try {
      final response = await client
          .from('ekub_collections')
          .select('ekub_name')
          .order('ekub_name');
      final rows = List<Map<String, dynamic>>.from(response);
      // Deduplicate by ekub_name
      final seen = <String>{};
      final result = <Map<String, dynamic>>[];
      for (final row in rows) {
        final name = row['ekub_name']?.toString() ?? '';
        if (name.isNotEmpty && seen.add(name)) {
          result.add({'ekub_name': name});
        }
      }
      return result;
    } catch (e) {
      return [];
    }
  }

  // ─── PERFORMER RANKING REPORT ─────────────────────────────────────────────

  /// Returns top 3 employees ranked by total [fieldKey] activity value
  /// within [dateFrom]..[dateTo]. If [bestPerformers] is true, returns
  /// highest values; otherwise returns lowest (non-zero) values.
  Future<List<Map<String, dynamic>>> getPerformerRanking({
    required String activity,
    required String fieldKey,
    required DateTime dateFrom,
    required DateTime dateTo,
    required bool bestPerformers,
  }) async {
    return getPerformerRankingFull(
      activity: activity,
      fieldKey: fieldKey,
      dateFrom: dateFrom,
      dateTo: dateTo,
      performanceType: bestPerformers ? 'Top Performers' : 'Poor Performers',
    );
  }

  /// Enhanced performer ranking: supports Top Performers, Poor Performers,
  /// Ranking List, and Top 3 Performers. Includes Staff ID and Branch.
  /// Always includes ALL employees — non-submitters appear with 0 achievement
  /// as "Poor Performer - No Activity Submitted".
  Future<List<Map<String, dynamic>>> getPerformerRankingFull({
    required String activity,
    required String fieldKey,
    required DateTime dateFrom,
    required DateTime dateTo,
    required String performanceType,
  }) async {
    try {
      // Normalize dates: dateFrom at start of day, dateTo at end of day
      final normalizedFrom = DateTime(
        dateFrom.year,
        dateFrom.month,
        dateFrom.day,
      );
      final normalizedTo = DateTime(
        dateTo.year,
        dateTo.month,
        dateTo.day,
        23,
        59,
        59,
      );

      final fromStr =
          '${normalizedFrom.year}-${normalizedFrom.month.toString().padLeft(2, '0')}-${normalizedFrom.day.toString().padLeft(2, '0')}';
      final toStr =
          '${normalizedTo.year}-${normalizedTo.month.toString().padLeft(2, '0')}-${normalizedTo.day.toString().padLeft(2, '0')}';

      // Fetch all active staff users
      final branch = _currentUser?.branch ?? 'Arsi Negele Branch';
      final staffResponse = await client
          .from('staff_users')
          .select('username, full_name, team, id')
          .eq('is_active', true)
          .neq('role', 'manager')
          .eq('branch', branch);
      final staffList = List<Map<String, dynamic>>.from(staffResponse as List);

      // Build staff map for quick lookup
      final staffMap = <String, Map<String, dynamic>>{};
      for (final s in staffList) {
        final uname = s['username']?.toString() ?? '';
        if (uname.isNotEmpty) {
          staffMap[uname.toUpperCase()] = Map<String, dynamic>.from(s);
        }
      }

      // Fetch activity_logs within date range — use gte/lte on the 'date' column
      // The 'date' column stores YYYY-MM-DD strings, so string comparison works correctly
      List<Map<String, dynamic>> rows = [];
      try {
        final response = await client
            .from('activity_logs')
            .select('username, full_name, $fieldKey, date')
            .gte('date', fromStr)
            .lte('date', toStr)
            .eq('branch', branch);
        rows = List<Map<String, dynamic>>.from(response as List);
      } catch (_) {
        // If the specific field doesn't exist, try selecting all and filtering
        try {
          final response = await client
              .from('activity_logs')
              .select()
              .gte('date', fromStr)
              .lte('date', toStr)
              .eq('branch', branch);
          rows = List<Map<String, dynamic>>.from(response as List);
        } catch (_) {
          rows = [];
        }
      }

      // Aggregate totals per employee (only those who submitted)
      final Map<String, double> submittedTotals = {};
      for (final row in rows) {
        final username = (row['username']?.toString() ?? '').toUpperCase();
        if (username.isEmpty) continue;
        final value = row[fieldKey];
        final numValue = (value is num) ? value.toDouble() : 0.0;
        submittedTotals[username] =
            (submittedTotals[username] ?? 0.0) + numValue;
      }

      // Build complete list: ALL employees, non-submitters get 0
      final List<Map<String, dynamic>> allEmployees = [];
      for (final s in staffList) {
        final uname = (s['username']?.toString() ?? '').toUpperCase();
        final total = submittedTotals[uname] ?? 0.0;
        final hasSubmitted = submittedTotals.containsKey(uname);
        allEmployees.add({
          'username': s['username']?.toString() ?? '',
          'full_name':
              s['full_name']?.toString() ?? s['username']?.toString() ?? '',
          'staff_id': s['username']?.toString() ?? '',
          'branch': branch,
          'total': total,
          'has_submitted': hasSubmitted,
        });
      }

      if (allEmployees.isEmpty) return [];

      // Sort all employees by total descending
      allEmployees.sort(
        (a, b) => (b['total'] as double).compareTo(a['total'] as double),
      );

      // Calculate performance status based on relative ranking
      final submittedList = allEmployees
          .where((e) => e['has_submitted'] == true)
          .toList();
      final submittedCount = submittedList.length;

      // Assign performance status to each employee
      for (int i = 0; i < allEmployees.length; i++) {
        final emp = allEmployees[i];
        final hasSubmitted = emp['has_submitted'] as bool;
        final total = emp['total'] as double;

        if (!hasSubmitted || total == 0) {
          emp['performance_status'] = 'Poor Performer - No Activity Submitted';
          emp['performance_pct'] = 0.0;
          continue;
        }

        // Calculate performance % relative to top performer
        final maxTotal = submittedList.isNotEmpty
            ? (submittedList.first['total'] as double)
            : 1.0;
        final perfPct = maxTotal > 0 ? (total / maxTotal * 100.0) : 0.0;
        emp['performance_pct'] = perfPct;

        // Assign status based on rank among submitted employees
        final rankAmongSubmitted = submittedList.indexWhere(
          (e) => e['username'] == emp['username'],
        );

        if (submittedCount == 1) {
          // Only one submitter — always Top Performer
          emp['performance_status'] = 'Top Performer';
        } else if (rankAmongSubmitted == 0) {
          emp['performance_status'] = 'Top Performer';
        } else if (perfPct >= 70) {
          emp['performance_status'] = 'Good Performer';
        } else if (perfPct >= 40) {
          emp['performance_status'] = 'Average Performer';
        } else {
          emp['performance_status'] = 'Poor Performer';
        }
      }

      // Apply performance type filter
      switch (performanceType) {
        case 'Poor Performers':
          // Show employees with Poor Performer status (including no-submission)
          final poor = allEmployees
              .where(
                (e) => (e['performance_status'] as String).startsWith('Poor'),
              )
              .toList();
          // Sort: no-submission last, then by total ascending
          poor.sort((a, b) {
            final aNoSub = !(a['has_submitted'] as bool);
            final bNoSub = !(b['has_submitted'] as bool);
            if (aNoSub && !bNoSub) return 1;
            if (!aNoSub && bNoSub) return -1;
            return (a['total'] as double).compareTo(b['total'] as double);
          });
          return poor;

        case 'Top 3 Performers':
          return allEmployees.take(3).toList();

        case 'Ranking List':
          // Full ranking — all employees sorted highest to lowest
          return allEmployees;

        case 'Top Performers':
        default:
          // Show top performers (Top + Good)
          final top = allEmployees
              .where(
                (e) =>
                    (e['performance_status'] as String) == 'Top Performer' ||
                    (e['performance_status'] as String) == 'Good Performer',
              )
              .toList();
          // If no good/top performers found, return all sorted
          if (top.isEmpty) return allEmployees.take(10).toList();
          return top.take(10).toList();
      }
    } catch (e) {
      return [];
    }
  }

  /// Create a task and assign it to selected employees, then notify them
  Future<bool> createTask({
    required String title,
    required String taskType,
    required String description,
    required String priority,
    String? ekubName,
    required DateTime startDatetime,
    required DateTime dueDatetime,
    required List<StaffUser> assignedEmployees,
  }) async {
    try {
      final now = DateTime.now();
      final taskId =
          'TASK-${now.millisecondsSinceEpoch}-${(now.microsecond % 9999).toString().padLeft(4, '0')}';
      final bmUser = currentUser;
      final bmName = bmUser?.fullName ?? 'Branch Manager';
      final bmUsername = bmUser?.username ?? 'manager';

      // Insert task
      await client.from('tasks').insert({
        'id': taskId,
        'title': title,
        'task_type': taskType,
        'description': description,
        'priority': priority,
        'ekub_name': ekubName,
        'start_datetime': startDatetime.toIso8601String(),
        'due_datetime': dueDatetime.toIso8601String(),
        'assigned_by': bmUsername,
        'assigned_by_name': bmName,
        'assigned_by_username': bmUsername,
        'status': 'Pending',
        'created_at': now.toIso8601String(),
        'updated_at': now.toIso8601String(),
      });

      // Audit trail: task created
      await _insertTaskAuditLog(
        taskId: taskId,
        action: 'created',
        performedBy: bmUsername,
        performedByName: bmName,
        notes:
            'Task created and assigned to ${assignedEmployees.map((e) => e.fullName).join(', ')}',
      );

      // Insert assignments and notifications for each employee
      for (final emp in assignedEmployees) {
        final assignmentId =
            'ASSIGN-${now.millisecondsSinceEpoch}-${emp.username}';
        await client.from('task_assignments').insert({
          'id': assignmentId,
          'task_id': taskId,
          'employee_username': emp.username,
          'employee_name': emp.fullName,
          'status': 'Pending',
          'assigned_at': now.toIso8601String(),
          'updated_at': now.toIso8601String(),
        });

        // Create notification for employee
        final notifId =
            'NOTIF-TASK-${now.millisecondsSinceEpoch}-${emp.username}';
        final ekubLine =
            (taskType == 'Ekub' && ekubName != null && ekubName.isNotEmpty)
            ? '\nEkub: $ekubName'
            : '';
        final body =
            'Task Type: $taskType$ekubLine\nPriority: $priority\nDescription: $description\nAssigned By: $bmName\nDeadline: ${_fmtDtForNotif(dueDatetime)}';
        try {
          await client.from('notifications').insert({
            'id': notifId,
            'title': 'New Task Assigned: $title',
            'body': body,
            'type': 'task',
            'target_username': emp.username,
            'target_roles': ['staff'],
            'is_read': false,
            'created_at': now.toIso8601String(),
          });
        } catch (_) {
          // notifications table may have different schema — skip silently
        }
      }

      return true;
    } catch (e) {
      return false;
    }
  }

  /// Branch Manager: update any field in any task (full authority)
  Future<bool> managerUpdateTask({
    required String taskId,
    required Map<String, dynamic> updates,
    String? notes,
  }) async {
    try {
      final user = _currentUser;
      if (user == null || !user.isManager) return false;
      final now = DateTime.now();
      final updateData = Map<String, dynamic>.from(updates);
      updateData['updated_at'] = now.toIso8601String();

      // Try to update with optional columns — fall back if they don't exist
      try {
        updateData['last_updated_by'] = user.username;
        updateData['last_updated_at'] = now.toIso8601String();
        await client.from('tasks').update(updateData).eq('id', taskId);
      } catch (_) {
        // Retry without optional columns
        final fallback = Map<String, dynamic>.from(updates);
        fallback['updated_at'] = now.toIso8601String();
        await client.from('tasks').update(fallback).eq('id', taskId);
      }

      // Audit trail — non-blocking
      for (final entry in updates.entries) {
        _insertTaskAuditLog(
          taskId: taskId,
          action: 'updated',
          performedBy: user.username,
          performedByName: user.fullName,
          fieldChanged: entry.key,
          newValue: entry.value?.toString(),
          notes: notes,
        );
      }
      return true;
    } catch (e) {
      return false;
    }
  }

  /// Insert a task audit log entry
  Future<void> _insertTaskAuditLog({
    required String taskId,
    required String action,
    required String performedBy,
    required String performedByName,
    String? fieldChanged,
    String? oldValue,
    String? newValue,
    String? notes,
  }) async {
    try {
      final now = DateTime.now();
      await client.from('task_audit_log').insert({
        'id': 'TAUDIT-${now.millisecondsSinceEpoch}-$performedBy',
        'task_id': taskId,
        'action': action,
        'performed_by': performedBy,
        'performed_by_name': performedByName,
        'field_changed': fieldChanged,
        'old_value': oldValue,
        'new_value': newValue,
        'notes': notes,
        'performed_at': now.toIso8601String(),
        'created_at': now.toIso8601String(),
      });
    } catch (_) {}
  }

  /// Get task audit log for a specific task
  Future<List<Map<String, dynamic>>> getTaskAuditLog(String taskId) async {
    try {
      final response = await client
          .from('task_audit_log')
          .select()
          .eq('task_id', taskId)
          .order('performed_at', ascending: false);
      return List<Map<String, dynamic>>.from(response);
    } catch (e) {
      return [];
    }
  }

  /// Get tasks created by a specific user (for Girdeg/Hayter)
  Future<List<Map<String, dynamic>>> getTasksCreatedBy(String username) async {
    try {
      final tasksResponse = await client
          .from('tasks')
          .select()
          .ilike('assigned_by', username)
          .order('created_at', ascending: false);
      final tasks = List<Map<String, dynamic>>.from(tasksResponse);
      if (tasks.isEmpty) return [];

      final taskIds = tasks.map((t) => t['id']?.toString() ?? '').toList();
      final assignmentsResponse = await client
          .from('task_assignments')
          .select()
          .inFilter('task_id', taskIds);
      final assignments = List<Map<String, dynamic>>.from(assignmentsResponse);

      final responsesResponse = await client
          .from('task_responses')
          .select()
          .inFilter('task_id', taskIds);
      final responses = List<Map<String, dynamic>>.from(responsesResponse);

      final responseMap = <String, Map<String, dynamic>>{};
      for (final r in responses) {
        responseMap[r['assignment_id']?.toString() ?? ''] = r;
      }

      final assignmentsByTask = <String, List<Map<String, dynamic>>>{};
      for (final a in assignments) {
        final tid = a['task_id']?.toString() ?? '';
        final aid = a['id']?.toString() ?? '';
        final enriched = Map<String, dynamic>.from(a);
        if (responseMap.containsKey(aid)) {
          enriched['response'] = responseMap[aid];
        }
        assignmentsByTask.putIfAbsent(tid, () => []).add(enriched);
      }

      return tasks.map((task) {
        final enriched = Map<String, dynamic>.from(task);
        enriched['assignments'] =
            assignmentsByTask[task['id']?.toString() ?? ''] ?? [];
        return enriched;
      }).toList();
    } catch (e) {
      return [];
    }
  }

  // ─── LIVE ANALYTICS (Branch Manager Dashboard) ──────────────────────────

  /// Get KPI submission rates for the last N days (for trend chart)
  Future<List<Map<String, dynamic>>> getKpiSubmissionTrend({
    int days = 7,
  }) async {
    try {
      final now = DateTime.now();
      final branch = _currentUser?.branch ?? 'Arsi Negele Branch';
      // Get total staff count for this branch
      final staffCountResponse = await client
          .from('staff_users')
          .select('id')
          .neq('role', 'manager')
          .eq('is_active', true)
          .eq('branch', branch);
      final totalStaff = (staffCountResponse as List).length;
      final staffCount = totalStaff > 0 ? totalStaff : 16;

      final result = <Map<String, dynamic>>[];

      for (int i = days - 1; i >= 0; i--) {
        final day = now.subtract(Duration(days: i));
        final dateStr =
            '${day.year}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';

        final response = await client
            .from('activity_logs')
            .select('username')
            .eq('date', dateStr)
            .eq('branch', branch);
        final rows = List<Map<String, dynamic>>.from(response);
        // Count unique employees who submitted
        final uniqueEmployees = rows
            .map((r) => r['username']?.toString().toUpperCase() ?? '')
            .toSet();

        result.add({
          'date': dateStr,
          'day_label': _shortDayLabel(day),
          'submission_count': uniqueEmployees.length,
          'total_staff': staffCount,
          'rate': uniqueEmployees.isEmpty
              ? 0.0
              : (uniqueEmployees.length / staffCount.toDouble() * 100)
                    .roundToDouble(),
        });
      }
      return result;
    } catch (e) {
      return [];
    }
  }

  /// Get approval SLA stats: avg time from submission to approval (in hours)
  Future<Map<String, dynamic>> getApprovalSlaSummary() async {
    try {
      final branch = _currentUser?.branch ?? 'Arsi Negele Branch';
      final response = await client
          .from('activity_approvals')
          .select('approval_status, created_at, updated_at')
          .inFilter('approval_status', ['approved', 'rejected'])
          .eq('branch', branch)
          .order('created_at', ascending: false)
          .limit(50);
      final rows = List<Map<String, dynamic>>.from(response);

      if (rows.isEmpty) {
        return {'avg_hours': 0.0, 'approved': 0, 'rejected': 0, 'total': 0};
      }

      double totalHours = 0;
      int approved = 0;
      int rejected = 0;
      int counted = 0;

      for (final row in rows) {
        final status = row['approval_status']?.toString() ?? '';
        if (status == 'approved') approved++;
        if (status == 'rejected') rejected++;

        final createdAt = row['created_at']?.toString() ?? '';
        final updatedAt = row['updated_at']?.toString() ?? '';
        if (createdAt.isNotEmpty && updatedAt.isNotEmpty) {
          try {
            final created = DateTime.parse(createdAt);
            final updated = DateTime.parse(updatedAt);
            final diff = updated.difference(created).inMinutes / 60.0;
            if (diff >= 0 && diff < 720) {
              totalHours += diff;
              counted++;
            }
          } catch (_) {}
        }
      }

      return {
        'avg_hours': counted > 0 ? (totalHours / counted) : 0.0,
        'approved': approved,
        'rejected': rejected,
        'total': rows.length,
      };
    } catch (e) {
      return {'avg_hours': 0.0, 'approved': 0, 'rejected': 0, 'total': 0};
    }
  }

  /// Get task completion time stats (avg hours from assignment to completion)
  Future<Map<String, dynamic>> getTaskCompletionStats() async {
    try {
      final responsesResponse = await client
          .from('task_responses')
          .select('task_id, assignment_id, completion_status, submitted_at')
          .eq('completion_status', 'Completed');
      final responses = List<Map<String, dynamic>>.from(responsesResponse);

      if (responses.isEmpty) {
        return {'avg_hours': 0.0, 'completed': 0, 'total_tasks': 0};
      }

      final taskIds = responses
          .map((r) => r['task_id']?.toString() ?? '')
          .toSet()
          .toList();
      final tasksResponse = await client
          .from('tasks')
          .select('id, created_at, status')
          .inFilter('id', taskIds);
      final tasks = List<Map<String, dynamic>>.from(tasksResponse);
      final taskMap = <String, Map<String, dynamic>>{};
      for (final t in tasks) {
        taskMap[t['id']?.toString() ?? ''] = t;
      }

      double totalHours = 0;
      int counted = 0;
      for (final resp in responses) {
        final tid = resp['task_id']?.toString() ?? '';
        final task = taskMap[tid];
        if (task == null) continue;
        final createdAt = task['created_at']?.toString() ?? '';
        final submittedAt = resp['submitted_at']?.toString() ?? '';
        if (createdAt.isNotEmpty && submittedAt.isNotEmpty) {
          try {
            final created = DateTime.parse(createdAt);
            final submitted = DateTime.parse(submittedAt);
            final diff = submitted.difference(created).inMinutes / 60.0;
            if (diff >= 0 && diff < 720) {
              totalHours += diff;
              counted++;
            }
          } catch (_) {}
        }
      }

      final totalTasksResponse = await client.from('tasks').select('id');
      final totalTasks = (totalTasksResponse as List).length;

      return {
        'avg_hours': counted > 0 ? (totalHours / counted) : 0.0,
        'completed': responses.length,
        'total_tasks': totalTasks,
      };
    } catch (e) {
      return {'avg_hours': 0.0, 'completed': 0, 'total_tasks': 0};
    }
  }

  String _shortDayLabel(DateTime dt) {
    const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    return days[dt.weekday - 1];
  }

  String _fmtDtForNotif(DateTime dt) {
    final months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final h = dt.hour > 12 ? dt.hour - 12 : (dt.hour == 0 ? 12 : dt.hour);
    final ampm = dt.hour >= 12 ? 'PM' : 'AM';
    final m = dt.minute.toString().padLeft(2, '0');
    return '${dt.day} ${months[dt.month - 1]} ${dt.year}, $h:$m $ampm';
  }

  /// Get all tasks for Branch Manager with their assignments and responses
  Future<List<Map<String, dynamic>>> getAllTasksForManager() async {
    try {
      final branch = _currentUser?.branch ?? 'Arsi Negele Branch';
      // Get branch employee usernames to filter tasks
      final staffResponse = await client
          .from('staff_users')
          .select('username')
          .eq('branch', branch)
          .eq('is_active', true);
      final branchUsernames = (staffResponse as List)
          .map((e) => (e['username']?.toString() ?? '').toUpperCase())
          .where((u) => u.isNotEmpty)
          .toList();

      final tasksResponse = await client
          .from('tasks')
          .select()
          .neq('is_deleted', true)
          .order('created_at', ascending: false);
      final tasks = List<Map<String, dynamic>>.from(tasksResponse);
      if (tasks.isEmpty) return [];

      // Filter tasks: only include tasks assigned by this branch's manager
      // or tasks that have at least one assignment to a branch employee
      final taskIds = tasks.map((t) => t['id']?.toString() ?? '').toList();

      // Fetch all assignments
      final assignmentsResponse = await client
          .from('task_assignments')
          .select()
          .inFilter('task_id', taskIds);
      final allAssignments = List<Map<String, dynamic>>.from(
        assignmentsResponse,
      );

      // Filter to only assignments for this branch's employees
      final branchAssignments = allAssignments.where((a) {
        final empUsername = (a['employee_username']?.toString() ?? '')
            .toUpperCase();
        return branchUsernames.contains(empUsername);
      }).toList();

      // Get task IDs that have branch assignments
      final branchTaskIds = branchAssignments
          .map((a) => a['task_id']?.toString() ?? '')
          .toSet();

      // Also include tasks created by this branch's manager
      final managerUsername = (_currentUser?.username ?? '').toUpperCase();
      final branchTasks = tasks.where((t) {
        final tid = t['id']?.toString() ?? '';
        final assignedBy = (t['assigned_by']?.toString() ?? '').toUpperCase();
        return branchTaskIds.contains(tid) || assignedBy == managerUsername;
      }).toList();

      if (branchTasks.isEmpty) return [];

      final filteredTaskIds = branchTasks
          .map((t) => t['id']?.toString() ?? '')
          .toList();
      final assignments = branchAssignments;

      // Fetch all responses
      final responsesResponse = await client
          .from('task_responses')
          .select()
          .inFilter('task_id', filteredTaskIds);
      final responses = List<Map<String, dynamic>>.from(responsesResponse);

      // Build response map by assignment_id
      final responseMap = <String, Map<String, dynamic>>{};
      for (final r in responses) {
        responseMap[r['assignment_id']?.toString() ?? ''] = r;
      }

      // Group assignments by task_id and attach responses
      final assignmentsByTask = <String, List<Map<String, dynamic>>>{};
      for (final a in assignments) {
        final tid = a['task_id']?.toString() ?? '';
        final aid = a['id']?.toString() ?? '';
        final enriched = Map<String, dynamic>.from(a);
        if (responseMap.containsKey(aid)) {
          enriched['response'] = responseMap[aid];
        }
        assignmentsByTask.putIfAbsent(tid, () => []).add(enriched);
      }

      // Auto-expire overdue tasks
      final now = DateTime.now();
      final result = <Map<String, dynamic>>[];
      for (final task in branchTasks) {
        final enriched = Map<String, dynamic>.from(task);
        final tid = task['id']?.toString() ?? '';
        enriched['assignments'] = assignmentsByTask[tid] ?? [];

        // Auto-expire if past due and not completed
        final dueStr = task['due_datetime']?.toString() ?? '';
        final status = task['status']?.toString() ?? '';
        if (dueStr.isNotEmpty && status == 'Pending' ||
            status == 'In Progress') {
          try {
            final due = DateTime.parse(dueStr);
            if (due.isBefore(now)) {
              // Update to Expired in DB (fire and forget)
              _autoExpireTask(tid);
              enriched['status'] = 'Expired';
            }
          } catch (_) {}
        }

        result.add(enriched);
      }

      return result;
    } catch (e) {
      return [];
    }
  }

  void _autoExpireTask(String taskId) {
    try {
      client
          .from('tasks')
          .update({
            'status': 'Expired',
            'updated_at': DateTime.now().toIso8601String(),
          })
          .eq('id', taskId)
          .eq('status', 'Pending');
    } catch (_) {}
  }

  /// Get assignments for a specific task (for detail view)
  Future<List<Map<String, dynamic>>> getTaskAssignments(String taskId) async {
    try {
      final assignmentsResponse = await client
          .from('task_assignments')
          .select()
          .eq('task_id', taskId);
      final assignments = List<Map<String, dynamic>>.from(assignmentsResponse);

      final responsesResponse = await client
          .from('task_responses')
          .select()
          .eq('task_id', taskId);
      final responses = List<Map<String, dynamic>>.from(responsesResponse);

      final responseMap = <String, Map<String, dynamic>>{};
      for (final r in responses) {
        responseMap[r['assignment_id']?.toString() ?? ''] = r;
      }

      return assignments.map((a) {
        final enriched = Map<String, dynamic>.from(a);
        final aid = a['id']?.toString() ?? '';
        if (responseMap.containsKey(aid)) {
          enriched['response'] = responseMap[aid];
        }
        return enriched;
      }).toList();
    } catch (e) {
      return [];
    }
  }

  /// Get task assignments for a specific employee
  Future<List<Map<String, dynamic>>> getMyTaskAssignments(
    String username,
  ) async {
    try {
      final assignmentsResponse = await client
          .from('task_assignments')
          .select()
          .ilike('employee_username', username)
          .order('assigned_at', ascending: false);
      final assignments = List<Map<String, dynamic>>.from(assignmentsResponse);
      if (assignments.isEmpty) return [];

      final taskIds = assignments
          .map((a) => a['task_id']?.toString() ?? '')
          .where((id) => id.isNotEmpty)
          .toList();

      // Fetch tasks
      final tasksResponse = await client
          .from('tasks')
          .select()
          .inFilter('id', taskIds);
      final tasks = List<Map<String, dynamic>>.from(tasksResponse);
      final taskMap = <String, Map<String, dynamic>>{};
      for (final t in tasks) {
        taskMap[t['id']?.toString() ?? ''] = t;
      }

      // Fetch responses for this employee
      final responsesResponse = await client
          .from('task_responses')
          .select()
          .ilike('employee_username', username);
      final responses = List<Map<String, dynamic>>.from(responsesResponse);
      final responseMap = <String, Map<String, dynamic>>{};
      for (final r in responses) {
        responseMap[r['assignment_id']?.toString() ?? ''] = r;
      }

      final now = DateTime.now();
      return assignments.map((a) {
        final enriched = Map<String, dynamic>.from(a);
        final tid = a['task_id']?.toString() ?? '';
        final aid = a['id']?.toString() ?? '';
        enriched['task'] = taskMap[tid] ?? {};
        if (responseMap.containsKey(aid)) {
          enriched['response'] = responseMap[aid];
        }

        // Auto-expire check
        final task = taskMap[tid] ?? {};
        final dueStr = task['due_datetime']?.toString() ?? '';
        final status = a['status']?.toString() ?? '';
        if (dueStr.isNotEmpty &&
            (status == 'Pending' || status == 'In Progress')) {
          try {
            final due = DateTime.parse(dueStr);
            if (due.isBefore(now)) {
              enriched['status'] = 'Expired';
            }
          } catch (_) {}
        }

        return enriched;
      }).toList();
    } catch (e) {
      return [];
    }
  }

  /// Submit employee task response and update assignment status
  Future<bool> submitTaskResponse({
    required String assignmentId,
    required String taskId,
    required String employeeUsername,
    required String employeeName,
    required String completionStatus,
    String? completionNote,
    DateTime? completedAt,
  }) async {
    try {
      final now = DateTime.now();
      final responseId = 'RESP-${now.millisecondsSinceEpoch}-$employeeUsername';

      // Upsert response
      await client.from('task_responses').upsert({
        'id': responseId,
        'task_id': taskId,
        'assignment_id': assignmentId,
        'employee_username': employeeUsername,
        'employee_name': employeeName,
        'completion_status': completionStatus,
        'completion_note': completionNote ?? '',
        'completed_at': completedAt?.toIso8601String(),
        'submitted_at': now.toIso8601String(),
        'created_at': now.toIso8601String(),
        'updated_at': now.toIso8601String(),
      });

      // Update assignment status
      await client
          .from('task_assignments')
          .update({
            'status': completionStatus,
            'updated_at': now.toIso8601String(),
          })
          .eq('id', assignmentId);

      // Update task status if completed
      if (completionStatus == 'Completed') {
        // Check if all assignments are completed
        final allAssignments = await client
            .from('task_assignments')
            .select('status')
            .eq('task_id', taskId);
        final allDone = (allAssignments as List).every(
          (a) =>
              a['status'] == 'Completed' || a['status'] == 'Unable to Complete',
        );
        if (allDone) {
          await client
              .from('tasks')
              .update({
                'status': 'Completed',
                'updated_at': now.toIso8601String(),
              })
              .eq('id', taskId);
        } else {
          await client
              .from('tasks')
              .update({
                'status': 'In Progress',
                'updated_at': now.toIso8601String(),
              })
              .eq('id', taskId);
        }
      } else if (completionStatus == 'In Progress') {
        await client
            .from('tasks')
            .update({
              'status': 'In Progress',
              'updated_at': now.toIso8601String(),
            })
            .eq('id', taskId);
      }

      return true;
    } catch (e) {
      return false;
    }
  }

  // ─── REPORT DETAILS (Branch Manager only) ───────────────────────────────

  /// Extract detail records from existing activity_logs for the Report Details screen.
  /// Maps each activity type to its detail field and returns flat records sorted newest first.
  Future<List<Map<String, dynamic>>> getReportDetailRecords({
    String? employeeUsername,
    String? fromDate,
    String? toDate,
    String? activityType,
  }) async {
    try {
      final branch = _currentUser?.branch ?? 'Arsi Negele Branch';
      // Fetch staff users to get team info
      final staffResponse = await client
          .from('staff_users')
          .select('username, team')
          .eq('branch', branch);
      final staffMap = <String, String>{};
      for (final s in (staffResponse as List)) {
        staffMap[(s['username'] as String).toUpperCase()] =
            s['team']?.toString() ?? '';
      }

      var query = client
          .from('activity_logs')
          .select(
            'username, employee_name, date, '
            'customer_base_details, a_birr_recruitment_details, a_birr_activation_details, '
            'card_recruitment_details, card_activation_details, '
            'biller_recruitment_details, biller_activation_details, '
            'agent_activation_details',
          )
          .eq('branch', branch);

      if (employeeUsername != null && employeeUsername.isNotEmpty) {
        query = query.ilike('username', employeeUsername);
      }
      if (fromDate != null && fromDate.isNotEmpty) {
        query = query.gte('date', fromDate);
      }
      if (toDate != null && toDate.isNotEmpty) {
        query = query.lte('date', toDate);
      }

      final response = await query.order('date', ascending: false);
      final rows = List<Map<String, dynamic>>.from(response);

      // Flatten: one record per detail entry per activity type
      final List<Map<String, dynamic>> result = [];

      // Map of activity type label -> field name in activity_logs
      final activityFieldMap = {
        'Customer Base': 'customer_base_details',
        'A-Birr Recruitment': 'a_birr_recruitment_details',
        'A-Birr Activation': 'a_birr_activation_details',
        'Card Recruitment': 'card_recruitment_details',
        'Card Activation': 'card_activation_details',
        'Biller Recruitment': 'biller_recruitment_details',
        'Biller Activation': 'biller_activation_details',
        'Agent Activation': 'agent_activation_details',
      };

      for (final row in rows) {
        final username = row['username']?.toString() ?? '';
        final empName = row['employee_name']?.toString() ?? username;
        final reportDate = row['date']?.toString() ?? '';
        final team = staffMap[username.toUpperCase()] ?? branch;

        for (final entry in activityFieldMap.entries) {
          final label = entry.key;
          final field = entry.value;

          // Filter by activity type if specified
          if (activityType != null &&
              activityType.isNotEmpty &&
              label != activityType) {
            continue;
          }

          final rawDetails = row[field];
          if (rawDetails == null) continue;

          // Details stored as JSONB array of strings
          List<String> details = [];
          if (rawDetails is List) {
            details = rawDetails
                .map((e) => e?.toString() ?? '')
                .where((s) => s.isNotEmpty)
                .toList();
          } else if (rawDetails is String && rawDetails.isNotEmpty) {
            // Try to parse as JSON array
            try {
              final trimmed = rawDetails.trim();
              if (trimmed.startsWith('[')) {
                final inner = trimmed.substring(1, trimmed.length - 1);
                if (inner.trim().isNotEmpty) {
                  details = inner
                      .split(',')
                      .map((s) => s.trim().replaceAll('"', ''))
                      .where((s) => s.isNotEmpty)
                      .toList();
                }
              } else if (trimmed.isNotEmpty) {
                details = [trimmed];
              }
            } catch (_) {
              if (rawDetails.isNotEmpty) details = [rawDetails];
            }
          }

          for (final detail in details) {
            result.add({
              'employee_name': empName,
              'branch': team,
              'report_date': reportDate,
              'activity_type': label,
              'detail_value': detail,
            });
          }
        }
      }

      return result;
    } catch (e) {
      return [];
    }
  }

  // ─── BRANCH INFO MANAGEMENT ──────────────────────────────────────────────

  /// Get branch staff info records
  Future<List<Map<String, dynamic>>> getBranchStaffInfo(String branch) async {
    try {
      final response = await client
          .from('branch_staff_info')
          .select()
          .eq('branch', branch)
          .order('staff_name', ascending: true);
      return List<Map<String, dynamic>>.from(response);
    } catch (e) {
      return [];
    }
  }

  /// Upsert branch staff info
  Future<void> upsertBranchStaffInfo(Map<String, dynamic> data) async {
    await client.from('branch_staff_info').upsert(data);
  }

  /// Delete branch staff info
  Future<void> deleteBranchStaffInfo(String id) async {
    await client.from('branch_staff_info').delete().eq('id', id);
  }

  /// Get branch ekub info records
  Future<List<Map<String, dynamic>>> getBranchEkubInfo(String branch) async {
    try {
      final response = await client
          .from('branch_ekub_info')
          .select()
          .eq('branch', branch)
          .order('ekub_name', ascending: true);
      return List<Map<String, dynamic>>.from(response);
    } catch (e) {
      return [];
    }
  }

  /// Upsert branch ekub info
  Future<void> upsertBranchEkubInfo(Map<String, dynamic> data) async {
    await client.from('branch_ekub_info').upsert(data);
  }

  /// Delete branch ekub info
  Future<void> deleteBranchEkubInfo(String id) async {
    await client.from('branch_ekub_info').delete().eq('id', id);
  }

  /// Get branch activity info records
  Future<List<Map<String, dynamic>>> getBranchActivityInfo(
    String branch,
  ) async {
    try {
      final response = await client
          .from('branch_activity_info')
          .select()
          .eq('branch', branch)
          .order('activity_name', ascending: true);
      return List<Map<String, dynamic>>.from(response);
    } catch (e) {
      return [];
    }
  }

  /// Upsert branch activity info
  Future<void> upsertBranchActivityInfo(Map<String, dynamic> data) async {
    await client.from('branch_activity_info').upsert(data);
  }

  /// Delete branch activity info
  Future<void> deleteBranchActivityInfo(String id) async {
    await client.from('branch_activity_info').delete().eq('id', id);
  }

  // ─── TASK DELETE (Manager Authority) ────────────────────────────────────

  /// Soft-delete a task (manager only). Marks as deleted, removes from active views.
  Future<bool> deleteTask(String taskId) async {
    try {
      final user = _currentUser;
      if (user == null || !user.isManager) return false;
      final now = DateTime.now();

      // Try full update with optional columns first, fall back to minimal update
      try {
        await client
            .from('tasks')
            .update({
              'is_deleted': true,
              'deleted_at': now.toIso8601String(),
              'updated_at': now.toIso8601String(),
              'last_updated_by': user.username,
            })
            .eq('id', taskId);
      } catch (_) {
        // Fallback: update only core columns
        try {
          await client
              .from('tasks')
              .update({
                'is_deleted': true,
                'deleted_at': now.toIso8601String(),
                'updated_at': now.toIso8601String(),
              })
              .eq('id', taskId);
        } catch (_) {
          // Final fallback: just mark status as Expired if is_deleted column missing
          await client
              .from('tasks')
              .update({
                'status': 'Expired',
                'updated_at': now.toIso8601String(),
              })
              .eq('id', taskId);
        }
      }

      // Audit trail — non-blocking
      _insertTaskAuditLog(
        taskId: taskId,
        action: 'deleted',
        performedBy: user.username,
        performedByName: user.fullName,
        notes: 'Task deleted by manager',
      );
      return true;
    } catch (e) {
      return false;
    }
  }

  // ─── TASK AMEND WITH HISTORY ─────────────────────────────────────────────

  /// Amend a task with full amendment history tracking
  Future<bool> amendTask({
    required String taskId,
    required Map<String, dynamic> updates,
    Map<String, dynamic>? oldValues,
    String? notes,
  }) async {
    try {
      final user = _currentUser;
      if (user == null || !user.isManager) return false;
      final now = DateTime.now();

      final updateData = Map<String, dynamic>.from(updates);
      updateData['updated_at'] = now.toIso8601String();

      // Try with optional columns, fall back without them
      try {
        updateData['last_updated_by'] = user.username;
        updateData['last_updated_at'] = now.toIso8601String();
        await client.from('tasks').update(updateData).eq('id', taskId);
      } catch (_) {
        final fallback = Map<String, dynamic>.from(updates);
        fallback['updated_at'] = now.toIso8601String();
        await client.from('tasks').update(fallback).eq('id', taskId);
      }

      // Record amendment history — non-blocking
      for (final entry in updates.entries) {
        final amendId = 'AMEND-${now.millisecondsSinceEpoch}-${entry.key}';
        try {
          await client.from('task_amendments').insert({
            'id': amendId,
            'task_id': taskId,
            'amendment_date': now.toIso8601String(),
            'amended_by': user.username,
            'amended_by_name': user.fullName,
            'field_changed': entry.key,
            'old_value': oldValues?[entry.key]?.toString(),
            'new_value': entry.value?.toString(),
            'notes': notes,
            'created_at': now.toIso8601String(),
          });
        } catch (_) {}
      }

      // Also log in task_audit_log — non-blocking
      _insertTaskAuditLog(
        taskId: taskId,
        action: 'amended',
        performedBy: user.username,
        performedByName: user.fullName,
        notes: notes ?? 'Task amended by manager',
      );

      return true;
    } catch (e) {
      return false;
    }
  }

  /// Get amendment history for a task
  Future<List<Map<String, dynamic>>> getTaskAmendments(String taskId) async {
    try {
      final response = await client
          .from('task_amendments')
          .select()
          .eq('task_id', taskId)
          .order('amendment_date', ascending: false);
      return List<Map<String, dynamic>>.from(response);
    } catch (e) {
      return [];
    }
  }

  // ─── MULTI-EKUB ASSIGNMENT ───────────────────────────────────────────────

  /// Save multi-ekub assignments for a task
  Future<void> saveTaskEkubAssignments(
    String taskId,
    List<Map<String, dynamic>> ekubAssignments,
  ) async {
    try {
      // Delete existing ekub assignments for this task
      await client.from('task_ekub_assignments').delete().eq('task_id', taskId);

      // Insert new ekub assignments
      final now = DateTime.now();
      for (final ea in ekubAssignments) {
        final id = 'TEA-${now.millisecondsSinceEpoch}-${ea['ekub_name']}';
        await client.from('task_ekub_assignments').insert({
          'id': id,
          'task_id': taskId,
          'ekub_name': ea['ekub_name'],
          'staff_usernames': ea['staff_usernames'] ?? [],
          'staff_names': ea['staff_names'] ?? [],
          'created_at': now.toIso8601String(),
          'updated_at': now.toIso8601String(),
        });
      }
    } catch (_) {}
  }

  /// Get multi-ekub assignments for a task
  Future<List<Map<String, dynamic>>> getTaskEkubAssignments(
    String taskId,
  ) async {
    try {
      final response = await client
          .from('task_ekub_assignments')
          .select()
          .eq('task_id', taskId)
          .order('created_at', ascending: true);
      return List<Map<String, dynamic>>.from(response);
    } catch (e) {
      return [];
    }
  }

  /// Create a task with multi-ekub support
  Future<bool> createTaskWithMultiEkub({
    required String title,
    required String taskType,
    required String description,
    required String priority,
    required DateTime startDatetime,
    required DateTime dueDatetime,
    required List<StaffUser> assignedEmployees,
    // Multi-ekub: list of {ekub_name, staff_usernames, staff_names}
    List<Map<String, dynamic>>? ekubAssignments,
    String? ekubName,
  }) async {
    try {
      final now = DateTime.now();
      final taskId =
          'TASK-${now.millisecondsSinceEpoch}-${(now.microsecond % 9999).toString().padLeft(4, '0')}';
      final bmUser = currentUser;
      final bmName = bmUser?.fullName ?? 'Branch Manager';
      final bmUsername = bmUser?.username ?? 'manager';

      // For multi-ekub, build a summary ekub_name
      String? summaryEkubName = ekubName;
      if (ekubAssignments != null && ekubAssignments.isNotEmpty) {
        summaryEkubName = ekubAssignments.map((e) => e['ekub_name']).join(', ');
      }

      // Insert task
      await client.from('tasks').insert({
        'id': taskId,
        'title': title,
        'task_type': taskType,
        'description': description,
        'priority': priority,
        'ekub_name': summaryEkubName,
        'start_datetime': startDatetime.toIso8601String(),
        'due_datetime': dueDatetime.toIso8601String(),
        'assigned_by': bmUsername,
        'assigned_by_name': bmName,
        'assigned_by_username': bmUsername,
        'status': 'Pending',
        'created_at': now.toIso8601String(),
        'updated_at': now.toIso8601String(),
      });

      // Save multi-ekub assignments if provided
      if (ekubAssignments != null && ekubAssignments.isNotEmpty) {
        await saveTaskEkubAssignments(taskId, ekubAssignments);
      }

      // Audit trail
      await _insertTaskAuditLog(
        taskId: taskId,
        action: 'created',
        performedBy: bmUsername,
        performedByName: bmName,
        notes:
            'Task created and assigned to ${assignedEmployees.map((e) => e.fullName).join(', ')}',
      );

      // Insert assignments and notifications for each employee
      for (final emp in assignedEmployees) {
        final assignmentId =
            'ASSIGN-${now.millisecondsSinceEpoch}-${emp.username}';
        await client.from('task_assignments').insert({
          'id': assignmentId,
          'task_id': taskId,
          'employee_username': emp.username,
          'employee_name': emp.fullName,
          'status': 'Pending',
          'assigned_at': now.toIso8601String(),
          'updated_at': now.toIso8601String(),
        });

        // Create notification for employee
        final notifId =
            'NOTIF-TASK-${now.millisecondsSinceEpoch}-${emp.username}';
        final ekubLine =
            (taskType == 'Ekub' &&
                summaryEkubName != null &&
                summaryEkubName.isNotEmpty)
            ? '\nEkub: $summaryEkubName'
            : '';
        final body =
            'Task Type: $taskType$ekubLine\nPriority: $priority\nDescription: $description\nAssigned By: $bmName\nDeadline: ${_fmtDtForNotif(dueDatetime)}';
        try {
          await client.from('notifications').insert({
            'id': notifId,
            'title': 'New Task Assigned: $title',
            'body': body,
            'type': 'task',
            'target_username': emp.username,
            'target_roles': ['staff'],
            'is_read': false,
            'created_at': now.toIso8601String(),
          });
        } catch (_) {}
      }

      return true;
    } catch (e) {
      return false;
    }
  }
}