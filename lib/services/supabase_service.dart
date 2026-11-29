import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/material.dart' show Color, Colors;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/services/aiIntegrations/chat_completion_service.dart';

class StaffUser {
  final String id;
  final String username;
  final String fullName;
  final String team;
  final String role;
  final String branch;

  /// True when logged in with the secondary password (restricted Rpt Details session)
  final bool isRestrictedSession;

  const StaffUser({
    required this.id,
    required this.username,
    required this.fullName,
    required this.team,
    required this.role,
    this.branch = 'Arsi Negele Branch',
    this.isRestrictedSession = false,
  });

  bool get isManager => role == 'manager';

  /// Director: all-branch access
  bool get isDirector => role == 'director';

  /// Super Admin (hussienh): full branch administrator
  bool get isSuperAdmin =>
      role == 'super_admin' || username.toUpperCase() == 'HUSSIENH';

  /// Area Manager: multi-branch access (Hawassa & Dilla Area)
  /// Identified by role='area_manager' OR username='habamb' (case-insensitive)
  bool get isAreaManager =>
      role == 'area_manager' || username.toUpperCase() == 'HABAMB';

  /// GIRDEG identification by username (case-insensitive) — spec §5
  bool get isGirdeg => username.toUpperCase() == 'GIRDEG';

  /// REDGIR identification by username (case-insensitive) — Dilla branch incremental deposit
  bool get isRedgir => username.toUpperCase() == 'REDGIR';

  /// BINMAR identification by username (case-insensitive) — Amaro Kele branch deposit exception
  bool get isBinmar => username.toUpperCase() == 'BINMAR';

  /// ASNWOR identification by username (case-insensitive) — Bulchana branch deposit exception
  bool get isAsnwor => username.toUpperCase() == 'ASNWOR';

  /// ASHADA identification by username (case-insensitive) — Wondo Basha branch deposit exception (fifth exception user)
  bool get isAshada => username.toUpperCase() == 'ASHADA';

  /// HAYTER identification by username (case-insensitive)
  bool get isHayter => username.toUpperCase() == 'HAYTER';

  /// Can create tasks: Branch Manager, Girdeg, or Hayter
  bool get canCreateTasks => isManager || isGirdeg || isHayter;

  /// Manager, Director, Area Manager, or Super Admin: can approve/edit/delete reports
  bool get isManagerOrDirector =>
      isManager || isDirector || isAreaManager || isSuperAdmin;

  factory StaffUser.fromJson(Map<String, dynamic> json) {
    return StaffUser(
      id: json['id']?.toString() ?? '',
      username: json['username']?.toString() ?? '',
      fullName: json['full_name']?.toString() ?? '',
      team: json['team']?.toString() ?? '',
      role: json['role']?.toString() ?? 'staff',
      branch: json['branch']?.toString() ?? 'Arsi Negele Branch',
      isRestrictedSession: json['is_restricted_session'] == true,
    );
  }

  /// Serialize for local persistence (SharedPreferences).
  /// NOTE: never contains the password.
  Map<String, dynamic> toJson() => {
    'id': id,
    'username': username,
    'full_name': fullName,
    'team': team,
    'role': role,
    'branch': branch,
    'is_restricted_session': isRestrictedSession,
  };
}

/// Helper class representing a branch filter for Supabase queries.
/// Used by [SupabaseService._getBranchFilter] to express the correct
/// branch scope for each user role.
class _BranchFilter {
  /// Filter type
  final _BranchFilterType type;

  /// Single branch name (used when type == single)
  final String? singleBranch;

  /// List of branch names (used when type == multiple)
  final List<String> branches;

  const _BranchFilter._({
    required this.type,
    this.singleBranch,
    this.branches = const [],
  });

  /// No branch filter — return all data (Director + All Branches)
  factory _BranchFilter.all() =>
      const _BranchFilter._(type: _BranchFilterType.all);

  /// Filter by a single branch
  factory _BranchFilter.single(String branch) =>
      _BranchFilter._(type: _BranchFilterType.single, singleBranch: branch);

  /// Filter by multiple branches (Area Manager + All Branches)
  factory _BranchFilter.multiple(List<String> branches) =>
      _BranchFilter._(type: _BranchFilterType.multiple, branches: branches);

  /// Return empty result — unauthorized or no assignments
  factory _BranchFilter.empty() =>
      const _BranchFilter._(type: _BranchFilterType.empty);

  bool get isAll => type == _BranchFilterType.all;
  bool get isSingle => type == _BranchFilterType.single;
  bool get isMultiple => type == _BranchFilterType.multiple;
  bool get isEmpty => type == _BranchFilterType.empty;
}

enum _BranchFilterType { all, single, multiple, empty }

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

  // In-memory only (never persisted): verified credential for server-side
  // authorization of Deposit Performance RPCs.
  String? _verifiedPassword;
  String? get verifiedPassword => _verifiedPassword;
  void setVerifiedPassword(String? value) => _verifiedPassword = value;

  // Director/Area Manager: selected branch override (null = all branches / no filter)
  String? _directorSelectedBranch;
  String? get directorSelectedBranch => _directorSelectedBranch;

  // Cache of active branch names loaded from Supabase (dynamic — no hard-coding)
  List<String> _cachedActiveBranches = [
    'Arsi Negele Branch',
    'Dilla Branch',
    'Amaro Kele Branch',
    'Bulchana Branch',
    'Wondo Basha Branch',
  ];

  /// All known branches in the system — kept for backward compatibility.
  /// Prefer [getActiveBranchNames] for fresh data.
  List<String> get allKnownBranches => List.unmodifiable(_cachedActiveBranches);

  // Cache of authorized branches for the current Area Manager (populated at login)
  List<String> _cachedAreaManagerBranches = [];

  /// Returns the authorized branches for the current Area Manager (from cache).
  /// Empty list means no assignments — never falls back to all branches.
  List<String> get areaManagerAuthorizedBranches =>
      List.unmodifiable(_cachedAreaManagerBranches);

  // Cache of exception usernames keyed by branch name
  final Map<String, String> _exceptionUserCache = {};

  /// Set the branch the director/area manager is currently viewing (null = all branches)
  void setDirectorBranch(String? branch) {
    _directorSelectedBranch = branch;
  }

  /// Effective branch for queries: director/area manager/super_admin uses selected branch or falls back to own branch
  String get _effectiveBranch {
    final user = _currentUser;
    if ((user?.isDirector == true ||
            user?.isAreaManager == true ||
            user?.isSuperAdmin == true) &&
        _directorSelectedBranch != null) {
      return _directorSelectedBranch!;
    }
    return user?.branch ?? 'Arsi Negele Branch';
  }

  /// Returns true when the current user is an Area Manager with "All Branches"
  /// selected (i.e., no specific branch chosen). In this state, queries must
  /// use `inFilter('branch', authorizedBranches)` instead of `eq('branch', x)`.
  bool get _isAreaManagerAllBranches {
    final user = _currentUser;
    return (user?.isAreaManager == true) && _directorSelectedBranch == null;
  }

  /// Returns true when the current user is a Director with "All Branches"
  /// selected. In this state, queries must NOT filter by branch at all.
  bool get _isDirectorAllBranches {
    final user = _currentUser;
    return (user?.isDirector == true) && _directorSelectedBranch == null;
  }

  /// Apply the correct branch filter to a Supabase query based on the current
  /// user's role and selected branch.
  ///
  /// - Director + All Branches: no branch filter (all application data)
  /// - Area Manager + All Branches: `inFilter('branch', authorizedBranches)`
  /// - Area Manager + specific branch: `eq('branch', branch)` only if authorized
  /// - super_admin: always Arsi Negele Branch
  /// - Manager / staff: their own branch
  ///
  /// Returns null if the query should return empty (e.g., unauthorized branch).
  Future<_BranchFilter> _getBranchFilter() async {
    final user = _currentUser;
    if (user == null) return _BranchFilter.empty();

    if (user.isSuperAdmin) {
      return _BranchFilter.single('Arsi Negele Branch');
    }

    if (user.isDirector) {
      if (_directorSelectedBranch != null) {
        return _BranchFilter.single(_directorSelectedBranch!);
      }
      return _BranchFilter.all(); // No branch filter
    }

    if (user.isAreaManager) {
      if (_directorSelectedBranch != null) {
        // Verify the selected branch is authorized
        final authorized = await getAuthorizedBranchesForCurrentUser();
        if (!authorized.contains(_directorSelectedBranch)) {
          return _BranchFilter.empty();
        }
        return _BranchFilter.single(_directorSelectedBranch!);
      }
      // All Branches = only authorized branches
      final authorized = await getAuthorizedBranchesForCurrentUser();
      if (authorized.isEmpty) return _BranchFilter.empty();
      return _BranchFilter.multiple(authorized);
    }

    // Manager / staff: own branch
    return _BranchFilter.single(user.branch);
  }

  /// Returns the list of branches the current user is authorized to access.
  ///
  /// - Director / super_admin → all active application branches
  /// - Area Manager → only their assigned branches (from area_manager_branches table)
  /// - Manager / staff → their own branch only
  ///
  /// This is the single source of truth for branch scope. Never falls back to
  /// all branches for an Area Manager — returns empty list if no assignments.
  Future<List<String>> getAuthorizedBranchesForCurrentUser() async {
    final user = _currentUser;
    if (user == null) return [];
    try {
      final result = await client.rpc(
        'get_authorized_branches_for_user',
        params: {'p_username': user.username, 'p_role': user.role},
      );
      final branches = (result as List)
          .map((r) => r['branch_name']?.toString() ?? '')
          .where((b) => b.isNotEmpty)
          .toList();
      // Cache area manager branches for UI selectors
      if (user.isAreaManager) {
        _cachedAreaManagerBranches = List.from(branches);
      }
      return branches;
    } catch (e) {
      debugPrint('getAuthorizedBranchesForCurrentUser error: $e');
      // Fallback: for area manager use cached; for director use all known
      if (user.isAreaManager) {
        if (_cachedAreaManagerBranches.isNotEmpty) {
          return List.from(_cachedAreaManagerBranches);
        }
        // Direct DB fallback
        try {
          final resp = await client
              .from('area_manager_branches')
              .select('branch_name')
              .eq('area_manager_username', user.username.toUpperCase());
          final list = (resp as List)
              .map((r) => r['branch_name']?.toString() ?? '')
              .where((b) => b.isNotEmpty)
              .toList();
          _cachedAreaManagerBranches = list;
          return list;
        } catch (_) {
          return _cachedAreaManagerBranches;
        }
      }
      if (user.isDirector || user.isSuperAdmin) {
        return List.from(_cachedActiveBranches);
      }
      return [user.branch];
    }
  }

  /// Returns branches to show in the branch selector for the current user.
  ///
  /// - Director → all application branches
  /// - Area Manager → only their assigned branches
  /// - Others → their own branch
  ///
  /// The returned list does NOT include 'All Branches' — callers prepend it.
  Future<List<String>> getBranchSelectorOptions() async {
    return getAuthorizedBranchesForCurrentUser();
  }

  // Active session token for single-session enforcement
  String? _sessionToken;
  String? get sessionToken => _sessionToken;

  // Realtime subscription for session invalidation
  RealtimeChannel? _sessionChannel;

  // Callback invoked when this session is invalidated by another login
  void Function()? onSessionInvalidated;

  // Flag: was this session invalidated by another device? Used to show security message on login screen.
  bool sessionWasInvalidated = false;

  // ─── PERSISTENCE (Remember Me) ───────────────────────────────────────────
  // Keys used in SharedPreferences for the "Remember Me" flow. Passwords
  // are NEVER persisted — only the StaffUser record and the session token.
  static const String _prefsKeyUser = 'auth.user_json';
  static const String _prefsKeySessionToken = 'auth.session_token';
  static const String _prefsKeyRememberMe = 'auth.remember_me';

  /// True if the user last logged in with "Remember Me" checked and we
  /// therefore have a persisted session to restore. Reflects the last
  /// known value; refreshed by [restoreSession].
  bool _rememberMeEnabled = false;
  bool get rememberMeEnabled => _rememberMeEnabled;

  /// Write the current in-memory session to SharedPreferences so it
  /// survives app restarts. Called on successful login when the user
  /// opts in to "Remember Me".
  Future<void> _persistSession() async {
    try {
      final user = _currentUser;
      final token = _sessionToken;
      if (user == null || token == null) return;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefsKeyUser, jsonEncode(user.toJson()));
      await prefs.setString(_prefsKeySessionToken, token);
      await prefs.setBool(_prefsKeyRememberMe, true);
    } catch (e) {
      debugPrint('SupabaseService._persistSession error: $e');
    }
  }

  /// Wipe any persisted session. Called on logout and on session
  /// invalidation so the next launch goes straight to the login screen.
  Future<void> _clearPersistedSession() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_prefsKeyUser);
      await prefs.remove(_prefsKeySessionToken);
      await prefs.remove(_prefsKeyRememberMe);
      _rememberMeEnabled = false;
    } catch (e) {
      debugPrint('SupabaseService._clearPersistedSession error: $e');
    }
  }

  /// Attempt to restore a previously persisted "Remember Me" session.
  /// Safe to call before Supabase is initialized (will simply be a no-op
  /// in that case). Verifies the persisted session token still matches
  /// the server-side `active_sessions` row so a session invalidated by
  /// another device does not silently reappear.
  ///
  /// Returns true if a session was restored, false otherwise.
  Future<bool> restoreSession() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final remembered = prefs.getBool(_prefsKeyRememberMe) ?? false;
      _rememberMeEnabled = remembered;
      if (!remembered) return false;

      final userJson = prefs.getString(_prefsKeyUser);
      final token = prefs.getString(_prefsKeySessionToken);
      if (userJson == null ||
          userJson.isEmpty ||
          token == null ||
          token.isEmpty) {
        await _clearPersistedSession();
        return false;
      }

      final decoded = jsonDecode(userJson);
      if (decoded is! Map<String, dynamic>) {
        await _clearPersistedSession();
        return false;
      }

      final restoredUser = StaffUser.fromJson(decoded);

      // If Supabase is up, verify the token is still the active one for
      // this user. If another device logged in since, invalidate locally.
      if (_initialized) {
        try {
          final result = await client
              .from('active_sessions')
              .select('session_token')
              .eq('user_id', restoredUser.id)
              .maybeSingle();
          final activeToken = result?['session_token']?.toString() ?? '';
          if (activeToken.isEmpty || activeToken != token) {
            debugPrint(
              'SupabaseService.restoreSession: server token mismatch — '
              'clearing persisted session',
            );
            await _clearPersistedSession();
            return false;
          }
        } catch (e) {
          // Network / RLS error — keep the persisted session and let the
          // realtime channel below catch invalidation once online.
          debugPrint(
            'SupabaseService.restoreSession: token verify failed '
            '(offline?), continuing with cached session: $e',
          );
        }
      }

      _currentUser = restoredUser;
      _sessionToken = token;
      _startSessionMonitoring(restoredUser.id, token);
      debugPrint(
        'SupabaseService.restoreSession: restored session for '
        '${restoredUser.username} (${restoredUser.role})',
      );
      return true;
    } catch (e) {
      debugPrint('SupabaseService.restoreSession error: $e');
      return false;
    }
  }

  static Future<void> initialize() async {
    if (supabaseUrl.isEmpty || supabaseAnonKey.isEmpty) {
      debugPrint(
        'Warning: SUPABASE_URL or SUPABASE_ANON_KEY is not configured. '
        'App will run in offline mode.',
      );
      return; // Do not throw — allow app to launch and show login screen
    }
    await Supabase.initialize(url: supabaseUrl, anonKey: supabaseAnonKey);
    _initialized = true;
  }

  static bool _initialized = false;
  static bool get isInitialized => _initialized;

  SupabaseClient? get clientOrNull {
    if (!_initialized) return null;
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  SupabaseClient get client {
    if (!_initialized) {
      throw StateError(
        'SupabaseService is not initialized. '
        'Check your SUPABASE_URL and SUPABASE_ANON_KEY configuration.',
      );
    }
    return Supabase.instance.client;
  }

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
  // Team A (TL: Binalf Maru Dejene / BINMAR)
  static const List<String> _amaroKeleTeamAOrder = [
    'BINMAR', // Binalf Maru Dejene — Team Leader
    'ESAAGE', // Esrael Ageze Andeba
    'ABDAMA', // Abdo Aman Geleto
    'MELDAY', // Melkamu Daye Dadi
    'AYELEM', // Ayele Alemayehu Mati
    'MELSHU', // Melka Shumi Katur
    'AMTES', // Amare Tesfaye Areru
  ];

  // Team B (TL: Desalegn Lemma Feisa / DESLEM)
  static const List<String> _amaroKeleTeamBOrder = [
    'DESLEM', // Desalegn Lemma Feisa — Team Leader
    'DEYDEJ', // Dayamu Deju Derza
    'AHMDAR', // Ahemed Daryos Buchillo
    'MARSHO', // Marta Shoke Yanda
    'TAMESH', // Tamirat Eshine Gelo
    'TEMTEN', // Temelash Tenbele Tekara
  ];

  // ─── BULCHANA BRANCH FIXED EMPLOYEE ORDER ────────────────────────────────
  // Team A: first 7 employees
  static const List<String> _bulchanaTeamAOrder = [
    'ASNWOR', // Asnaku Worku Bdada
    'MEDHAI', // Medhanit Haile Gizaw
    'MEKRED', // Mekiyu Redi Siraj
    'GUYEDA', // Guye Edaso Gudiso
    'DEJHUN', // Dejene Hunde
    'BESALI', // Beshir Aliyi
  ];

  // Team B: remaining 8 employees
  static const List<String> _bulchanaTeamBOrder = [
    'TAMHAL', // Tamene Haliso Lorato
    'GIZHAI', // Gizachew Hailu Muleta
    'TEMTES', // Temesgen Tesema Gemede
    'ABDHAJ', // Abdurehim Haji Tufa
    'WORGEM', // Worke Gemechu
    'ABDUSM', // Abduljebar Usman
    'ENSHUS', // Ensa Hussen Kasiro
    'LEGNIG', // Legese Nigussie
  ];

  // ─── AUTH ────────────────────────────────────────────────────────────────

  /// Generate a cryptographically random session token
  String _generateSessionToken() {
    final rand = Random.secure();
    final bytes = List<int>.generate(32, (_) => rand.nextInt(256));
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  /// Login with username + password — case-insensitive username matching (spec §13).
  /// When [rememberMe] is true, the resulting session (user record + session
  /// token, never the password) is persisted to SharedPreferences so a later
  /// call to [restoreSession] can bring the user straight back to the app.
  Future<StaffUser?> login(
    String username,
    String password, {
    bool rememberMe = false,
  }) async {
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
          .select(
            'id, username, full_name, team, role, branch, secondary_password',
          )
          .eq('id', userRow['id'])
          .eq('password_hash', password.trim())
          .maybeSingle();

      // Check if this is a secondary password login (restricted session)
      bool isRestrictedSession = false;
      Map<String, dynamic>? mergedData;

      if (pwCheck == null) {
        // Primary password failed — check secondary password for managers
        final roleNorm = userRow['role']?.toString() ?? '';
        if (roleNorm == 'manager') {
          final secCheck = await client
              .from('staff_users')
              .select(
                'id, username, full_name, team, role, branch, secondary_password',
              )
              .eq('id', userRow['id'])
              .eq('secondary_password', password.trim())
              .maybeSingle();
          if (secCheck == null) return null;
          isRestrictedSession = true;
          mergedData = Map<String, dynamic>.from(secCheck);
        } else {
          return null;
        }
      } else {
        mergedData = Map<String, dynamic>.from(pwCheck);
      }

      // Merge branch from the initial query if mergedData doesn't include it
      if ((mergedData['branch'] == null ||
          mergedData['branch'].toString().isEmpty)) {
        mergedData['branch'] =
            userRow['branch']?.toString() ?? 'Arsi Negele Branch';
      }
      mergedData['is_restricted_session'] = isRestrictedSession;

      _currentUser = StaffUser.fromJson(mergedData);
      _verifiedPassword = password.trim();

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

      // Refresh dynamic branch list and exception user cache on login
      // (fire-and-forget — don't block login)
      // ignore: discarded_futures
      getActiveBranchNames();
      // ignore: discarded_futures
      getBranchExceptionUsername(_currentUser!.branch);
      // For Area Manager: pre-cache their authorized branches at login
      if (_currentUser!.isAreaManager) {
        // ignore: discarded_futures
        getAuthorizedBranchesForCurrentUser();
      }

      // Persist "Remember Me" if the user opted in; otherwise clear any
      // stale persisted session from a previous login so it doesn't leak
      // across users.
      if (rememberMe) {
        await _persistSession();
        _rememberMeEnabled = true;
      } else {
        await _clearPersistedSession();
      }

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
    // Persisted "Remember Me" is no longer valid — drop it so the next
    // launch goes to the login screen instead of bouncing back in.
    // Fire-and-forget: don't block the callback.
    // ignore: discarded_futures
    _clearPersistedSession();
    onSessionInvalidated?.call();
  }

  void logout() {
    final userId = _currentUser?.id;
    _currentUser = null;
    _verifiedPassword = null;
    _sessionToken = null;
    _sessionChannel?.unsubscribe();
    _sessionChannel = null;
    // Explicit logout must also clear the persisted "Remember Me" record.
    // ignore: discarded_futures
    _clearPersistedSession();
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

  // ─── DUPLICATE ACTIVITY VALIDATION ──────────────────────────────────────

  /// Canonical activity type names used for validation-period lookup.
  /// The DB function normalises raw names (e.g. "A-Birr Pro Recruitment" →
  /// "A-Birr Recruitment") so we only need the canonical set here.
  static const Map<String, int> _activityValidationDays = {
    'Cash Collection': 1,
    'Account Opening': 365,
    'A-Birr Recruitment': 90,
    'A-Birr Activation': 90,
    'Card Recruitment': 90,
    'Card Activation': 90,
    'Biller Recruitment': 365,
    'Biller Activation': 30,
    'Agent Activation': 30,
    'POS': 30,
  };

  /// Normalise an activity type name on the Dart side (mirrors the DB function).
  /// This ensures the correct validation period is used even when raw names
  /// like "A-Birr Pro Recruitment" are passed in.
  static String _normalizeActivityType(String raw) {
    switch (raw.trim().toLowerCase()) {
      case 'a-birr pro recruitment':
      case 'a-birr recruitment':
        return 'A-Birr Recruitment';
      case 'a-birr pro activation':
      case 'a-birr activation':
        return 'A-Birr Activation';
      case 'atm card recruitment':
      case 'card recruitment':
        return 'Card Recruitment';
      case 'atm card activation':
      case 'card activation':
        return 'Card Activation';
      case 'cash collection':
        return 'Cash Collection';
      case 'account opening':
      case 'customer base':
      case 'c/base':
        return 'Account Opening';
      case 'biller recruitment':
        return 'Biller Recruitment';
      case 'biller activation':
        return 'Biller Activation';
      case 'agent activation':
        return 'Agent Activation';
      case 'pos':
      case 'pos activation':
        return 'POS';
      default:
        return raw.trim();
    }
  }

  /// Check branch-wide duplicate for a single activity detail at submit time.
  ///
  /// [activityType]   – raw or canonical activity name (normalised internally)
  /// [activityDetail] – the specific identifier (account no, phone no, etc.)
  /// [excludeId]      – UUID of the existing record to skip when editing;
  ///                    pass null for new submissions
  ///
  /// Returns null if OK to proceed, or a 'DUPLICATE:<name>' string if rejected.
  Future<String?> checkBranchDuplicate({
    required String activityType,
    required String activityDetail,
    required String username,
    required String employeeName,
    required String branch,
    required DateTime submissionDate,
    String? excludeId,
  }) async {
    try {
      final canonicalType = _normalizeActivityType(activityType);
      final validationDays = _activityValidationDays[canonicalType] ?? 1;
      final expiresAt = submissionDate.add(Duration(days: validationDays));

      final params = <String, dynamic>{
        'p_branch': branch,
        'p_activity_type': activityType,
        'p_activity_detail': activityDetail.trim().toLowerCase(),
        'p_username': username.toUpperCase(),
        'p_employee_name': employeeName,
        'p_submission_date':
            '${submissionDate.year}-${submissionDate.month.toString().padLeft(2, '0')}-${submissionDate.day.toString().padLeft(2, '0')}',
        'p_expires_at': expiresAt.toIso8601String(),
        'p_exclude_id': excludeId,
      };

      final result = await client.rpc(
        'check_and_register_branch_activity_detail',
        params: params,
      );

      if (result != null && result.toString().startsWith('DUPLICATE:')) {
        return result.toString();
      }
      return null;
    } catch (e) {
      debugPrint('checkBranchDuplicate error: $e');
      return null;
    }
  }

  /// Validate all activity details in a report for branch-wide duplicates.
  /// Called immediately before finalising a submission.
  ///
  /// [excludeId] – pass the existing record's UUID when editing so the
  ///               current record is not flagged as its own duplicate.
  ///
  /// Returns a list of human-readable rejection messages (empty = no duplicates).
  Future<List<String>> validateBranchDuplicates({
    required Map<String, dynamic> reportData,
    required String branch,
    required String username,
    required String employeeName,
    required DateTime submissionDate,
    String? excludeId,
  }) async {
    final errors = <String>[];

    // ── helper ────────────────────────────────────────────────────────────
    Future<void> checkList(
      String reportKey,
      String activityType,
      String activityLabel,
    ) async {
      final list = reportData[reportKey];
      if (list == null || list is! List || list.isEmpty) return;
      for (final item in list) {
        final detail = item.toString().trim();
        if (detail.isEmpty) continue;
        final err = await checkBranchDuplicate(
          activityType: activityType,
          activityDetail: detail,
          username: username,
          employeeName: employeeName,
          branch: branch,
          submissionDate: submissionDate,
          excludeId: excludeId,
        );
        if (err != null) {
          // Build a specific message identifying exactly which detail is duplicated
          errors.add(
            'Duplicate Activity Report Detail detected:\n'
            '  Activity: $activityLabel\n'
            '  Detail: $detail\n'
            '  (This detail has already been submitted by another employee in this branch.)',
          );
        }
      }
    }
    // ─────────────────────────────────────────────────────────────────────

    // Cash Collection — same calendar day
    await checkList(
      'cash_collection_account_numbers',
      'Cash Collection',
      'Cash Collection',
    );

    // Account Opening / Customer Base — 1 year
    await checkList(
      'customer_base_details',
      'Account Opening',
      'Account Opening / Customer Base',
    );

    // A-Birr Recruitment — 3 months
    await checkList(
      'a_birr_recruitment_details',
      'A-Birr Recruitment',
      'A-Birr Recruitment',
    );

    // A-Birr Activation — 3 months
    await checkList(
      'a_birr_activation_details',
      'A-Birr Activation',
      'A-Birr Activation',
    );

    // Card Recruitment — 3 months
    await checkList(
      'card_recruitment_details',
      'Card Recruitment',
      'Card Recruitment',
    );

    // Card Activation — 3 months
    await checkList(
      'card_activation_details',
      'Card Activation',
      'Card Activation',
    );

    // Biller Recruitment — 1 year
    await checkList(
      'biller_recruitment_details',
      'Biller Recruitment',
      'Biller Recruitment',
    );

    // Biller Activation — 1 month
    await checkList(
      'biller_activation_details',
      'Biller Activation',
      'Biller Activation',
    );

    // Agent Activation — 1 month
    await checkList(
      'agent_activation_details',
      'Agent Activation',
      'Agent Activation',
    );

    return errors;
  }

  // ─── MY REQUEST ──────────────────────────────────────────────────────────

  /// Normalize role to 'staff' or 'manager' for storage
  String _normalizeRequesterRole(StaffUser user) {
    if (user.isAreaManager) return 'area_manager';
    if (user.isManager) return 'manager';
    return 'staff';
  }

  /// Submit a new request (employee or branch manager only).
  /// Area Managers do NOT submit requests — they review only.
  /// Employee requests route to: Branch Manager + Area Manager.
  /// Branch Manager requests route to: Area Manager only.
  /// Returns null on success, or an error message string on failure.
  Future<String?> submitRequestWithError({
    required String requestCategory,
    required String requestDetails,
    String? routedToManager,
  }) async {
    try {
      final user = _currentUser;
      if (user == null) return 'Not logged in. Please log in and try again.';
      final now = DateTime.now();
      final roleNormalized = _normalizeRequesterRole(user);

      // Determine routing:
      // - Employee (staff): routed_to_manager = their BM username, routed_to_area_manager = HABAMB
      // - Branch Manager (manager): routed_to_manager = null, routed_to_area_manager = HABAMB
      String? bmUsername = routedToManager;
      if (roleNormalized == 'manager') {
        // BM requests go only to Area Manager
        bmUsername = null;
      } else if (roleNormalized == 'staff' &&
          (bmUsername == null || bmUsername.isEmpty)) {
        // Try to fetch BM username if not provided
        bmUsername = await getBranchManagerUsername(user.branch);
      }

      await client.from('staff_requests').insert({
        'requester_username': user.username.toUpperCase(),
        'requester_name': user.fullName.isNotEmpty
            ? user.fullName
            : user.username,
        'requester_role': roleNormalized,
        'branch': user.branch,
        'request_category': requestCategory,
        'request_details': requestDetails,
        'routed_to_manager': bmUsername,
        'routed_to_area_manager': 'HABAMB',
        'status': 'Submitted',
        'created_at': now.toIso8601String(),
        'updated_at': now.toIso8601String(),
      });
      return null; // success
    } catch (e) {
      debugPrint('submitRequest error: $e');
      final msg = e.toString();
      if (msg.contains('violates') || msg.contains('constraint')) {
        return 'Submission failed: a required field is missing or invalid.';
      }
      if (msg.contains('permission') ||
          msg.contains('policy') ||
          msg.contains('RLS')) {
        return 'Permission denied. Please contact your administrator.';
      }
      if (msg.contains('network') ||
          msg.contains('connection') ||
          msg.contains('SocketException')) {
        return 'Network error. Please check your connection and try again.';
      }
      return 'Submission failed: $msg';
    }
  }

  /// Legacy wrapper — kept for backward compatibility
  Future<bool> submitRequest({
    required String requestCategory,
    required String requestDetails,
    String? routedToManager,
  }) async {
    final err = await submitRequestWithError(
      requestCategory: requestCategory,
      requestDetails: requestDetails,
      routedToManager: routedToManager,
    );
    return err == null;
  }

  /// Submit a new request with optional file attachment.
  /// Returns null on success, or an error message string on failure.
  Future<String?> submitRequestWithFile({
    required String requestCategory,
    required String requestDetails,
    String? routedToManager,
    String? filePath,
    String? fileName,
    int? fileSize,
    String? fileType,
  }) async {
    try {
      final user = _currentUser;
      if (user == null) return 'Not logged in. Please log in and try again.';
      final now = DateTime.now();
      final roleNormalized = _normalizeRequesterRole(user);

      String? bmUsername = routedToManager;
      if (roleNormalized == 'manager') {
        bmUsername = null;
      } else if (roleNormalized == 'staff' &&
          (bmUsername == null || bmUsername.isEmpty)) {
        bmUsername = await getBranchManagerUsername(user.branch);
      }

      await client.from('staff_requests').insert({
        'requester_username': user.username.toUpperCase(),
        'requester_name': user.fullName.isNotEmpty
            ? user.fullName
            : user.username,
        'requester_role': roleNormalized,
        'branch': user.branch,
        'request_category': requestCategory,
        'request_details': requestDetails,
        'routed_to_manager': bmUsername,
        'routed_to_area_manager': 'HABAMB',
        'status': 'Submitted',
        'file_path': filePath,
        'file_name': fileName,
        'file_size': fileSize,
        'file_type': fileType,
        'created_at': now.toIso8601String(),
        'updated_at': now.toIso8601String(),
      });
      return null;
    } catch (e) {
      debugPrint('submitRequestWithFile error: $e');
      final msg = e.toString();
      if (msg.contains('violates') || msg.contains('constraint')) {
        return 'Submission failed: a required field is missing or invalid.';
      }
      if (msg.contains('permission') ||
          msg.contains('policy') ||
          msg.contains('RLS')) {
        return 'Permission denied. Please contact your administrator.';
      }
      return 'Submission failed: $msg';
    }
  }

  /// Upload a file to the employee-requests storage bucket.
  /// Returns a map with 'path' key on success, or null on failure.
  Future<Map<String, String>?> uploadRequestFile({
    required Uint8List fileBytes,
    required String fileName,
    required String fileExtension,
  }) async {
    try {
      final user = _currentUser;
      if (user == null) return null;
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final safeName = fileName.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
      final path = '${user.username.toUpperCase()}/$timestamp/$safeName';

      await client.storage
          .from('employee-requests')
          .uploadBinary(
            path,
            fileBytes,
            fileOptions: FileOptions(
              contentType: _mimeTypeForExtension(fileExtension),
              upsert: false,
            ),
          );
      return {'path': path};
    } catch (e) {
      debugPrint('uploadRequestFile error: $e');
      return null;
    }
  }

  /// Get a signed URL for a request file (valid for 1 hour).
  Future<String?> getRequestFileSignedUrl(String filePath) async {
    try {
      final response = await client.storage
          .from('employee-requests')
          .createSignedUrl(filePath, 3600);
      return response;
    } catch (e) {
      debugPrint('getRequestFileSignedUrl error: $e');
      return null;
    }
  }

  String _mimeTypeForExtension(String ext) {
    switch (ext.toLowerCase()) {
      case 'jpg':
      case 'jpeg':
        return 'image/jpeg';
      case 'png':
        return 'image/png';
      case 'pdf':
        return 'application/pdf';
      case 'doc':
        return 'application/msword';
      case 'docx':
        return 'application/vnd.openxmlformats-officedocument.wordprocessingml.document';
      case 'xls':
        return 'application/vnd.ms-excel';
      case 'xlsx':
        return 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
      default:
        return 'application/octet-stream';
    }
  }

  /// Get requests submitted by the current user (own requests only)
  Future<List<Map<String, dynamic>>> getMyRequests() async {
    try {
      final user = _currentUser;
      if (user == null) return [];
      final response = await client
          .from('staff_requests')
          .select()
          .ilike('requester_username', user.username)
          .order('created_at', ascending: false);
      return List<Map<String, dynamic>>.from(response);
    } catch (e) {
      debugPrint('getMyRequests error: $e');
      return [];
    }
  }

  /// Get employee requests for the branch manager's branch (inbox).
  /// Shows requests from employees (role='staff') in the same branch only.
  /// Branch Managers cannot see other BM requests — only employee requests from their branch.
  Future<List<Map<String, dynamic>>> getBranchEmployeeRequests() async {
    try {
      final user = _currentUser;
      if (user == null || (!user.isManager && !user.isSuperAdmin)) return [];
      final response = await client
          .from('staff_requests')
          .select()
          .eq('branch', user.branch)
          .eq('requester_role', 'staff')
          .order('created_at', ascending: false);
      return List<Map<String, dynamic>>.from(response);
    } catch (e) {
      debugPrint('getBranchEmployeeRequests error: $e');
      return [];
    }
  }

  /// Get ALL requests for the area manager (habamb):
  /// - All employee requests from all branches in the area
  /// - All branch manager requests from all branches in the area
  /// Supports optional branch filter.
  Future<List<Map<String, dynamic>>> getAreaManagerRequests({
    String? branch,
    String? requestCategory,
    String? status,
    String? fromDate,
    String? toDate,
  }) async {
    try {
      final user = _currentUser;
      if (user == null) return [];

      var query = client
          .from('staff_requests')
          .select()
          .inFilter('branch', _cachedActiveBranches);

      if (branch != null && branch.isNotEmpty) {
        query = query.eq('branch', branch);
      }
      if (requestCategory != null && requestCategory.isNotEmpty) {
        query = query.eq('request_category', requestCategory);
      }
      if (status != null && status.isNotEmpty) {
        query = query.eq('status', status);
      }
      if (fromDate != null && fromDate.isNotEmpty) {
        query = query.gte('created_at', fromDate);
      }
      if (toDate != null && toDate.isNotEmpty) {
        query = query.lte('created_at', toDate);
      }

      final response = await query.order('created_at', ascending: false);
      return List<Map<String, dynamic>>.from(response);
    } catch (e) {
      debugPrint('getAreaManagerRequests error: $e');
      return [];
    }
  }

  /// Respond to a request (branch manager or area manager).
  /// Saves response text, responder name, role, and timestamp.
  /// Never overwrites an existing response — both BM and AM responses are preserved.
  Future<String?> respondToRequest({
    required String requestId,
    required String responseText,
    required String newStatus,
    required bool isAreaManagerResponding,
  }) async {
    try {
      final user = _currentUser;
      if (user == null) return 'Not logged in.';
      final now = DateTime.now().toIso8601String();
      final updates = <String, dynamic>{'status': newStatus, 'updated_at': now};
      if (isAreaManagerResponding) {
        // Area manager response — never overwrite BM response
        updates['area_manager_response'] = responseText;
        updates['area_manager_response_by'] = user.fullName.isNotEmpty
            ? user.fullName
            : user.username;
        updates['area_manager_response_at'] = now;
        if (responseText.isNotEmpty) {
          updates['area_manager_note'] = responseText;
        }
      } else {
        // Branch manager response — never overwrite AM response
        updates['manager_response'] = responseText;
        updates['manager_response_by'] = user.fullName.isNotEmpty
            ? user.fullName
            : user.username;
        updates['manager_response_at'] = now;
        if (responseText.isNotEmpty) updates['manager_note'] = responseText;
      }
      await client.from('staff_requests').update(updates).eq('id', requestId);
      return null; // success
    } catch (e) {
      debugPrint('respondToRequest error: $e');
      return 'Failed to save response: ${e.toString()}';
    }
  }

  /// Update request status (branch manager or area manager) — legacy method
  Future<bool> updateRequestStatus({
    required String requestId,
    required String newStatus,
    String? note,
    bool isAreaManager = false,
  }) async {
    try {
      final user = _currentUser;
      if (user == null) return false;
      final now = DateTime.now();
      final updates = <String, dynamic>{
        'status': newStatus,
        'updated_at': now.toIso8601String(),
      };
      if (note != null && note.isNotEmpty) {
        if (isAreaManager) {
          updates['area_manager_note'] = note;
          updates['area_manager_response'] = note;
          updates['area_manager_response_by'] = user.fullName.isNotEmpty
              ? user.fullName
              : user.username;
          updates['area_manager_response_at'] = now.toIso8601String();
        } else {
          updates['manager_note'] = note;
          updates['manager_response'] = note;
          updates['manager_response_by'] = user.fullName.isNotEmpty
              ? user.fullName
              : user.username;
          updates['manager_response_at'] = now.toIso8601String();
        }
      }
      await client.from('staff_requests').update(updates).eq('id', requestId);
      return true;
    } catch (e) {
      debugPrint('updateRequestStatus error: $e');
      return false;
    }
  }

  /// Get branch manager username for a given branch
  Future<String?> getBranchManagerUsername(String branch) async {
    try {
      final response = await client
          .from('staff_users')
          .select('username')
          .eq('branch', branch)
          .eq('role', 'manager')
          .eq('is_active', true)
          .maybeSingle();
      return response?['username']?.toString();
    } catch (e) {
      return null;
    }
  }

  // ─── LOAN REQUESTS ──────────────────────────────────────────────────────────

  /// Submit a new loan request.
  Future<String?> submitLoanRequest({
    required String loanType,
    required double loanAmount,
    String? requestDetails,
    String? guarantor,
    double? monthlyRepaymentAmount,
    String? filePath,
    String? fileName,
    int? fileSize,
    String? fileType,
  }) async {
    try {
      final user = _currentUser;
      if (user == null) return 'Not logged in.';
      final managerUsername = await getBranchManagerUsername(user.branch);
      final now = DateTime.now();
      await client.from('loan_requests').insert({
        'requester_username': user.username.toUpperCase(),
        'requester_name': user.fullName.isNotEmpty
            ? user.fullName
            : user.username,
        'staff_id': user.username.toUpperCase(),
        'branch': user.branch,
        'loan_type': loanType,
        'loan_amount': loanAmount,
        'request_details': requestDetails,
        'guarantor': guarantor,
        'monthly_repayment_amount': monthlyRepaymentAmount,
        'file_path': filePath,
        'file_name': fileName,
        'file_size': fileSize,
        'file_type': fileType,
        'routed_to_manager': managerUsername,
        'status': 'Pending',
        'created_at': now.toIso8601String(),
        'updated_at': now.toIso8601String(),
      });
      return null;
    } catch (e) {
      debugPrint('submitLoanRequest error: $e');
      return 'Failed to submit loan request: ${e.toString()}';
    }
  }

  /// Get loan requests submitted by the current user.
  Future<List<Map<String, dynamic>>> getMyLoanRequests() async {
    try {
      final user = _currentUser;
      if (user == null) return [];
      final response = await client
          .from('loan_requests')
          .select()
          .ilike('requester_username', user.username)
          .order('created_at', ascending: false);
      return List<Map<String, dynamic>>.from(response);
    } catch (e) {
      debugPrint('getMyLoanRequests error: $e');
      return [];
    }
  }

  /// Get loan requests for the branch manager's branch.
  Future<List<Map<String, dynamic>>> getBranchLoanRequests({
    String? statusFilter,
    String? loanTypeFilter,
    String? employeeFilter,
    DateTime? fromDate,
    DateTime? toDate,
  }) async {
    try {
      final user = _currentUser;
      if (user == null || (!user.isManager && !user.isSuperAdmin)) return [];
      var query = client
          .from('loan_requests')
          .select()
          .eq('branch', user.branch);
      if (statusFilter != null && statusFilter.isNotEmpty) {
        query = query.eq('status', statusFilter);
      }
      if (loanTypeFilter != null && loanTypeFilter.isNotEmpty) {
        query = query.eq('loan_type', loanTypeFilter);
      }
      if (employeeFilter != null && employeeFilter.isNotEmpty) {
        query = query.ilike('requester_username', '%$employeeFilter%');
      }
      if (fromDate != null) {
        query = query.gte('created_at', fromDate.toIso8601String());
      }
      if (toDate != null) {
        final endOfDay = DateTime(
          toDate.year,
          toDate.month,
          toDate.day,
          23,
          59,
          59,
        );
        query = query.lte('created_at', endOfDay.toIso8601String());
      }
      final response = await query.order('created_at', ascending: false);
      return List<Map<String, dynamic>>.from(response);
    } catch (e) {
      debugPrint('getBranchLoanRequests error: $e');
      return [];
    }
  }

  /// Manager approves or rejects a loan request.
  Future<String?> decideLoanRequest({
    required String requestId,
    required String decision, // 'Approved' or 'Rejected'
    String? rejectionReason,
  }) async {
    try {
      final user = _currentUser;
      if (user == null) return 'Not logged in.';
      if (decision == 'Rejected' &&
          (rejectionReason == null || rejectionReason.trim().isEmpty)) {
        return 'Rejection reason is required.';
      }
      final now = DateTime.now();
      await client
          .from('loan_requests')
          .update({
            'status': decision,
            'manager_decision_by': user.fullName.isNotEmpty
                ? user.fullName
                : user.username,
            'manager_decision_at': now.toIso8601String(),
            'rejection_reason': rejectionReason?.trim(),
            'updated_at': now.toIso8601String(),
          })
          .eq('id', requestId);
      return null;
    } catch (e) {
      debugPrint('decideLoanRequest error: $e');
      return 'Failed to save decision: ${e.toString()}';
    }
  }

  // ─── LEAVE REQUESTS ─────────────────────────────────────────────────────────

  /// Submit a new leave request.
  Future<String?> submitLeaveRequest({
    required DateTime fromDate,
    required DateTime toDate,
    required int totalLeaveDays,
    String? requestDetails,
    String? filePath,
    String? fileName,
    int? fileSize,
    String? fileType,
  }) async {
    try {
      final user = _currentUser;
      if (user == null) return 'Not logged in.';
      final managerUsername = await getBranchManagerUsername(user.branch);
      final now = DateTime.now();
      await client.from('leave_requests').insert({
        'requester_username': user.username.toUpperCase(),
        'requester_name': user.fullName.isNotEmpty
            ? user.fullName
            : user.username,
        'staff_id': user.username.toUpperCase(),
        'branch': user.branch,
        'from_date':
            '${fromDate.year}-${fromDate.month.toString().padLeft(2, '0')}-${fromDate.day.toString().padLeft(2, '0')}',
        'to_date':
            '${toDate.year}-${toDate.month.toString().padLeft(2, '0')}-${toDate.day.toString().padLeft(2, '0')}',
        'total_leave_days': totalLeaveDays,
        'request_details': requestDetails,
        'file_path': filePath,
        'file_name': fileName,
        'file_size': fileSize,
        'file_type': fileType,
        'routed_to_manager': managerUsername,
        'status': 'Pending',
        'created_at': now.toIso8601String(),
        'updated_at': now.toIso8601String(),
      });
      return null;
    } catch (e) {
      debugPrint('submitLeaveRequest error: $e');
      return 'Failed to submit leave request: ${e.toString()}';
    }
  }

  /// Get leave requests submitted by the current user.
  Future<List<Map<String, dynamic>>> getMyLeaveRequests() async {
    try {
      final user = _currentUser;
      if (user == null) return [];
      final response = await client
          .from('leave_requests')
          .select()
          .ilike('requester_username', user.username)
          .order('created_at', ascending: false);
      return List<Map<String, dynamic>>.from(response);
    } catch (e) {
      debugPrint('getMyLeaveRequests error: $e');
      return [];
    }
  }

  /// Get leave requests for the branch manager's branch.
  Future<List<Map<String, dynamic>>> getBranchLeaveRequests({
    String? statusFilter,
    String? employeeFilter,
    DateTime? fromDate,
    DateTime? toDate,
  }) async {
    try {
      final user = _currentUser;
      if (user == null || (!user.isManager && !user.isSuperAdmin)) return [];
      var query = client
          .from('leave_requests')
          .select()
          .eq('branch', user.branch);
      if (statusFilter != null && statusFilter.isNotEmpty) {
        query = query.eq('status', statusFilter);
      }
      if (employeeFilter != null && employeeFilter.isNotEmpty) {
        query = query.ilike('requester_username', '%$employeeFilter%');
      }
      if (fromDate != null) {
        query = query.gte('created_at', fromDate.toIso8601String());
      }
      if (toDate != null) {
        final endOfDay = DateTime(
          toDate.year,
          toDate.month,
          toDate.day,
          23,
          59,
          59,
        );
        query = query.lte('created_at', endOfDay.toIso8601String());
      }
      final response = await query.order('created_at', ascending: false);
      return List<Map<String, dynamic>>.from(response);
    } catch (e) {
      debugPrint('getBranchLeaveRequests error: $e');
      return [];
    }
  }

  /// Manager approves or rejects a leave request.
  Future<String?> decideLeaveRequest({
    required String requestId,
    required String decision, // 'Approved' or 'Rejected'
    String? rejectionReason,
  }) async {
    try {
      final user = _currentUser;
      if (user == null) return 'Not logged in.';
      if (decision == 'Rejected' &&
          (rejectionReason == null || rejectionReason.trim().isEmpty)) {
        return 'Rejection reason is required.';
      }
      final now = DateTime.now();
      await client
          .from('leave_requests')
          .update({
            'status': decision,
            'manager_decision_by': user.fullName.isNotEmpty
                ? user.fullName
                : user.username,
            'manager_decision_at': now.toIso8601String(),
            'rejection_reason': rejectionReason?.trim(),
            'updated_at': now.toIso8601String(),
          })
          .eq('id', requestId);
      return null;
    } catch (e) {
      debugPrint('decideLeaveRequest error: $e');
      return 'Failed to save decision: ${e.toString()}';
    }
  }

  /// Get a signed URL for a loan/leave request file (valid for 1 hour).
  Future<String?> getLoanLeaveRequestFileUrl(String filePath) async {
    try {
      final response = await client.storage
          .from('employee-requests')
          .createSignedUrl(filePath, 3600);
      return response;
    } catch (e) {
      debugPrint('getLoanLeaveRequestFileUrl error: $e');
      return null;
    }
  }

  // ─── BRANCH MANAGER: EDIT/DELETE EMPLOYEE REQUESTS ──────────────────────

  /// Delete a staff_request by id. Branch manager can only delete requests
  /// from their own branch (enforced by RLS + frontend check).
  Future<String?> deleteStaffRequest(String requestId) async {
    try {
      final user = _currentUser;
      if (user == null || (!user.isManager && !user.isSuperAdmin)) {
        return 'Access denied.';
      }
      // Verify the request belongs to this manager's branch before deleting
      final existing = await client
          .from('staff_requests')
          .select('branch')
          .eq('id', requestId)
          .maybeSingle();
      if (existing == null) return 'Request not found.';
      if (!user.isSuperAdmin && existing['branch'] != user.branch) {
        return 'You can only delete requests from your own branch.';
      }
      await client.from('staff_requests').delete().eq('id', requestId);
      return null;
    } catch (e) {
      debugPrint('deleteStaffRequest error: $e');
      return 'Failed to delete request: ${e.toString()}';
    }
  }

  /// Edit a staff_request's details. Branch manager can only edit requests
  /// from their own branch.
  Future<String?> editStaffRequest({
    required String requestId,
    required String requestDetails,
    required String requestCategory,
  }) async {
    try {
      final user = _currentUser;
      if (user == null || (!user.isManager && !user.isSuperAdmin)) {
        return 'Access denied.';
      }
      final existing = await client
          .from('staff_requests')
          .select('branch')
          .eq('id', requestId)
          .maybeSingle();
      if (existing == null) return 'Request not found.';
      if (!user.isSuperAdmin && existing['branch'] != user.branch) {
        return 'You can only edit requests from your own branch.';
      }
      await client
          .from('staff_requests')
          .update({
            'request_details': requestDetails,
            'request_category': requestCategory,
            'updated_at': DateTime.now().toIso8601String(),
          })
          .eq('id', requestId);
      return null;
    } catch (e) {
      debugPrint('editStaffRequest error: $e');
      return 'Failed to edit request: ${e.toString()}';
    }
  }

  /// Delete a loan_request by id. Branch manager can only delete requests
  /// from their own branch.
  Future<String?> deleteLoanRequest(String requestId) async {
    try {
      final user = _currentUser;
      if (user == null || (!user.isManager && !user.isSuperAdmin)) {
        return 'Access denied.';
      }
      final existing = await client
          .from('loan_requests')
          .select('branch')
          .eq('id', requestId)
          .maybeSingle();
      if (existing == null) return 'Request not found.';
      if (!user.isSuperAdmin && existing['branch'] != user.branch) {
        return 'You can only delete requests from your own branch.';
      }
      await client.from('loan_requests').delete().eq('id', requestId);
      return null;
    } catch (e) {
      debugPrint('deleteLoanRequest error: $e');
      return 'Failed to delete loan request: ${e.toString()}';
    }
  }

  /// Edit a loan_request's details. Branch manager can only edit requests
  /// from their own branch.
  Future<String?> editLoanRequest({
    required String requestId,
    required String loanType,
    required double loanAmount,
    String? requestDetails,
    String? guarantor,
    double? monthlyRepaymentAmount,
  }) async {
    try {
      final user = _currentUser;
      if (user == null || (!user.isManager && !user.isSuperAdmin)) {
        return 'Access denied.';
      }
      final existing = await client
          .from('loan_requests')
          .select('branch, status')
          .eq('id', requestId)
          .maybeSingle();
      if (existing == null) return 'Request not found.';
      if (!user.isSuperAdmin && existing['branch'] != user.branch) {
        return 'You can only edit requests from your own branch.';
      }
      await client
          .from('loan_requests')
          .update({
            'loan_type': loanType,
            'loan_amount': loanAmount,
            'request_details': requestDetails,
            'guarantor': guarantor,
            'monthly_repayment_amount': monthlyRepaymentAmount,
            'updated_at': DateTime.now().toIso8601String(),
          })
          .eq('id', requestId);
      return null;
    } catch (e) {
      debugPrint('editLoanRequest error: $e');
      return 'Failed to edit loan request: ${e.toString()}';
    }
  }

  /// Delete a leave_request by id. Branch manager can only delete requests
  /// from their own branch.
  Future<String?> deleteLeaveRequest(String requestId) async {
    try {
      final user = _currentUser;
      if (user == null || (!user.isManager && !user.isSuperAdmin)) {
        return 'Access denied.';
      }
      final existing = await client
          .from('leave_requests')
          .select('branch')
          .eq('id', requestId)
          .maybeSingle();
      if (existing == null) return 'Request not found.';
      if (!user.isSuperAdmin && existing['branch'] != user.branch) {
        return 'You can only delete requests from your own branch.';
      }
      await client.from('leave_requests').delete().eq('id', requestId);
      return null;
    } catch (e) {
      debugPrint('deleteLeaveRequest error: $e');
      return 'Failed to delete leave request: ${e.toString()}';
    }
  }

  /// Edit a leave_request's details. Branch manager can only edit requests
  /// from their own branch.
  Future<String?> editLeaveRequest({
    required String requestId,
    required DateTime fromDate,
    required DateTime toDate,
    required int totalLeaveDays,
    String? requestDetails,
  }) async {
    try {
      final user = _currentUser;
      if (user == null || (!user.isManager && !user.isSuperAdmin)) {
        return 'Access denied.';
      }
      final existing = await client
          .from('leave_requests')
          .select('branch')
          .eq('id', requestId)
          .maybeSingle();
      if (existing == null) return 'Request not found.';
      if (!user.isSuperAdmin && existing['branch'] != user.branch) {
        return 'You can only edit requests from your own branch.';
      }
      await client
          .from('leave_requests')
          .update({
            'from_date':
                '${fromDate.year}-${fromDate.month.toString().padLeft(2, '0')}-${fromDate.day.toString().padLeft(2, '0')}',
            'to_date':
                '${toDate.year}-${toDate.month.toString().padLeft(2, '0')}-${toDate.day.toString().padLeft(2, '0')}',
            'total_leave_days': totalLeaveDays,
            'request_details': requestDetails,
            'updated_at': DateTime.now().toIso8601String(),
          })
          .eq('id', requestId);
      return null;
    } catch (e) {
      debugPrint('editLeaveRequest error: $e');
      return 'Failed to edit leave request: ${e.toString()}';
    }
  }

  // ─── HUSSIENH: BRANCH SUBMITTED ACTIVITIES ───────────────────────────────

  /// Get submitted activity logs for a specific branch (hussienh only).
  /// Returns activity_logs filtered by branch, with approval status.
  Future<List<Map<String, dynamic>>> getBranchSubmittedActivities(
    String branch, {
    String? dateFilter,
    String? employeeFilter,
    String? statusFilter,
  }) async {
    try {
      final user = _currentUser;
      if (user == null || (!user.isSuperAdmin && !user.isManager)) return [];

      var query = client.from('activity_logs').select().eq('branch', branch);

      if (dateFilter != null && dateFilter.isNotEmpty) {
        query = query.eq('date', dateFilter);
      }
      if (employeeFilter != null && employeeFilter.isNotEmpty) {
        query = query.ilike('username', '%$employeeFilter%');
      }

      final response = await query.order('created_at', ascending: false);
      final logs = List<Map<String, dynamic>>.from(response);

      if (logs.isEmpty) return logs;

      // Enrich with approval status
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

      final enriched = logs.map((log) {
        final lid = log['id']?.toString() ?? '';
        return {...log, 'approval_status': approvalMap[lid] ?? 'pending'};
      }).toList();

      // Apply status filter after enrichment
      if (statusFilter != null && statusFilter.isNotEmpty) {
        return enriched
            .where(
              (l) =>
                  (l['approval_status']?.toString() ?? '').toLowerCase() ==
                  statusFilter.toLowerCase(),
            )
            .toList();
      }

      return enriched;
    } catch (e) {
      debugPrint('getBranchSubmittedActivities error: $e');
      return [];
    }
  }

  /// Delete an activity log and its associated approval record (hussienh only).
  Future<String?> deleteActivityLog(String logId) async {
    try {
      final user = _currentUser;
      if (user == null || (!user.isSuperAdmin && !user.isManager)) {
        return 'Access denied.';
      }
      // Verify the log belongs to this manager's branch
      final existing = await client
          .from('activity_logs')
          .select('branch')
          .eq('id', logId)
          .maybeSingle();
      if (existing == null) return 'Activity not found.';
      if (!user.isSuperAdmin && existing['branch'] != user.branch) {
        return 'You can only delete activities from your own branch.';
      }
      // Delete approval record first (FK constraint)
      try {
        await client
            .from('activity_approvals')
            .delete()
            .eq('activity_log_id', logId);
      } catch (_) {}
      await client.from('activity_logs').delete().eq('id', logId);
      return null;
    } catch (e) {
      debugPrint('deleteActivityLog error: $e');
      return 'Failed to delete activity: ${e.toString()}';
    }
  }

  /// Update an activity log's notes/comments (hussienh or branch manager).
  Future<String?> updateActivityLogNotes({
    required String logId,
    required String notes,
  }) async {
    try {
      final user = _currentUser;
      if (user == null || (!user.isSuperAdmin && !user.isManager)) {
        return 'Access denied.';
      }
      final existing = await client
          .from('activity_logs')
          .select('branch')
          .eq('id', logId)
          .maybeSingle();
      if (existing == null) return 'Activity not found.';
      if (!user.isSuperAdmin && existing['branch'] != user.branch) {
        return 'You can only edit activities from your own branch.';
      }
      await client
          .from('activity_logs')
          .update({
            'notes': notes,
            'updated_at': DateTime.now().toIso8601String(),
          })
          .eq('id', logId);
      return null;
    } catch (e) {
      debugPrint('updateActivityLogNotes error: $e');
      return 'Failed to update activity: ${e.toString()}';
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
  /// Filtered to the current user's authorized branch scope.
  Future<List<Map<String, dynamic>>> getAllReportsForDate(String date) async {
    try {
      final filter = await _getBranchFilter();
      if (filter.isEmpty) return [];

      if (filter.isAll) {
        final response = await client
            .from('activity_logs')
            .select()
            .eq('date', date);
        return (response as List<dynamic>).cast<Map<String, dynamic>>();
      }

      if (filter.isMultiple) {
        final response = await client
            .from('activity_logs')
            .select()
            .eq('date', date)
            .inFilter('branch', filter.branches);
        return (response as List<dynamic>).cast<Map<String, dynamic>>();
      }

      // Single branch
      final response = await client
          .from('activity_logs')
          .select()
          .eq('date', date)
          .eq('branch', filter.singleBranch!);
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
      final filter = await _getBranchFilter();
      if (filter.isEmpty) return [];

      List<dynamic> rawResponse;
      if (filter.isAll) {
        rawResponse = await client
            .from('activity_logs')
            .select()
            .gte('date', fromDate)
            .lte('date', toDate);
      } else if (filter.isMultiple) {
        rawResponse = await client
            .from('activity_logs')
            .select()
            .gte('date', fromDate)
            .lte('date', toDate)
            .inFilter('branch', filter.branches);
      } else {
        rawResponse = await client
            .from('activity_logs')
            .select()
            .gte('date', fromDate)
            .lte('date', toDate)
            .eq('branch', filter.singleBranch!);
      }

      final rows = rawResponse.cast<Map<String, dynamic>>();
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
  /// For Area Manager + All Branches: returns staff from all authorized branches.
  /// For Director + All Branches: returns staff from all application branches.
  Future<List<StaffUser>> getAllStaffUsersOrdered() async {
    try {
      final filter = await _getBranchFilter();
      if (filter.isEmpty) return [];

      List<dynamic> rawResponse;
      if (filter.isAll) {
        rawResponse = await client
            .from('staff_users')
            .select('id, username, full_name, team, role, branch')
            .neq('role', 'manager')
            .eq('is_active', true);
      } else if (filter.isMultiple) {
        rawResponse = await client
            .from('staff_users')
            .select('id, username, full_name, team, role, branch')
            .neq('role', 'manager')
            .eq('is_active', true)
            .inFilter('branch', filter.branches);
      } else {
        rawResponse = await client
            .from('staff_users')
            .select('id, username, full_name, team, role, branch')
            .neq('role', 'manager')
            .eq('is_active', true)
            .eq('branch', filter.singleBranch!);
      }

      final allStaff = (rawResponse)
          .map((e) => StaffUser.fromJson(e as Map<String, dynamic>))
          .toList();

      // For multi-branch or all-branches, return sorted by branch then full_name
      if (filter.isAll || filter.isMultiple) {
        allStaff.sort((a, b) {
          final branchCmp = a.branch.compareTo(b.branch);
          if (branchCmp != 0) return branchCmp;
          return a.fullName.compareTo(b.fullName);
        });
        return allStaff;
      }

      // Single branch: use fixed order
      final branch = filter.singleBranch!;
      final List<String> allOrder;
      final bool isDilla = branch.toLowerCase().contains('dilla');
      final bool isAmaroKele = branch.toLowerCase().contains('amaro kele');
      final bool isBulchana = branch.toLowerCase().contains('bulchana');
      if (isDilla) {
        allOrder = [..._dillaTeamAOrder, ..._dillaTeamBOrder];
      } else if (isAmaroKele) {
        allOrder = [..._amaroKeleTeamAOrder, ..._amaroKeleTeamBOrder];
      } else if (isBulchana) {
        allOrder = [..._bulchanaTeamAOrder, ..._bulchanaTeamBOrder];
      } else {
        allOrder = [..._teamAOrder, ..._teamBOrder];
      }

      final orderedList = <StaffUser>[];
      for (final username in allOrder) {
        final match = allStaff.where(
          (s) => s.username.toUpperCase() == username.toUpperCase(),
        );
        if (match.isNotEmpty) {
          final staff = match.first;
          if (isDilla) {
            final isTeamA = _dillaTeamAOrder.any(
              (u) => u.toUpperCase() == staff.username.toUpperCase(),
            );
            orderedList.add(
              StaffUser(
                id: staff.id,
                username: staff.username,
                fullName: staff.fullName,
                team: isTeamA ? 'Team A' : 'Team B',
                role: staff.role,
                branch: staff.branch,
              ),
            );
          } else if (isAmaroKele) {
            final isTeamA = _amaroKeleTeamAOrder.any(
              (u) => u.toUpperCase() == staff.username.toUpperCase(),
            );
            orderedList.add(
              StaffUser(
                id: staff.id,
                username: staff.username,
                fullName: staff.fullName,
                team: isTeamA ? 'Team A' : 'Team B',
                role: staff.role,
                branch: staff.branch,
              ),
            );
          } else if (isBulchana) {
            final isTeamA = _bulchanaTeamAOrder.any(
              (u) => u.toUpperCase() == staff.username.toUpperCase(),
            );
            orderedList.add(
              StaffUser(
                id: staff.id,
                username: staff.username,
                fullName: staff.fullName,
                team: isTeamA ? 'Team A' : 'Team B',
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
  /// Only the branch's configured exception user contributes Incremental Deposit/IFB.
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

      // Dynamic exception user lookup — works for any branch including new ones
      final branchExceptionUser = await getBranchExceptionUsername(
        _effectiveBranch,
      );

      for (final row in rows) {
        final uname = (row['username']?.toString() ?? '').toUpperCase();
        // Only the configured exception user for this branch contributes
        // Incremental Deposit and Incremental IFB Deposit to the cumulative total.
        final isExceptionUser =
            branchExceptionUser != null &&
            uname == branchExceptionUser.toUpperCase();
        if (isExceptionUser) {
          incDeposit += (row['incremental_deposit'] ?? 0).toDouble();
          incIfbDeposit += (row['incremental_ifb_deposit'] ?? 0).toDouble();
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

  /// Get team report data in FIXED ORDER.
  /// Exception user's Incremental Deposit is excluded from Team Report
  /// (it appears only in the Cumulative Report) — dynamic for any branch.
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

      // Dynamic exception user for this branch
      final branchExceptionUser = await getBranchExceptionUsername(
        _effectiveBranch,
      );

      return staffList.map((staff) {
        final uname = staff.username.toUpperCase();
        final log = logMap[uname];
        final isGirdeg = uname == 'GIRDEG';
        // Exception user's Incremental Deposit is excluded from Team Report
        // (it appears only in the Cumulative Report) — works for any branch
        final isExceptionUserInBranch =
            branchExceptionUser != null &&
            uname == branchExceptionUser.toUpperCase();

        return {
          'username': staff.username,
          'full_name': staff.fullName,
          'team': staff.team,
          'is_girdeg': isGirdeg,
          'has_submission': log != null,
          // Deposit: excluded for GIRDEG (all data) and for the branch exception user
          // Both incremental_deposit and incremental_ifb_deposit are excluded from Team Report
          // for exception users — they appear only in the Cumulative Report
          'incremental_deposit': isGirdeg
              ? null
              : isExceptionUserInBranch
              ? null
              : (log?['incremental_deposit'] ?? 0).toDouble(),
          'incremental_ifb_deposit': isGirdeg
              ? null
              : isExceptionUserInBranch
              ? null
              : (log?['incremental_ifb_deposit'] ?? 0).toDouble(),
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
      if (manager == null || !manager.isManagerOrDirector) return false;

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
      if (manager == null || !manager.isManagerOrDirector) return false;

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
      if (manager == null || !manager.isManagerOrDirector) return false;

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
      if (manager == null || !manager.isManagerOrDirector) return false;

      final now = DateTime.now();
      await client
          .from('activity_approvals')
          .update({
            'approval_status': 'rejected',
            'approved_by': manager.username,
            'custom_remark': remark,
            'rejection_reason': remark,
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
      final filter = await _getBranchFilter();
      if (filter.isEmpty) return [];

      dynamic query;
      if (filter.isAll) {
        query = client.from('activity_logs').select();
      } else if (filter.isMultiple) {
        query = client
            .from('activity_logs')
            .select()
            .inFilter('branch', filter.branches);
      } else {
        query = client
            .from('activity_logs')
            .select()
            .eq('branch', filter.singleBranch!);
      }

      if (date != null && date.isNotEmpty) {
        query = query.eq('date', date);
      }
      if (employeeUsername != null && employeeUsername.isNotEmpty) {
        query = query.ilike('username', employeeUsername);
      }
      if (team != null && team.isNotEmpty) {
        // Filter by team via staff_users join — use username list
        List<dynamic> staffInTeam;
        if (filter.isAll) {
          staffInTeam = await client
              .from('staff_users')
              .select('username')
              .eq('team', team);
        } else if (filter.isMultiple) {
          staffInTeam = await client
              .from('staff_users')
              .select('username')
              .eq('team', team)
              .inFilter('branch', filter.branches);
        } else {
          staffInTeam = await client
              .from('staff_users')
              .select('username')
              .eq('team', team)
              .eq('branch', filter.singleBranch!);
        }
        final usernames = (staffInTeam)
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
      final branch = _effectiveBranch;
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
      if (manager == null || !manager.isManagerOrDirector) return false;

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
      final branch = _effectiveBranch;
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
      final branch = _effectiveBranch;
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
      final branch = _effectiveBranch;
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

  // ─── ACTIVITY MANAGEMENT (hussienh only) ────────────────────────────────

  /// Get all activity types (active and inactive)
  Future<List<Map<String, dynamic>>> getActivityTypes({
    bool activeOnly = false,
  }) async {
    try {
      var query = client.from('activity_types').select();
      if (activeOnly) {
        query = query.eq('is_active', true);
      }
      final response = await query.order('name', ascending: true);
      return List<Map<String, dynamic>>.from(response);
    } catch (e) {
      debugPrint('getActivityTypes error: $e');
      return [];
    }
  }

  /// Get all active activity types for a specific branch (used by employees).
  /// Returns only activities where the branch is in the `branches` array and is_active = true.
  Future<List<Map<String, dynamic>>> getActivitiesForBranch(
    String branch,
  ) async {
    try {
      final response = await client
          .from('activity_types')
          .select()
          .eq('is_active', true)
          .eq('is_builtin', false)
          .contains('branches', [branch])
          .order('display_order', ascending: true)
          .order('name', ascending: true);
      return List<Map<String, dynamic>>.from(response);
    } catch (e) {
      debugPrint('getActivitiesForBranch error: $e');
      return [];
    }
  }

  /// Built-in (standard) activity settings for a branch, keyed by `field_key`.
  /// Includes inactive rows so a deactivated activity is hidden on employee forms.
  Future<Map<String, Map<String, dynamic>>> getBuiltinActivitySettings(
    String branch,
  ) async {
    try {
      final response = await client
          .from('activity_types')
          .select('field_key, name, is_active, placements')
          .eq('is_builtin', true)
          .contains('branches', [branch]);
      final out = <String, Map<String, dynamic>>{};
      for (final r in List<Map<String, dynamic>>.from(response)) {
        final key = r['field_key']?.toString();
        if (key != null && key.isNotEmpty) out[key] = r;
      }
      return out;
    } catch (e) {
      debugPrint('getBuiltinActivitySettings error: $e');
      return {};
    }
  }

  /// Get ALL activity types for a branch (active + inactive) — for hussienh management.
  Future<List<Map<String, dynamic>>> getAllActivitiesForBranch(
    String branch,
  ) async {
    try {
      final response = await client
          .from('activity_types')
          .select()
          .contains('branches', [branch])
          .order('display_order', ascending: true)
          .order('name', ascending: true);
      return List<Map<String, dynamic>>.from(response);
    } catch (e) {
      debugPrint('getAllActivitiesForBranch error: $e');
      return [];
    }
  }

  /// Toggle enable/disable for an activity type (hussienh only).
  Future<void> toggleActivityEnabled({
    required String id,
    required bool enabled,
  }) async {
    await client
        .from('activity_types')
        .update({
          'is_active': enabled,
          'updated_at': DateTime.now().toIso8601String(),
        })
        .eq('id', id);
  }

  /// Add a new activity type
  Future<void> addActivityType({
    required String name,
    required List<String> branches,
    required String reportType,
    required String createdBy,
    Map<String, dynamic>? validationRules,
    Map<String, dynamic>? placements,
  }) async {
    await client.from('activity_types').insert({
      'name': name,
      'branches': branches,
      'report_type': reportType,
      'is_active': true,
      'created_by': createdBy,
      'created_at': DateTime.now().toIso8601String(),
      'updated_at': DateTime.now().toIso8601String(),
      if (validationRules != null) 'validation_rules': validationRules,
      if (placements != null) 'placements': placements,
    });
  }

  /// Update an existing activity type
  Future<void> updateActivityType({
    required String id,
    required String name,
    required List<String> branches,
    required String reportType,
    Map<String, dynamic>? validationRules,
    Map<String, dynamic>? placements,
  }) async {
    await client
        .from('activity_types')
        .update({
          'name': name,
          'branches': branches,
          'report_type': reportType,
          'updated_at': DateTime.now().toIso8601String(),
          if (validationRules != null) 'validation_rules': validationRules,
          if (placements != null) 'placements': placements,
        })
        .eq('id', id);
  }

  /// Soft-delete an activity type (preserves historical submissions)
  Future<void> deleteActivityType({required String id}) async {
    await client
        .from('activity_types')
        .update({
          'is_active': false,
          'updated_at': DateTime.now().toIso8601String(),
        })
        .eq('id', id);
  }

  /// Update activity type AND sync the name/report_type change to all related
  /// employee activity submissions and report records. Returns count of synced rows.
  Future<int> updateActivityTypeWithSync({
    required String id,
    required String oldName,
    required String newName,
    required List<String> branches,
    required String reportType,
    required String amendedBy,
    Map<String, dynamic>? validationRules,
    Map<String, dynamic>? placements,
  }) async {
    int affected = 0;
    // Snapshot old rules for the audit trail
    Map<String, dynamic>? oldRules;
    try {
      final prev = await client
          .from('activity_types')
          .select('validation_rules')
          .eq('id', id)
          .maybeSingle();
      final vr = prev?['validation_rules'];
      if (vr is Map) oldRules = Map<String, dynamic>.from(vr);
    } catch (_) {}
    // 1. Update the master activity_types record
    await client
        .from('activity_types')
        .update({
          'name': newName,
          'branches': branches,
          'report_type': reportType,
          'updated_at': DateTime.now().toIso8601String(),
          if (validationRules != null) 'validation_rules': validationRules,
          if (placements != null) 'placements': placements,
        })
        .eq('id', id);

    // 2. Sync activity_logs rows that reference the old name
    if (oldName != newName) {
      try {
        final logsResult = await client
            .from('activity_logs')
            .select('id')
            .eq('activity_type', oldName);
        final logIds = (logsResult as List).map((r) => r['id']).toList();
        if (logIds.isNotEmpty) {
          await client
              .from('activity_logs')
              .update({'activity_type': newName})
              .eq('activity_type', oldName);
          affected += logIds.length;
        }
      } catch (e) {
        debugPrint('updateActivityTypeWithSync: activity_logs sync error: $e');
      }

      // 3. Sync daily_reports rows that reference the old activity name
      try {
        final reportsResult = await client
            .from('daily_reports')
            .select('id')
            .eq('activity_type', oldName);
        final reportIds = (reportsResult as List).map((r) => r['id']).toList();
        if (reportIds.isNotEmpty) {
          await client
              .from('daily_reports')
              .update({'activity_type': newName})
              .eq('activity_type', oldName);
          affected += reportIds.length;
        }
      } catch (e) {
        debugPrint('updateActivityTypeWithSync: daily_reports sync error: $e');
      }
    }

    // 4. Write amendment audit log
    try {
      await client.from('activity_amendment_log').insert({
        'activity_type_id': id,
        'old_name': oldName,
        'new_name': newName,
        'old_report_type': reportType,
        'new_report_type': reportType,
        'amended_by': amendedBy,
        'amended_at': DateTime.now().toIso8601String(),
        'affected_rows': affected,
        if (oldRules != null) 'old_rules': oldRules,
        if (validationRules != null) 'new_rules': validationRules,
      });
    } catch (e) {
      debugPrint('updateActivityTypeWithSync: audit log error: $e');
    }

    return affected;
  }

  // ─── REPORT LAYOUT PREFERENCES ───────────────────────────────────────────

  /// Load saved layout preferences for a report type
  Future<Map<String, dynamic>?> getReportLayoutPreferences(
    String reportType,
  ) async {
    try {
      final result = await client
          .from('report_layout_preferences')
          .select()
          .eq('report_type', reportType)
          .maybeSingle();
      if (result == null) return null;
      final data = result['layout_data'];
      if (data is Map<String, dynamic>) return data;
      if (data is String) return jsonDecode(data) as Map<String, dynamic>;
      return null;
    } catch (e) {
      debugPrint('getReportLayoutPreferences error: $e');
      return null;
    }
  }

  /// Save layout preferences for a report type (hussienh only — enforced by RLS)
  Future<bool> saveReportLayoutPreferences({
    required String reportType,
    required Map<String, dynamic> layoutData,
    required String savedBy,
  }) async {
    try {
      await client.from('report_layout_preferences').upsert({
        'report_type': reportType,
        'layout_data': layoutData,
        'created_by': savedBy,
        'updated_at': DateTime.now().toIso8601String(),
      }, onConflict: 'report_type');
      return true;
    } catch (e) {
      debugPrint('saveReportLayoutPreferences error: $e');
      return false;
    }
  }

  // ─── MANAGER MENU ORDER ───────────────────────────────────────────────────

  /// Load the saved menu order for a manager (returns null if not set)
  Future<List<int>?> getManagerMenuOrder(String userId) async {
    try {
      final result = await client
          .from('manager_menu_order')
          .select('menu_order')
          .eq('user_id', userId)
          .maybeSingle();
      if (result == null) return null;
      final raw = result['menu_order'];
      if (raw is List) return raw.map((e) => (e as num).toInt()).toList();
      return null;
    } catch (e) {
      debugPrint('getManagerMenuOrder error: $e');
      return null;
    }
  }

  /// Save the manager's custom menu order
  Future<bool> saveManagerMenuOrder({
    required String userId,
    required List<int> menuOrder,
  }) async {
    try {
      await client.from('manager_menu_order').upsert({
        'user_id': userId,
        'menu_order': menuOrder,
        'updated_at': DateTime.now().toIso8601String(),
      }, onConflict: 'user_id');
      return true;
    } catch (e) {
      debugPrint('saveManagerMenuOrder error: $e');
      return false;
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
      final branch = _effectiveBranch;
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

  /// Get Ekub Report for hussienh — Arsi Negele Branch only.
  /// Filters: date, ekubName, staffName. Returns rows with full_name enriched.
  /// Enforces branch isolation at query level.
  Future<List<Map<String, dynamic>>> getEkubReport({
    String? date,
    String? ekubName,
    String? staffName,
  }) async {
    try {
      const branch = 'Arsi Negele Branch';
      var query = client
          .from('activity_logs')
          .select()
          .not('ekub_name', 'is', null)
          .eq('branch', branch);

      if (date != null && date.isNotEmpty) {
        query = query.eq('date', date);
      }
      if (ekubName != null && ekubName.isNotEmpty) {
        query = query.eq('ekub_name', ekubName);
      }

      final response = await query.order('date', ascending: false);
      final rows = List<Map<String, dynamic>>.from(response);

      // Enrich with full_name from staff_users
      final usernames = rows
          .map((r) => (r['username'] ?? '').toString())
          .where((u) => u.isNotEmpty)
          .toSet()
          .toList();

      Map<String, String> fullNameMap = {};
      if (usernames.isNotEmpty) {
        try {
          final staffRows = await client
              .from('staff_users')
              .select('username, full_name')
              .inFilter('username', usernames);
          for (final s in List<Map<String, dynamic>>.from(staffRows)) {
            final u = (s['username'] ?? '').toString().toLowerCase();
            final fn = (s['full_name'] ?? '').toString();
            if (u.isNotEmpty && fn.isNotEmpty) fullNameMap[u] = fn;
          }
        } catch (_) {}
      }

      final enriched = rows.map((r) {
        final uname = (r['username'] ?? '').toString().toLowerCase();
        final fn =
            fullNameMap[uname] ??
            (r['employee_name'] ?? r['full_name'] ?? r['username'] ?? '')
                .toString();
        return {...r, 'full_name': fn};
      }).toList();

      // Apply staff name filter after enrichment
      if (staffName != null && staffName.isNotEmpty) {
        return enriched
            .where(
              (r) =>
                  (r['full_name'] ?? '').toString().toLowerCase() ==
                  staffName.toLowerCase(),
            )
            .toList();
      }

      return enriched;
    } catch (e) {
      debugPrint('getEkubReport error: $e');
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
      // Verify current password against staff_users
      final check = await client
          .from('staff_users')
          .select('id, username')
          .eq('id', userId)
          .eq('password_hash', currentPassword.trim())
          .maybeSingle();
      if (check == null) return false;

      final username = check['username']?.toString() ?? '';

      // Update password in staff_users — old password immediately invalidated
      await client
          .from('staff_users')
          .update({
            'password_hash': newPassword.trim(),
            'updated_at': DateTime.now().toIso8601String(),
          })
          .eq('id', userId);

      // Verify the update actually took effect before reporting success
      final verify = await client
          .from('staff_users')
          .select('id')
          .eq('id', userId)
          .eq('password_hash', newPassword.trim())
          .maybeSingle();
      if (verify == null) return false;

      // Keep employee_credentials in sync (plain_password mirror)
      if (username.isNotEmpty) {
        try {
          await client
              .from('employee_credentials')
              .update({
                'plain_password': newPassword.trim(),
                'updated_at': DateTime.now().toIso8601String(),
              })
              .eq('username', username);
        } catch (credErr) {
          debugPrint(
            'changePassword: employee_credentials sync error: $credErr',
          );
          // Non-critical — staff_users is the source of truth for auth
        }
      }

      // Invalidate all active sessions for this user so the old session
      // cannot be reused — forces re-login with the new password
      try {
        await client.from('active_sessions').delete().eq('user_id', userId);
      } catch (_) {
        // Session table may not exist — proceed
      }

      return true;
    } catch (e) {
      debugPrint('changePassword error: $e');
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
      final branch = _effectiveBranch;
      // Get staff info for this branch
      final staffResponse = await client
          .from('staff_users')
          .select('username, branch, role')
          .eq('branch', branch)
          .eq('is_active', true);
      final branchStaff = (staffResponse as List).cast<Map<String, dynamic>>();
      final branchUsernames = branchStaff
          .map((e) => e['username']?.toString() ?? '')
          .where((u) => u.isNotEmpty)
          .toList();

      if (branchUsernames.isEmpty) return [];

      final response = await client
          .from('password_change_events')
          .select('id, username, full_name, changed_at, status')
          .inFilter('username', branchUsernames)
          .order('changed_at', ascending: false);

      // Enrich with branch and role from staff_users
      final staffMap = {
        for (final s in branchStaff) s['username']?.toString() ?? '': s,
      };
      return (response as List).map((e) {
        final row = Map<String, dynamic>.from(e as Map);
        final staffInfo = staffMap[row['username']?.toString() ?? ''];
        row['branch'] = staffInfo?['branch']?.toString() ?? branch;
        row['role'] = staffInfo?['role']?.toString() ?? 'staff';
        return row;
      }).toList();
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
    if (manager == null || !manager.isManagerOrDirector) {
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
      final branch = _effectiveBranch;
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

  /// Get all employees for the current user's branch scope.
  ///
  /// - super_admin (hussienh): Arsi Negele Branch only
  /// - Area Manager + specific branch selected: that branch only (must be in authorized list)
  /// - Area Manager + All Branches: all assigned branches only (never app-wide)
  /// - Director + specific branch: that branch only
  /// - Director + All Branches: all application branches
  /// - Manager: their own branch
  Future<List<Map<String, dynamic>>> getEmployeesForBranch() async {
    try {
      final user = _currentUser;
      if (user == null) return [];

      // hussienh always sees only Arsi Negele Branch
      if (user.isSuperAdmin) {
        final response = await client
            .from('staff_users')
            .select(
              'id, username, full_name, team, role, branch, is_active, position, staff_id, phone, email, deleted_at, photo_url',
            )
            .eq('branch', 'Arsi Negele Branch')
            .eq('is_active', true)
            .filter('deleted_at', 'is', null)
            .order('full_name', ascending: true);
        return List<Map<String, dynamic>>.from(response);
      }

      // Area Manager scope
      if (user.isAreaManager) {
        if (_directorSelectedBranch != null) {
          // Specific branch selected — verify it's in authorized list
          final authorized = await getAuthorizedBranchesForCurrentUser();
          if (!authorized.contains(_directorSelectedBranch)) {
            return []; // Unauthorized branch — return empty
          }
          final response = await client
              .from('staff_users')
              .select(
                'id, username, full_name, team, role, branch, is_active, position, staff_id, phone, email, deleted_at, photo_url',
              )
              .eq('branch', _directorSelectedBranch!)
              .eq('is_active', true)
              .filter('deleted_at', 'is', null)
              .order('full_name', ascending: true);
          return List<Map<String, dynamic>>.from(response);
        } else {
          // All Branches = only authorized branches
          final authorized = await getAuthorizedBranchesForCurrentUser();
          if (authorized.isEmpty) return [];
          final response = await client
              .from('staff_users')
              .select(
                'id, username, full_name, team, role, branch, is_active, position, staff_id, phone, email, deleted_at, photo_url',
              )
              .inFilter('branch', authorized)
              .eq('is_active', true)
              .filter('deleted_at', 'is', null)
              .order('full_name', ascending: true);
          return List<Map<String, dynamic>>.from(response);
        }
      }

      // Director scope
      if (user.isDirector) {
        if (_directorSelectedBranch != null) {
          final response = await client
              .from('staff_users')
              .select(
                'id, username, full_name, team, role, branch, is_active, position, staff_id, phone, email, deleted_at, photo_url',
              )
              .eq('branch', _directorSelectedBranch!)
              .eq('is_active', true)
              .filter('deleted_at', 'is', null)
              .order('full_name', ascending: true);
          return List<Map<String, dynamic>>.from(response);
        } else {
          // All Branches = all application branches
          final response = await client
              .from('staff_users')
              .select(
                'id, username, full_name, team, role, branch, is_active, position, staff_id, phone, email, deleted_at, photo_url',
              )
              .eq('is_active', true)
              .filter('deleted_at', 'is', null)
              .order('full_name', ascending: true);
          return List<Map<String, dynamic>>.from(response);
        }
      }

      // Manager / staff: own branch only
      final branch = user.branch;
      try {
        final response = await client
            .from('staff_users')
            .select(
              'id, username, full_name, team, role, branch, is_active, position, staff_id, phone, email, deleted_at, photo_url',
            )
            .eq('branch', branch)
            .eq('is_active', true)
            .filter('deleted_at', 'is', null)
            .order('full_name', ascending: true);
        return List<Map<String, dynamic>>.from(response);
      } catch (_) {
        final response = await client
            .from('staff_users')
            .select(
              'id, username, full_name, team, role, branch, is_active, position, staff_id, phone, email, photo_url',
            )
            .eq('branch', branch)
            .eq('is_active', true)
            .order('full_name', ascending: true);
        return List<Map<String, dynamic>>.from(response);
      }
    } catch (e) {
      debugPrint('getEmployeesForBranch error: $e');
      return [];
    }
  }

  /// Get employee credentials for the current user's branch (manager/admin only)
  Future<List<Map<String, dynamic>>> getEmployeeCredentials() async {
    try {
      final branch = _effectiveBranch;
      final isAdmin =
          _currentUser?.role == 'admin' ||
          _currentUser?.role == 'hr_admin' ||
          _currentUser?.role == 'system_admin' ||
          _currentUser?.isDirector == true ||
          _currentUser?.isAreaManager == true ||
          _currentUser?.isSuperAdmin == true;

      var query = client
          .from('employee_credentials')
          .select()
          .neq('status', 'deleted');

      if (!isAdmin) {
        query = query.eq('branch', branch);
      }

      final response = await query.order('full_name', ascending: true);
      return List<Map<String, dynamic>>.from(response);
    } catch (e) {
      // Fallback without status filter
      try {
        final branch = _effectiveBranch;
        final isAdmin =
            _currentUser?.role == 'admin' ||
            _currentUser?.role == 'hr_admin' ||
            _currentUser?.role == 'system_admin' ||
            _currentUser?.isDirector == true ||
            _currentUser?.isAreaManager == true ||
            _currentUser?.isSuperAdmin == true;

        var query = client.from('employee_credentials').select();
        if (!isAdmin) {
          query = query.eq('branch', branch);
        }
        final response = await query.order('full_name', ascending: true);
        return List<Map<String, dynamic>>.from(response);
      } catch (e2) {
        return [];
      }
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
  /// Uses DB function for atomic insert with duplicate validation
  Future<Map<String, dynamic>> addEmployeeWithCredentials({
    required String fullName,
    required String team,
    required String role,
    String position = '',
    String staffId = '',
  }) async {
    try {
      final manager = _currentUser;
      if (manager == null) return {'success': false, 'error': 'Not logged in'};

      final branch = manager.branch;
      final baseUsername = _generateUsername(fullName);
      final username = await _ensureUniqueUsername(baseUsername);
      const password = '1211';

      // Primary path: use DB function for atomic insert with validation
      dynamic rpcResult;
      bool rpcFailed = false;
      try {
        rpcResult = await client.rpc(
          'add_employee_with_sync',
          params: {
            'p_username': username,
            'p_full_name': fullName,
            'p_team': team,
            'p_role': role,
            'p_branch': branch,
            'p_position': position,
            'p_staff_id': staffId,
            'p_password': password,
            'p_created_by': manager.username,
          },
        );
      } catch (rpcErr) {
        final errStr = rpcErr.toString();
        // Only fall back if the function genuinely doesn't exist
        if (errStr.contains('does not exist') ||
            errStr.contains('function') ||
            errStr.contains('42883')) {
          rpcFailed = true;
        } else {
          // Real DB error — propagate it
          return {'success': false, 'error': errStr};
        }
      }

      if (!rpcFailed) {
        if (rpcResult is Map && rpcResult['success'] == true) {
          return {'success': true, 'username': username, 'password': password};
        } else if (rpcResult is Map && rpcResult['success'] == false) {
          return {
            'success': false,
            'error': rpcResult['error']?.toString() ?? 'Failed to add employee',
          };
        }
      }

      // Fallback: direct insert (only if DB function doesn't exist)
      await client.from('staff_users').insert({
        'username': username,
        'full_name': fullName,
        'team': team,
        'role': role,
        'branch': branch,
        'is_active': true,
        'password_hash': password,
        'position': position,
        'staff_id': staffId.isNotEmpty ? staffId : null,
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
      } catch (credErr) {
        debugPrint('addEmployee credentials error (non-blocking): $credErr');
      }

      return {'success': true, 'username': username, 'password': password};
    } catch (e) {
      debugPrint('addEmployeeWithCredentials error: $e');
      return {'success': false, 'error': e.toString()};
    }
  }

  /// Update employee details — team change is automatically reflected in
  /// Team Reports because getTeamReportForDate queries staff_users dynamically
  Future<bool> updateEmployee({
    required String id,
    required String fullName,
    required String team,
    required String role,
    String position = '',
    String staffId = '',
  }) async {
    try {
      final manager = _currentUser;
      final branch = manager?.branch ?? _effectiveBranch;

      // Primary path: use DB function for atomic update with branch validation
      dynamic rpcResult;
      bool rpcFailed = false;
      try {
        rpcResult = await client.rpc(
          'update_employee_with_team_sync',
          params: {
            'p_employee_id': id,
            'p_full_name': fullName,
            'p_team': team,
            'p_role': role,
            'p_position': position,
            'p_staff_id': staffId,
            'p_manager_branch': branch,
          },
        );
      } catch (rpcErr) {
        final errStr = rpcErr.toString();
        if (errStr.contains('does not exist') ||
            errStr.contains('function') ||
            errStr.contains('42883')) {
          rpcFailed = true;
        } else {
          debugPrint('updateEmployee RPC error: $errStr');
          return false;
        }
      }

      if (!rpcFailed) {
        if (rpcResult is Map && rpcResult['success'] == true) {
          return true;
        } else if (rpcResult is Map && rpcResult['success'] == false) {
          debugPrint('updateEmployee DB error: ${rpcResult['error']}');
          return false;
        }
      }

      // Fallback: direct update
      await client
          .from('staff_users')
          .update({
            'full_name': fullName,
            'team': team,
            'role': role,
            'position': position,
            'staff_id': staffId.isNotEmpty ? staffId : null,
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
      } catch (credErr) {
        debugPrint(
          'updateEmployee credentials sync error (non-blocking): $credErr',
        );
      }

      return true;
    } catch (e) {
      debugPrint('updateEmployee error: $e');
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
      } catch (credErr) {
        debugPrint(
          'setEmployeeActiveStatus credentials sync error (non-blocking): $credErr',
        );
      }

      // If deactivating, also invalidate sessions
      if (!isActive) {
        try {
          await client.from('active_sessions').delete().eq('user_id', id);
        } catch (_) {}
      }

      return true;
    } catch (e) {
      debugPrint('setEmployeeActiveStatus error: $e');
      return false;
    }
  }

  /// Delete employee — uses DB function for atomic soft-delete with branch validation.
  /// Sets is_active=false and deleted_at=now() to preserve historical activity records.
  /// Removes from active sessions so the employee cannot log in.
  /// Team Reports and Cumulative Reports automatically exclude the employee
  /// because getAllStaffUsersOrdered() filters is_active=true.
  Future<bool> deleteEmployee({required String id}) async {
    try {
      final manager = _currentUser;
      final branch = manager?.branch ?? _effectiveBranch;

      // Primary path: use DB function for atomic delete with branch validation
      dynamic rpcResult;
      bool rpcFailed = false;
      try {
        rpcResult = await client.rpc(
          'delete_employee_with_sync',
          params: {'p_employee_id': id, 'p_manager_branch': branch},
        );
      } catch (rpcErr) {
        final errStr = rpcErr.toString();
        if (errStr.contains('does not exist') ||
            errStr.contains('function') ||
            errStr.contains('42883')) {
          rpcFailed = true;
        } else {
          debugPrint('deleteEmployee RPC error: $errStr');
          return false;
        }
      }

      if (!rpcFailed) {
        if (rpcResult is Map && rpcResult['success'] == true) {
          return true;
        } else if (rpcResult is Map && rpcResult['success'] == false) {
          debugPrint('deleteEmployee DB error: ${rpcResult['error']}');
          return false;
        }
      }

      // Fallback: direct soft-delete
      await client
          .from('staff_users')
          .update({
            'is_active': false,
            'deleted_at': DateTime.now().toIso8601String(),
            'updated_at': DateTime.now().toIso8601String(),
          })
          .eq('id', id);

      // Update credentials status to deleted
      try {
        final emp = await client
            .from('staff_users')
            .select('username')
            .eq('id', id)
            .maybeSingle();
        if (emp != null) {
          final username = emp['username']?.toString() ?? '';
          await client
              .from('employee_credentials')
              .update({
                'status': 'deleted',
                'updated_at': DateTime.now().toIso8601String(),
              })
              .eq('username', username);

          // Invalidate active sessions
          try {
            await client.from('active_sessions').delete().eq('user_id', id);
          } catch (_) {}
        }
      } catch (credErr) {
        debugPrint(
          'deleteEmployee credentials sync error (non-blocking): $credErr',
        );
      }

      return true;
    } catch (e) {
      debugPrint('deleteEmployee error: $e');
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
  /// Area Manager: employee must belong to an authorized branch.
  Future<List<Map<String, dynamic>>> getEmployeeActivityReport({
    required String employeeUsername,
    required String fromDate,
    required String toDate,
  }) async {
    try {
      final currentUser = _currentUser;
      final isManager = currentUser?.isManager ?? false;
      final isDirector = currentUser?.isDirector ?? false;
      final isAreaManager = currentUser?.isAreaManager ?? false;
      final isSuperAdmin = currentUser?.isSuperAdmin ?? false;
      final isAuthorized =
          isManager || isDirector || isAreaManager || isSuperAdmin;

      final effectiveUsername = isAuthorized
          ? employeeUsername
          : (currentUser?.username ?? '');

      final filter = await _getBranchFilter();
      if (filter.isEmpty) return [];

      List<dynamic> rawResponse;
      if (filter.isAll) {
        rawResponse = await client
            .from('activity_logs')
            .select()
            .ilike('username', effectiveUsername)
            .gte('date', fromDate)
            .lte('date', toDate)
            .order('date', ascending: true);
      } else if (filter.isMultiple) {
        rawResponse = await client
            .from('activity_logs')
            .select()
            .ilike('username', effectiveUsername)
            .gte('date', fromDate)
            .lte('date', toDate)
            .inFilter('branch', filter.branches)
            .order('date', ascending: true);
      } else {
        rawResponse = await client
            .from('activity_logs')
            .select()
            .ilike('username', effectiveUsername)
            .gte('date', fromDate)
            .lte('date', toDate)
            .eq('branch', filter.singleBranch!)
            .order('date', ascending: true);
      }
      return List<Map<String, dynamic>>.from(rawResponse);
    } catch (e) {
      return [];
    }
  }

  /// Get aggregated activity logs for ALL active employees in the authorized branch scope.
  /// Returns one row per date, with all KPI fields summed across all employees.
  Future<List<Map<String, dynamic>>> getEmployeeActivityReportForBranch({
    required String fromDate,
    required String toDate,
  }) async {
    try {
      final filter = await _getBranchFilter();
      if (filter.isEmpty) return [];

      List<dynamic> rawResponse;
      if (filter.isAll) {
        rawResponse = await client
            .from('activity_logs')
            .select()
            .gte('date', fromDate)
            .lte('date', toDate)
            .order('date', ascending: true);
      } else if (filter.isMultiple) {
        rawResponse = await client
            .from('activity_logs')
            .select()
            .gte('date', fromDate)
            .lte('date', toDate)
            .inFilter('branch', filter.branches)
            .order('date', ascending: true);
      } else {
        rawResponse = await client
            .from('activity_logs')
            .select()
            .gte('date', fromDate)
            .lte('date', toDate)
            .eq('branch', filter.singleBranch!)
            .order('date', ascending: true);
      }

      final rows = List<Map<String, dynamic>>.from(rawResponse);
      if (rows.isEmpty) return [];

      final scopeLabel = filter.isAll
          ? 'All Branches'
          : filter.isMultiple
          ? 'All Branches'
          : filter.singleBranch!;

      // Group by date and sum all numeric KPI fields
      final Map<String, Map<String, dynamic>> byDate = {};
      for (final row in rows) {
        final date = row['date']?.toString() ?? '';
        if (!byDate.containsKey(date)) {
          byDate[date] = {
            'date': date,
            'username': 'TOTAL_BRANCH',
            'employee_name': 'Total Branch',
            'branch': scopeLabel,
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
  ///
  /// Scope rules:
  /// - super_admin (hussienh): Arsi Negele Branch only
  /// - Area Manager + specific branch: that branch (if authorized)
  /// - Area Manager + All Branches: only their assigned branches
  /// - Director + specific branch: that branch
  /// - Director + All Branches: all application branches
  /// - Manager: their own branch
  Future<List<StaffUser>> getActiveStaffList() async {
    try {
      final user = _currentUser;
      if (user == null) return [];

      // super_admin (hussienh): always Arsi Negele Branch
      if (user.isSuperAdmin) {
        final response = await client
            .from('staff_users')
            .select('id, username, full_name, team, role, branch')
            .neq('role', 'manager')
            .neq('role', 'director')
            .neq('role', 'area_manager')
            .eq('is_active', true)
            .eq('branch', 'Arsi Negele Branch')
            .order('full_name');
        return (response as List)
            .map((e) => StaffUser.fromJson(e as Map<String, dynamic>))
            .toList();
      }

      // Area Manager scope
      if (user.isAreaManager) {
        if (_directorSelectedBranch != null) {
          // Specific branch — verify authorization
          final authorized = await getAuthorizedBranchesForCurrentUser();
          if (!authorized.contains(_directorSelectedBranch)) return [];
          final response = await client
              .from('staff_users')
              .select('id, username, full_name, team, role, branch')
              .neq('role', 'manager')
              .neq('role', 'director')
              .neq('role', 'area_manager')
              .eq('is_active', true)
              .eq('branch', _directorSelectedBranch!)
              .order('full_name');
          return (response as List)
              .map((e) => StaffUser.fromJson(e as Map<String, dynamic>))
              .toList();
        } else {
          // All Branches = only authorized branches
          final authorized = await getAuthorizedBranchesForCurrentUser();
          if (authorized.isEmpty) return [];
          final response = await client
              .from('staff_users')
              .select('id, username, full_name, team, role, branch')
              .neq('role', 'manager')
              .neq('role', 'director')
              .neq('role', 'area_manager')
              .eq('is_active', true)
              .inFilter('branch', authorized)
              .order('full_name');
          return (response as List)
              .map((e) => StaffUser.fromJson(e as Map<String, dynamic>))
              .toList();
        }
      }

      // Director scope
      if (user.isDirector) {
        if (_directorSelectedBranch != null) {
          final response = await client
              .from('staff_users')
              .select('id, username, full_name, team, role, branch')
              .neq('role', 'manager')
              .neq('role', 'director')
              .neq('role', 'area_manager')
              .eq('is_active', true)
              .eq('branch', _directorSelectedBranch!)
              .order('full_name');
          return (response as List)
              .map((e) => StaffUser.fromJson(e as Map<String, dynamic>))
              .toList();
        } else {
          // All Branches = all application branches
          final response = await client
              .from('staff_users')
              .select('id, username, full_name, team, role, branch')
              .neq('role', 'manager')
              .neq('role', 'director')
              .neq('role', 'area_manager')
              .eq('is_active', true)
              .order('full_name');
          return (response as List)
              .map((e) => StaffUser.fromJson(e as Map<String, dynamic>))
              .toList();
        }
      }

      // Manager / staff: own branch only
      final response = await client
          .from('staff_users')
          .select('id, username, full_name, team, role, branch')
          .neq('role', 'manager')
          .neq('role', 'director')
          .neq('role', 'area_manager')
          .eq('is_active', true)
          .eq('branch', user.branch)
          .order('full_name');
      return (response as List)
          .map((e) => StaffUser.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (e) {
      debugPrint('getActiveStaffList error: $e');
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
      final branch = _effectiveBranch;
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

  /// Performer ranking across ALL activities combined.
  /// Retrieves all activity_logs rows for the branch/date range, sums every
  /// numeric activity field per employee, then applies the same ranking
  /// methodology as getPerformerRankingFull.
  Future<List<Map<String, dynamic>>> getPerformerRankingAllActivities({
    required DateTime dateFrom,
    required DateTime dateTo,
    required String performanceType,
  }) async {
    // All activity field keys used in the standard ranking
    const allFieldKeys = [
      'incremental_deposit',
      'cash_collection',
      'a_birr_pro_activation',
      'a_birr_activation',
      'atm_card_activation',
      'card_activation',
      'biller_recruitment',
      'biller_activation',
      'customer_base',
    ];

    /// Evaluates an employee's aggregated activity data against scaled
    /// thresholds (daily thresholds × workingDays) and returns a
    /// percentage score (0–100) based on the authoritative scoring table.
    double evaluateScore(Map<String, double> totals, int workingDays) {
      final wd = workingDays < 1 ? 1 : workingDays;
      double score = 0;

      // 1. Deposit (max 25%) — daily thresholds scaled by workingDays
      final d = totals['incremental_deposit'] ?? 0;
      if (d > 300000 * wd) {
        score += 25;
      } else if (d >= 250001 * wd)
        score += 20;
      else if (d >= 200001 * wd)
        score += 15;
      else if (d >= 100001 * wd)
        score += 12;
      else if (d >= 1)
        score += 7;

      // 2. Cash Collection (max 27.5%) — daily thresholds scaled by workingDays
      final cc = totals['cash_collection'] ?? 0;
      if (cc > 300000 * wd) {
        score += 27.5;
      } else if (cc >= 250001 * wd)
        score += 25;
      else if (cc >= 200001 * wd)
        score += 20;
      else if (cc >= 100001 * wd)
        score += 15;
      else if (cc >= 1)
        score += 5;

      // 3. A-Birr Recruitment (max 7.5%) — daily thresholds scaled by workingDays
      final ar = totals['a_birr_pro_activation'] ?? 0;
      if (ar > 9 * wd) {
        score += 7.5;
      } else if (ar >= 7 * wd)
        score += 7;
      else if (ar >= 4 * wd)
        score += 5;
      else if (ar >= 1)
        score += 4;

      // 4. A-Birr Activation (max 7.5%) — daily thresholds scaled by workingDays
      final aa = totals['a_birr_activation'] ?? 0;
      if (aa > 9 * wd) {
        score += 7.5;
      } else if (aa >= 7 * wd)
        score += 7;
      else if (aa >= 4 * wd)
        score += 5;
      else if (aa >= 1)
        score += 4;

      // 5. Card Recruitment (max 5%) — daily thresholds scaled by workingDays
      final cr = totals['atm_card_activation'] ?? 0;
      if (cr > 6 * wd) {
        score += 5;
      } else if (cr >= 5 * wd)
        score += 4;
      else if (cr >= 3 * wd)
        score += 3;
      else if (cr >= 1)
        score += 2;

      // 6. Card Activation (max 5%) — daily thresholds scaled by workingDays
      final ca = totals['card_activation'] ?? 0;
      if (ca > 6 * wd) {
        score += 5;
      } else if (ca >= 5 * wd)
        score += 4;
      else if (ca >= 3 * wd)
        score += 3;
      else if (ca >= 1)
        score += 2;

      // 7. Biller Recruitment (max 5%) — daily thresholds scaled by workingDays
      final br = totals['biller_recruitment'] ?? 0;
      if (br > 6 * wd) {
        score += 5;
      } else if (br >= 5 * wd)
        score += 4;
      else if (br >= 3 * wd)
        score += 3;
      else if (br >= 1)
        score += 2;

      // 8. Biller Activation (max 7.5%) — daily thresholds scaled by workingDays
      final ba = totals['biller_activation'] ?? 0;
      if (ba > 30 * wd) {
        score += 7.5;
      } else if (ba >= 21 * wd)
        score += 7;
      else if (ba >= 11 * wd)
        score += 4;
      else if (ba >= 1)
        score += 2.5;

      // 9. Customer Base (max 10%) — daily thresholds scaled by workingDays
      final cb = totals['customer_base'] ?? 0;
      if (cb > 6 * wd) {
        score += 10;
      } else if (cb >= 5 * wd)
        score += 7;
      else if (cb >= 3 * wd)
        score += 5;
      else if (cb >= 1)
        score += 3;

      return score;
    }

    try {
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

      final branch = _effectiveBranch;

      // Determine the number of actual working days in the selected period.
      // Working days exclude Saturday, Sunday, and configured holidays.
      final workingDays = await getWorkingDaysCount(
        fromDate: fromStr,
        toDate: toStr,
        branch: branch,
      );
      // Ensure at least 1 working day to avoid division/zero issues
      final effectiveWorkingDays = workingDays < 1 ? 1 : workingDays;

      // Fetch all active staff users in scope
      final staffResponse = await client
          .from('staff_users')
          .select('username, full_name, team, id')
          .eq('is_active', true)
          .neq('role', 'manager')
          .eq('branch', branch);
      final staffList = List<Map<String, dynamic>>.from(staffResponse as List);

      if (staffList.isEmpty) return [];

      // Fetch all activity_logs rows for the date range
      List<Map<String, dynamic>> rows = [];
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

      // Aggregate sum of ALL numeric activity fields per employee
      final Map<String, Map<String, double>> submittedTotals = {};
      for (final row in rows) {
        final username = (row['username']?.toString() ?? '').toUpperCase();
        if (username.isEmpty) continue;
        submittedTotals[username] ??= {};
        for (final key in allFieldKeys) {
          final v = row[key];
          if (v is num) {
            submittedTotals[username]![key] =
                (submittedTotals[username]![key] ?? 0.0) + v.toDouble();
          }
        }
      }

      // Build complete employee list — non-submitters get 0
      final List<Map<String, dynamic>> allEmployees = [];
      for (final s in staffList) {
        final uname = (s['username']?.toString() ?? '').toUpperCase();
        final hasSubmitted = submittedTotals.containsKey(uname);
        final fieldTotals = submittedTotals[uname] ?? {};
        // Evaluate against scaled thresholds (daily × workingDays)
        final score = hasSubmitted
            ? evaluateScore(fieldTotals, effectiveWorkingDays)
            : 0.0;

        // Determine performance status based on absolute score thresholds
        String performanceStatus;
        if (!hasSubmitted || score == 0) {
          performanceStatus = 'Poor Performer - No Activity Submitted';
        } else if (score >= 80) {
          performanceStatus = 'Top Performer';
        } else if (score >= 50) {
          performanceStatus = 'Good Performer';
        } else if (score >= 30) {
          performanceStatus = 'Needs Improvement';
        } else {
          performanceStatus = 'Poor Performer';
        }

        allEmployees.add({
          'username': s['username']?.toString() ?? '',
          'full_name':
              s['full_name']?.toString() ?? s['username']?.toString() ?? '',
          'staff_id': s['username']?.toString() ?? '',
          'branch': branch,
          'total': score,
          'performance_pct': score,
          'has_submitted': hasSubmitted,
          'performance_status': performanceStatus,
        });
      }

      if (allEmployees.isEmpty) return [];

      // Sort descending by score
      allEmployees.sort(
        (a, b) => (b['total'] as double).compareTo(a['total'] as double),
      );

      // Apply performance type filter — same logic as getPerformerRankingFull
      switch (performanceType) {
        case 'Poor Performers':
          final poor = allEmployees
              .where(
                (e) => (e['performance_status'] as String).startsWith('Poor'),
              )
              .toList();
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
          return allEmployees;

        case 'Top Performers':
        default:
          final top = allEmployees
              .where(
                (e) =>
                    (e['performance_status'] as String) == 'Top Performer' ||
                    (e['performance_status'] as String) == 'Good Performer',
              )
              .toList();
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
      if (user == null || !user.isManagerOrDirector) return false;
      final now = DateTime.now();
      final updateData = Map<String, dynamic>.from(updates);
      updateData['updated_at'] = now.toIso8601String();
      updateData['last_updated_by'] = user.username;
      updateData['last_updated_at'] = now.toIso8601String();

      await client.from('tasks').update(updateData).eq('id', taskId);

      // Audit trail
      for (final entry in updates.entries) {
        await _insertTaskAuditLog(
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
      final branch = _effectiveBranch;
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
      final branch = _effectiveBranch;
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
      final branch = _effectiveBranch;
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
      final branch = _effectiveBranch;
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

  // ─── MAPPING REQUESTS ────────────────────────────────────────────────────

  /// Submit one or more mapping request records
  Future<void> submitMappingRequests(List<Map<String, dynamic>> records) async {
    await client.from('mapping_requests').insert(records);
  }

  /// Fetch all mapping requests for the current user's branch (manager)
  /// or all requests if super-admin
  Future<List<Map<String, dynamic>>> getMappingRequests() async {
    try {
      final user = currentUser;
      dynamic query;

      if (user != null && user.isSuperAdmin) {
        // hussienh (super_admin): restricted to Arsi Negele Branch for Mapping
        query = client
            .from('mapping_requests')
            .select('*')
            .eq('branch', 'Arsi Negele Branch')
            .order('submitted_at', ascending: false);
      } else if (user != null && user.isManager && !user.isGirdeg) {
        query = client
            .from('mapping_requests')
            .select('*')
            .eq('branch', user.branch)
            .order('submitted_at', ascending: false);
      } else {
        query = client
            .from('mapping_requests')
            .select('*')
            .order('submitted_at', ascending: false);
      }

      final response = await query;
      return (response as List<dynamic>).cast<Map<String, dynamic>>();
    } catch (e) {
      return [];
    }
  }

  /// Generate a CSV-based "PDF" export for mapping requests
  Future<Uint8List> generateMappingRequestsPdf(
    List<Map<String, dynamic>> records,
  ) async {
    final buffer = StringBuffer();
    buffer.writeln('Mapping Requests Report');
    buffer.writeln('Generated: ${DateTime.now()}');
    buffer.writeln('');
    buffer.writeln(
      '#,Employee Name,Branch,Activity Type,Activity Details,Date,Time,Status',
    );
    for (var i = 0; i < records.length; i++) {
      final r = records[i];
      final details = _formatMappingDetails(r['activity_details']);
      buffer.writeln(
        '${i + 1},"${r['employee_name'] ?? ''}",'
        '"${r['branch'] ?? ''}","${r['activity_type'] ?? ''}",'
        '"$details","${r['submission_date'] ?? ''}",'
        '"${r['submission_time'] ?? ''}","${r['status'] ?? ''}"',
      );
    }
    return Uint8List.fromList(buffer.toString().codeUnits);
  }

  /// Generate a CSV Excel export for mapping requests
  Future<Uint8List> generateMappingRequestsExcel(
    List<Map<String, dynamic>> records,
  ) async {
    final buffer = StringBuffer();
    buffer.writeln(
      '#,Employee Name,Branch,Activity Type,Activity Details,Date,Time,Status',
    );
    for (var i = 0; i < records.length; i++) {
      final r = records[i];
      final details = _formatMappingDetails(r['activity_details']);
      buffer.writeln(
        '${i + 1},"${r['employee_name'] ?? ''}",'
        '"${r['branch'] ?? ''}","${r['activity_type'] ?? ''}",'
        '"$details","${r['submission_date'] ?? ''}",'
        '"${r['submission_time'] ?? ''}","${r['status'] ?? ''}"',
      );
    }
    return Uint8List.fromList(buffer.toString().codeUnits);
  }

  String _formatMappingDetails(dynamic details) {
    if (details == null) return '';
    if (details is Map) {
      return details.entries.map((e) => '${e.key}: ${e.value}').join(' | ');
    }
    return details.toString();
  }

  // ─── ACTIVITY NAME STANDARDIZATION ──────────────────────────────────────

  /// Standardize activity names: merge all variants into canonical display names.
  /// This ensures consistent display across all reports, exports, and UI.
  ///
  /// Canonical mappings per spec §5-6:
  ///   Card Activation / ATM Card Activation → "Card Activation"
  ///   Card Recruitment / ATM Card Recruitment → "Card Recruitment"
  ///   A-Birr Pro Activation / Awash Birr Pro Activation / A-Birr Activation → "A-Birr Activation"
  ///   A-Birr Pro Recruitment / Awash Birr Pro Recruitment / A-Birr Recruitment → "A-Birr Recruitment"
  static String standardizeActivityName(String name) {
    final lower = name.trim().toLowerCase();
    // Card Activation variants
    if (lower == 'atm card activation' ||
        lower == 'atm/card activation' ||
        lower == 'card activation') {
      return 'Card Activation';
    }
    // Card Recruitment variants
    if (lower == 'atm card recruitment' ||
        lower == 'atm/card recruitment' ||
        lower == 'card recruitment') {
      return 'Card Recruitment';
    }
    // A-Birr Activation variants (standardized to "A-Birr Activation" per spec §6)
    if (lower == 'awash birr pro activation' ||
        lower == 'a-birr activation' ||
        lower == 'a-birr pro activation' ||
        lower == 'a birr pro activation' ||
        lower == 'a birr activation') {
      return 'A-Birr Activation';
    }
    // A-Birr Recruitment variants (standardized to "A-Birr Recruitment" per spec §5)
    if (lower == 'awash birr pro recruitment' ||
        lower == 'a-birr recruitment' ||
        lower == 'a-birr pro recruitment' ||
        lower == 'a birr pro recruitment' ||
        lower == 'a birr recruitment') {
      return 'A-Birr Recruitment';
    }
    return name.trim();
  }

  /// Get the canonical display label for a DB column key.
  /// Maps internal DB field names to standardized user-facing labels.
  static String getActivityDisplayLabel(String fieldKey) {
    switch (fieldKey) {
      case 'card_activation':
        return 'Card Activation';
      case 'atm_card_activation':
        return 'Card Recruitment';
      case 'a_birr_activation':
        return 'A-Birr Activation';
      case 'a_birr_pro_activation':
        return 'A-Birr Recruitment';
      case 'incremental_deposit':
        return 'Incremental Deposit';
      case 'incremental_ifb_deposit':
        return 'IFB Deposit';
      case 'cash_collection':
        return 'Cash Collection';
      case 'customer_base':
        return 'Customer Base';
      case 'biller_activation':
        return 'Biller Activation';
      case 'biller_recruitment':
        return 'Biller Recruitment';
      case 'agent_activation':
        return 'Agent Activation';
      case 'agent_recruitment':
        return 'Agent Recruitment';
      case 'pos_activation':
        return 'POS Activation';
      case 'e_school':
        return 'E-School';
      case 'daily_incremental':
        return 'Daily Incremental';
      case 'signature_captured':
        return 'Signature Captured';
      default:
        return fieldKey
            .replaceAll('_', ' ')
            .split(' ')
            .map(
              (w) => w.isEmpty ? '' : '${w[0].toUpperCase()}${w.substring(1)}',
            )
            .join(' ');
    }
  }

  /// Normalize a mapping request activity_type to the canonical name.
  /// Used when displaying mapping request records.
  static String normalizeMappingActivityType(String activityType) {
    return standardizeActivityName(activityType);
  }

  /// Aggregate activity data, merging variant field names into canonical totals.
  /// Accepts a raw activity_log row and returns a map with standardized keys.
  static Map<String, double> aggregateActivityData(Map<String, dynamic> row) {
    return {
      'card_activation': (row['card_activation'] ?? 0).toDouble(),
      'card_recruitment': (row['atm_card_activation'] ?? 0).toDouble(),
      // A-Birr Activation = a_birr_activation field
      'a_birr_activation': (row['a_birr_activation'] ?? 0).toDouble(),
      // A-Birr Recruitment = a_birr_pro_activation field
      'a_birr_recruitment': (row['a_birr_pro_activation'] ?? 0).toDouble(),
      'incremental_deposit': (row['incremental_deposit'] ?? 0).toDouble(),
      'incremental_ifb_deposit': (row['incremental_ifb_deposit'] ?? 0)
          .toDouble(),
      'cash_collection': (row['cash_collection'] ?? 0).toDouble(),
      'customer_base': (row['customer_base'] ?? 0).toDouble(),
      'biller_activation': (row['biller_activation'] ?? 0).toDouble(),
      'biller_recruitment': (row['biller_recruitment'] ?? 0).toDouble(),
      'agent_activation': (row['agent_activation'] ?? 0).toDouble(),
      'agent_recruitment': (row['agent_recruitment'] ?? 0).toDouble(),
      'pos_activation': (row['pos_activation'] ?? 0).toDouble(),
      'e_school': (row['e_school'] ?? 0).toDouble(),
    };
  }

  /// Get the latest branch letter for the current employee (for dashboard display).
  /// Returns the most recent letter sent to this employee, with branch isolation.
  Future<Map<String, dynamic>?> getLatestLetterForEmployee() async {
    try {
      final user = _currentUser;
      if (user == null) return null;
      final result = await client.rpc(
        'get_latest_branch_letter_for_employee',
        params: {'p_username': user.username},
      );
      if (result == null) return null;
      return Map<String, dynamic>.from(result as Map);
    } catch (e) {
      debugPrint('getLatestLetterForEmployee error: $e');
      return null;
    }
  }

  // ─── NOTICE DISMISSALS ───────────────────────────────────────────────────

  /// Dismiss a single notice (report card) for the current employee.
  /// Ownership enforced at DB level — only the report owner can dismiss.
  /// Never deletes the underlying report/data.
  Future<bool> dismissNotice(String activityLogId) async {
    try {
      final user = _currentUser;
      if (user == null) return false;
      final result = await client.rpc(
        'dismiss_notice',
        params: {
          'p_employee_username': user.username,
          'p_activity_log_id': activityLogId,
          'p_branch': user.branch,
        },
      );
      return result == true;
    } catch (e) {
      debugPrint('dismissNotice error: $e');
      return false;
    }
  }

  /// Bulk dismiss multiple notices for the current employee.
  /// Returns the count of successfully dismissed notices.
  Future<int> bulkDismissNotices(List<String> activityLogIds) async {
    try {
      final user = _currentUser;
      if (user == null) return 0;
      if (activityLogIds.isEmpty) return 0;
      final result = await client.rpc(
        'bulk_dismiss_notices',
        params: {
          'p_employee_username': user.username,
          'p_branch': user.branch,
          'p_activity_log_ids': activityLogIds,
        },
      );
      return (result as int?) ?? 0;
    } catch (e) {
      debugPrint('bulkDismissNotices error: $e');
      return 0;
    }
  }

  /// Get the set of dismissed activity_log IDs for the current employee.
  /// Used to filter out dismissed notices from the Recent Reports display.
  Future<Set<String>> getDismissedNoticeIds() async {
    try {
      final user = _currentUser;
      if (user == null) return {};
      final result = await client.rpc(
        'get_dismissed_notice_ids',
        params: {'p_employee_username': user.username, 'p_branch': user.branch},
      );
      if (result == null) return {};
      final list = result as List;
      return list.map((e) => e.toString()).toSet();
    } catch (e) {
      debugPrint('getDismissedNoticeIds error: $e');
      return {};
    }
  }

  /// Get the active (non-manager) employee count for a branch dynamically.
  Future<int> getActiveEmployeeCount({String? branch}) async {
    try {
      final effectiveBranch = branch ?? _effectiveBranch;
      final result = await client.rpc(
        'get_active_employee_count',
        params: {'p_branch': effectiveBranch},
      );
      return (result as int?) ?? 0;
    } catch (e) {
      debugPrint('getActiveEmployeeCount error: $e');
      // Fallback: count directly
      try {
        final effectiveBranch = branch ?? _effectiveBranch;
        final response = await client
            .from('staff_users')
            .select('id')
            .eq('branch', effectiveBranch)
            .eq('is_active', true)
            .not(
              'role',
              'in',
              '("manager","director","area_manager","super_admin")',
            );
        return (response as List).length;
      } catch (_) {
        return 0;
      }
    }
  }

  /// Get the number of working days between [fromDate] and [toDate] (inclusive).
  /// Excludes Saturday, Sunday, and any configured holidays/non-working days.
  /// Uses the server-side RPC first; falls back to client-side calculation.
  Future<int> getWorkingDaysCount({
    required String fromDate,
    required String toDate,
    String? branch,
  }) async {
    try {
      final effectiveBranch = branch ?? _effectiveBranch;
      final result = await client.rpc(
        'get_working_days_count',
        params: {
          'p_from_date': fromDate,
          'p_to_date': toDate,
          'p_branch': effectiveBranch,
        },
      );
      final count = (result as int?) ?? 0;
      if (count >= 0) return count;
    } catch (e) {
      debugPrint(
        'getWorkingDaysCount RPC error: $e — falling back to client-side',
      );
    }

    // Client-side fallback: exclude Sat/Sun, fetch holidays from DB
    return _clientSideWorkingDays(
      fromDate: fromDate,
      toDate: toDate,
      branch: branch,
    );
  }

  /// Client-side working-days calculation (fallback).
  /// Fetches holidays from the DB and excludes weekends + holidays.
  Future<int> _clientSideWorkingDays({
    required String fromDate,
    required String toDate,
    String? branch,
  }) async {
    final from = DateTime.tryParse(fromDate);
    final to = DateTime.tryParse(toDate);
    if (from == null || to == null || to.isBefore(from)) return 0;

    // Fetch configured holidays for the range
    Set<String> holidaySet = {};
    try {
      final effectiveBranch = branch ?? _effectiveBranch;
      final response = await client
          .from('holidays')
          .select('holiday_date')
          .gte('holiday_date', fromDate)
          .lte('holiday_date', toDate)
          .or('branch.is.null,branch.eq.$effectiveBranch');
      for (final row in (response as List<dynamic>)) {
        final d = row['holiday_date']?.toString() ?? '';
        if (d.isNotEmpty) holidaySet.add(d.substring(0, 10));
      }
    } catch (_) {
      // If holidays table doesn't exist yet, proceed with weekends-only exclusion
    }

    int count = 0;
    DateTime current = DateTime(from.year, from.month, from.day);
    final end = DateTime(to.year, to.month, to.day);
    while (!current.isAfter(end)) {
      final dow = current.weekday; // 1=Mon … 7=Sun
      if (dow != DateTime.saturday && dow != DateTime.sunday) {
        final key =
            '${current.year}-${current.month.toString().padLeft(2, '0')}-${current.day.toString().padLeft(2, '0')}';
        if (!holidaySet.contains(key)) {
          count++;
        }
      }
      current = current.add(const Duration(days: 1));
    }
    return count;
  }

  // ─── KPI RATING THRESHOLDS ───────────────────────────────────────────────

  /// Standard single-day KPI thresholds per employee (base values).
  /// These are used ONLY for scaling: Required = baseThreshold × days (employee)
  /// or baseThreshold × activeEmployees × days (branch).
  /// Rating is computed by absolute value against the EXACT spec boundaries below.
  static const Map<String, double> kpiDailyThresholds = {
    'incremental_deposit': 100000,
    'cash_collection': 100000,
    'customer_base': 1,
    'a_birr_pro_activation': 6, // A-Birr Recruitment
    'a_birr_activation': 6, // A-Birr Activation
    'atm_card_activation': 3, // Card Recruitment
    'card_activation': 3, // Card Activation
    'biller_recruitment': 5,
    'biller_activation': 11,
    'agent_activation': 1,
    'pos_activation': 1, // School
    'e_school': 1,
    'daily_incremental': 51, // Transaction
  };

  /// Compute KPI rating using EXACT absolute-value boundaries from spec.
  /// Each KPI has its own boundary set. [kpiKey] identifies which KPI.
  /// [actual] is the raw summed value. [scaledThreshold] is unused for boundary
  /// selection but kept for API compatibility.
  static KpiRating computeKpiRating(
    double actual,
    double scaledThreshold, {
    String? kpiKey,
  }) {
    // Use absolute boundaries per spec
    return _computeKpiRatingByKey(actual, kpiKey);
  }

  /// Compute rating using exact spec boundaries for each KPI key.
  static KpiRating _computeKpiRatingByKey(double actual, String? kpiKey) {
    switch (kpiKey) {
      case 'incremental_deposit':
        // 0/NV Poor | 1–100,000 Fair | 100,001–250,000 Good | 250,001–500,000 Very Good | >500,000 Excellent
        if (actual <= 0) return KpiRating.poor;
        if (actual <= 100000) return KpiRating.fair;
        if (actual <= 250000) return KpiRating.good;
        if (actual <= 500000) return KpiRating.veryGood;
        return KpiRating.excellent;

      case 'cash_collection':
        // 0/NV Poor | 1–100,000 Fair | 100,001–400,000 Good | 400,001–650,000 Very Good | >650,000 Excellent
        if (actual <= 0) return KpiRating.poor;
        if (actual <= 100000) return KpiRating.fair;
        if (actual <= 400000) return KpiRating.good;
        if (actual <= 650000) return KpiRating.veryGood;
        return KpiRating.excellent;

      case 'customer_base':
        // 0/NV Poor | 1–2 Fair | 3–5 Good | 6–7 Very Good | >7 Excellent
        if (actual <= 0) return KpiRating.poor;
        if (actual <= 2) return KpiRating.fair;
        if (actual <= 5) return KpiRating.good;
        if (actual <= 7) return KpiRating.veryGood;
        return KpiRating.excellent;

      case 'a_birr_pro_activation': // A-Birr Recruitment
        // 0–5 Poor | 6–10 Fair | 11–14 Good | 15–20 Very Good | >20 Excellent
        if (actual <= 5) return KpiRating.poor;
        if (actual <= 10) return KpiRating.fair;
        if (actual <= 14) return KpiRating.good;
        if (actual <= 20) return KpiRating.veryGood;
        return KpiRating.excellent;

      case 'a_birr_activation': // A-Birr Activation
        // 0–5 Poor | 6–10 Fair | 11–14 Good | 15–20 Very Good | >20 Excellent
        if (actual <= 5) return KpiRating.poor;
        if (actual <= 10) return KpiRating.fair;
        if (actual <= 14) return KpiRating.good;
        if (actual <= 20) return KpiRating.veryGood;
        return KpiRating.excellent;

      case 'atm_card_activation': // Card Recruitment
        // 0–2 Poor | 3–5 Fair | 6–8 Good | 9–14 Very Good | 15+ Excellent
        if (actual <= 2) return KpiRating.poor;
        if (actual <= 5) return KpiRating.fair;
        if (actual <= 8) return KpiRating.good;
        if (actual <= 14) return KpiRating.veryGood;
        return KpiRating.excellent;

      case 'card_activation': // Card Activation
        // 0–2 Poor | 3–5 Fair | 6–8 Good | 9–14 Very Good | 15+ Excellent
        if (actual <= 2) return KpiRating.poor;
        if (actual <= 5) return KpiRating.fair;
        if (actual <= 8) return KpiRating.good;
        if (actual <= 14) return KpiRating.veryGood;
        return KpiRating.excellent;

      case 'biller_recruitment':
        // 0–4 Poor | 5–8 Fair | 9–14 Good | 15–20 Very Good | >20 Excellent
        if (actual <= 4) return KpiRating.poor;
        if (actual <= 8) return KpiRating.fair;
        if (actual <= 14) return KpiRating.good;
        if (actual <= 20) return KpiRating.veryGood;
        return KpiRating.excellent;

      case 'biller_activation':
        // 0–10 Poor | 11–22 Fair | 23–30 Good | 31–45 Very Good | >45 Excellent
        if (actual <= 10) return KpiRating.poor;
        if (actual <= 22) return KpiRating.fair;
        if (actual <= 30) return KpiRating.good;
        if (actual <= 45) return KpiRating.veryGood;
        return KpiRating.excellent;

      case 'agent_activation': // Agent
        // 0/NV Poor | 1–2 Fair | 3–5 Good | 6–9 Very Good | >9 Excellent
        if (actual <= 0) return KpiRating.poor;
        if (actual <= 2) return KpiRating.fair;
        if (actual <= 5) return KpiRating.good;
        if (actual <= 9) return KpiRating.veryGood;
        return KpiRating.excellent;

      case 'pos_activation': // School
        // 0/NV Poor | 1 Fair | 2–3 Good | 4 Very Good | >4 Excellent
        if (actual <= 0) return KpiRating.poor;
        if (actual <= 1) return KpiRating.fair;
        if (actual <= 3) return KpiRating.good;
        if (actual <= 4) return KpiRating.veryGood;
        return KpiRating.excellent;

      case 'e_school': // School (alias)
        if (actual <= 0) return KpiRating.poor;
        if (actual <= 1) return KpiRating.fair;
        if (actual <= 3) return KpiRating.good;
        if (actual <= 4) return KpiRating.veryGood;
        return KpiRating.excellent;

      case 'daily_incremental': // Transaction
        // 0–50 Poor | 51–80 Fair | 81–120 Good | 121–150 Very Good | >150 Excellent
        if (actual <= 50) return KpiRating.poor;
        if (actual <= 80) return KpiRating.fair;
        if (actual <= 120) return KpiRating.good;
        if (actual <= 150) return KpiRating.veryGood;
        return KpiRating.excellent;

      default:
        // No known boundaries — use noData
        return KpiRating.noData;
    }
  }

  /// Get cumulative KPI totals for a date RANGE (inclusive).
  /// Sums actual activity for every selected date. Never averages, duplicates, or infers.
  /// Branch mode: sums all employees' activity across the date range.
  Future<Map<String, dynamic>> getCumulativeKpiForDateRange({
    required String fromDate,
    required String toDate,
  }) async {
    try {
      final filter = await _getBranchFilter();
      if (filter.isEmpty) return {'no_data': true};

      List<dynamic> rawResponse;
      if (filter.isAll) {
        rawResponse = await client
            .from('activity_logs')
            .select()
            .gte('date', fromDate)
            .lte('date', toDate);
      } else if (filter.isMultiple) {
        rawResponse = await client
            .from('activity_logs')
            .select()
            .gte('date', fromDate)
            .lte('date', toDate)
            .inFilter('branch', filter.branches);
      } else {
        rawResponse = await client
            .from('activity_logs')
            .select()
            .gte('date', fromDate)
            .lte('date', toDate)
            .eq('branch', filter.singleBranch!);
      }

      final rows = rawResponse.cast<Map<String, dynamic>>();
      if (rows.isEmpty) return {'no_data': true};

      double incDeposit = 0, incIfbDeposit = 0, cashCollection = 0;
      double customerBase = 0, aBirrRec = 0, aBirrAct = 0;
      double cardRec = 0, cardAct = 0;
      double billerActivation = 0, billerRecruitment = 0, agentActivation = 0;
      double posActivation = 0, dailyIncremental = 0, signatureCaptured = 0;
      double eSchool = 0;

      // For multi-branch, exception user logic applies per-branch
      // For single branch, use the existing exception user lookup
      final String? branchExceptionUser = filter.isSingle
          ? await getBranchExceptionUsername(filter.singleBranch!)
          : null;

      for (final row in rows) {
        final uname = (row['username']?.toString() ?? '').toUpperCase();
        final rowBranch = row['branch']?.toString() ?? '';

        // For multi-branch or all: look up exception user per branch
        String? effectiveExceptionUser = branchExceptionUser;
        if (!filter.isSingle && rowBranch.isNotEmpty) {
          effectiveExceptionUser = await getBranchExceptionUsername(rowBranch);
        }

        final isExceptionUser =
            effectiveExceptionUser != null &&
            uname == effectiveExceptionUser.toUpperCase();
        if (isExceptionUser) {
          incDeposit += (row['incremental_deposit'] ?? 0).toDouble();
          incIfbDeposit += (row['incremental_ifb_deposit'] ?? 0).toDouble();
        }
        cashCollection += (row['cash_collection'] ?? 0).toDouble();
        customerBase += (row['customer_base'] ?? 0).toDouble();
        aBirrRec += (row['a_birr_pro_activation'] ?? 0).toDouble();
        aBirrAct += (row['a_birr_activation'] ?? 0).toDouble();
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

      // Count unique submitters
      final Set<String> uniqueSubmitters = {};
      for (final row in rows) {
        final uname = (row['username']?.toString() ?? '').toUpperCase();
        if (uname.isNotEmpty) uniqueSubmitters.add(uname);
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
        'total_staff_submitted': uniqueSubmitters.length,
        'no_data': false,
      };
    } catch (e) {
      debugPrint('getCumulativeKpiForDateRange error: $e');
      return {'no_data': true};
    }
  }

  // ─── BRANCH-EXPLICIT COMPARISON METHODS ─────────────────────────────────
  // These methods accept an explicit branchName parameter and bypass
  // _getBranchFilter() / _effectiveBranch entirely. This enforces strict
  // branch-context data isolation in the Comparison screen for ALL user roles,
  // including super_admin (hussienh), regardless of the global
  // _directorSelectedBranch state.

  /// Cumulative KPI totals scoped strictly to [branchName] + date range.
  Future<Map<String, dynamic>> getCumulativeKpiForBranchAndDateRange({
    required String branchName,
    required String fromDate,
    required String toDate,
  }) async {
    try {
      // Normalise branch name: accept both "Dilla" and "Dilla Branch"
      final branchPattern = branchName.endsWith(' Branch')
          ? branchName
          : '$branchName Branch';

      final rawResponse = await client
          .from('activity_logs')
          .select()
          .gte('date', fromDate)
          .lte('date', toDate)
          .eq('branch', branchPattern);

      final rows = (rawResponse as List).cast<Map<String, dynamic>>();
      if (rows.isEmpty) return {'no_data': true};

      double incDeposit = 0, incIfbDeposit = 0, cashCollection = 0;
      double customerBase = 0, aBirrRec = 0, aBirrAct = 0;
      double cardRec = 0, cardAct = 0;
      double billerActivation = 0, billerRecruitment = 0, agentActivation = 0;
      double posActivation = 0, dailyIncremental = 0, signatureCaptured = 0;
      double eSchool = 0;

      final String? branchExceptionUser = await getBranchExceptionUsername(
        branchPattern,
      );

      for (final row in rows) {
        final uname = (row['username']?.toString() ?? '').toUpperCase();
        final isExceptionUser =
            branchExceptionUser != null &&
            uname == branchExceptionUser.toUpperCase();
        if (isExceptionUser) {
          incDeposit += (row['incremental_deposit'] ?? 0).toDouble();
          incIfbDeposit += (row['incremental_ifb_deposit'] ?? 0).toDouble();
        }
        cashCollection += (row['cash_collection'] ?? 0).toDouble();
        customerBase += (row['customer_base'] ?? 0).toDouble();
        aBirrRec += (row['a_birr_pro_activation'] ?? 0).toDouble();
        aBirrAct += (row['a_birr_activation'] ?? 0).toDouble();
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

      final Set<String> uniqueSubmitters = {};
      for (final row in rows) {
        final uname = (row['username']?.toString() ?? '').toUpperCase();
        if (uname.isNotEmpty) uniqueSubmitters.add(uname);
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
        'total_staff_submitted': uniqueSubmitters.length,
        'no_data': false,
      };
    } catch (e) {
      debugPrint('getCumulativeKpiForBranchAndDateRange error: $e');
      return {'no_data': true};
    }
  }

  /// Employee activity report rows scoped strictly to [branchName] + date range.
  Future<List<Map<String, dynamic>>> getEmployeeActivityReportForBranchScoped({
    required String branchName,
    required String fromDate,
    required String toDate,
  }) async {
    try {
      final branchPattern = branchName.endsWith(' Branch')
          ? branchName
          : '$branchName Branch';

      final rawResponse = await client
          .from('activity_logs')
          .select()
          .gte('date', fromDate)
          .lte('date', toDate)
          .eq('branch', branchPattern)
          .order('date', ascending: true);

      final rows = (rawResponse as List).cast<Map<String, dynamic>>();
      if (rows.isEmpty) return [];

      final Map<String, Map<String, dynamic>> byDate = {};
      for (final row in rows) {
        final date = row['date']?.toString() ?? '';
        if (!byDate.containsKey(date)) {
          byDate[date] = {
            'date': date,
            'username': 'TOTAL_BRANCH',
            'employee_name': 'Total Branch',
            'branch': branchPattern,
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

  /// Performer ranking scoped strictly to [branchName] + date range + activity.
  Future<List<Map<String, dynamic>>> getPerformerRankingForBranch({
    required String branchName,
    required String activity,
    required String fieldKey,
    required DateTime dateFrom,
    required DateTime dateTo,
    required String performanceType,
  }) async {
    try {
      final branchPattern = branchName.endsWith(' Branch')
          ? branchName
          : '$branchName Branch';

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

      // Fetch staff scoped to this branch only
      final staffResponse = await client
          .from('staff_users')
          .select('username, full_name, team, id')
          .eq('is_active', true)
          .neq('role', 'manager')
          .eq('branch', branchPattern);
      final staffList = List<Map<String, dynamic>>.from(staffResponse as List);

      final staffMap = <String, Map<String, dynamic>>{};
      for (final s in staffList) {
        final uname = s['username']?.toString() ?? '';
        if (uname.isNotEmpty) {
          staffMap[uname.toUpperCase()] = Map<String, dynamic>.from(s);
        }
      }

      // Fetch activity_logs scoped to this branch only
      List<Map<String, dynamic>> rows = [];
      try {
        final response = await client
            .from('activity_logs')
            .select('username, full_name, $fieldKey, date')
            .gte('date', fromStr)
            .lte('date', toStr)
            .eq('branch', branchPattern);
        rows = List<Map<String, dynamic>>.from(response as List);
      } catch (_) {
        try {
          final response = await client
              .from('activity_logs')
              .select()
              .gte('date', fromStr)
              .lte('date', toStr)
              .eq('branch', branchPattern);
          rows = List<Map<String, dynamic>>.from(response as List);
        } catch (_) {
          rows = [];
        }
      }

      final Map<String, double> submittedTotals = {};
      for (final row in rows) {
        final username = (row['username']?.toString() ?? '').toUpperCase();
        if (username.isEmpty) continue;
        final value = row[fieldKey];
        final numValue = (value is num) ? value.toDouble() : 0.0;
        submittedTotals[username] =
            (submittedTotals[username] ?? 0.0) + numValue;
      }

      final List<Map<String, dynamic>> allEmployees = [];
      for (final s in staffList) {
        final uname = (s['username']?.toString() ?? '').toUpperCase();
        final total = submittedTotals[uname] ?? 0.0;
        final hasSubmitted = submittedTotals.containsKey(uname);

        String performanceStatus;
        if (!hasSubmitted || total == 0) {
          performanceStatus = 'Poor Performer - No Activity Submitted';
        } else {
          performanceStatus = 'Good Performer';
        }

        allEmployees.add({
          'username': s['username']?.toString() ?? '',
          'full_name':
              s['full_name']?.toString() ?? s['username']?.toString() ?? '',
          'staff_id': s['username']?.toString() ?? '',
          'branch': branchPattern,
          'total': total,
          'has_submitted': hasSubmitted,
          'performance_status': performanceStatus,
        });
      }

      allEmployees.sort(
        (a, b) => (b['total'] as double).compareTo(a['total'] as double),
      );

      // Assign ranks
      for (int i = 0; i < allEmployees.length; i++) {
        allEmployees[i]['rank'] = i + 1;
        allEmployees[i]['score'] = allEmployees[i]['total'];
      }

      return allEmployees;
    } catch (e) {
      return [];
    }
  }

  /// Performer ranking across ALL activities scoped strictly to [branchName].
  Future<List<Map<String, dynamic>>> getPerformerRankingAllActivitiesForBranch({
    required String branchName,
    required DateTime dateFrom,
    required DateTime dateTo,
    required String performanceType,
  }) async {
    const allFieldKeys = [
      'incremental_deposit',
      'cash_collection',
      'a_birr_pro_activation',
      'a_birr_activation',
      'atm_card_activation',
      'card_activation',
      'biller_recruitment',
      'biller_activation',
      'customer_base',
    ];

    double evaluateScore(Map<String, double> totals, int workingDays) {
      final wd = workingDays < 1 ? 1 : workingDays;
      double score = 0;
      final d = totals['incremental_deposit'] ?? 0;
      if (d > 300000 * wd) {
        score += 25;
      } else if (d >= 250001 * wd)
        score += 20;
      else if (d >= 200001 * wd)
        score += 15;
      else if (d >= 100001 * wd)
        score += 12;
      else if (d >= 1)
        score += 7;
      final cc = totals['cash_collection'] ?? 0;
      if (cc > 300000 * wd) {
        score += 27.5;
      } else if (cc >= 250001 * wd)
        score += 25;
      else if (cc >= 200001 * wd)
        score += 20;
      else if (cc >= 100001 * wd)
        score += 15;
      else if (cc >= 1)
        score += 5;
      final ar = totals['a_birr_pro_activation'] ?? 0;
      if (ar > 9 * wd) {
        score += 7.5;
      } else if (ar >= 7 * wd)
        score += 7;
      else if (ar >= 4 * wd)
        score += 5;
      else if (ar >= 1)
        score += 4;
      final aa = totals['a_birr_activation'] ?? 0;
      if (aa > 9 * wd) {
        score += 7.5;
      } else if (aa >= 7 * wd)
        score += 7;
      else if (aa >= 4 * wd)
        score += 5;
      else if (aa >= 1)
        score += 4;
      final cr = totals['atm_card_activation'] ?? 0;
      if (cr > 6 * wd) {
        score += 5;
      } else if (cr >= 5 * wd)
        score += 4;
      else if (cr >= 3 * wd)
        score += 3;
      else if (cr >= 1)
        score += 2;
      final ca = totals['card_activation'] ?? 0;
      if (ca > 6 * wd) {
        score += 5;
      } else if (ca >= 5 * wd)
        score += 4;
      else if (ca >= 3 * wd)
        score += 3;
      else if (ca >= 1)
        score += 2;
      final br = totals['biller_recruitment'] ?? 0;
      if (br > 6 * wd) {
        score += 5;
      } else if (br >= 5 * wd)
        score += 4;
      else if (br >= 3 * wd)
        score += 3;
      else if (br >= 1)
        score += 2;
      final ba = totals['biller_activation'] ?? 0;
      if (ba > 30 * wd) {
        score += 7.5;
      } else if (ba >= 21 * wd)
        score += 7;
      else if (ba >= 11 * wd)
        score += 4;
      else if (ba >= 1)
        score += 2.5;
      final cb = totals['customer_base'] ?? 0;
      if (cb > 6 * wd) {
        score += 10;
      } else if (cb >= 5 * wd)
        score += 7;
      else if (cb >= 3 * wd)
        score += 5;
      else if (cb >= 1)
        score += 3;
      return score;
    }

    try {
      final branchPattern = branchName.endsWith(' Branch')
          ? branchName
          : '$branchName Branch';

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

      final workingDays = await getWorkingDaysCount(
        fromDate: fromStr,
        toDate: toStr,
        branch: branchPattern,
      );
      final effectiveWorkingDays = workingDays < 1 ? 1 : workingDays;

      final staffResponse = await client
          .from('staff_users')
          .select('username, full_name, team, id')
          .eq('is_active', true)
          .neq('role', 'manager')
          .eq('branch', branchPattern);
      final staffList = List<Map<String, dynamic>>.from(staffResponse as List);

      if (staffList.isEmpty) return [];

      List<Map<String, dynamic>> rows = [];
      try {
        final response = await client
            .from('activity_logs')
            .select()
            .gte('date', fromStr)
            .lte('date', toStr)
            .eq('branch', branchPattern);
        rows = List<Map<String, dynamic>>.from(response as List);
      } catch (_) {
        rows = [];
      }

      final Map<String, Map<String, double>> submittedTotals = {};
      for (final row in rows) {
        final username = (row['username']?.toString() ?? '').toUpperCase();
        if (username.isEmpty) continue;
        submittedTotals[username] ??= {};
        for (final key in allFieldKeys) {
          final v = row[key];
          if (v is num) {
            submittedTotals[username]![key] =
                (submittedTotals[username]![key] ?? 0.0) + v.toDouble();
          }
        }
      }

      final List<Map<String, dynamic>> allEmployees = [];
      for (final s in staffList) {
        final uname = (s['username']?.toString() ?? '').toUpperCase();
        final hasSubmitted = submittedTotals.containsKey(uname);
        final fieldTotals = submittedTotals[uname] ?? {};
        final score = hasSubmitted
            ? evaluateScore(fieldTotals, effectiveWorkingDays)
            : 0.0;

        String performanceStatus;
        if (!hasSubmitted || score == 0) {
          performanceStatus = 'Poor Performer - No Activity Submitted';
        } else if (score >= 80) {
          performanceStatus = 'Top Performer';
        } else if (score >= 50) {
          performanceStatus = 'Good Performer';
        } else if (score >= 30) {
          performanceStatus = 'Needs Improvement';
        } else {
          performanceStatus = 'Poor Performer';
        }

        allEmployees.add({
          'username': s['username']?.toString() ?? '',
          'full_name':
              s['full_name']?.toString() ?? s['username']?.toString() ?? '',
          'staff_id': s['username']?.toString() ?? '',
          'branch': branchPattern,
          'total': score,
          'performance_pct': score,
          'has_submitted': hasSubmitted,
          'performance_status': performanceStatus,
        });
      }

      if (allEmployees.isEmpty) return [];

      allEmployees.sort(
        (a, b) => (b['total'] as double).compareTo(a['total'] as double),
      );

      for (int i = 0; i < allEmployees.length; i++) {
        allEmployees[i]['rank'] = i + 1;
        allEmployees[i]['score'] = allEmployees[i]['total'];
      }

      switch (performanceType) {
        case 'Poor Performers':
          return allEmployees
              .where(
                (e) => (e['performance_status'] as String).startsWith('Poor'),
              )
              .toList();
        case 'Top Performers':
          return allEmployees
              .where((e) => e['performance_status'] == 'Top Performer')
              .toList();
        default:
          return allEmployees;
      }
    } catch (e) {
      return [];
    }
  }

  // ─── END BRANCH-EXPLICIT COMPARISON METHODS ─────────────────────────────

  /// Get a single employee's KPI totals for a date range (inclusive).
  /// Sums all their activity_logs rows across the date range.
  Future<Map<String, dynamic>> getEmployeeKpiForDateRange({
    required String username,
    required String fromDate,
    required String toDate,
  }) async {
    try {
      final branch = _effectiveBranch;
      final response = await client
          .from('activity_logs')
          .select()
          .ilike('username', username)
          .gte('date', fromDate)
          .lte('date', toDate)
          .eq('branch', branch);

      final rows = (response as List<dynamic>).cast<Map<String, dynamic>>();
      if (rows.isEmpty) return {};

      double incDeposit = 0, incIfbDeposit = 0, cashCollection = 0;
      double customerBase = 0, aBirrRec = 0, aBirrAct = 0;
      double cardRec = 0, cardAct = 0;
      double billerActivation = 0, billerRecruitment = 0, agentActivation = 0;
      double posActivation = 0, dailyIncremental = 0, signatureCaptured = 0;
      double eSchool = 0;

      for (final row in rows) {
        incDeposit += (row['incremental_deposit'] ?? 0).toDouble();
        incIfbDeposit += (row['incremental_ifb_deposit'] ?? 0).toDouble();
        cashCollection += (row['cash_collection'] ?? 0).toDouble();
        customerBase += (row['customer_base'] ?? 0).toDouble();
        aBirrRec += (row['a_birr_pro_activation'] ?? 0).toDouble();
        aBirrAct += (row['a_birr_activation'] ?? 0).toDouble();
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
      };
    } catch (e) {
      debugPrint('getEmployeeKpiForDateRange error: $e');
      return {};
    }
  }

  // ─── BRANCH LETTERS (Action Menu) ────────────────────────────────────────

  /// Get employees for the current manager's branch (for recipient selection preview)
  Future<List<Map<String, dynamic>>> getBranchEmployeesForLetters() async {
    try {
      final user = _currentUser;
      if (user == null) return [];
      final branch = user.branch;
      final response = await client
          .from('staff_users')
          .select('id, username, full_name, branch, role, team')
          .eq('branch', branch)
          .eq('is_active', true)
          .neq('role', 'manager')
          .neq('role', 'director')
          .neq('role', 'area_manager')
          .order('full_name');
      return List<Map<String, dynamic>>.from(response as List);
    } catch (e) {
      debugPrint('getBranchEmployeesForLetters error: $e');
      return [];
    }
  }

  /// Submit a branch letter — automatically distributes to ALL branch employees + Area Manager.
  /// [toEmployeeId] and [toEmployeeName] identify the primary "To" recipient.
  /// CC = all other active branch employees + Area Manager (handled by DB function).
  Future<String?> submitBranchLetterV2({
    required String letterType,
    required String letterDate,
    required String branch,
    required String letterContent,
    String? toEmployeeId,
    String? toEmployeeName,
    String? signatureUrl,
    String? signatureStoragePath,
    String? fromDate,
    String? toDate,
  }) async {
    try {
      final user = _currentUser;
      if (user == null) throw Exception('Not logged in');

      // Authorization check at Flutter layer (DB RPC enforces the same rule)
      if (!user.isManager && !user.isSuperAdmin) {
        throw Exception('Only Branch Managers can submit letters');
      }

      // Branch isolation: super_admin can only submit for their own branch
      if (user.isSuperAdmin && user.branch != branch) {
        throw Exception(
          'Branch authorization failed: you are authorized for ${user.branch} only',
        );
      }

      // Pass signature data directly into the RPC for atomic persistence
      final params = <String, dynamic>{
        'p_letter_type': letterType,
        'p_letter_date': letterDate,
        'p_branch': branch,
        'p_created_by_username': user.username,
        'p_created_by_name': user.fullName,
        'p_letter_content': letterContent,
      };
      if (toEmployeeId != null) params['p_to_employee_id'] = toEmployeeId;
      if (toEmployeeName != null) params['p_to_employee_name'] = toEmployeeName;
      // Signature is now passed to the RPC so it is saved atomically with the letter
      if (signatureUrl != null) params['p_signature_url'] = signatureUrl;
      if (signatureStoragePath != null) {
        params['p_signature_storage_path'] = signatureStoragePath;
      }
      // Performance period dates for underperformance letters
      if (fromDate != null && fromDate.isNotEmpty) {
        params['p_from_date'] = fromDate;
      }
      if (toDate != null && toDate.isNotEmpty) params['p_to_date'] = toDate;

      final result = await client.rpc(
        'submit_branch_letter_v2',
        params: params,
      );

      final letterId = result?.toString();
      return letterId;
    } catch (e) {
      debugPrint('submitBranchLetterV2 error: $e');
      rethrow;
    }
  }

  /// Legacy single-recipient submit (kept for backward compatibility)
  Future<String?> submitBranchLetter({
    required String letterType,
    required String letterDate,
    required String recipientUsername,
    required String recipientName,
    required String branch,
    required String letterContent,
  }) async {
    // Delegate to the new auto-distribution function
    return submitBranchLetterV2(
      letterType: letterType,
      letterDate: letterDate,
      branch: branch,
      letterContent: letterContent,
    );
  }

  /// Get letter history for the current manager's branch
  Future<List<Map<String, dynamic>>> getBranchLetterHistory() async {
    try {
      final user = _currentUser;
      if (user == null) return [];
      final branch = user.branch;
      final response = await client
          .from('branch_letters')
          .select('*')
          .eq('branch', branch)
          .order('created_at', ascending: false);
      return List<Map<String, dynamic>>.from(response as List);
    } catch (e) {
      debugPrint('getBranchLetterHistory error: $e');
      return [];
    }
  }

  /// Get letter recipients for a specific letter
  Future<List<Map<String, dynamic>>> getLetterRecipients(
    String letterId,
  ) async {
    try {
      final user = _currentUser;
      if (user == null) return [];
      final result = await client.rpc(
        'get_letter_recipients',
        params: {
          'p_letter_id': letterId,
          'p_requester_username': user.username,
        },
      );
      if (result == null) return [];
      return List<Map<String, dynamic>>.from(result as List);
    } catch (e) {
      debugPrint('getLetterRecipients error: $e');
      return [];
    }
  }

  /// Get letters addressed to the current user (employee/area manager view)
  Future<List<Map<String, dynamic>>> getMyLetters() async {
    try {
      final user = _currentUser;
      if (user == null) return [];
      final result = await client.rpc(
        'get_my_letters',
        params: {'p_username': user.username},
      );
      if (result == null) return [];
      return List<Map<String, dynamic>>.from(result as List);
    } catch (e) {
      debugPrint('getMyLetters error: $e');
      return [];
    }
  }

  /// Mark a letter as read by the recipient
  Future<bool> markLetterRead(String letterId) async {
    try {
      final user = _currentUser;
      if (user == null) return false;
      final result = await client.rpc(
        'mark_letter_read_v2',
        params: {'p_letter_id': letterId, 'p_reader_username': user.username},
      );
      return result == true;
    } catch (e) {
      debugPrint('markLetterRead error: $e');
      return false;
    }
  }

  /// Get the next reminder number for a staff member + letter type
  Future<int> getReminderNumber({
    required String toEmployeeId,
    required String letterType,
    required String branch,
  }) async {
    try {
      final result = await client.rpc(
        'get_reminder_number',
        params: {
          'p_to_employee_id': toEmployeeId,
          'p_letter_type': letterType,
          'p_branch': branch,
        },
      );
      return (result as int?) ?? 1;
    } catch (e) {
      debugPrint('getReminderNumber error: $e');
      return 1;
    }
  }

  /// Update (amend) a submitted letter — manager only
  Future<bool> updateBranchLetter({
    required String letterId,
    required String letterContent,
    String? letterDate,
    String? toEmployeeName,
  }) async {
    try {
      final user = _currentUser;
      if (user == null) throw Exception('Not logged in');
      final result = await client.rpc(
        'update_branch_letter',
        params: {
          'p_letter_id': letterId,
          'p_manager_username': user.username,
          'p_letter_content': letterContent,
          if (letterDate != null) 'p_letter_date': letterDate,
          if (toEmployeeName != null) 'p_to_employee_name': toEmployeeName,
        },
      );
      return result == true;
    } catch (e) {
      debugPrint('updateBranchLetter error: $e');
      rethrow;
    }
  }

  /// Delete a submitted letter — manager only
  Future<bool> deleteBranchLetter(String letterId) async {
    try {
      final user = _currentUser;
      if (user == null) throw Exception('Not logged in');
      final result = await client.rpc(
        'delete_branch_letter',
        params: {'p_letter_id': letterId, 'p_manager_username': user.username},
      );
      return result == true;
    } catch (e) {
      debugPrint('deleteBranchLetter error: $e');
      rethrow;
    }
  }

  /// Delete a branch and all related records. Super admin (hussienh) only.
  /// Requires confirmation before calling — this is permanent.
  Future<Map<String, dynamic>> deleteBranch(String branchName) async {
    try {
      final user = _currentUser;
      if (user == null) return {'success': false, 'error': 'Not logged in'};
      if (!user.isSuperAdmin) {
        return {
          'success': false,
          'error': 'Only Super Administrator can delete branches',
        };
      }

      final result = await client.rpc(
        'delete_branch',
        params: {
          'p_branch_name': branchName.trim(),
          'p_requester_username': user.username,
        },
      );
      final map = Map<String, dynamic>.from(result as Map);
      if (map['success'] == true) {
        // Refresh branch cache
        await getActiveBranchNames();
      }
      return map;
    } catch (e) {
      debugPrint('deleteBranch error: $e');
      return {'success': false, 'error': e.toString()};
    }
  }

  /// Reset the branch manager's password via secure server-side RPC.
  /// Only super_admin (hussienh) can call this.
  /// The new password takes effect immediately; all existing sessions are invalidated.
  Future<Map<String, dynamic>> resetManagerPassword({
    required String branchName,
    required String newPassword,
  }) async {
    try {
      final user = _currentUser;
      if (user == null) return {'success': false, 'error': 'Not logged in'};
      if (!user.isSuperAdmin) {
        return {
          'success': false,
          'error': 'Only Super Administrator can reset passwords',
        };
      }
      if (newPassword.trim().length < 4) {
        return {
          'success': false,
          'error': 'Password must be at least 4 characters',
        };
      }

      final result = await client.rpc(
        'reset_manager_password',
        params: {
          'p_branch_name': branchName.trim(),
          'p_new_password': newPassword.trim(),
          'p_requester_username': user.username,
        },
      );
      return Map<String, dynamic>.from(result as Map);
    } catch (e) {
      debugPrint('resetManagerPassword error: $e');
      return {'success': false, 'error': e.toString()};
    }
  }

  /// Reset the exception user's password via secure server-side RPC.
  /// Only super_admin (hussienh) can call this.
  /// The new password takes effect immediately; all existing sessions are invalidated.
  Future<Map<String, dynamic>> resetExceptionUserPassword({
    required String branchName,
    required String newPassword,
  }) async {
    try {
      final user = _currentUser;
      if (user == null) return {'success': false, 'error': 'Not logged in'};
      if (!user.isSuperAdmin) {
        return {
          'success': false,
          'error': 'Only Super Administrator can reset passwords',
        };
      }
      if (newPassword.trim().length < 4) {
        return {
          'success': false,
          'error': 'Password must be at least 4 characters',
        };
      }

      final result = await client.rpc(
        'reset_exception_user_password',
        params: {
          'p_branch_name': branchName.trim(),
          'p_new_password': newPassword.trim(),
          'p_requester_username': user.username,
        },
      );
      return Map<String, dynamic>.from(result as Map);
    } catch (e) {
      debugPrint('resetExceptionUserPassword error: $e');
      return {'success': false, 'error': e.toString()};
    }
  }

  // ─── LETTER SIGNATURE STORAGE ─────────────────────────────────────────────

  /// Upload a manager's letter signature to Supabase Storage.
  /// Returns a map with 'url' and 'path' keys.
  /// The signature is stored in the 'letter-signatures' bucket.
  /// Retries once on failure to handle transient network issues.
  Future<Map<String, String>> uploadLetterSignature({
    required Uint8List signatureBytes,
    required String letterType,
    required String managerUsername,
  }) async {
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final storagePath =
        '$managerUsername/${letterType}_${timestamp}_signature.png';
    const bucketName = 'letter-signatures';

    Future<Map<String, String>> doUpload() async {
      await client.storage
          .from(bucketName)
          .uploadBinary(
            storagePath,
            signatureBytes,
            fileOptions: const FileOptions(
              contentType: 'image/png',
              upsert: true,
            ),
          );

      final publicUrl = client.storage
          .from(bucketName)
          .getPublicUrl(storagePath);

      if (publicUrl.isEmpty) {
        throw Exception('Storage returned empty URL for $storagePath');
      }

      return {'url': publicUrl, 'path': storagePath, 'bucket': bucketName};
    }

    try {
      return await doUpload();
    } catch (firstError) {
      debugPrint('uploadLetterSignature first attempt failed: $firstError');
      // Retry once after a short delay
      await Future.delayed(const Duration(milliseconds: 800));
      try {
        return await doUpload();
      } catch (e) {
        debugPrint('uploadLetterSignature retry failed: $e');
        rethrow;
      }
    }
  }

  /// Retrieve the immutable signature snapshot URL for a letter.
  /// Uses signature_snapshot_url (set at submission, never changed) so
  /// historical letters always show the correct signature.
  Future<String?> getLetterSignatureSnapshotUrl(String letterId) async {
    try {
      final row = await client
          .from('branch_letters')
          .select('signature_snapshot_url, signature_url')
          .eq('id', letterId)
          .maybeSingle();
      if (row == null) return null;
      // Prefer snapshot (immutable), fall back to signature_url
      return (row['signature_snapshot_url'] as String?)?.isNotEmpty == true
          ? row['signature_snapshot_url'] as String
          : row['signature_url'] as String?;
    } catch (e) {
      debugPrint('getLetterSignatureSnapshotUrl error: $e');
      return null;
    }
  }

  /// Download signature image bytes from a URL (Supabase Storage public URL).
  Future<Uint8List?> downloadSignatureBytes(String url) async {
    try {
      if (url.isEmpty) return null;
      final uri = Uri.parse(url);
      // Extract bucket and path from the URL
      // URL format: https://<project>.supabase.co/storage/v1/object/public/<bucket>/<path>
      final pathSegments = uri.pathSegments;
      final publicIdx = pathSegments.indexOf('public');
      if (publicIdx >= 0 && publicIdx + 2 < pathSegments.length) {
        final bucket = pathSegments[publicIdx + 1];
        final filePath = pathSegments.sublist(publicIdx + 2).join('/');
        final bytes = await client.storage.from(bucket).download(filePath);
        return bytes;
      }
      return null;
    } catch (e) {
      debugPrint('downloadSignatureBytes error: $e');
      return null;
    }
  }

  // ─── DYNAMIC BRANCH MANAGEMENT ──────────────────────────────────────────

  /// Load all active branch names from Supabase and cache them.
  /// Called at login and whenever branch list is needed.
  Future<List<String>> getActiveBranchNames() async {
    try {
      final response = await client
          .from('branches')
          .select('branch_name')
          .eq('is_active', true)
          .order('branch_name');
      final names = (response as List<dynamic>)
          .map((r) => r['branch_name']?.toString() ?? '')
          .where((n) => n.isNotEmpty)
          .toList();
      if (names.isNotEmpty) {
        _cachedActiveBranches = names;
      }
      return _cachedActiveBranches;
    } catch (e) {
      debugPrint('getActiveBranchNames error: $e');
      return _cachedActiveBranches;
    }
  }

  /// Get all branches (active + inactive) for admin management screen.
  Future<List<Map<String, dynamic>>> getAllBranchesForAdmin() async {
    try {
      final response = await client
          .from('branches')
          .select()
          .order('branch_name');
      return List<Map<String, dynamic>>.from(response);
    } catch (e) {
      debugPrint('getAllBranchesForAdmin error: $e');
      return [];
    }
  }

  /// Create a new branch via the atomic RPC (provisions everything at once).
  Future<Map<String, dynamic>> createBranch({
    required String branchName,
    required String branchCode,
    String? exceptionUsername,
    String? exceptionFullName,
    // Manager account
    String? managerFullName,
    String? managerUsername,
    String? managerPassword,
    // Exception user account
    String? excUserFullName,
    String? excUserUsername,
    String? excUserPassword,
    String? excUserTeam,
  }) async {
    try {
      final user = _currentUser;
      if (user == null) {
        return {'success': false, 'error': 'Not logged in'};
      }
      final result = await client.rpc(
        'provision_new_branch',
        params: {
          'p_branch_name': branchName.trim(),
          'p_branch_code': branchCode.trim(),
          'p_created_by': user.username,
          'p_exception_username': exceptionUsername?.trim().toUpperCase(),
          'p_exception_fullname': exceptionFullName?.trim(),
          'p_manager_fullname': managerFullName?.trim(),
          'p_manager_username': managerUsername?.trim().toUpperCase(),
          'p_manager_password': managerPassword?.trim(),
          'p_exc_user_fullname': excUserFullName?.trim(),
          'p_exc_user_username': excUserUsername?.trim().toUpperCase(),
          'p_exc_user_password': excUserPassword?.trim(),
          'p_exc_user_team': excUserTeam?.trim() ?? 'Team A',
        },
      );
      final map = Map<String, dynamic>.from(result as Map);
      // Refresh branch cache
      if (map['success'] == true) {
        await getActiveBranchNames();
      }
      return map;
    } catch (e) {
      debugPrint('createBranch error: $e');
      return {'success': false, 'error': e.toString()};
    }
  }

  /// Create a Special Director User — only callable by hussienh (super_admin).
  /// Director has read-only access to all branches and all existing reports/data.
  /// Director cannot create, edit, delete, approve, amend, or submit data.
  Future<Map<String, dynamic>> createDirectorUser({
    required String username,
    required String fullName,
    required String password,
  }) async {
    try {
      final caller = _currentUser;
      if (caller == null || !caller.isSuperAdmin) {
        return {
          'success': false,
          'error': 'Only hussienh can create Director users.',
        };
      }
      if (username.trim().isEmpty || password.trim().isEmpty) {
        return {
          'success': false,
          'error': 'Username and password are required.',
        };
      }

      // Check if username already exists
      final existing = await client
          .from('staff_users')
          .select('id, username, role')
          .ilike('username', username.trim())
          .maybeSingle();

      if (existing != null) {
        // If already a director, update; otherwise reject to avoid overwriting other roles
        final existingRole = existing['role']?.toString() ?? '';
        if (existingRole == 'director') {
          // Update existing director
          await client
              .from('staff_users')
              .update({
                'full_name': fullName.trim().isNotEmpty
                    ? fullName.trim()
                    : 'Director',
                'password_hash': password.trim(),
                'is_active': true,
                'updated_at': DateTime.now().toIso8601String(),
              })
              .eq('id', existing['id'].toString());
          return {
            'success': true,
            'director_username': username.trim().toUpperCase(),
            'updated': true,
          };
        } else {
          return {
            'success': false,
            'error':
                'Username "${username.trim()}" already exists with role "$existingRole". Choose a different username.',
          };
        }
      }

      // Insert new director user
      await client.from('staff_users').insert({
        'id':
            (await client.rpc('gen_random_uuid_text') as String?) ??
            DateTime.now().millisecondsSinceEpoch.toString(),
        'username': username.trim().toUpperCase(),
        'full_name': fullName.trim().isNotEmpty ? fullName.trim() : 'Director',
        'team': '',
        'role': 'director',
        'password_hash': password.trim(),
        'is_active': true,
        'branch': 'Arsi Negele Branch',
        'created_at': DateTime.now().toIso8601String(),
        'updated_at': DateTime.now().toIso8601String(),
      });

      return {
        'success': true,
        'director_username': username.trim().toUpperCase(),
        'updated': false,
      };
    } catch (e) {
      debugPrint('createDirectorUser error: $e');
      // Fallback: try without the gen_random_uuid_text RPC
      try {
        final caller = _currentUser;
        if (caller == null || !caller.isSuperAdmin) {
          return {'success': false, 'error': 'Not authorized.'};
        }
        await client.from('staff_users').insert({
          'username': username.trim().toUpperCase(),
          'full_name': fullName.trim().isNotEmpty
              ? fullName.trim()
              : 'Director',
          'team': '',
          'role': 'director',
          'password_hash': password.trim(),
          'is_active': true,
          'branch': 'Arsi Negele Branch',
          'created_at': DateTime.now().toIso8601String(),
          'updated_at': DateTime.now().toIso8601String(),
        });
        return {
          'success': true,
          'director_username': username.trim().toUpperCase(),
          'updated': false,
        };
      } catch (e2) {
        return {'success': false, 'error': e2.toString()};
      }
    }
  }

  /// Update branch info (name, code, active status).
  Future<Map<String, dynamic>> updateBranch({
    required String currentBranchName,
    String? newBranchName,
    String? branchCode,
    bool? isActive,
  }) async {
    try {
      final user = _currentUser;
      if (user == null) return {'success': false, 'error': 'Not logged in'};
      final result = await client.rpc(
        'update_branch_info',
        params: {
          'p_branch_name': currentBranchName.trim(),
          'p_new_branch_name': newBranchName?.trim(),
          'p_branch_code': branchCode?.trim(),
          'p_is_active': isActive,
          'p_updated_by': user.username,
        },
      );
      final map = Map<String, dynamic>.from(result as Map);
      if (map['success'] == true) {
        await getActiveBranchNames();
      }
      return map;
    } catch (e) {
      debugPrint('updateBranch error: $e');
      return {'success': false, 'error': e.toString()};
    }
  }

  // ─── DYNAMIC EXCEPTION USER ──────────────────────────────────────────────

  /// Get the exception username for a branch (dynamic — from Supabase).
  /// Falls back to legacy hard-coded values if DB lookup fails.
  Future<String?> getBranchExceptionUsername(String branchName) async {
    // Check cache first
    final cached = _exceptionUserCache[branchName];
    if (cached != null) return cached;

    try {
      final result = await client.rpc(
        'get_branch_exception_user',
        params: {'p_branch_name': branchName.trim()},
      );
      final username = result?.toString();
      if (username != null && username.isNotEmpty) {
        _exceptionUserCache[branchName] = username.toUpperCase();
        return username.toUpperCase();
      }
    } catch (e) {
      debugPrint('getBranchExceptionUsername error: $e');
    }

    // Legacy fallback (keeps existing branches working if DB lookup fails)
    final lower = branchName.toLowerCase();
    if (lower.contains('dilla')) return 'REDGIR';
    if (lower.contains('amaro kele')) return 'BINMAR';
    if (lower.contains('bulchana')) return 'ASNWOR';
    if (lower.contains('wondo basha')) return 'ASHADA';
    return 'GIRDEG'; // Arsi Negele default
  }

  /// Check if the given username is the exception user for the given branch.
  Future<bool> isExceptionUserForBranch(
    String username,
    String branchName,
  ) async {
    final exceptionUser = await getBranchExceptionUsername(branchName);
    return exceptionUser?.toUpperCase() == username.toUpperCase();
  }

  /// Set or change the exception user for a branch.
  Future<Map<String, dynamic>> setBranchExceptionUser({
    required String branchName,
    required String exceptionUsername,
    required String exceptionFullName,
  }) async {
    try {
      final user = _currentUser;
      if (user == null) return {'success': false, 'error': 'Not logged in'};
      final result = await client.rpc(
        'set_branch_exception_user',
        params: {
          'p_branch_name': branchName.trim(),
          'p_exception_username': exceptionUsername.trim().toUpperCase(),
          'p_exception_fullname': exceptionFullName.trim(),
          'p_set_by': user.username,
        },
      );
      final map = Map<String, dynamic>.from(result as Map);
      if (map['success'] == true) {
        // Invalidate cache for this branch
        _exceptionUserCache.remove(branchName);
      }
      return map;
    } catch (e) {
      debugPrint('setBranchExceptionUser error: $e');
      return {'success': false, 'error': e.toString()};
    }
  }

  /// Get all exception users (for admin display).
  Future<List<Map<String, dynamic>>> getAllBranchExceptionUsers() async {
    try {
      final response = await client
          .from('branch_exception_users')
          .select()
          .order('branch_name');
      return List<Map<String, dynamic>>.from(response);
    } catch (e) {
      debugPrint('getAllBranchExceptionUsers error: $e');
      return [];
    }
  }

  /// Update branch manager name and/or exception user info for a branch.
  /// Used by hussienh (super_admin) to edit branch personnel details.
  Future<Map<String, dynamic>> updateBranchManagerAndException({
    required String branchName,
    String? newManagerFullName,
    String? exceptionUserFullName,
    String? exceptionUserNewPassword,
  }) async {
    try {
      final user = _currentUser;
      if (user == null) return {'success': false, 'error': 'Not logged in'};
      if (!user.isSuperAdmin) {
        return {'success': false, 'error': 'Unauthorized'};
      }

      // Update manager full_name in staff_users
      if (newManagerFullName != null && newManagerFullName.isNotEmpty) {
        await client
            .from('staff_users')
            .update({
              'full_name': newManagerFullName.trim(),
              'updated_at': DateTime.now().toIso8601String(),
            })
            .eq('branch', branchName)
            .eq('role', 'manager');

        // Sync employee_credentials
        try {
          final mgr = await client
              .from('staff_users')
              .select('username')
              .eq('branch', branchName)
              .eq('role', 'manager')
              .maybeSingle();
          if (mgr != null) {
            await client
                .from('employee_credentials')
                .update({'full_name': newManagerFullName.trim()})
                .eq('username', mgr['username']?.toString() ?? '');
          }
        } catch (_) {}
      }

      // Update exception user full_name and/or password
      if (exceptionUserFullName != null || exceptionUserNewPassword != null) {
        // Get exception username for this branch
        final exRow = await client
            .from('branch_exception_users')
            .select('exception_username')
            .eq('branch_name', branchName)
            .maybeSingle();

        final exUsername = exRow?['exception_username']?.toString() ?? '';

        if (exUsername.isNotEmpty) {
          // Update full_name in branch_exception_users
          if (exceptionUserFullName != null &&
              exceptionUserFullName.isNotEmpty) {
            await client
                .from('branch_exception_users')
                .update({'exception_full_name': exceptionUserFullName.trim()})
                .eq('branch_name', branchName);
          }

          // Update password in staff_users + employee_credentials
          if (exceptionUserNewPassword != null &&
              exceptionUserNewPassword.isNotEmpty) {
            await client
                .from('staff_users')
                .update({
                  'password_hash': exceptionUserNewPassword.trim(),
                  'updated_at': DateTime.now().toIso8601String(),
                })
                .eq('username', exUsername);

            try {
              await client
                  .from('employee_credentials')
                  .update({
                    'plain_password': exceptionUserNewPassword.trim(),
                    'updated_at': DateTime.now().toIso8601String(),
                  })
                  .eq('username', exUsername);
            } catch (_) {}

            // Invalidate sessions for exception user
            try {
              final exUser = await client
                  .from('staff_users')
                  .select('id')
                  .eq('username', exUsername)
                  .maybeSingle();
              if (exUser != null) {
                await client
                    .from('active_sessions')
                    .delete()
                    .eq('user_id', exUser['id']?.toString() ?? '');
              }
            } catch (_) {}
          }

          // Update full_name in staff_users too
          if (exceptionUserFullName != null &&
              exceptionUserFullName.isNotEmpty) {
            try {
              await client
                  .from('staff_users')
                  .update({'full_name': exceptionUserFullName.trim()})
                  .eq('username', exUsername);
              await client
                  .from('employee_credentials')
                  .update({'full_name': exceptionUserFullName.trim()})
                  .eq('username', exUsername);
            } catch (_) {}
          }
        }
      }

      return {'success': true};
    } catch (e) {
      debugPrint('updateBranchManagerAndException error: $e');
      return {'success': false, 'error': e.toString()};
    }
  }

  // ─── DAILY NOTES & REMINDERS ─────────────────────────────────────────────

  /// Get branch manager contact info (address, phone, email) for a given branch name.
  /// Returns a map with keys: manager_address, manager_phone, manager_email.
  /// Used to render the contact footer on letters.
  Future<Map<String, String>> getBranchManagerContact(String branchName) async {
    try {
      final response = await client
          .from('branches')
          .select('manager_address, manager_phone, manager_email')
          .eq('branch_name', branchName)
          .maybeSingle();
      if (response == null) return {};
      return {
        'manager_address': response['manager_address']?.toString() ?? '',
        'manager_phone': response['manager_phone']?.toString() ?? '',
        'manager_email': response['manager_email']?.toString() ?? '',
      };
    } catch (e) {
      debugPrint('getBranchManagerContact error: $e');
      return {};
    }
  }

  /// Update branch manager contact fields (address, phone, email).
  /// Only super_admin (hussienh) is allowed.
  Future<Map<String, dynamic>> updateBranchManagerContact({
    required String branchName,
    String? managerAddress,
    String? managerPhone,
    String? managerEmail,
  }) async {
    try {
      final user = _currentUser;
      if (user == null) return {'success': false, 'error': 'Not logged in'};
      if (!user.isSuperAdmin) {
        return {'success': false, 'error': 'Unauthorized'};
      }
      final updates = <String, dynamic>{};
      if (managerAddress != null) updates['manager_address'] = managerAddress;
      if (managerPhone != null) updates['manager_phone'] = managerPhone;
      if (managerEmail != null) updates['manager_email'] = managerEmail;
      if (updates.isEmpty) return {'success': true};
      await client
          .from('branches')
          .update(updates)
          .eq('branch_name', branchName);
      return {'success': true};
    } catch (e) {
      debugPrint('updateBranchManagerContact error: $e');
      return {'success': false, 'error': e.toString()};
    }
  }

  /// Get all daily notes for the current manager (own notes only, RLS enforced)
  Future<List<Map<String, dynamic>>> getDailyNotes({String? date}) async {
    try {
      final user = _currentUser;
      if (user == null) return [];
      var query = client
          .from('manager_daily_notes')
          .select()
          .eq('manager_id', user.id);
      if (date != null && date.isNotEmpty) {
        query = query.eq('note_date', date);
      }
      final response = await query.order('created_at', ascending: false);
      return List<Map<String, dynamic>>.from(response);
    } catch (e) {
      debugPrint('getDailyNotes error: $e');
      return [];
    }
  }

  /// Save (upsert) a daily note for the current manager
  Future<Map<String, dynamic>> saveDailyNote(
    Map<String, dynamic> noteData,
  ) async {
    try {
      final user = _currentUser;
      if (user == null) return {'success': false, 'error': 'Not logged in'};
      if (!user.isManager && !user.isSuperAdmin) {
        return {
          'success': false,
          'error': 'Only branch managers can save notes',
        };
      }

      final data = Map<String, dynamic>.from(noteData);
      data['manager_id'] = user.id;
      data['manager_branch'] = user.branch;
      data['updated_at'] = DateTime.now().toIso8601String();

      if (data['id'] != null && data['id'].toString().isNotEmpty) {
        // Update existing
        await client
            .from('manager_daily_notes')
            .update(data)
            .eq('id', data['id'].toString())
            .eq('manager_id', user.id);
      } else {
        // Insert new
        data.remove('id');
        data['created_at'] = DateTime.now().toIso8601String();
        final result = await client
            .from('manager_daily_notes')
            .insert(data)
            .select()
            .single();
        return {'success': true, 'data': result};
      }
      return {'success': true};
    } catch (e) {
      debugPrint('saveDailyNote error: $e');
      return {'success': false, 'error': e.toString()};
    }
  }

  /// Delete a daily note (manager can only delete their own)
  Future<bool> deleteDailyNote(String noteId) async {
    try {
      final user = _currentUser;
      if (user == null) return false;
      await client
          .from('manager_daily_notes')
          .delete()
          .eq('id', noteId)
          .eq('manager_id', user.id);
      return true;
    } catch (e) {
      debugPrint('deleteDailyNote error: $e');
      return false;
    }
  }

  /// Toggle a reminder item's checked state
  Future<bool> toggleReminderItem({
    required String noteId,
    required String itemKey,
    required bool checked,
  }) async {
    try {
      final user = _currentUser;
      if (user == null) return false;
      // Fetch current note
      final note = await client
          .from('manager_daily_notes')
          .select()
          .eq('id', noteId)
          .eq('manager_id', user.id)
          .single();
      final checkedItems = List<String>.from(
        (note['checked_items'] as List? ?? []).map((e) => e.toString()),
      );
      if (checked) {
        if (!checkedItems.contains(itemKey)) checkedItems.add(itemKey);
      } else {
        checkedItems.remove(itemKey);
      }
      await client
          .from('manager_daily_notes')
          .update({
            'checked_items': checkedItems,
            'updated_at': DateTime.now().toIso8601String(),
          })
          .eq('id', noteId)
          .eq('manager_id', user.id);
      return true;
    } catch (e) {
      debugPrint('toggleReminderItem error: $e');
      return false;
    }
  }

  // ─── PERSONAL NOTES ──────────────────────────────────────────────────────

  /// Get all personal notes for the current manager
  Future<List<Map<String, dynamic>>> getPersonalNotes() async {
    try {
      final user = _currentUser;
      if (user == null) return [];
      final response = await client
          .from('personal_notes')
          .select()
          .eq('manager_id', user.id)
          .order('note_date', ascending: false)
          .order('created_at', ascending: false);
      return List<Map<String, dynamic>>.from(response);
    } catch (e) {
      debugPrint('getPersonalNotes error: $e');
      return [];
    }
  }

  /// Save (upsert) a personal note
  Future<Map<String, dynamic>> savePersonalNote(
    Map<String, dynamic> data,
  ) async {
    try {
      final user = _currentUser;
      if (user == null) return {'success': false, 'error': 'Not logged in'};
      final payload = {
        'manager_id': user.id,
        'title': data['title'] ?? '',
        'note_date': data['note_date'] ?? _todayDateStr,
        'note': data['note'] ?? '',
        'remark': data['remark'] ?? '',
        'additional_note': data['additional_note'] ?? '',
        'updated_at': DateTime.now().toIso8601String(),
      };
      if (data['id'] != null) {
        final result = await client
            .from('personal_notes')
            .update(payload)
            .eq('id', data['id'])
            .eq('manager_id', user.id)
            .select()
            .single();
        return {'success': true, 'data': result};
      } else {
        final result = await client
            .from('personal_notes')
            .insert(payload)
            .select()
            .single();
        return {'success': true, 'data': result};
      }
    } catch (e) {
      debugPrint('savePersonalNote error: $e');
      return {'success': false, 'error': e.toString()};
    }
  }

  /// Delete a personal note
  Future<bool> deletePersonalNote(String noteId) async {
    try {
      final user = _currentUser;
      if (user == null) return false;
      await client
          .from('personal_notes')
          .delete()
          .eq('id', noteId)
          .eq('manager_id', user.id);
      return true;
    } catch (e) {
      debugPrint('deletePersonalNote error: $e');
      return false;
    }
  }

  String get _todayDateStr {
    final now = DateTime.now();
    return '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
  }

  // ─── PERSONAL REMINDERS ──────────────────────────────────────────────────

  /// Get all personal reminders for the current manager
  Future<List<Map<String, dynamic>>> getPersonalReminders() async {
    try {
      final user = _currentUser;
      if (user == null) return [];
      final response = await client
          .from('personal_reminders')
          .select()
          .eq('manager_id', user.id)
          .order('reminder_date', ascending: true)
          .order('reminder_time', ascending: true);
      return List<Map<String, dynamic>>.from(response);
    } catch (e) {
      debugPrint('getPersonalReminders error: $e');
      return [];
    }
  }

  /// Save (upsert) a personal reminder
  Future<Map<String, dynamic>> savePersonalReminder(
    Map<String, dynamic> data,
  ) async {
    try {
      final user = _currentUser;
      if (user == null) return {'success': false, 'error': 'Not logged in'};
      final payload = {
        'manager_id': user.id,
        'what_to_remember': data['what_to_remember'] ?? '',
        'additional_details': data['additional_details'] ?? '',
        'reminder_date': data['reminder_date'] ?? _todayDateStr,
        'reminder_time': data['reminder_time'] ?? '09:00',
        'repeat_type': data['repeat_type'] ?? 'none',
        'notification_on': data['notification_on'] ?? true,
        'is_completed': data['is_completed'] ?? false,
        'updated_at': DateTime.now().toIso8601String(),
      };
      if (data['id'] != null) {
        final result = await client
            .from('personal_reminders')
            .update(payload)
            .eq('id', data['id'])
            .eq('manager_id', user.id)
            .select()
            .single();
        return {'success': true, 'data': result};
      } else {
        final result = await client
            .from('personal_reminders')
            .insert(payload)
            .select()
            .single();
        return {'success': true, 'data': result};
      }
    } catch (e) {
      debugPrint('savePersonalReminder error: $e');
      return {'success': false, 'error': e.toString()};
    }
  }

  /// Delete a personal reminder
  Future<bool> deletePersonalReminder(String reminderId) async {
    try {
      final user = _currentUser;
      if (user == null) return false;
      await client
          .from('personal_reminders')
          .delete()
          .eq('id', reminderId)
          .eq('manager_id', user.id);
      return true;
    } catch (e) {
      debugPrint('deletePersonalReminder error: $e');
      return false;
    }
  }

  /// Mark a personal reminder as completed/uncompleted
  Future<bool> togglePersonalReminderCompleted(
    String reminderId,
    bool completed,
  ) async {
    try {
      final user = _currentUser;
      if (user == null) return false;
      await client
          .from('personal_reminders')
          .update({
            'is_completed': completed,
            'updated_at': DateTime.now().toIso8601String(),
          })
          .eq('id', reminderId)
          .eq('manager_id', user.id);
      return true;
    } catch (e) {
      debugPrint('togglePersonalReminderCompleted error: $e');
      return false;
    }
  }

  // ─── DAILY NOTE REMINDER SETTINGS ────────────────────────────────────────

  /// Get daily note reminder settings for the current manager
  Future<Map<String, dynamic>> getDailyNoteReminderSettings() async {
    try {
      final user = _currentUser;
      if (user == null) return {'enabled': true, 'reminder_time': '16:00'};
      final response = await client
          .from('daily_note_reminder_settings')
          .select()
          .eq('manager_id', user.id)
          .maybeSingle();
      if (response == null) return {'enabled': true, 'reminder_time': '16:00'};
      return Map<String, dynamic>.from(response);
    } catch (e) {
      debugPrint('getDailyNoteReminderSettings error: $e');
      return {'enabled': true, 'reminder_time': '16:00'};
    }
  }

  /// Save daily note reminder settings for the current manager
  Future<bool> saveDailyNoteReminderSettings({
    required bool enabled,
    required String reminderTime,
  }) async {
    try {
      final user = _currentUser;
      if (user == null) return false;
      await client.from('daily_note_reminder_settings').upsert({
        'manager_id': user.id,
        'enabled': enabled,
        'reminder_time': reminderTime,
        'updated_at': DateTime.now().toIso8601String(),
      }, onConflict: 'manager_id');
      return true;
    } catch (e) {
      debugPrint('saveDailyNoteReminderSettings error: $e');
      return false;
    }
  }

  // ─── INFO MENU DOCUMENTS ─────────────────────────────────────────────────

  /// Get info documents — managers see all branch docs, employees see only their own
  /// hussienh (super_admin) is restricted to Arsi Negele Branch only
  Future<List<Map<String, dynamic>>> getInfoDocuments({
    String? filterEmployeeUsername,
    String? filterStaffId,
    String? filterFromDate,
    String? filterToDate,
  }) async {
    try {
      final user = _currentUser;
      if (user == null) return [];
      final isManager = user.isManager || user.isSuperAdmin || user.isDirector;

      // hussienh is always restricted to Arsi Negele Branch regardless of director-selected branch
      final branch = user.isSuperAdmin
          ? 'Arsi Negele Branch'
          : _effectiveBranch;

      if (isManager) {
        var query = client
            .from('branch_info_documents')
            .select()
            .eq('branch', branch);

        if (filterEmployeeUsername != null &&
            filterEmployeeUsername.isNotEmpty) {
          query = query.eq('employee_username', filterEmployeeUsername);
        }
        if (filterStaffId != null && filterStaffId.isNotEmpty) {
          query = query.eq('staff_id', filterStaffId);
        }
        if (filterFromDate != null && filterFromDate.isNotEmpty) {
          query = query.gte('created_at', filterFromDate);
        }
        if (filterToDate != null && filterToDate.isNotEmpty) {
          final to = DateTime.tryParse(filterToDate);
          if (to != null) {
            final toEnd = to.add(const Duration(days: 1));
            query = query.lt(
              'created_at',
              toEnd.toIso8601String().substring(0, 10),
            );
          }
        }

        final data = await query.order('created_at', ascending: false);
        return List<Map<String, dynamic>>.from(data);
      } else {
        // Employee: only their own documents (directly assigned or shared with them)
        // Always use the employee's own branch — never allow cross-branch access
        final empBranch = user.branch;
        final data = await client
            .from('branch_info_documents')
            .select()
            .eq('branch', empBranch)
            .order('created_at', ascending: false);

        return List<Map<String, dynamic>>.from(data).where((doc) {
          // Direct assignment
          if (doc['employee_username'] == user.username) return true;
          // Shared with this employee
          final sharedWith = doc['shared_with_usernames'];
          if (sharedWith != null) {
            final list = List<String>.from(sharedWith as List);
            if (list.contains(user.username)) return true;
          }
          // Multi-employee (branch-wide)
          if (doc['is_multi_employee'] == true) {
            final multiUsernames = doc['multi_employee_usernames'];
            if (multiUsernames == null) return true;
            final list = List<String>.from(multiUsernames as List);
            return list.isEmpty || list.contains(user.username);
          }
          return false;
        }).toList();
      }
    } catch (e) {
      debugPrint('getInfoDocuments error: $e');
      return [];
    }
  }

  /// Upload an info document to storage and save metadata
  Future<void> uploadInfoDocument({
    required List<int> fileBytes,
    required String fileName,
    required String title,
    required String category,
    String? description,
    String? employeeUsername,
    String? employeeName,
    String? staffId,
    bool isMultiEmployee = false,
    List<String> sharedWithUsernames = const [],
    List<String> sharedWithNames = const [],
    List<String> sharedWithStaffIds = const [],
  }) async {
    final user = _currentUser;
    if (user == null) throw Exception('Not logged in');
    if (!user.isManager && !user.isSuperAdmin && !user.isDirector) {
      throw Exception('Only managers can upload documents');
    }

    // Validate file size: 1KB–25MB
    if (fileBytes.length < 1024) {
      throw Exception('File is too small (minimum 1 KB)');
    }
    if (fileBytes.length > 26214400) {
      throw Exception('File is too large (maximum 25 MB)');
    }

    // hussienh is always restricted to Arsi Negele Branch
    final branch = user.isSuperAdmin ? 'Arsi Negele Branch' : _effectiveBranch;
    final ext = fileName.split('.').last.toLowerCase();
    final allowedExts = [
      'png',
      'jpg',
      'jpeg',
      'pdf',
      'xls',
      'xlsx',
      'doc',
      'docx',
      'mp4',
      'mpeg',
      'mpg',
      'mov',
      'avi',
      'webm',
      '3gp',
    ];
    if (!allowedExts.contains(ext)) {
      throw Exception(
        'File type not allowed. Use PNG, JPG, JPEG, PDF, XLS, XLSX, DOC, DOCX, or common video formats.',
      );
    }

    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final safeName = fileName.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    final storagePath =
        'info-docs/${branch.replaceAll(' ', '_')}/${timestamp}_$safeName';

    await client.storage
        .from('branch-info-docs')
        .uploadBinary(
          storagePath,
          Uint8List.fromList(fileBytes),
          fileOptions: FileOptions(contentType: _mimeType(ext), upsert: false),
        );

    final hasSharing = sharedWithUsernames.isNotEmpty;
    final sharingStatus = hasSharing
        ? 'shared'
        : (isMultiEmployee ? 'branch_wide' : 'unshared');

    final sizeBytes = fileBytes.length;
    final sizeLabel = sizeBytes >= 1048576
        ? '${(sizeBytes / 1048576).toStringAsFixed(1)} MB'
        : '${(sizeBytes / 1024).toStringAsFixed(1)} KB';

    await client.from('branch_info_documents').insert({
      'branch': branch,
      'uploaded_by': user.username,
      'uploaded_by_name': user.fullName,
      'employee_username': employeeUsername,
      'employee_name': employeeName,
      'staff_id': staffId,
      'file_name': fileName,
      'file_path': storagePath,
      'file_type': ext,
      'file_size_bytes': sizeBytes,
      'file_size_label': sizeLabel,
      'document_title': title,
      'document_description': description ?? '',
      'document_category': category.isEmpty ? 'general' : category,
      'extraction_status': 'pending',
      'is_multi_employee': isMultiEmployee,
      'shared_with_usernames': sharedWithUsernames,
      'shared_with_names': sharedWithNames,
      'shared_with_staff_ids': sharedWithStaffIds,
      'sharing_status': sharingStatus,
    });
  }

  String _mimeType(String ext) {
    switch (ext) {
      case 'pdf':
        return 'application/pdf';
      case 'png':
        return 'image/png';
      case 'jpg':
      case 'jpeg':
        return 'image/jpeg';
      case 'xls':
        return 'application/vnd.ms-excel';
      case 'xlsx':
        return 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
      case 'doc':
        return 'application/msword';
      case 'docx':
        return 'application/vnd.openxmlformats-officedocument.wordprocessingml.document';
      case 'mp4':
        return 'video/mp4';
      case 'mpeg':
      case 'mpg':
        return 'video/mpeg';
      case 'mov':
        return 'video/quicktime';
      case 'avi':
        return 'video/x-msvideo';
      case 'webm':
        return 'video/webm';
      case '3gp':
        return 'video/3gpp';
      default:
        return 'application/octet-stream';
    }
  }

  /// Get a signed URL for an info document (expires in 1 hour)
  /// Never exposes the raw storage path to the caller
  Future<String> getInfoDocumentSignedUrl(String filePath) async {
    try {
      final response = await client.storage
          .from('branch-info-docs')
          .createSignedUrl(filePath, 3600);
      return response;
    } catch (e) {
      debugPrint('getInfoDocumentSignedUrl error: $e');
      rethrow;
    }
  }

  /// Download the raw bytes of an info document using a signed URL
  /// Returns the bytes and the original filename
  Future<Uint8List> downloadInfoDocumentBytes(String filePath) async {
    try {
      final bytes = await client.storage
          .from('branch-info-docs')
          .download(filePath);
      return bytes;
    } catch (e) {
      debugPrint('downloadInfoDocumentBytes error: $e');
      rethrow;
    }
  }

  /// Get public URL for an info document — DEPRECATED: use getInfoDocumentSignedUrl instead
  String getInfoDocumentUrl(String filePath) {
    // Fall back to signed URL approach — callers should migrate to getInfoDocumentSignedUrl
    try {
      return client.storage.from('branch-info-docs').getPublicUrl(filePath);
    } catch (_) {
      return '';
    }
  }

  /// Update info document metadata
  Future<void> updateInfoDocument({
    required String docId,
    required String title,
    required String category,
    String? description,
    String? employeeUsername,
    String? employeeName,
    String? staffId,
    bool isMultiEmployee = false,
    List<String> sharedWithUsernames = const [],
    List<String> sharedWithNames = const [],
    List<String> sharedWithStaffIds = const [],
  }) async {
    final user = _currentUser;
    if (user == null) throw Exception('Not logged in');
    if (!user.isManager && !user.isSuperAdmin && !user.isDirector) {
      throw Exception('Only managers can update documents');
    }
    // hussienh restricted to Arsi Negele Branch
    final branch = user.isSuperAdmin ? 'Arsi Negele Branch' : _effectiveBranch;
    final hasSharing = sharedWithUsernames.isNotEmpty;
    final sharingStatus = hasSharing
        ? 'shared'
        : (isMultiEmployee ? 'branch_wide' : 'unshared');

    await client
        .from('branch_info_documents')
        .update({
          'document_title': title,
          'document_description': description ?? '',
          'document_category': category.isEmpty ? 'general' : category,
          'employee_username': employeeUsername,
          'employee_name': employeeName,
          'staff_id': staffId,
          'is_multi_employee': isMultiEmployee,
          'shared_with_usernames': sharedWithUsernames,
          'shared_with_names': sharedWithNames,
          'shared_with_staff_ids': sharedWithStaffIds,
          'sharing_status': sharingStatus,
          'updated_at': DateTime.now().toIso8601String(),
        })
        .eq('id', docId)
        .eq('branch', branch);
  }

  /// Delete an info document (storage + metadata)
  Future<void> deleteInfoDocument({
    required String docId,
    required String filePath,
  }) async {
    final user = _currentUser;
    if (user == null) throw Exception('Not logged in');
    if (!user.isManager && !user.isSuperAdmin && !user.isDirector) {
      throw Exception('Only managers can delete documents');
    }
    // hussienh restricted to Arsi Negele Branch
    final branch = user.isSuperAdmin ? 'Arsi Negele Branch' : _effectiveBranch;
    if (filePath.isNotEmpty) {
      try {
        await client.storage.from('branch-info-docs').remove([filePath]);
      } catch (e) {
        debugPrint('deleteInfoDocument storage error: $e');
      }
    }
    await client
        .from('branch_info_documents')
        .delete()
        .eq('id', docId)
        .eq('branch', branch);
  }

  // ─── EMPLOYEE CONTACT (PHONE / EMAIL) ────────────────────────────────────

  /// Update phone and email for an employee — branch managers can only update
  /// employees in their own branch. hussienh restricted to Arsi Negele Branch.
  Future<bool> updateEmployeeContact({
    required String employeeId,
    required String phone,
    required String email,
    required String allowedBranch,
  }) async {
    try {
      final user = _currentUser;
      if (user == null) return false;
      final isSuperAdmin = user.isSuperAdmin;
      final isManager = user.isManager;
      if (!isSuperAdmin && !isManager) return false;

      if (!isSuperAdmin) {
        final emp = await client
            .from('staff_users')
            .select('branch')
            .eq('id', employeeId)
            .maybeSingle();
        if (emp == null || emp['branch'] != allowedBranch) return false;
      }

      await client
          .from('staff_users')
          .update({
            'phone': phone.trim(),
            'email': email.trim(),
            'updated_at': DateTime.now().toIso8601String(),
          })
          .eq('id', employeeId)
          .eq('branch', allowedBranch);

      return true;
    } catch (e) {
      debugPrint('updateEmployeeContact error: $e');
      return false;
    }
  }

  // ─── AREA MANAGER MANAGEMENT (hussienh only) ─────────────────────────────

  /// Get all users with role='area_manager', including their assigned branches.
  Future<List<Map<String, dynamic>>> getAreaManagers() async {
    try {
      final managers = await client
          .from('staff_users')
          .select('id, username, full_name, staff_id, is_active, role, branch')
          .eq('role', 'area_manager')
          .order('full_name');

      final List<Map<String, dynamic>> result = [];
      for (final mgr in managers) {
        final username = mgr['username']?.toString().toUpperCase() ?? '';
        final branches = await client
            .from('area_manager_branches')
            .select('branch_name')
            .eq('area_manager_username', username);
        final branchList = (branches as List)
            .map((b) => b['branch_name']?.toString() ?? '')
            .where((b) => b.isNotEmpty)
            .toList();
        result.add({...mgr, 'assigned_branches': branchList});
      }
      return result;
    } catch (e) {
      debugPrint('getAreaManagers error: $e');
      return [];
    }
  }

  /// Get assigned branches for a specific area manager username.
  Future<List<String>> getAreaManagerBranches(String username) async {
    try {
      final response = await client
          .from('area_manager_branches')
          .select('branch_name')
          .eq('area_manager_username', username.toUpperCase());
      return (response as List)
          .map((b) => b['branch_name']?.toString() ?? '')
          .where((b) => b.isNotEmpty)
          .toList();
    } catch (e) {
      debugPrint('getAreaManagerBranches error: $e');
      return [];
    }
  }

  /// Create a new Area Manager user and assign branches.
  Future<Map<String, dynamic>> createAreaManager({
    required String fullName,
    required String username,
    required String staffId,
    required String password,
    required List<String> assignedBranches,
  }) async {
    try {
      final upperUsername = username.trim().toUpperCase();
      // Check duplicate username
      final existing = await client
          .from('staff_users')
          .select('id')
          .ilike('username', upperUsername)
          .maybeSingle();
      if (existing != null) {
        return {
          'success': false,
          'error': 'Username "$upperUsername" already exists.',
        };
      }
      // Check duplicate staff_id
      if (staffId.trim().isNotEmpty) {
        final existingStaffId = await client
            .from('staff_users')
            .select('id')
            .eq('staff_id', staffId.trim())
            .maybeSingle();
        if (existingStaffId != null) {
          return {
            'success': false,
            'error': 'Staff ID "${staffId.trim()}" already exists.',
          };
        }
      }
      // Insert user
      await client.from('staff_users').insert({
        'username': upperUsername,
        'full_name': fullName.trim(),
        'staff_id': staffId.trim().isEmpty ? null : staffId.trim(),
        'password_hash': password.trim(),
        'role': 'area_manager',
        'team': 'Management',
        'branch': assignedBranches.isNotEmpty ? assignedBranches.first : '',
        'is_active': true,
        'created_at': DateTime.now().toIso8601String(),
        'updated_at': DateTime.now().toIso8601String(),
      });
      // Assign branches
      for (final branch in assignedBranches) {
        await client.from('area_manager_branches').insert({
          'area_manager_username': upperUsername,
          'branch_name': branch,
        });
      }
      return {'success': true, 'username': upperUsername};
    } catch (e) {
      debugPrint('createAreaManager error: $e');
      return {'success': false, 'error': e.toString()};
    }
  }

  /// Update Area Manager details and branch assignments.
  Future<Map<String, dynamic>> updateAreaManager({
    required String username,
    String? fullName,
    String? staffId,
    bool? isActive,
    List<String>? assignedBranches,
  }) async {
    try {
      final upperUsername = username.toUpperCase();
      final updates = <String, dynamic>{
        'updated_at': DateTime.now().toIso8601String(),
      };
      if (fullName != null && fullName.isNotEmpty) {
        updates['full_name'] = fullName;
      }
      if (staffId != null && staffId.isNotEmpty) updates['staff_id'] = staffId;
      if (isActive != null) updates['is_active'] = isActive;

      await client
          .from('staff_users')
          .update(updates)
          .ilike('username', upperUsername);

      if (assignedBranches != null) {
        // Remove all existing assignments and re-insert
        await client
            .from('area_manager_branches')
            .delete()
            .eq('area_manager_username', upperUsername);
        for (final branch in assignedBranches) {
          await client.from('area_manager_branches').insert({
            'area_manager_username': upperUsername,
            'branch_name': branch,
          });
        }
      }
      return {'success': true};
    } catch (e) {
      debugPrint('updateAreaManager error: $e');
      return {'success': false, 'error': e.toString()};
    }
  }

  /// Remove an Area Manager: deactivate account and remove all branch assignments.
  Future<Map<String, dynamic>> deleteAreaManager({
    required String username,
  }) async {
    try {
      final upperUsername = username.toUpperCase();
      await client
          .from('area_manager_branches')
          .delete()
          .eq('area_manager_username', upperUsername);
      await client
          .from('staff_users')
          .update({
            'is_active': false,
            'updated_at': DateTime.now().toIso8601String(),
          })
          .ilike('username', upperUsername);
      return {'success': true};
    } catch (e) {
      debugPrint('deleteAreaManager error: $e');
      return {'success': false, 'error': e.toString()};
    }
  }

  // ─── PLAN MODULE ────────────────────────────────────────────────────────────

  /// Fetch all branch plan indicators for a given branch and plan period.
  /// Returns list of maps with indicator_name, indicator_category, indicator_order,
  /// is_percentage, actual_value, all monthly value columns, and cascade_indicator_key.
  Future<List<Map<String, dynamic>>> getBranchPlanData({
    required String branchName,
    required String planPeriod,
  }) async {
    try {
      final response = await client
          .from('branch_plans')
          .select(
            'id, indicator_name, indicator_category, indicator_order, '
            'is_percentage, actual_value, cascade_indicator_key, '
            'july_value, august_value, september_value, october_value, '
            'november_value, december_value, january_value, february_value, '
            'march_value, april_value, may_value, june_value',
          )
          .eq('branch_name', branchName)
          .eq('plan_period', planPeriod)
          .order('indicator_order', ascending: true);

      return List<Map<String, dynamic>>.from(response as List);
    } catch (e) {
      debugPrint('getBranchPlanData error: $e');
      return [];
    }
  }

  /// Fetch all distinct plan periods available in the system.
  /// Returns a sorted list of plan period strings (e.g. ['2025/2026', '2026/2027']).
  Future<List<String>> getAvailablePlanPeriods() async {
    try {
      final response = await client
          .from('branch_plans')
          .select('plan_period')
          .order('plan_period', ascending: false);
      final rows = List<Map<String, dynamic>>.from(response as List);
      final periods = rows
          .map((r) => r['plan_period'] as String? ?? '')
          .where((p) => p.isNotEmpty)
          .toSet()
          .toList();
      periods.sort((a, b) => b.compareTo(a)); // newest first
      return periods;
    } catch (e) {
      debugPrint('getAvailablePlanPeriods error: $e');
      return ['2026/2027'];
    }
  }

  /// Fetch all active cascade rules for a given plan period.
  /// Returns indicator_key, indicator_display_name, position_title, cascade_percentage.
  Future<List<Map<String, dynamic>>> getCascadeRules({
    required String planPeriod,
  }) async {
    return getCascadeRulesForBranch(
      planPeriod: planPeriod,
      branchName: 'Arsi Negele Branch',
    );
  }

  /// Fetch cascade rules for a specific branch and plan period.
  /// Branch-isolated: only returns rules for [branchName].
  Future<List<Map<String, dynamic>>> getCascadeRulesForBranch({
    required String planPeriod,
    required String branchName,
  }) async {
    try {
      // Query branch-specific rules only — do NOT fall back to all-branch rules
      // to prevent Arsi Negele data bleeding into other branches.
      final response = await client
          .from('plan_cascade_rules')
          .select(
            'id, indicator_key, indicator_display_name, indicator_name, '
            'position_title, cascade_percentage, is_active, branch_name, '
            'original_cso_percentage, cso_count_at_calculation',
          )
          .eq('plan_period', planPeriod)
          .eq('is_active', true)
          .eq('branch_name', branchName)
          .order('indicator_key', ascending: true)
          .order('position_title', ascending: true);
      return List<Map<String, dynamic>>.from(response as List);
    } catch (e) {
      debugPrint('getCascadeRulesForBranch ($branchName): $e');
      return [];
    }
  }

  /// Fetch individual plan data for a specific position from the v_individual_plan view.
  /// Returns all plan rows with pre-computed individual monthly values for the given position.
  Future<List<Map<String, dynamic>>> getIndividualPlanData({
    required String planPeriod,
    required String positionTitle,
  }) async {
    try {
      final response = await client
          .from('v_individual_plan')
          .select(
            'plan_id, branch_name, plan_period, indicator_name, indicator_category, '
            'indicator_order, cascade_indicator_key, is_percentage, '
            'july_value, august_value, september_value, october_value, '
            'november_value, december_value, january_value, february_value, '
            'march_value, april_value, may_value, june_value, '
            'indicator_key, cascade_indicator_display, position_title, cascade_percentage, '
            'ind_july, ind_august, ind_september, ind_october, ind_november, ind_december, '
            'ind_january, ind_february, ind_march, ind_april, ind_may, ind_june',
          )
          .eq('plan_period', planPeriod)
          .eq('position_title', positionTitle)
          .order('indicator_order', ascending: true);

      return List<Map<String, dynamic>>.from(response as List);
    } catch (e) {
      debugPrint('getIndividualPlanData error: $e');
      return [];
    }
  }

  /// Fetch the live position of an employee from staff_users by username.
  /// Returns a map with: username, full_name, staff_id, position (raw),
  /// normalized_position, branch, contact.
  /// This is the authoritative source — never use hard-coded or cached position.
  Future<Map<String, dynamic>?> getEmployeePositionByUsername(
    String username,
  ) async {
    try {
      final response = await client
          .from('staff_users')
          .select('username, full_name, staff_id, position, branch, phone')
          .ilike('username', username)
          .eq('is_active', true)
          .isFilter('deleted_at', null)
          .maybeSingle();

      return response;
    } catch (e) {
      debugPrint('getEmployeePositionByUsername error: $e');
      return null;
    }
  }

  /// Fetch all active employees belonging to Arsi Negele Branch.
  /// Uses staff_users as the authoritative source for:
  /// Employee Name, Staff ID, Position, Contact, Branch.
  /// Returns id, username, full_name, staff_id, position, team, branch, contact (phone).
  Future<List<Map<String, dynamic>>> getArsiNegeleEmployees() async {
    return getEmployeesForBranchByName('Arsi Negele Branch');
  }

  /// Fetch all active employees for ANY branch by name.
  /// Branch-isolated: only returns employees whose branch matches [branchName].
  Future<List<Map<String, dynamic>>> getEmployeesForBranchByName(
    String branchName,
  ) async {
    try {
      // Build a partial match for the branch name (e.g. 'Dilla' matches 'Dilla Branch')
      final branchPattern = '%${branchName.replaceAll(' Branch', '').trim()}%';
      final response = await client
          .from('staff_users')
          .select(
            'id, username, full_name, staff_id, position, team, branch, phone, photo_url',
          )
          .ilike('branch', branchPattern)
          .eq('is_active', true)
          .isFilter('deleted_at', null)
          .order('full_name', ascending: true);

      // Map phone to contact for UI compatibility
      final list = List<Map<String, dynamic>>.from(response as List);
      return list.map((e) {
        final m = Map<String, dynamic>.from(e);
        m['contact'] = m['phone'] ?? '';
        return m;
      }).toList();
    } catch (e) {
      debugPrint('getEmployeesForBranch error ($branchName): $e');
      return [];
    }
  }

  // ─── EMPLOYEE PHOTO MODULE ────────────────────────────────────────────────

  static const String _employeePhotosBucket = 'employee-photos';

  /// Upload or replace an employee photo in Supabase Storage.
  /// [employeeId] is the staff_users.id (stable UUID).
  /// [employeeUsername] is used for branch-scope verification.
  /// [photoBytes] is the raw image bytes (JPG/PNG/WebP).
  /// [mimeType] is 'image/jpeg', 'image/png', or 'image/webp'.
  /// Returns the storage path on success, throws a descriptive exception on failure.
  Future<String?> uploadEmployeePhoto({
    required String employeeId,
    required String employeeUsername,
    required Uint8List photoBytes,
    required String mimeType,
  }) async {
    // 1. Session check
    final user = _currentUser;
    if (user == null) {
      throw Exception('Session expired. Please log in again.');
    }

    // 2. Employee existence check
    Map<String, dynamic>? emp;
    try {
      emp = await client
          .from('staff_users')
          .select('id, branch, is_active')
          .eq('username', employeeUsername)
          .maybeSingle();
    } catch (e) {
      throw Exception(
        'Employee not found: could not query employee record. ($e)',
      );
    }
    if (emp == null) {
      throw Exception(
        'Employee not found: no record for username "$employeeUsername".',
      );
    }
    if (emp['is_active'] == false) {
      throw Exception('Employee not found: employee is inactive.');
    }

    // 3. Branch authorization check
    if (!user.isSuperAdmin && !user.isDirector && !user.isAreaManager) {
      final empBranch = (emp['branch'] as String? ?? '').toLowerCase();
      final managerBranch = user.branch.toLowerCase();
      final empBranchCore = empBranch.replaceAll(' branch', '').trim();
      final managerBranchCore = managerBranch.replaceAll(' branch', '').trim();
      if (!empBranch.contains(managerBranchCore) &&
          !managerBranch.contains(empBranchCore)) {
        debugPrint('uploadEmployeePhoto: branch mismatch — unauthorized');
        throw Exception(
          'Unauthorized: employee belongs to a different branch. '
          'You can only upload photos for employees in your authorized branch.',
        );
      }
    }

    // 4. Storage path — use employeeId directly (no subdirectory) to match RLS path expectations
    final ext = mimeType == 'image/png'
        ? 'png'
        : mimeType == 'image/webp'
        ? 'webp'
        : 'jpg';
    final storagePath = '$employeeId.$ext';

    // 5. Upload to Storage
    try {
      debugPrint(
        'uploadEmployeePhoto: uploading to bucket=$_employeePhotosBucket path=$storagePath mime=$mimeType size=${photoBytes.length}',
      );
      await client.storage
          .from(_employeePhotosBucket)
          .uploadBinary(
            storagePath,
            photoBytes,
            fileOptions: FileOptions(contentType: mimeType, upsert: true),
          );
      debugPrint('uploadEmployeePhoto: upload succeeded');
    } on StorageException catch (e) {
      debugPrint(
        'uploadEmployeePhoto storage error: statusCode=${e.statusCode} message=${e.message} error=${e.error}',
      );
      final msg = e.message.toLowerCase();
      final code = e.statusCode ?? '';
      if (code == '403' ||
          msg.contains('policy') ||
          msg.contains('denied') ||
          msg.contains('row-level security') ||
          msg.contains('rls')) {
        throw Exception(
          'Storage permission denied (${e.statusCode}): ${e.message}. '
          'This is a Storage RLS policy issue — the employee-photos bucket policies '
          'must allow uploads from the application session. '
          'Apply the latest migration to fix the Storage RLS policies.',
        );
      } else if (code == '404' ||
          msg.contains('bucket') ||
          msg.contains('not found')) {
        throw Exception(
          'Bucket/path error (${e.statusCode}): the employee-photos storage bucket was not found. '
          'Ensure the bucket exists in Supabase Storage. (${e.message})',
        );
      } else if (code == '413' ||
          msg.contains('size') ||
          msg.contains('limit')) {
        throw Exception(
          'File too large (${e.statusCode}): the photo exceeds the 25 MB storage limit. '
          'Please choose a smaller image. (${e.message})',
        );
      } else {
        throw Exception(
          'Upload failure (${e.statusCode}): could not upload photo to storage. ${e.message}',
        );
      }
    } catch (e) {
      debugPrint('uploadEmployeePhoto storage upload error: $e');
      final errStr = e.toString().toLowerCase();
      if (errStr.contains('network') ||
          errStr.contains('socket') ||
          errStr.contains('connection')) {
        throw Exception(
          'Network failure: check your internet connection and try again. ($e)',
        );
      }
      throw Exception('Upload failure: $e');
    }

    // 6. Update photo_url reference in staff_users
    try {
      await client
          .from('staff_users')
          .update({'photo_url': storagePath})
          .eq('id', employeeId);
      debugPrint(
        'uploadEmployeePhoto: photo_url updated for employee $employeeId',
      );
    } catch (e) {
      debugPrint('uploadEmployeePhoto photo-reference update error: $e');
      throw Exception(
        'Photo-reference update failure: photo was uploaded but the employee record could not be updated. ($e)',
      );
    }

    return storagePath;
  }

  /// Generate a signed URL for an employee photo (valid for 1 hour).
  Future<String?> getEmployeePhotoSignedUrl(String storagePath) async {
    try {
      if (storagePath.isEmpty) return null;
      final signedUrl = await client.storage
          .from(_employeePhotosBucket)
          .createSignedUrl(storagePath, 3600);
      return signedUrl;
    } catch (e) {
      debugPrint('getEmployeePhotoSignedUrl error: $e');
      return null;
    }
  }

  // ─── BBF MODULE ─────────────────────────────────────────────────────────────

  /// Fetch all BBF values for a branch and plan period.
  /// Returns list of {indicator_name, bbf_value, updated_by, updated_at}.
  /// BBF is branch-level data ONLY — never used in Individual Plan calculations.
  Future<List<Map<String, dynamic>>> getBranchBbf({
    required String branchName,
    required String planPeriod,
  }) async {
    try {
      final response = await client
          .from('branch_bbf')
          .select(
            'id, indicator_name, bbf_value, notes, updated_by, updated_at',
          )
          .eq('branch_name', branchName)
          .eq('plan_period', planPeriod)
          .order('indicator_name', ascending: true);
      return List<Map<String, dynamic>>.from(response as List);
    } catch (e) {
      debugPrint('getBranchBbf error: $e');
      return [];
    }
  }

  /// Upsert a single BBF value for a branch indicator.
  /// Only hussienh should call this. Persists to Supabase immediately.
  Future<bool> upsertBranchBbf({
    required String branchName,
    required String planPeriod,
    required String indicatorName,
    required double bbfValue,
    required String updatedBy,
  }) async {
    try {
      await client.from('branch_bbf').upsert({
        'branch_name': branchName,
        'plan_period': planPeriod,
        'indicator_name': indicatorName,
        'bbf_value': bbfValue,
        'updated_by': updatedBy,
        'updated_at': DateTime.now().toIso8601String(),
      }, onConflict: 'branch_name,plan_period,indicator_name');
      return true;
    } catch (e) {
      debugPrint('upsertBranchBbf error: $e');
      return false;
    }
  }

  /// Fetch Branch Total Plan from v_branch_total_plan view.
  /// Returns monthly_* (incremental) and total_* (BBF + incremental) and bbf_value per indicator.
  Future<List<Map<String, dynamic>>> getBranchTotalPlan({
    required String branchName,
    required String planPeriod,
  }) async {
    try {
      final response = await client
          .from('v_branch_total_plan')
          .select(
            'id, indicator_name, indicator_category, indicator_order, '
            'is_percentage, cascade_indicator_key, bbf_value, branch_target, '
            'monthly_july, monthly_august, monthly_september, monthly_october, '
            'monthly_november, monthly_december, monthly_january, monthly_february, '
            'monthly_march, monthly_april, monthly_may, monthly_june, '
            'total_july, total_august, total_september, total_october, '
            'total_november, total_december, total_january, total_february, '
            'total_march, total_april, total_may, total_june',
          )
          .eq('branch_name', branchName)
          .eq('plan_period', planPeriod)
          .order('indicator_order', ascending: true);
      return List<Map<String, dynamic>>.from(response as List);
    } catch (e) {
      debugPrint('getBranchTotalPlan error: $e');
      // Fallback to branch_plans if view not available
      return getBranchPlanData(branchName: branchName, planPeriod: planPeriod);
    }
  }

  // ─── AGP CONFIGURATION ────────────────────────────────────────────────────

  /// Retrieve the AGP Deposit Multiplier from Supabase app_settings.
  /// Returns 1.40 as the default if the record is not found.
  /// The multiplier is applied ONLY to Deposit when AGP View is ON.
  /// Original Deposit values in the database are NEVER modified.
  Future<double> getAgpMultiplier() async {
    try {
      final result = await client
          .from('app_settings')
          .select('setting_value')
          .eq('setting_key', 'AGP_DEPOSIT_MULTIPLIER')
          .maybeSingle();
      if (result != null && result['setting_value'] != null) {
        return double.tryParse(result['setting_value'].toString()) ?? 1.40;
      }
      return 1.40;
    } catch (e) {
      debugPrint('getAgpMultiplier error: $e');
      return 1.40;
    }
  }

  // ─── DASHBOARD QUOTE CONFIGURATION ────────────────────────────────────────

  /// Retrieve the currently selected dashboard quote index from Supabase app_settings.
  /// Returns 0 (first quote) as the default if the record is not found.
  Future<int> getSelectedQuoteIndex() async {
    try {
      final result = await client
          .from('app_settings')
          .select('setting_value')
          .eq('setting_key', 'DASHBOARD_QUOTE_INDEX')
          .maybeSingle();
      if (result != null && result['setting_value'] != null) {
        return int.tryParse(result['setting_value'].toString()) ?? 0;
      }
      return 0;
    } catch (e) {
      debugPrint('getSelectedQuoteIndex error: $e');
      return 0;
    }
  }

  /// Save the selected dashboard quote index to Supabase app_settings.
  /// Uses upsert to prevent duplicate records.
  Future<bool> saveSelectedQuoteIndex(int index) async {
    try {
      await client.from('app_settings').upsert({
        'setting_key': 'DASHBOARD_QUOTE_INDEX',
        'setting_value': index.toString(),
        'description': 'Index of the currently selected dashboard quote (0-14)',
        'updated_at': DateTime.now().toIso8601String(),
      }, onConflict: 'setting_key');
      return true;
    } catch (e) {
      debugPrint('saveSelectedQuoteIndex error: $e');
      return false;
    }
  }

  /// Calculate AGP Deposit value from the original deposit.
  /// If agpEnabled is false, returns the original value unchanged.
  /// If agpEnabled is true, returns originalDeposit × multiplier.
  /// The multiplier must come from [getAgpMultiplier].
  double calculateAgpDeposit({
    required double originalDeposit,
    required bool agpEnabled,
    required double multiplier,
  }) {
    if (!agpEnabled) return originalDeposit;
    return originalDeposit * multiplier;
  }

  /// Fetch the Branch Deposit Plan with position cascading breakdown for a given month.
  /// Returns the branch deposit target for the month and the cascading breakdown
  /// for all positions (BM, BCSM, OM, RO, CSO Pool).
  /// INDICATOR-SPECIFIC CSO POOL: Deposit CSO Pool = 25% of Branch Target.
  /// Individual CSO Target = CSO Pool ÷ Active CSO Count.
  Future<Map<String, dynamic>> getBranchDepositPlanCascading({
    required String branchName,
    required String planPeriod,
    required String month,
  }) async {
    try {
      // 1. Get deposit branch plan row
      final planRows = await getBranchPlanData(
        branchName: branchName,
        planPeriod: planPeriod,
      );

      // Find the canonical deposit row
      Map<String, dynamic>? depositRow;
      for (final row in planRows) {
        final name = row['indicator_name'] as String? ?? '';
        final key = row['cascade_indicator_key'] as String? ?? '';
        if (key == 'deposit' || _isCanonicalDepositName(name)) {
          depositRow = row;
          break;
        }
      }

      if (depositRow == null) {
        return {
          'error': 'No Deposit plan found for $branchName $planPeriod',
          'branch_deposit_target': 0.0,
          'cascading': [],
        };
      }

      // 2. Get the monthly value (stored in thousands, display × 1000)
      final monthCol = _monthToColumn(month);
      final branchDepositRaw =
          (depositRow[monthCol] as num?)?.toDouble() ?? 0.0;
      // Financial values stored in thousands — multiply by 1000 for ETB display
      final branchDepositEtb = branchDepositRaw * 1000.0;

      // 3. Get cascade rules for deposit
      final cascadeRules = await getCascadeRulesForBranch(
        planPeriod: planPeriod,
        branchName: branchName,
      );
      final depositRules = cascadeRules
          .where(
            (r) => r['indicator_key'] == 'deposit' && r['is_active'] == true,
          )
          .toList();

      // 4. Get active CSO count
      final activeCsoCount = await getActiveCsoCount(branchName);

      // 5. Build cascading breakdown
      // Position order: BM, BCSM, OM, RO, CSO Pool
      const positionOrder = [
        'Branch Manager',
        'Business & Customer Service Manager',
        'Operations Manager',
        'Relationship Officer',
        'Customer Service Officer',
      ];

      final cascading = <Map<String, dynamic>>[];

      for (final pos in positionOrder) {
        // Find rule for this position
        Map<String, dynamic>? rule;
        for (final r in depositRules) {
          final rPos = r['position_title'] as String? ?? '';
          if (_positionMatches(rPos, pos)) {
            rule = r;
            break;
          }
        }

        final isCso = _isCsoPosition(pos);

        // Pool rate: for CSO = 25% (indicator-specific), for others = their cascade %
        double poolPct;
        double individualTarget;
        double? csoPoolTarget;
        int? csoCount;

        if (isCso) {
          // CSO Pool = Branch Target × 25%
          poolPct = 25.0; // Deposit-specific CSO pool rate
          csoPoolTarget = branchDepositEtb * poolPct / 100.0;
          csoCount = activeCsoCount;
          individualTarget = activeCsoCount > 0
              ? csoPoolTarget / activeCsoCount
              : 0.0;
        } else {
          // Non-CSO: use cascade percentage from rule
          poolPct = rule != null
              ? (rule['cascade_percentage'] as num?)?.toDouble() ?? 0.0
              : _getDefaultDepositCascadePct(pos);
          individualTarget = branchDepositEtb * poolPct / 100.0;
        }

        cascading.add({
          'position': pos,
          'position_short': _shortPositionName(pos),
          'cascade_pct': poolPct,
          'is_cso': isCso,
          'cso_pool_target': csoPoolTarget,
          'cso_count': csoCount,
          'individual_target': individualTarget,
        });
      }

      return {
        'branch_deposit_target': branchDepositEtb,
        'branch_deposit_raw': branchDepositRaw,
        'month': month,
        'plan_period': planPeriod,
        'branch_name': branchName,
        'active_cso_count': activeCsoCount,
        'cascading': cascading,
      };
    } catch (e) {
      debugPrint('getBranchDepositPlanCascading error: $e');
      return {
        'error': e.toString(),
        'branch_deposit_target': 0.0,
        'cascading': [],
      };
    }
  }

  /// Get the 12-month deposit plan with cascading for all months.
  Future<List<Map<String, dynamic>>> getBranchDepositPlan12Month({
    required String branchName,
    required String planPeriod,
  }) async {
    try {
      final planRows = await getBranchPlanData(
        branchName: branchName,
        planPeriod: planPeriod,
      );

      Map<String, dynamic>? depositRow;
      for (final row in planRows) {
        final name = row['indicator_name'] as String? ?? '';
        final key = row['cascade_indicator_key'] as String? ?? '';
        if (key == 'deposit' || _isCanonicalDepositName(name)) {
          depositRow = row;
          break;
        }
      }

      if (depositRow == null) return [];

      const months = [
        'July',
        'August',
        'September',
        'October',
        'November',
        'December',
        'January',
        'February',
        'March',
        'April',
        'May',
        'June',
      ];

      final result = <Map<String, dynamic>>[];
      for (final month in months) {
        final col = _monthToColumn(month);
        final rawVal = (depositRow[col] as num?)?.toDouble() ?? 0.0;
        result.add({
          'month': month,
          'branch_deposit_raw': rawVal,
          'branch_deposit_etb': rawVal * 1000.0,
        });
      }
      return result;
    } catch (e) {
      debugPrint('getBranchDepositPlan12Month error: $e');
      return [];
    }
  }

  /// Default deposit cascade percentage for a position (used when no rule found).
  double _getDefaultDepositCascadePct(String position) {
    final p = position.toLowerCase();
    if (p.contains('branch manager')) return 30.0;
    if (p.contains('business') && p.contains('customer')) return 25.0;
    if (p.contains('operations manager')) return 10.0;
    if (p.contains('relationship officer')) return 10.0;
    if (p.contains('customer service officer') || p == 'cso') return 25.0;
    return 0.0;
  }

  /// Short display name for a position.
  String _shortPositionName(String position) {
    final p = position.toLowerCase();
    if (p.contains('branch manager')) return 'BM';
    if (p.contains('business') && p.contains('customer')) return 'BCSM';
    if (p.contains('operations manager')) return 'OM';
    if (p.contains('relationship officer')) return 'RO';
    if (p.contains('customer service officer') || p == 'cso') return 'CSO Pool';
    return position;
  }

  /// Upsert a manually entered Branch Target for a specific indicator.
  /// Only hussienh should call this. Target is NEVER overwritten by recalculation.
  Future<bool> upsertBranchTarget({
    required String branchName,
    required String planPeriod,
    required String indicatorName,
    required double targetValue,
  }) async {
    try {
      await client.from('branch_targets').upsert({
        'branch_name': branchName,
        'plan_period': planPeriod,
        'indicator_name': indicatorName,
        'target_value': targetValue,
        'updated_by': 'hussienh',
        'updated_at': DateTime.now().toIso8601String(),
      }, onConflict: 'branch_name,plan_period,indicator_name');
      return true;
    } catch (e) {
      debugPrint('upsertBranchTarget error: $e');
      return false;
    }
  }

  /// Get all manually entered branch targets for a branch and period.
  Future<Map<String, double>> getBranchTargets({
    required String branchName,
    required String planPeriod,
  }) async {
    try {
      final response = await client
          .from('branch_targets')
          .select('indicator_name, target_value')
          .eq('branch_name', branchName)
          .eq('plan_period', planPeriod);
      final result = <String, double>{};
      for (final row in (response as List)) {
        final name = row['indicator_name'] as String? ?? '';
        final val = (row['target_value'] as num?)?.toDouble() ?? 0.0;
        if (name.isNotEmpty) result[name] = val;
      }
      return result;
    } catch (e) {
      debugPrint('getBranchTargets error: $e');
      return {};
    }
  }

  // ─── PLAN SOURCE UPLOADS ─────────────────────────────────────────────────────

  /// Upload a plan document (Annual Branch Plan or Position Cascading Point)
  /// to Supabase Storage and record metadata in plan_source_uploads.
  /// Only hussienh should call this.
  Future<Map<String, dynamic>> uploadPlanDocument({
    required String branchName,
    required String planPeriod,
    required String uploadType,
    // 'annual_branch_plan' | 'position_cascading_point'
    required Uint8List fileBytes,
    required String fileName,
    required String mimeType,
    String? positionTitle,
    String? notes,
  }) async {
    try {
      // Build storage path
      final sanitizedBranch = branchName.replaceAll(' ', '_').toLowerCase();
      final sanitizedPeriod = planPeriod.replaceAll('-', '_');
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final ext = fileName.contains('.') ? fileName.split('.').last : 'jpg';
      final storagePath =
          'plan-documents/$sanitizedBranch/$sanitizedPeriod/$uploadType/${timestamp}_$fileName';

      // Upload to Supabase Storage
      await client.storage
          .from('plan-documents')
          .uploadBinary(
            storagePath,
            fileBytes,
            fileOptions: FileOptions(contentType: mimeType, upsert: true),
          );

      // Get current max version for this type
      final existing = await client
          .from('plan_source_uploads')
          .select('version_number')
          .eq('branch_name', branchName)
          .eq('plan_period', planPeriod)
          .eq('upload_type', uploadType)
          .order('version_number', ascending: false)
          .limit(1);

      int nextVersion = 1;
      if (existing.isNotEmpty) {
        nextVersion = ((existing.first['version_number'] as int?) ?? 0) + 1;
      }

      // Insert metadata record (trigger will deactivate old versions)
      final result = await client
          .from('plan_source_uploads')
          .insert({
            'branch_name': branchName,
            'plan_period': planPeriod,
            'upload_type': uploadType,
            'position_title': positionTitle,
            'file_path': storagePath,
            'file_name': fileName,
            'file_size': fileBytes.length,
            'mime_type': mimeType,
            'version_number': nextVersion,
            'is_active': true,
            'notes': notes,
            'uploaded_by': 'hussienh',
          })
          .select()
          .single();

      return {'success': true, 'upload': result, 'path': storagePath};
    } catch (e) {
      debugPrint('uploadPlanDocument error: $e');
      return {'success': false, 'error': e.toString()};
    }
  }

  /// Get all plan source uploads for a branch and period.
  Future<List<Map<String, dynamic>>> getPlanSourceUploads({
    required String branchName,
    required String planPeriod,
    String? uploadType,
    bool activeOnly = false,
  }) async {
    try {
      var query = client
          .from('plan_source_uploads')
          .select(
            'id, upload_type, position_title, file_path, file_name, '
            'file_size, mime_type, version_number, is_active, notes, '
            'uploaded_by, uploaded_at, replaced_at',
          )
          .eq('branch_name', branchName)
          .eq('plan_period', planPeriod);

      if (uploadType != null) {
        query = query.eq('upload_type', uploadType);
      }
      if (activeOnly) {
        query = query.eq('is_active', true);
      }

      final response = await query.order('uploaded_at', ascending: false);
      return List<Map<String, dynamic>>.from(response as List);
    } catch (e) {
      debugPrint('getPlanSourceUploads error: $e');
      return [];
    }
  }

  /// Get a signed URL for a plan document (private bucket).
  Future<String?> getPlanDocumentSignedUrl(
    String filePath, {
    int expiresInSeconds = 3600,
  }) async {
    try {
      final url = await client.storage
          .from('plan-documents')
          .createSignedUrl(filePath, expiresInSeconds);
      return url;
    } catch (e) {
      debugPrint('getPlanDocumentSignedUrl error: $e');
      return null;
    }
  }

  /// Delete a plan document from storage and mark as inactive.
  Future<bool> deletePlanDocument(String uploadId, String filePath) async {
    try {
      await client.storage.from('plan-documents').remove([filePath]);
      await client
          .from('plan_source_uploads')
          .update({
            'is_active': false,
            'updated_at': DateTime.now().toIso8601String(),
          })
          .eq('id', uploadId);
      return true;
    } catch (e) {
      debugPrint('deletePlanDocument error: $e');
      return false;
    }
  }

  // ─── MONTHLY OVERRIDES (hussienh-only) ──────────────────────────────────────

  /// Upsert a hussienh-entered Monthly override for a specific indicator/month.
  /// This value takes precedence over the uploaded/calculated monthly value.
  Future<bool> upsertMonthlyOverride({
    required String branchName,
    required String planPeriod,
    required String indicatorName,
    required String month,
    required double overrideValue,
  }) async {
    try {
      await client.from('monthly_overrides').upsert({
        'branch_name': branchName,
        'plan_period': planPeriod,
        'indicator_name': indicatorName,
        'month': month,
        'override_value': overrideValue,
        'updated_by': 'hussienh',
        'updated_at': DateTime.now().toIso8601String(),
      }, onConflict: 'branch_name,plan_period,indicator_name,month');
      return true;
    } catch (e) {
      debugPrint('upsertMonthlyOverride error: $e');
      return false;
    }
  }

  /// Get all monthly overrides for a branch/period as a map:
  /// key = 'indicatorName|month', value = override_value
  Future<Map<String, double>> getMonthlyOverrides({
    required String branchName,
    required String planPeriod,
  }) async {
    try {
      final response = await client
          .from('monthly_overrides')
          .select('indicator_name, month, override_value')
          .eq('branch_name', branchName)
          .eq('plan_period', planPeriod);
      final result = <String, double>{};
      for (final row in (response as List)) {
        final name = row['indicator_name'] as String? ?? '';
        final month = row['month'] as String? ?? '';
        final val = (row['override_value'] as num?)?.toDouble() ?? 0.0;
        if (name.isNotEmpty && month.isNotEmpty) {
          result['$name|$month'] = val;
        }
      }
      return result;
    } catch (e) {
      debugPrint('getMonthlyOverrides error: $e');
      return {};
    }
  }

  /// Returns true if the indicator name contains the word "account" (case-insensitive).
  /// Used to apply the ÷100 rule: Account-named values are stored ×100 and must be
  /// divided by 100 before display or calculation.
  static bool isAccountIndicator(String indicatorName) {
    return indicatorName.toLowerCase().contains('account');
  }

  /// Apply the Account ÷100 rule to a raw value.
  /// If [indicatorName] contains "account", divide by 100 exactly once.
  /// Pass [alreadyNormalized]=true to skip division (prevents double-division).
  static double applyAccountDivRule(
    double rawValue,
    String indicatorName, {
    bool alreadyNormalized = false,
  }) {
    if (alreadyNormalized) return rawValue;
    if (isAccountIndicator(indicatorName)) return rawValue / 100.0;
    return rawValue;
  }

  // ─── CSO CASCADING ENGINE ─────────────────────────────────────────────────

  /// Returns the count of active Customer Service Officers in a branch.
  /// Reads from the live staff_users table — never hard-coded.
  /// Used for CSO percentage division: Uploaded CSO % ÷ CSO Count.
  Future<int> getActiveCsoCount(String branchName) async {
    try {
      // Try DB function first
      try {
        final result = await client.rpc(
          'get_active_cso_count',
          params: {'p_branch_name': branchName},
        );
        if (result != null) return (result as int?) ?? 0;
      } catch (_) {}
      // Fallback: direct query
      final response = await client
          .from('staff_users')
          .select('id, position, role')
          .eq('is_active', true)
          .ilike('branch', branchName);
      int count = 0;
      for (final row in (response as List)) {
        final pos = (row['position'] as String? ?? '').toLowerCase().trim();
        final role = (row['role'] as String? ?? '').toLowerCase().trim();
        if (pos.contains('customer service officer') ||
            pos == 'cso' ||
            role.contains('customer service officer')) {
          count++;
        }
      }
      return count;
    } catch (e) {
      debugPrint('getActiveCsoCount error: $e');
      return 0;
    }
  }

  /// Get the current document plan status for a branch/period.
  /// Returns: 'PLAN_ACTIVE' | 'PLAN_INCOMPLETE' | 'NO_DATA'
  Future<String> getDocumentPlanStatus({
    required String branchName,
    required String planPeriod,
  }) async {
    try {
      try {
        final result = await client.rpc(
          'get_document_plan_status',
          params: {'p_branch_name': branchName, 'p_plan_period': planPeriod},
        );
        if (result != null) return result.toString();
      } catch (_) {}
      // Fallback: check plan_source_uploads directly
      final uploads = await client
          .from('plan_source_uploads')
          .select('upload_type, is_active')
          .ilike('branch_name', branchName)
          .eq('plan_period', planPeriod)
          .eq('is_active', true);
      final list = (uploads as List).cast<Map<String, dynamic>>();
      final hasFinancial = list.any(
        (u) =>
            u['upload_type'] == 'financial_nonfinancial_plan' ||
            u['upload_type'] == 'annual_branch_plan' ||
            u['upload_type'] == 'non_financial_plan',
      );
      final hasCascading = list.any(
        (u) => u['upload_type'] == 'position_cascading_point',
      );
      if (hasFinancial && hasCascading) return 'PLAN_ACTIVE';
      if (hasFinancial || hasCascading) return 'PLAN_INCOMPLETE';
      return 'NO_DATA';
    } catch (e) {
      debugPrint('getDocumentPlanStatus error: $e');
      return 'NO_DATA';
    }
  }

  /// Deactivate all plan data for a branch when a source document is deleted.
  /// This implements the CRITICAL DATA-INTEGRITY REQUIREMENT:
  /// Deleting either source document → dependent plan data becomes NO DATA.
  Future<void> _deactivateBranchPlanData({
    required String branchName,
    required String planPeriod,
    required String uploadType,
    required String deletedBy,
  }) async {
    try {
      final isFinancialPlan =
          uploadType == 'financial_nonfinancial_plan' ||
          uploadType == 'annual_branch_plan' ||
          uploadType == 'non_financial_plan';
      final isCascadingPoint = uploadType == 'position_cascading_point';

      if (isFinancialPlan) {
        // Deactivate uploaded_branch_plan_rows
        await client
            .from('uploaded_branch_plan_rows')
            .update({'is_active': false})
            .eq('branch_name', branchName)
            .eq('plan_period', planPeriod);
        debugPrint(
          '_deactivateBranchPlanData: deactivated uploaded_branch_plan_rows for $branchName',
        );
      }

      if (isCascadingPoint) {
        // Deactivate uploaded_cascade_rows
        await client
            .from('uploaded_cascade_rows')
            .update({'is_active': false})
            .eq('branch_name', branchName)
            .eq('plan_period', planPeriod);
        // Deactivate plan_cascade_rules derived from this branch's uploads
        try {
          await client
              .from('plan_cascade_rules')
              .update({'is_active': false})
              .eq('branch_name', branchName)
              .eq('plan_period', planPeriod);
        } catch (_) {}
        // Deactivate CSO tracking records
        try {
          await client
              .from('cso_cascade_tracking')
              .update({'status': 'deactivated'})
              .eq('branch_name', branchName)
              .eq('plan_period', planPeriod);
        } catch (_) {}
        debugPrint(
          '_deactivateBranchPlanData: deactivated cascade rules for $branchName',
        );
      }

      // Update document_plan_status
      try {
        await client
            .from('document_plan_status')
            .upsert(
              {
                'branch_name': branchName,
                'plan_period': planPeriod,
                'has_financial_plan': isFinancialPlan ? false : null,
                'has_cascading_guidelines': isCascadingPoint ? false : null,
                'plan_status': 'NO_DATA',
                'last_recalculated_by': deletedBy,
                'updated_at': DateTime.now().toIso8601String(),
              },
              onConflict: 'branch_name,plan_period',
              ignoreDuplicates: false,
            );
      } catch (_) {}
    } catch (e) {
      debugPrint('_deactivateBranchPlanData error: $e');
    }
  }

  /// Recalculate CSO KPIs for a branch when employee data changes.
  /// Called when: employee added/removed/transferred/position changed.
  /// Only recalculates CSO-specific cascade percentages.
  Future<void> recalculateCsoKpisForBranch({
    required String branchName,
    required String planPeriod,
  }) async {
    try {
      // Check if cascading guidelines are active for this branch
      final status = await getDocumentPlanStatus(
        branchName: branchName,
        planPeriod: planPeriod,
      );
      if (status == 'NO_DATA') return;

      // Get current active CSO count
      final csoCount = await getActiveCsoCount(branchName);

      // Get uploaded CSO cascade rows for this branch
      final uploadedCsoRows = await client
          .from('uploaded_cascade_rows')
          .select()
          .eq('branch_name', branchName)
          .eq('plan_period', planPeriod)
          .eq('is_active', true)
          .ilike('position_title', '%customer service officer%');

      for (final row in (uploadedCsoRows as List)) {
        final originalPct =
            (row['original_cso_percentage'] as num?)?.toDouble() ??
            (row['cascade_percentage'] as num?)?.toDouble() ??
            0.0;
        final indicatorKey = row['indicator_key'] as String? ?? '';
        final month = row['applicable_month'] as String?;

        if (indicatorKey.isEmpty || originalPct == 0) continue;

        double calculatedPct;
        bool zeroCsoError = false;

        if (csoCount == 0) {
          calculatedPct = 0.0;
          zeroCsoError = true;
          debugPrint(
            'recalculateCsoKpisForBranch: Cannot Cascade — No Customer Service Officer Found in $branchName',
          );
        } else {
          calculatedPct = originalPct / csoCount;
        }

        // Update plan_cascade_rules with recalculated percentage
        try {
          final query = client
              .from('plan_cascade_rules')
              .update({
                'cascade_percentage': calculatedPct,
                'original_cso_percentage': originalPct,
                'cso_count_at_calculation': csoCount,
                'updated_at': DateTime.now().toIso8601String(),
              })
              .eq('branch_name', branchName)
              .eq('plan_period', planPeriod)
              .eq('indicator_key', indicatorKey)
              .ilike('position_title', '%customer service officer%');
          if (month != null && month.isNotEmpty) {
            await query.eq('applicable_month', month);
          } else {
            await query;
          }
        } catch (e) {
          debugPrint('recalculateCsoKpisForBranch update error: $e');
        }

        // Log to cso_cascade_tracking
        try {
          await client
              .from('cso_cascade_tracking')
              .upsert(
                {
                  'branch_name': branchName,
                  'plan_period': planPeriod,
                  'applicable_month': month,
                  'indicator_key': indicatorKey,
                  'indicator_name':
                      row['indicator_name'] as String? ?? indicatorKey,
                  'position_title': 'Customer Service Officer',
                  'source_upload_id': row['source_upload_id'],
                  'original_cso_percentage': originalPct,
                  'active_cso_count': csoCount,
                  'calculated_individual_pct': calculatedPct,
                  'status': zeroCsoError ? 'zero_cso_error' : 'active',
                  'zero_cso_error': zeroCsoError,
                  'error_message': zeroCsoError
                      ? 'Cannot Cascade — No Customer Service Officer Found'
                      : null,
                  'updated_at': DateTime.now().toIso8601String(),
                },
                onConflict: 'branch_name,plan_period,indicator_key',
                ignoreDuplicates: false,
              );
        } catch (_) {}
      }

      debugPrint(
        'recalculateCsoKpisForBranch: recalculated CSO KPIs for $branchName (CSO count: $csoCount)',
      );
    } catch (e) {
      debugPrint('recalculateCsoKpisForBranch error: $e');
    }
  }

  /// Apply CSO percentage division when saving cascade rules from uploaded document.
  /// For CSO positions: Uploaded CSO % ÷ Current Active CSO Count = Individual CSO KPI %
  /// For non-CSO positions: preserve uploaded percentage as-is.
  /// INDICATOR-SPECIFIC: uses the correct pool rate per indicator.
  Future<void> _applyCsoCascadePercentages({
    required String uploadId,
    required String branchName,
    required String planPeriod,
    required List<Map<String, dynamic>> cascadeRows,
  }) async {
    final csoCount = await getActiveCsoCount(branchName);
    debugPrint(
      '_applyCsoCascadePercentages: branch=$branchName csoCount=$csoCount',
    );

    for (final row in cascadeRows) {
      final positionTitle = row['position_title'] as String? ?? '';
      final indicatorKey = row['indicator_key'] as String? ?? '';
      final month = row['applicable_month'] as String?;
      final uploadedPct =
          (row['cascade_percentage'] as num?)?.toDouble() ?? 0.0;

      if (indicatorKey.isEmpty || positionTitle.isEmpty) continue;

      final isCso =
          positionTitle.toLowerCase().contains('customer service officer') ||
          positionTitle.toLowerCase() == 'cso';

      double finalPct = uploadedPct;
      double? originalCsoPct;
      int? csoCountUsed;
      bool zeroCsoError = false;

      if (isCso) {
        // INDICATOR-SPECIFIC CSO POOL RATE
        // Use the uploaded percentage as the pool rate (it comes from the guidelines doc).
        // If the uploaded doc doesn't specify, fall back to the indicator-specific default.
        final indicatorDefaultPoolPct = _getIndicatorCsoPoolPct(indicatorKey);
        // The uploaded percentage IS the pool rate for CSO
        originalCsoPct = uploadedPct > 0
            ? uploadedPct
            : indicatorDefaultPoolPct;

        if (csoCount == 0) {
          finalPct = 0.0;
          zeroCsoError = true;
          debugPrint(
            '_applyCsoCascadePercentages: Cannot Cascade — No CSO Found in $branchName for $indicatorKey',
          );
        } else {
          finalPct = originalCsoPct / csoCount;
          csoCountUsed = csoCount;
          debugPrint(
            '_applyCsoCascadePercentages: $indicatorKey CSO pool=$originalCsoPct% ÷ $csoCount = $finalPct%',
          );
        }

        // Log to cso_cascade_tracking
        try {
          await client
              .from('cso_cascade_tracking')
              .upsert(
                {
                  'branch_name': branchName,
                  'plan_period': planPeriod,
                  'applicable_month': month,
                  'indicator_key': indicatorKey,
                  'indicator_name':
                      row['indicator_name'] as String? ?? indicatorKey,
                  'position_title': 'Customer Service Officer',
                  'source_upload_id': uploadId,
                  'source_document_name':
                      row['source_document_name'] as String?,
                  'original_cso_percentage': originalCsoPct,
                  'active_cso_count': csoCount,
                  'calculated_individual_pct': finalPct,
                  'status': zeroCsoError ? 'zero_cso_error' : 'active',
                  'zero_cso_error': zeroCsoError,
                  'error_message': zeroCsoError
                      ? 'Cannot Cascade — No Customer Service Officer Found'
                      : null,
                  'updated_at': DateTime.now().toIso8601String(),
                },
                onConflict: 'branch_name,plan_period,indicator_key',
                ignoreDuplicates: false,
              );
        } catch (_) {}
      }

      // Update the cascade row with the final (possibly divided) percentage
      // and store original CSO percentage for traceability
      try {
        final updateData = <String, dynamic>{
          'cascade_percentage': finalPct,
          'updated_at': DateTime.now().toIso8601String(),
        };
        if (isCso) {
          updateData['original_cso_percentage'] = originalCsoPct;
        }
        if (month != null && month.isNotEmpty) {
          updateData['applicable_month'] = month;
        }

        final q = client
            .from('plan_cascade_rules')
            .update(updateData)
            .eq('branch_name', branchName)
            .eq('plan_period', planPeriod)
            .eq('indicator_key', indicatorKey)
            .eq('position_title', positionTitle);
        await q;
      } catch (e) {
        debugPrint('_applyCsoCascadePercentages update rule error: $e');
      }

      // Also update uploaded_cascade_rows with original_cso_percentage
      if (isCso) {
        try {
          await client
              .from('uploaded_cascade_rows')
              .update({
                'original_cso_percentage': originalCsoPct,
                'cascade_percentage': finalPct,
              })
              .eq('source_upload_id', uploadId)
              .eq('indicator_key', indicatorKey)
              .eq('position_title', positionTitle);
        } catch (_) {}
      }
    }
  }

  /// Get individual plan data for a specific employee (by username).
  /// Computes: Branch Monthly Target × Cascade % for each applicable indicator.
  /// PRIMARY SOURCE: plan_cascade_rules (populated when documents are saved).
  /// FALLBACK SOURCE: uploaded_cascade_rows + uploaded_branch_plan_rows (direct document read).
  /// SPECIAL RULE for CSO: cascade_percentage already contains the divided value
  /// (Uploaded CSO % ÷ Active CSO Count) — applied during document save.
  Future<Map<String, dynamic>> getEmployeeIndividualPlan({
    required String employeeUsername,
    required String planPeriod,
    required String month,
  }) async {
    try {
      // 1. Get employee's live position from staff_users
      final empData = await getEmployeePositionByUsername(employeeUsername);
      if (empData == null) {
        return {'error': 'Employee not found', 'rows': []};
      }

      final rawPosition = empData['position'] as String? ?? '';
      final normalizedPosition = _normalizePositionForCascade(rawPosition);

      if (normalizedPosition == null || normalizedPosition.isEmpty) {
        return {
          'error': 'Requires Configuration',
          'employee': empData,
          'rows': [],
        };
      }

      final employeeBranch =
          empData['branch'] as String? ?? 'Arsi Negele Branch';

      // 2. Check document plan status — if NO_DATA, return empty plan
      // (applies to ALL branches — document-driven plan is authoritative)
      final isArsiNegele = employeeBranch.toLowerCase().contains('arsi negele');
      final planStatus = await getDocumentPlanStatus(
        branchName: employeeBranch,
        planPeriod: planPeriod,
      );
      // For Arsi Negele: only block if BOTH documents are missing AND plan_cascade_rules is also empty
      // For other branches: block on NO_DATA — BUT also allow if branch_plans has seeded data
      if (!isArsiNegele && planStatus == 'NO_DATA') {
        // Check if branch_plans has seeded data for this branch (e.g. Dilla Branch)
        final seededRows = await getBranchPlanData(
          branchName: employeeBranch,
          planPeriod: planPeriod,
        );
        if (seededRows.isEmpty) {
          return {
            'error': 'NO_DATA',
            'plan_status': 'NO_DATA',
            'employee': empData,
            'position': normalizedPosition,
            'rows': [],
          };
        }
        // Branch has seeded plan data — proceed with cascade rules check
      }

      // 3. Get branch plan data (monthly incremental only — BBF excluded)
      final branchPlan = await getBranchPlanData(
        branchName: employeeBranch,
        planPeriod: planPeriod,
      );

      // 3b. Get monthly overrides so hussienh-edited Monthly values are used
      final monthlyOverrides = await getMonthlyOverrides(
        branchName: employeeBranch,
        planPeriod: planPeriod,
      );

      // 4. Get cascade rules for this position (branch-isolated)
      final cascadeRules = await getCascadeRulesForBranch(
        planPeriod: planPeriod,
        branchName: employeeBranch,
      );
      final positionRules = cascadeRules
          .where(
            (r) =>
                _positionMatches(
                  r['position_title'] as String? ?? '',
                  normalizedPosition,
                ) &&
                r['is_active'] == true,
          )
          .toList();

      // 4b. DOCUMENT-DRIVEN FALLBACK: if plan_cascade_rules has no data for this
      // branch/position, read directly from uploaded_cascade_rows + uploaded_branch_plan_rows.
      // This handles ALL branches including Arsi Negele — uploaded documents are authoritative.
      if (positionRules.isEmpty) {
        debugPrint(
          'getEmployeeIndividualPlan: plan_cascade_rules empty for '
          '$employeeBranch/$normalizedPosition — trying document-driven fallback',
        );
        return await _buildIndividualPlanFromUploadedDocs(
          empData: empData,
          normalizedPosition: normalizedPosition,
          employeeBranch: employeeBranch,
          planPeriod: planPeriod,
          month: month,
          monthlyOverrides: monthlyOverrides,
          branchPlan: branchPlan,
        );
      }

      if (positionRules.isEmpty) {
        return {
          'error': 'Requires Configuration',
          'employee': empData,
          'position': normalizedPosition,
          'rows': [],
        };
      }

      // 5. Build individual plan rows
      final monthCol = _monthToColumn(month);
      final rows = <Map<String, dynamic>>[];

      // For CSO positions: get active CSO count once (used for all indicators)
      final isCsoPos = _isCsoPosition(normalizedPosition);
      int activeCsoCount = 0;
      if (isCsoPos) {
        activeCsoCount = await getActiveCsoCount(employeeBranch);
        debugPrint(
          'getEmployeeIndividualPlan: CSO position, branch=$employeeBranch, activeCsoCount=$activeCsoCount',
        );
      }

      for (final rule in positionRules) {
        final indicatorKey = rule['indicator_key'] as String? ?? '';

        // INDICATOR-SPECIFIC CSO POOL LOGIC:
        // For CSO positions, the cascade_percentage in plan_cascade_rules stores
        // the POOL rate (e.g., 25% for Deposit). We must divide by active CSO count
        // at runtime to get the individual CSO target percentage.
        // For non-CSO positions, cascade_percentage is the direct individual rate.
        double cascadePct;
        double? originalCsoPct;
        int? csoCountUsed;

        if (isCsoPos) {
          // Get the pool rate: prefer cso_pool_percentage column, then cascade_percentage,
          // then indicator-specific default
          final storedPoolPct = (rule['cso_pool_percentage'] as num?)
              ?.toDouble();
          final storedCascadePct =
              (rule['cascade_percentage'] as num?)?.toDouble() ?? 0.0;
          final indicatorDefaultPoolPct = _getIndicatorCsoPoolPct(indicatorKey);

          // Pool rate priority: cso_pool_percentage > cascade_percentage (if it's the pool rate) > indicator default
          originalCsoPct =
              storedPoolPct ??
              (storedCascadePct > 0
                  ? storedCascadePct
                  : indicatorDefaultPoolPct);

          if (activeCsoCount == 0) {
            cascadePct = 0.0;
          } else {
            cascadePct = originalCsoPct / activeCsoCount;
          }
          csoCountUsed = activeCsoCount;

          debugPrint(
            'getEmployeeIndividualPlan: CSO $indicatorKey pool=$originalCsoPct% ÷ $activeCsoCount = $cascadePct%',
          );
        } else {
          cascadePct = (rule['cascade_percentage'] as num?)?.toDouble() ?? 0.0;
          originalCsoPct = (rule['original_cso_percentage'] as num?)
              ?.toDouble();
          csoCountUsed = (rule['cso_count_at_calculation'] as num?)?.toInt();
        }

        if (cascadePct == 0 && originalCsoPct == null) continue;

        // Find matching branch plan row(s) for this indicator key
        final matchingPlanRows = branchPlan
            .where(
              (bp) =>
                  bp['cascade_indicator_key'] == indicatorKey ||
                  _indicatorKeyMatches(
                    bp['indicator_name'] as String? ?? '',
                    indicatorKey,
                  ),
            )
            .toList();

        if (matchingPlanRows.isEmpty) continue;

        for (final planRow in matchingPlanRows) {
          // For deposit-category rows: only allow canonical deposit aliases
          // (Deposit / Deposit Mobilization / Total Deposit).
          // Skip non-canonical deposit sub-indicators like Incremental Deposit,
          // IFB Deposit, Deposit Growth, etc. to prevent duplicate rows.
          final cat = (planRow['indicator_category'] as String? ?? '')
              .toLowerCase();
          final indName = (planRow['indicator_name'] as String? ?? '');
          if (cat == 'deposit' && !_isCanonicalDepositName(indName)) continue;

          final branchMonthlyTarget =
              (planRow[monthCol] as num?)?.toDouble() ?? 0.0;
          final branchActual =
              (planRow['actual_value'] as num?)?.toDouble() ?? 0.0;

          // Apply monthly override if hussienh has set one for this indicator/month
          final overrideKey = '${planRow['indicator_name']}|$month';
          final effectiveMonthly = monthlyOverrides.containsKey(overrideKey)
              ? monthlyOverrides[overrideKey]!
              : branchMonthlyTarget;

          final displayName = planRow['indicator_name'] as String? ?? '';
          const bool needsDiv100 = false;

          double normalizedMonthly = effectiveMonthly;
          double normalizedActual = branchActual;

          const bool isAccountAmountIndicator = false;

          double individualTarget;
          double individualActual;
          if (isAccountAmountIndicator) {
            individualTarget = normalizedMonthly;
            individualActual = normalizedActual;
          } else {
            individualTarget = normalizedMonthly * cascadePct / 100.0;
            individualActual = normalizedActual * cascadePct / 100.0;
          }

          rows.add({
            'indicator_key': indicatorKey,
            'indicator_name': displayName,
            'indicator_display_name':
                rule['indicator_display_name'] ?? displayName,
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
            'is_account_amount_indicator': isAccountAmountIndicator,
            'account_div100_applied': needsDiv100,
          });
        }
      }

      // Sort by indicator_order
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
      };
    } catch (e) {
      debugPrint('getEmployeeIndividualPlan error: $e');
      return {'error': e.toString(), 'rows': []};
    }
  }

  /// Document-driven individual plan builder.
  /// Called when plan_cascade_rules has no data for the employee's branch/position.
  /// Reads directly from uploaded_cascade_rows + uploaded_branch_plan_rows.
  /// Applies CSO special rule: Uploaded CSO % ÷ Current Active CSO Count.
  Future<Map<String, dynamic>> _buildIndividualPlanFromUploadedDocs({
    required Map<String, dynamic> empData,
    required String normalizedPosition,
    required String employeeBranch,
    required String planPeriod,
    required String month,
    required Map<String, double> monthlyOverrides,
    required List<Map<String, dynamic>> branchPlan,
  }) async {
    try {
      // Step 1: Read active cascade rows for this branch/position from uploaded docs
      final cascadeResponse = await client
          .from('uploaded_cascade_rows')
          .select(
            'id, indicator_key, indicator_name, indicator_name_normalized, '
            'indicator_display_name, '
            'position_title, cascade_percentage, original_cso_percentage, '
            'applicable_month, is_active',
          )
          .eq('branch_name', employeeBranch)
          .eq('plan_period', planPeriod)
          .eq('is_active', true);

      final allCascadeRows = List<Map<String, dynamic>>.from(
        cascadeResponse as List,
      );

      // Filter by position with robust matching
      final positionCascadeRows = allCascadeRows
          .where(
            (r) => _positionMatches(
              r['position_title'] as String? ?? '',
              normalizedPosition,
            ),
          )
          .toList();

      if (positionCascadeRows.isEmpty) {
        debugPrint(
          '_buildIndividualPlanFromUploadedDocs: no cascade rows for '
          '$employeeBranch/$normalizedPosition in uploaded_cascade_rows',
        );
        return {
          'error': 'Requires Configuration',
          'employee': empData,
          'position': normalizedPosition,
          'rows': [],
          'source': 'uploaded_docs_fallback',
        };
      }

      // Step 2: Determine if CSO and get live CSO count
      final isCso = _isCsoPosition(normalizedPosition);
      int csoCount = 0;
      if (isCso) {
        csoCount = await getActiveCsoCount(employeeBranch);
        debugPrint(
          '_buildIndividualPlanFromUploadedDocs: CSO position, '
          'branch=$employeeBranch, csoCount=$csoCount',
        );
        if (csoCount == 0) {
          return {
            'error': 'Cannot Cascade — No Customer Service Officer Found',
            'employee': empData,
            'position': normalizedPosition,
            'rows': [],
            'source': 'uploaded_docs_fallback',
          };
        }
      }

      // Step 3: Read uploaded branch plan rows for this branch
      final uploadedPlanResponse = await client
          .from('uploaded_branch_plan_rows')
          .select(
            'id, indicator_name, indicator_name_normalized, indicator_category, '
            'indicator_order, '
            'is_percentage, cascade_indicator_key, '
            'july_value, august_value, september_value, october_value, '
            'november_value, december_value, january_value, february_value, '
            'march_value, april_value, may_value, june_value, annual_value',
          )
          .eq('branch_name', employeeBranch)
          .eq('plan_period', planPeriod)
          .eq('is_active', true);

      final uploadedPlanRows = List<Map<String, dynamic>>.from(
        uploadedPlanResponse as List,
      );

      // Merge with branch_plans — prefer uploaded rows, fall back to branch_plans
      final effectivePlanRows = uploadedPlanRows.isNotEmpty
          ? uploadedPlanRows
          : branchPlan;

      // Step 4: Build individual plan rows
      final monthCol = _monthToColumn(month);
      final rows = <Map<String, dynamic>>[];

      for (final cascadeRow in positionCascadeRows) {
        final indicatorKey = cascadeRow['indicator_key'] as String? ?? '';
        final cascadeIndicatorName =
            cascadeRow['indicator_name'] as String? ?? '';
        final cascadeIndicatorNorm =
            cascadeRow['indicator_name_normalized'] as String? ??
            _normalizeIndicatorName(cascadeIndicatorName);
        final applicableMonth = cascadeRow['applicable_month'] as String?;

        // Month matching: if cascade row has a specific month, it must match
        if (applicableMonth != null &&
            applicableMonth.isNotEmpty &&
            applicableMonth.toLowerCase() != month.toLowerCase()) {
          continue;
        }

        // Determine the original (pre-division) CSO percentage
        // Priority: original_cso_percentage field → cascade_percentage (for CSO rows)
        final storedOriginalCsoPct =
            (cascadeRow['original_cso_percentage'] as num?)?.toDouble();
        final storedCascadePct =
            (cascadeRow['cascade_percentage'] as num?)?.toDouble() ?? 0.0;

        // For CSO: use original_cso_percentage if available, else use cascade_percentage as original
        final uploadedCsoPct = isCso
            ? (storedOriginalCsoPct ?? storedCascadePct)
            : storedCascadePct;

        // Calculate effective cascade percentage
        double effectiveCascadePct;
        double? originalCsoPct;
        int? csoCountUsed;

        if (isCso) {
          // CSO special rule: divide uploaded percentage by current active CSO count
          originalCsoPct = uploadedCsoPct;
          csoCountUsed = csoCount;
          effectiveCascadePct = csoCount > 0 ? uploadedCsoPct / csoCount : 0.0;
          debugPrint(
            '_buildIndividualPlanFromUploadedDocs: CSO calc '
            '$uploadedCsoPct / $csoCount = $effectiveCascadePct for $indicatorKey',
          );
        } else {
          effectiveCascadePct = storedCascadePct;
        }

        if (effectiveCascadePct == 0) continue;

        // Find matching plan row(s) for this indicator
        // PRIMARY: match by indicator_key or cascade_indicator_key
        // SECONDARY: match by normalized indicator name (robust fuzzy match)
        List<Map<String, dynamic>> matchingPlanRows = effectivePlanRows
            .where(
              (bp) =>
                  (bp['cascade_indicator_key'] != null &&
                      bp['cascade_indicator_key'] == indicatorKey) ||
                  _indicatorKeyMatches(
                    bp['indicator_name'] as String? ?? '',
                    indicatorKey,
                  ),
            )
            .toList();

        // SECONDARY: if no key match, try name-based matching
        if (matchingPlanRows.isEmpty && cascadeIndicatorName.isNotEmpty) {
          matchingPlanRows = effectivePlanRows
              .where(
                (bp) => _indicatorNamesMatch(
                  bp['indicator_name'] as String? ?? '',
                  cascadeIndicatorName,
                ),
              )
              .toList();
        }

        // If no match in uploaded plan rows, try branch_plans as fallback
        if (matchingPlanRows.isEmpty && effectivePlanRows != branchPlan) {
          matchingPlanRows = branchPlan
              .where(
                (bp) =>
                    (bp['cascade_indicator_key'] != null &&
                        bp['cascade_indicator_key'] == indicatorKey) ||
                    _indicatorKeyMatches(
                      bp['indicator_name'] as String? ?? '',
                      indicatorKey,
                    ) ||
                    (cascadeIndicatorName.isNotEmpty &&
                        _indicatorNamesMatch(
                          bp['indicator_name'] as String? ?? '',
                          cascadeIndicatorName,
                        )),
              )
              .toList();
        }

        if (matchingPlanRows.isEmpty) {
          debugPrint(
            '_buildIndividualPlanFromUploadedDocs: no plan row match for '
            'indicatorKey=$indicatorKey cascadeIndicatorName=$cascadeIndicatorName',
          );
          continue;
        }

        for (final planRow in matchingPlanRows) {
          // For deposit-category rows: only allow canonical deposit aliases
          // (Deposit / Deposit Mobilization / Total Deposit).
          // Skip non-canonical deposit sub-indicators like Incremental Deposit,
          // IFB Deposit, Deposit Growth, etc. to prevent duplicate rows.
          final cat = (planRow['indicator_category'] as String? ?? '')
              .toLowerCase();
          final indName = (planRow['indicator_name'] as String? ?? '');
          if (cat == 'deposit' && !_isCanonicalDepositName(indName)) continue;

          final branchMonthlyTarget =
              (planRow[monthCol] as num?)?.toDouble() ?? 0.0;
          final branchActual =
              (planRow['actual_value'] as num?)?.toDouble() ?? 0.0;

          // Apply monthly override if set
          final overrideKey = '${planRow['indicator_name']}|$month';
          final effectiveMonthly = monthlyOverrides.containsKey(overrideKey)
              ? monthlyOverrides[overrideKey]!
              : branchMonthlyTarget;

          final displayName =
              cascadeRow['indicator_display_name'] as String? ??
              cascadeRow['indicator_name'] as String? ??
              planRow['indicator_name'] as String? ??
              '';

          final individualTarget =
              effectiveMonthly * effectiveCascadePct / 100.0;
          final individualActual = branchActual * effectiveCascadePct / 100.0;

          rows.add({
            'indicator_key': indicatorKey,
            'indicator_name': planRow['indicator_name'] ?? displayName,
            'indicator_display_name': displayName,
            'indicator_category': planRow['indicator_category'] ?? '',
            'branch_monthly_target': effectiveMonthly,
            'branch_actual': branchActual,
            'cascade_percentage': effectiveCascadePct,
            'original_cso_percentage': originalCsoPct,
            'cso_count_at_calculation': csoCountUsed,
            'individual_target': individualTarget,
            'individual_actual': individualActual,
            'is_percentage': planRow['is_percentage'] ?? false,
            'indicator_order': planRow['indicator_order'] ?? 99,
            'is_account_amount_indicator': false,
            'account_div100_applied': false,
            'source': 'uploaded_docs_fallback',
          });
        }
      }

      // Sort by indicator_order
      rows.sort(
        (a, b) => ((a['indicator_order'] as int?) ?? 99).compareTo(
          (b['indicator_order'] as int?) ?? 99,
        ),
      );

      debugPrint(
        '_buildIndividualPlanFromUploadedDocs: built ${rows.length} rows '
        'for $employeeBranch/$normalizedPosition/$month',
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
      debugPrint('_buildIndividualPlanFromUploadedDocs error: $e');
      return {
        'error': e.toString(),
        'employee': empData,
        'position': normalizedPosition,
        'rows': [],
      };
    }
  }

  /// Robust position matching: handles CSO/Customer Service Officer variants,
  /// capitalization differences, and harmless naming variations.
  bool _positionMatches(String rulePosition, String employeePosition) {
    if (rulePosition.isEmpty || employeePosition.isEmpty) return false;
    final r = rulePosition.toLowerCase().trim();
    final e = employeePosition.toLowerCase().trim();
    if (r == e) return true;

    // Normalize both and compare
    final rNorm =
        _normalizePositionForCascade(rulePosition)?.toLowerCase() ?? r;
    final eNorm =
        _normalizePositionForCascade(employeePosition)?.toLowerCase() ?? e;
    return rNorm == eNorm;
  }

  /// Robust indicator key matching: handles minor naming differences.
  /// CRITICAL: For deposit indicators, uses exact matching to prevent
  /// "total_deposit" from matching "incremental_deposit" or vice versa.
  /// CANONICAL DEPOSIT: "deposit", "deposit_mobilization", "total_deposit" are
  /// all treated as the same canonical DEPOSIT indicator.
  bool _indicatorKeyMatches(String indicatorName, String indicatorKey) {
    if (indicatorName.isEmpty || indicatorKey.isEmpty) return false;
    final n = indicatorName.toLowerCase().trim();
    final k = indicatorKey.toLowerCase().trim();
    if (n == k) return true;
    // Remove spaces/underscores/hyphens and compare
    final nClean = n.replaceAll(RegExp(r'[\s_\-]+'), '');
    final kClean = k.replaceAll(RegExp(r'[\s_\-]+'), '');
    if (nClean == kClean) return true;
    // Also compare indicator name against key (e.g. "Total Deposit" vs "total_deposit")
    // by converting the name to a key format and comparing
    final nAsKey = n.replaceAll(RegExp(r'[\s\-]+'), '_');
    if (nAsKey == k) return true;

    // CANONICAL DEPOSIT: treat deposit / deposit_mobilization / total_deposit as the same
    final nCanon = _canonicalDepositKey(nClean) ?? _canonicalDepositKey(nAsKey);
    final kCanon = _canonicalDepositKey(kClean) ?? _canonicalDepositKey(k);
    if (nCanon != null && kCanon != null && nCanon == kCanon) return true;

    // For other deposit-related keys, require exact match to prevent cross-contamination
    // between Incremental Deposit, IFB Deposit, etc.
    const strictDepositKeys = {
      'incremental_deposit',
      'incrementaldeposit',
      'ifb_deposit',
      'ifbdeposit',
      'deposit_growth',
      'depositgrowth',
    };
    if (strictDepositKeys.contains(kClean) ||
        strictDepositKeys.contains(nClean) ||
        strictDepositKeys.contains(k) ||
        strictDepositKeys.contains(nAsKey)) {
      // Only match if both normalized versions are identical (already checked above)
      return false;
    }
    return false;
  }

  /// Normalize position string to match cascade rule position_title values.
  String? _normalizePositionForCascade(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final p = raw.toLowerCase().trim();
    if (p == 'bm' || p.contains('branch manager')) return 'Branch Manager';
    if (p == 'bcsm' ||
        (p.contains('business') && p.contains('customer')) ||
        p.contains('customer service manager')) {
      return 'Business & Customer Service Manager';
    }
    if (p == 'om' || p.contains('operations manager')) {
      return 'Operations Manager';
    }
    if (p == 'ro' || p.contains('relationship officer')) {
      return 'Relationship Officer';
    }
    if (p == 'cso' || p.contains('customer service officer')) {
      return 'Customer Service Officer';
    }
    return raw;
  }

  /// Convert month name to branch_plans column name.
  String _monthToColumn(String month) {
    const map = {
      'July': 'july_value',
      'August': 'august_value',
      'September': 'september_value',
      'October': 'october_value',
      'November': 'november_value',
      'December': 'december_value',
      'January': 'january_value',
      'February': 'february_value',
      'March': 'march_value',
      'April': 'april_value',
      'May': 'may_value',
      'June': 'june_value',
    };
    return map[month] ?? 'july_value';
  }

  // ─── PLAN UPLOAD STAGING (Review/Save flow) ──────────────────────────────────

  /// Stage an uploaded document for review before Save confirmation.
  /// Stores file in Supabase Storage and records in plan_upload_staging.
  Future<Map<String, dynamic>> stagePlanDocument({
    required String branchName,
    required String planPeriod,
    required String uploadType,
    required Uint8List fileBytes,
    required String fileName,
    required String mimeType,
    String? notes,
  }) async {
    try {
      final currentUsername = currentUser?.username ?? 'hussienh';
      final sanitizedBranch = branchName.replaceAll(' ', '_').toLowerCase();
      final sanitizedPeriod = planPeriod.replaceAll('-', '_');
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final storagePath =
          'plan-documents/$sanitizedBranch/$sanitizedPeriod/staging/$uploadType/${timestamp}_$fileName';

      // Upload file to Supabase Storage
      await client.storage
          .from('plan-documents')
          .uploadBinary(
            storagePath,
            fileBytes,
            fileOptions: FileOptions(contentType: mimeType, upsert: true),
          );

      // Insert staging record — RLS now uses open anon policy (fixed in migration 20260831000000)
      final result = await client
          .from('plan_upload_staging')
          .insert({
            'branch_name': branchName,
            'plan_period': planPeriod,
            'upload_type': uploadType,
            'file_name': fileName,
            'file_path': storagePath,
            'file_size': fileBytes.length,
            'mime_type': mimeType,
            'uploaded_by': currentUsername,
            'status': 'pending_review',
            'notes': notes,
          })
          .select()
          .single();

      return {'success': true, 'record': result};
    } catch (e) {
      debugPrint('stagePlanDocument error: $e');
      return {'success': false, 'error': e.toString()};
    }
  }

  /// Get all staged documents (pending_review) for a branch/period.
  Future<List<Map<String, dynamic>>> getStagedDocuments({
    required String branchName,
    required String planPeriod,
  }) async {
    try {
      final response = await client
          .from('plan_upload_staging')
          .select(
            'id, upload_type, file_name, file_path, file_size, mime_type, '
            'uploaded_by, uploaded_at, status, saved_at, saved_by, notes',
          )
          .eq('branch_name', branchName)
          .eq('plan_period', planPeriod)
          .order('uploaded_at', ascending: false);
      return List<Map<String, dynamic>>.from(response as List);
    } catch (e) {
      debugPrint('getStagedDocuments error: $e');
      return [];
    }
  }

  /// Confirm Save: mark staged document as saved and promote to plan_source_uploads.
  /// This makes it the active source for calculations.
  /// After saving, syncs the uploaded document's indicator data to branch_plans
  /// and plan_cascade_rules so they become the authoritative calculation source.
  Future<Map<String, dynamic>> confirmSaveStagedDocument({
    required String stagingId,
    required String branchName,
    required String planPeriod,
    required String uploadType,
    required String filePath,
    required int fileSize,
    required String mimeType,
    List<Map<String, dynamic>>? parsedBranchPlanRows,
    List<Map<String, dynamic>>? parsedCascadeRows,
  }) async {
    try {
      final currentUsername = currentUser?.username ?? 'hussienh';

      // Mark staging record as saved
      await client
          .from('plan_upload_staging')
          .update({
            'status': 'saved',
            'saved_at': DateTime.now().toIso8601String(),
            'saved_by': currentUsername,
          })
          .eq('id', stagingId);

      // Get current max version
      final existing = await client
          .from('plan_source_uploads')
          .select('version_number')
          .eq('branch_name', branchName)
          .eq('plan_period', planPeriod)
          .eq('upload_type', uploadType)
          .order('version_number', ascending: false)
          .limit(1);

      int nextVersion = 1;
      if ((existing as List).isNotEmpty) {
        nextVersion = ((existing.first['version_number'] as int?) ?? 0) + 1;
      }

      // Deactivate previous active uploads of same type
      await client
          .from('plan_source_uploads')
          .update({'is_active': false})
          .eq('branch_name', branchName)
          .eq('plan_period', planPeriod)
          .eq('upload_type', uploadType)
          .eq('is_active', true);

      // Insert as new active source
      final result = await client
          .from('plan_source_uploads')
          .insert({
            'branch_name': branchName,
            'plan_period': planPeriod,
            'upload_type': uploadType,
            'file_path': filePath,
            'file_name': filePath.split('/').last,
            'file_size': fileSize,
            'mime_type': mimeType,
            'version_number': nextVersion,
            'is_active': true,
            'uploaded_by': currentUsername,
          })
          .select()
          .single();

      final uploadId = result['id'] as String;

      // Apply parsed document data to DB tables so they become the authoritative source
      if (uploadType == 'annual_branch_plan' &&
          parsedBranchPlanRows != null &&
          parsedBranchPlanRows.isNotEmpty) {
        await _applyParsedBranchPlanToDb(
          uploadId: uploadId,
          branchName: branchName,
          planPeriod: planPeriod,
          rows: parsedBranchPlanRows,
        );
      } else if (uploadType == 'annual_branch_plan') {
        // Fallback: sync existing indicator mappings
        await _syncBranchPlanIndicatorMappings(
          uploadId: uploadId,
          branchName: branchName,
          planPeriod: planPeriod,
        );
      }

      // Handle financial_nonfinancial_plan (combined Financial & Non-Financial Plan)
      if ((uploadType == 'financial_nonfinancial_plan') &&
          parsedBranchPlanRows != null &&
          parsedBranchPlanRows.isNotEmpty) {
        await _applyParsedBranchPlanToDb(
          uploadId: uploadId,
          branchName: branchName,
          planPeriod: planPeriod,
          rows: parsedBranchPlanRows,
        );
      } else if (uploadType == 'financial_nonfinancial_plan') {
        await _syncBranchPlanIndicatorMappings(
          uploadId: uploadId,
          branchName: branchName,
          planPeriod: planPeriod,
        );
      }

      if (uploadType == 'position_cascading_point' &&
          parsedCascadeRows != null &&
          parsedCascadeRows.isNotEmpty) {
        await _applyParsedCascadeRulesToDb(
          uploadId: uploadId,
          branchName: branchName,
          planPeriod: planPeriod,
          rows: parsedCascadeRows,
        );
      } else if (uploadType == 'position_cascading_point') {
        // Fallback: sync existing cascade rules and apply CSO division
        await _syncCascadingPointMappings(
          uploadId: uploadId,
          branchName: branchName,
          planPeriod: planPeriod,
        );
        // Recalculate CSO percentages using current employee data
        await recalculateCsoKpisForBranch(
          branchName: branchName,
          planPeriod: planPeriod,
        );
      }

      // Update document_plan_status after save
      try {
        final newStatus = await getDocumentPlanStatus(
          branchName: branchName,
          planPeriod: planPeriod,
        );
        await client
            .from('document_plan_status')
            .upsert(
              {
                'branch_name': branchName,
                'plan_period': planPeriod,
                'has_financial_plan':
                    uploadType == 'financial_nonfinancial_plan' ||
                    uploadType == 'annual_branch_plan' ||
                    uploadType == 'non_financial_plan',
                'has_cascading_guidelines':
                    uploadType == 'position_cascading_point',
                'plan_status': newStatus,
                'last_recalculated_by': currentUsername,
                'updated_at': DateTime.now().toIso8601String(),
              },
              onConflict: 'branch_name,plan_period',
              ignoreDuplicates: false,
            );
      } catch (_) {}

      return {'success': true, 'record': result, 'upload_id': uploadId};
    } catch (e) {
      debugPrint('confirmSaveStagedDocument error: $e');
      return {'success': false, 'error': e.toString()};
    }
  }

  /// Apply parsed Branch Plan rows from uploaded document to branch_plans table.
  /// This makes the uploaded document the authoritative source for all plan data.
  Future<void> _applyParsedBranchPlanToDb({
    required String uploadId,
    required String branchName,
    required String planPeriod,
    required List<Map<String, dynamic>> rows,
  }) async {
    try {
      // Store parsed rows in uploaded_branch_plan_rows
      // Deactivate previous rows for this branch/period
      await client
          .from('uploaded_branch_plan_rows')
          .update({'is_active': false})
          .eq('branch_name', branchName)
          .eq('plan_period', planPeriod);

      // Insert new parsed rows with normalized indicator names
      final toInsert = rows.map((r) {
        final indicatorName = r['indicator_name'] as String? ?? '';
        return {
          'source_upload_id': uploadId,
          'branch_name': branchName,
          'plan_period': planPeriod,
          'indicator_name': indicatorName,
          'indicator_name_normalized': _normalizeIndicatorName(indicatorName),
          'indicator_category': r['indicator_category'] ?? 'General',
          'indicator_order': r['indicator_order'] ?? 99,
          'is_percentage': r['is_percentage'] ?? false,
          'bbf_value': r['bbf_value'] ?? 0,
          'july_value': r['july_value'] ?? 0,
          'august_value': r['august_value'] ?? 0,
          'september_value': r['september_value'] ?? 0,
          'october_value': r['october_value'] ?? 0,
          'november_value': r['november_value'] ?? 0,
          'december_value': r['december_value'] ?? 0,
          'january_value': r['january_value'] ?? 0,
          'february_value': r['february_value'] ?? 0,
          'march_value': r['march_value'] ?? 0,
          'april_value': r['april_value'] ?? 0,
          'may_value': r['may_value'] ?? 0,
          'june_value': r['june_value'] ?? 0,
          'annual_value': r['annual_value'] ?? 0,
          'cascade_indicator_key': r['cascade_indicator_key'],
          'is_active': true,
        };
      }).toList();

      if (toInsert.isNotEmpty) {
        await client.from('uploaded_branch_plan_rows').insert(toInsert);
      }

      // Now upsert into branch_plans so the uploaded data drives all calculations
      for (final row in rows) {
        final indicatorName = row['indicator_name'] as String? ?? '';
        if (indicatorName.isEmpty) continue;

        // Check if row exists
        final existing = await client
            .from('branch_plans')
            .select('id')
            .eq('branch_name', branchName)
            .eq('plan_period', planPeriod)
            .eq('indicator_name', indicatorName)
            .maybeSingle();

        final data = {
          'branch_name': branchName,
          'plan_period': planPeriod,
          'indicator_name': indicatorName,
          'indicator_category': row['indicator_category'] ?? 'General',
          'indicator_order': row['indicator_order'] ?? 99,
          'is_percentage': row['is_percentage'] ?? false,
          'july_value': row['july_value'] ?? 0,
          'august_value': row['august_value'] ?? 0,
          'september_value': row['september_value'] ?? 0,
          'october_value': row['october_value'] ?? 0,
          'november_value': row['november_value'] ?? 0,
          'december_value': row['december_value'] ?? 0,
          'january_value': row['january_value'] ?? 0,
          'february_value': row['february_value'] ?? 0,
          'march_value': row['march_value'] ?? 0,
          'april_value': row['april_value'] ?? 0,
          'may_value': row['may_value'] ?? 0,
          'june_value': row['june_value'] ?? 0,
          'parsed_from_upload_id': uploadId,
          'updated_at': DateTime.now().toIso8601String(),
        };

        if (row['cascade_indicator_key'] != null) {
          data['cascade_indicator_key'] = row['cascade_indicator_key'];
        }

        if (existing != null) {
          await client
              .from('branch_plans')
              .update(data)
              .eq('id', existing['id'].toString());
        } else {
          data['created_at'] = DateTime.now().toIso8601String();
          await client.from('branch_plans').insert(data);
        }
      }

      // Also upsert BBF values if provided
      for (final row in rows) {
        final indicatorName = row['indicator_name'] as String? ?? '';
        final bbf = (row['bbf_value'] as num?)?.toDouble() ?? 0.0;
        if (indicatorName.isEmpty || bbf == 0) continue;
        await client.from('branch_bbf').upsert({
          'branch_name': branchName,
          'plan_period': planPeriod,
          'indicator_name': indicatorName,
          'bbf_value': bbf,
          'updated_by': 'hussienh',
          'updated_at': DateTime.now().toIso8601String(),
        }, onConflict: 'branch_name,plan_period,indicator_name');
      }

      debugPrint(
        'Applied ${rows.length} parsed Branch Plan rows to branch_plans for $branchName $planPeriod',
      );
    } catch (e) {
      debugPrint('_applyParsedBranchPlanToDb error: $e');
    }
  }

  /// Apply parsed Cascade rows from uploaded document to plan_cascade_rules table.
  /// This makes the uploaded document the authoritative source for all cascade percentages.
  Future<void> _applyParsedCascadeRulesToDb({
    required String uploadId,
    required String branchName,
    required String planPeriod,
    required List<Map<String, dynamic>> rows,
  }) async {
    try {
      // Store parsed rows in uploaded_cascade_rows
      await client
          .from('uploaded_cascade_rows')
          .update({'is_active': false})
          .eq('branch_name', branchName)
          .eq('plan_period', planPeriod);

      final toInsert = rows.map((r) {
        final indicatorName = r['indicator_name'] as String? ?? '';
        final positionTitle = r['position_title'] as String? ?? '';
        final cascadePct = (r['cascade_percentage'] as num?)?.toDouble() ?? 0.0;
        // Determine original_cso_percentage:
        // If OCR provided it explicitly, use that; otherwise for CSO positions use cascade_percentage
        final isCso =
            positionTitle.toLowerCase().contains('customer service officer') ||
            positionTitle.toLowerCase() == 'cso';
        final originalCsoPct = r['original_cso_percentage'] != null
            ? (r['original_cso_percentage'] as num?)?.toDouble()
            : (isCso ? cascadePct : null);

        return {
          'source_upload_id': uploadId,
          'branch_name': branchName,
          'plan_period': planPeriod,
          'indicator_key': r['indicator_key'] ?? '',
          'indicator_name': indicatorName,
          'indicator_name_normalized': _normalizeIndicatorName(indicatorName),
          'indicator_display_name': r['indicator_display_name'],
          'position_title': positionTitle,
          'cascade_percentage': cascadePct,
          'unit': r['unit'],
          'notes': r['notes'],
          'applicable_month': r['applicable_month'],
          // Store the ORIGINAL (pre-division) CSO percentage for traceability
          'original_cso_percentage': originalCsoPct,
          'is_active': true,
        };
      }).toList();

      if (toInsert.isNotEmpty) {
        await client.from('uploaded_cascade_rows').insert(toInsert);
      }

      // Upsert into plan_cascade_rules so the uploaded data drives all calculations
      for (final row in rows) {
        final indicatorKey = row['indicator_key'] as String? ?? '';
        final positionTitle = row['position_title'] as String? ?? '';
        if (indicatorKey.isEmpty || positionTitle.isEmpty) continue;

        final cascadePct =
            (row['cascade_percentage'] as num?)?.toDouble() ?? 0.0;

        // Check if rule exists
        final existing = await client
            .from('plan_cascade_rules')
            .select('id')
            .eq('plan_period', planPeriod)
            .eq('indicator_key', indicatorKey)
            .eq('position_title', positionTitle)
            .eq('branch_name', branchName)
            .maybeSingle();

        final data = {
          'plan_period': planPeriod,
          'indicator_key': indicatorKey,
          'indicator_name': row['indicator_name'] ?? indicatorKey,
          'indicator_display_name':
              row['indicator_display_name'] ??
              row['indicator_name'] ??
              indicatorKey,
          'position_title': positionTitle,
          'cascade_percentage': cascadePct,
          'is_active': true,
          'branch_name': branchName,
          'parsed_from_upload_id': uploadId,
          'updated_at': DateTime.now().toIso8601String(),
        };

        if (existing != null) {
          await client
              .from('plan_cascade_rules')
              .update(data)
              .eq('id', existing['id'].toString());
        } else {
          data['created_at'] = DateTime.now().toIso8601String();
          await client.from('plan_cascade_rules').insert(data);
        }
      }

      debugPrint(
        'Applied ${rows.length} parsed Cascade rows to plan_cascade_rules for $planPeriod',
      );

      // CRITICAL: Apply CSO percentage division AFTER inserting all rules.
      // For CSO positions: Uploaded CSO % ÷ Current Active CSO Count.
      // For non-CSO positions: percentage is preserved as-is.
      await _applyCsoCascadePercentages(
        uploadId: uploadId,
        branchName: branchName,
        planPeriod: planPeriod,
        cascadeRows: rows,
      );
    } catch (e) {
      debugPrint('_applyParsedCascadeRulesToDb error: $e');
    }
  }

  /// Get the active (document-driven) Branch Plan rows for a branch/period.
  /// Returns parsed rows from uploaded_branch_plan_rows if available,
  /// otherwise falls back to branch_plans table.
  Future<List<Map<String, dynamic>>> getDocumentDrivenBranchPlanRows({
    required String branchName,
    required String planPeriod,
  }) async {
    try {
      final response = await client
          .from('uploaded_branch_plan_rows')
          .select()
          .eq('branch_name', branchName)
          .eq('plan_period', planPeriod)
          .eq('is_active', true)
          .order('indicator_order', ascending: true);
      final rows = List<Map<String, dynamic>>.from(response as List);
      if (rows.isNotEmpty) return rows;
      // Fallback to branch_plans
      return getBranchPlanData(branchName: branchName, planPeriod: planPeriod);
    } catch (e) {
      debugPrint('getDocumentDrivenBranchPlanRows error: $e');
      return getBranchPlanData(branchName: branchName, planPeriod: planPeriod);
    }
  }

  /// Get the active (document-driven) Cascade rows for a branch/period.
  /// Branch-isolated: returns only cascade rows for [branchName].
  /// Returns parsed rows from uploaded_cascade_rows if available,
  /// otherwise falls back to plan_cascade_rules table.
  Future<List<Map<String, dynamic>>> getDocumentDrivenCascadeRows({
    required String planPeriod,
    String? branchName,
  }) async {
    try {
      var query = client
          .from('uploaded_cascade_rows')
          .select()
          .eq('plan_period', planPeriod)
          .eq('is_active', true);
      if (branchName != null && branchName.isNotEmpty) {
        query = query.eq('branch_name', branchName);
      }
      final response = await query.order('indicator_key', ascending: true);
      final rows = List<Map<String, dynamic>>.from(response as List);
      if (rows.isNotEmpty) return rows;
      // Fallback to plan_cascade_rules (branch-filtered)
      return getCascadeRulesForBranch(
        planPeriod: planPeriod,
        branchName: branchName ?? 'Arsi Negele Branch',
      );
    } catch (e) {
      debugPrint('getDocumentDrivenCascadeRows error: $e');
      return getCascadeRulesForBranch(
        planPeriod: planPeriod,
        branchName: branchName ?? 'Arsi Negele Branch',
      );
    }
  }

  /// Delete ALL plan documents (staged + active) for a branch/period.
  /// Only hussienh can call this. Requires confirmation in UI.
  Future<Map<String, dynamic>> deleteAllPlanDocuments({
    required String branchName,
    required String planPeriod,
    required String deletedBy,
  }) async {
    try {
      // Get all active source uploads to delete from storage
      final activeUploads = await client
          .from('plan_source_uploads')
          .select('id, file_path')
          .eq('branch_name', branchName)
          .eq('plan_period', planPeriod)
          .eq('is_active', true);

      // Get all staged documents to delete from storage
      final stagedDocs = await client
          .from('plan_upload_staging')
          .select('id, file_path')
          .eq('branch_name', branchName)
          .eq('plan_period', planPeriod)
          .eq('status', 'pending_review');

      // Delete files from storage
      final allPaths = [
        ...(activeUploads as List).map((r) => r['file_path'] as String? ?? ''),
        ...(stagedDocs as List).map((r) => r['file_path'] as String? ?? ''),
      ].where((p) => p.isNotEmpty).toList();

      if (allPaths.isNotEmpty) {
        try {
          await client.storage.from('plan-documents').remove(allPaths);
        } catch (e) {
          debugPrint('deleteAllPlanDocuments storage remove error: $e');
        }
      }

      // Deactivate all active source uploads
      await client
          .from('plan_source_uploads')
          .update({
            'is_active': false,
            'deleted_by': deletedBy,
            'deleted_at': DateTime.now().toIso8601String(),
            'delete_reason': 'Deleted all by $deletedBy',
          })
          .eq('branch_name', branchName)
          .eq('plan_period', planPeriod)
          .eq('is_active', true);

      // Discard all staged documents
      await client
          .from('plan_upload_staging')
          .update({'status': 'discarded'})
          .eq('branch_name', branchName)
          .eq('plan_period', planPeriod)
          .eq('status', 'pending_review');

      // Deactivate parsed rows
      await client
          .from('uploaded_branch_plan_rows')
          .update({'is_active': false})
          .eq('branch_name', branchName)
          .eq('plan_period', planPeriod);

      await client
          .from('uploaded_cascade_rows')
          .update({'is_active': false})
          .eq('branch_name', branchName)
          .eq('plan_period', planPeriod);

      // CRITICAL: Deactivate cascade rules and CSO tracking — both source docs deleted
      try {
        await client
            .from('plan_cascade_rules')
            .update({'is_active': false})
            .eq('branch_name', branchName)
            .eq('plan_period', planPeriod);
      } catch (_) {}
      try {
        await client
            .from('cso_cascade_tracking')
            .update({'status': 'deactivated'})
            .eq('branch_name', branchName)
            .eq('plan_period', planPeriod);
      } catch (_) {}
      // Update document_plan_status to NO_DATA
      try {
        await client
            .from('document_plan_status')
            .upsert(
              {
                'branch_name': branchName,
                'plan_period': planPeriod,
                'has_financial_plan': false,
                'has_cascading_guidelines': false,
                'plan_status': 'NO_DATA',
                'last_recalculated_by': deletedBy,
                'updated_at': DateTime.now().toIso8601String(),
              },
              onConflict: 'branch_name,plan_period',
              ignoreDuplicates: false,
            );
      } catch (_) {}

      return {'success': true, 'deleted_count': allPaths.length};
    } catch (e) {
      debugPrint('deleteAllPlanDocuments error: $e');
      return {'success': false, 'error': e.toString()};
    }
  }

  /// Get document source info for a branch/period.
  /// Returns info about which documents are currently active as sources.
  Future<Map<String, dynamic>> getDocumentSourceInfo({
    required String branchName,
    required String planPeriod,
  }) async {
    try {
      final uploads = await client
          .from('plan_source_uploads')
          .select('upload_type, file_name, uploaded_at, version_number')
          .eq('branch_name', branchName)
          .eq('plan_period', planPeriod)
          .eq('is_active', true);

      final branchPlanDoc = (uploads as List)
          .where(
            (u) =>
                u['upload_type'] == 'financial_nonfinancial_plan' ||
                u['upload_type'] == 'annual_branch_plan' ||
                u['upload_type'] == 'non_financial_plan',
          )
          .firstOrNull;
      final cascadeDoc = (uploads)
          .where((u) => u['upload_type'] == 'position_cascading_point')
          .firstOrNull;

      // Check if parsed rows exist — MUST filter by branch_name to avoid cross-branch bleed
      final parsedBranchRows = await client
          .from('uploaded_branch_plan_rows')
          .select('id')
          .eq('branch_name', branchName)
          .eq('plan_period', planPeriod)
          .eq('is_active', true)
          .limit(1);

      final parsedCascadeRows = await client
          .from('uploaded_cascade_rows')
          .select('id')
          .eq('branch_name', branchName)
          .eq('plan_period', planPeriod)
          .eq('is_active', true)
          .limit(1);

      return {
        'branch_plan_doc': branchPlanDoc,
        'cascade_doc': cascadeDoc,
        'has_parsed_branch_plan': (parsedBranchRows as List).isNotEmpty,
        'has_parsed_cascade': (parsedCascadeRows as List).isNotEmpty,
        'active_uploads': List<Map<String, dynamic>>.from(uploads),
        'plan_status': branchPlanDoc != null && cascadeDoc != null
            ? 'PLAN_ACTIVE'
            : (branchPlanDoc != null || cascadeDoc != null)
            ? 'PLAN_INCOMPLETE'
            : 'NO_DATA',
      };
    } catch (e) {
      debugPrint('getDocumentSourceInfo error: $e');
      return {};
    }
  }

  // ─── SHARE PLAN DOCUMENTS ────────────────────────────────────────────────────

  /// Upload a generated plan export (PDF/PNG) to shared-plan-exports bucket
  /// and record it in shared_plan_documents for the specified employees.
  /// Only hussienh should call this.
  Future<Map<String, dynamic>> sharePlanDocumentWithEmployees({
    required Uint8List fileBytes,
    required String fileName,
    required String mimeType,
    required String documentType,
    required String planPeriod,
    required List<String> sharedWithUsernames,
    String branchName = 'Arsi Negele Branch',
    String? month,
    String? notes,
  }) async {
    try {
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final storagePath =
          'shared-plan-exports/$branchName/${planPeriod.replaceAll('-', '_')}/$documentType/${timestamp}_$fileName';

      // Upload to storage
      await client.storage
          .from('shared-plan-exports')
          .uploadBinary(
            storagePath,
            fileBytes,
            fileOptions: FileOptions(contentType: mimeType, upsert: true),
          );

      // Record in shared_plan_documents
      final result = await client
          .from('shared_plan_documents')
          .insert({
            'shared_by': 'hussienh',
            'document_type': documentType,
            'branch_name': branchName,
            'plan_period': planPeriod,
            'month': month,
            'file_path': storagePath,
            'file_name': fileName,
            'mime_type': mimeType,
            'file_size': fileBytes.length,
            'shared_with': sharedWithUsernames,
            'notes': notes,
            'expires_at': DateTime.now()
                .add(const Duration(days: 30))
                .toIso8601String(),
          })
          .select()
          .single();

      return {'success': true, 'record': result, 'path': storagePath};
    } catch (e) {
      debugPrint('sharePlanDocumentWithEmployees error: $e');
      return {'success': false, 'error': e.toString()};
    }
  }

  /// Get all shared plan documents for hussienh (all) or for a specific employee.
  Future<List<Map<String, dynamic>>> getSharedPlanDocuments({
    String? forUsername,
  }) async {
    try {
      var query = client
          .from('shared_plan_documents')
          .select(
            'id, shared_by, document_type, branch_name, plan_period, month, '
            'file_path, file_name, mime_type, file_size, shared_with, notes, '
            'created_at, expires_at',
          );
      if (forUsername != null) {
        query = query.contains('shared_with', [forUsername]);
      }
      final response = await query.order('created_at', ascending: false);
      return List<Map<String, dynamic>>.from(response as List);
    } catch (e) {
      debugPrint('getSharedPlanDocuments error: $e');
      return [];
    }
  }

  /// Get a signed URL for a shared plan export file.
  Future<String?> getSharedPlanDocumentUrl(
    String filePath, {
    int expiresInSeconds = 3600,
  }) async {
    try {
      final url = await client.storage
          .from('shared-plan-exports')
          .createSignedUrl(filePath, expiresInSeconds);
      return url;
    } catch (e) {
      debugPrint('getSharedPlanDocumentUrl error: $e');
      return null;
    }
  }

  /// Fallback: sync existing branch_plans indicator mappings with the new upload record.
  Future<void> _syncBranchPlanIndicatorMappings({
    required String uploadId,
    required String branchName,
    required String planPeriod,
  }) async {
    try {
      await client
          .from('branch_plans')
          .update({
            'parsed_from_upload_id': uploadId,
            'updated_at': DateTime.now().toIso8601String(),
          })
          .eq('branch_name', branchName)
          .eq('plan_period', planPeriod);
    } catch (e) {
      debugPrint('_syncBranchPlanIndicatorMappings error: $e');
    }
  }

  /// Fallback: sync existing plan_cascade_rules with the new upload record.
  Future<void> _syncCascadingPointMappings({
    required String uploadId,
    required String branchName,
    required String planPeriod,
  }) async {
    try {
      // Try branch-specific update first
      try {
        await client
            .from('plan_cascade_rules')
            .update({
              'parsed_from_upload_id': uploadId,
              'updated_at': DateTime.now().toIso8601String(),
            })
            .eq('plan_period', planPeriod)
            .eq('branch_name', branchName)
            .eq('is_active', true);
        return;
      } catch (_) {}
      // Fallback without branch_name filter
      await client
          .from('plan_cascade_rules')
          .update({
            'parsed_from_upload_id': uploadId,
            'updated_at': DateTime.now().toIso8601String(),
          })
          .eq('plan_period', planPeriod)
          .eq('is_active', true);
    } catch (e) {
      debugPrint('_syncCascadingPointMappings error: $e');
    }
  }

  /// Discard a staged document (remove from staging, delete from storage).
  Future<bool> discardStagedDocument(String stagingId, String filePath) async {
    try {
      await client.storage.from('plan-documents').remove([filePath]);
      await client
          .from('plan_upload_staging')
          .update({'status': 'discarded'})
          .eq('id', stagingId);
      return true;
    } catch (e) {
      debugPrint('discardStagedDocument error: $e');
      return false;
    }
  }

  /// Delete an active plan source document (branch manager or hussienh).
  /// CRITICAL: Deleting either source document deactivates dependent plan data.
  Future<bool> deletePlanSourceDocument({
    required String uploadId,
    required String filePath,
    required String deletedBy,
    String? deleteReason,
    String? branchName,
    String? planPeriod,
    String? uploadType,
  }) async {
    try {
      // Fetch upload metadata if not provided
      String effectiveBranch = branchName ?? '';
      String effectivePeriod = planPeriod ?? '2026/2027';
      String effectiveType = uploadType ?? '';
      if (effectiveBranch.isEmpty || effectiveType.isEmpty) {
        try {
          final meta = await client
              .from('plan_source_uploads')
              .select('branch_name, plan_period, upload_type')
              .eq('id', uploadId)
              .maybeSingle();
          if (meta != null) {
            effectiveBranch = meta['branch_name'] as String? ?? effectiveBranch;
            effectivePeriod = meta['plan_period'] as String? ?? effectivePeriod;
            effectiveType = meta['upload_type'] as String? ?? effectiveType;
          }
        } catch (_) {}
      }

      await client.storage.from('plan-documents').remove([filePath]);
      await client
          .from('plan_source_uploads')
          .update({
            'is_active': false,
            'deleted_by': deletedBy,
            'deleted_at': DateTime.now().toIso8601String(),
            'delete_reason': deleteReason ?? 'Deleted by $deletedBy',
          })
          .eq('id', uploadId);

      // CRITICAL: Deactivate dependent plan data when source document is deleted
      if (effectiveBranch.isNotEmpty && effectiveType.isNotEmpty) {
        await _deactivateBranchPlanData(
          branchName: effectiveBranch,
          planPeriod: effectivePeriod,
          uploadType: effectiveType,
          deletedBy: deletedBy,
        );
      }

      return true;
    } catch (e) {
      debugPrint('deletePlanSourceDocument error: $e');
      return false;
    }
  }

  /// Get all active plan source uploads for a branch/period.
  Future<List<Map<String, dynamic>>> getActivePlanSourceUploads({
    required String branchName,
    required String planPeriod,
  }) async {
    try {
      final response = await client
          .from('plan_source_uploads')
          .select(
            'id, upload_type, file_path, file_name, file_size, mime_type, '
            'version_number, is_active, notes, uploaded_by, uploaded_at',
          )
          .eq('branch_name', branchName)
          .eq('plan_period', planPeriod)
          .eq('is_active', true)
          .order('uploaded_at', ascending: false);
      return List<Map<String, dynamic>>.from(response as List);
    } catch (e) {
      debugPrint('getActivePlanSourceUploads error: $e');
      return [];
    }
  }

  /// Get all plan indicator mappings for a branch/period.
  Future<List<Map<String, dynamic>>> getPlanIndicatorMappings({
    required String branchName,
    required String planPeriod,
  }) async {
    try {
      final response = await client
          .from('plan_indicator_mappings')
          .select(
            'id, branch_plan_indicator_name, cascade_indicator_key, '
            'kpi_indicator_key, kpi_indicator_name, kpi_category, '
            'mapping_type, weight, is_active',
          )
          .eq('branch_name', branchName)
          .eq('plan_period', planPeriod)
          .eq('is_active', true)
          .order('kpi_category');
      return List<Map<String, dynamic>>.from(response as List);
    } catch (e) {
      debugPrint('getPlanIndicatorMappings error: $e');
      return [];
    }
  }

  /// Calculate Individual Plans for ALL employees in a branch.
  /// Branch-isolated: only calculates plans for employees in [branchName].
  /// Calculates for ALL months to ensure complete data availability.
  Future<Map<String, Map<String, dynamic>>> calculateAllIndividualPlans({
    required String branchName,
    required String planPeriod,
    required String month,
  }) async {
    try {
      final employees = await getEmployeesForBranchByName(branchName);
      final results = <String, Map<String, dynamic>>{};
      // Calculate for the requested month (primary) and all other months
      const allMonths = [
        'July',
        'August',
        'September',
        'October',
        'November',
        'December',
        'January',
        'February',
        'March',
        'April',
        'May',
        'June',
      ];
      for (final emp in employees) {
        final username = emp['username'] as String? ?? '';
        if (username.isEmpty) continue;
        // Calculate for the primary month first
        final plan = await getEmployeeIndividualPlan(
          employeeUsername: username,
          planPeriod: planPeriod,
          month: month,
        );
        results[username] = plan;
        // Pre-calculate other months in background (fire-and-forget for performance)
        for (final m in allMonths) {
          if (m == month) continue;
          // ignore: discarded_futures
          getEmployeeIndividualPlan(
            employeeUsername: username,
            planPeriod: planPeriod,
            month: m,
          );
        }
      }
      return results;
    } catch (e) {
      debugPrint('calculateAllIndividualPlans error: $e');
      return {};
    }
  }

  /// Log an individual plan export to Supabase for audit/tracking.
  Future<void> logIndividualPlanExport({
    required String employeeUsername,
    required String planPeriod,
    required String month,
    required String exportType,
    String? fileName,
    int? fileSize,
    String? generatedBy,
  }) async {
    try {
      await client.from('plan_individual_exports').insert({
        'employee_username': employeeUsername,
        'plan_period': planPeriod,
        'month': month,
        'export_type': exportType,
        'file_name': fileName,
        'file_size': fileSize,
        'generated_by': generatedBy ?? 'hussienh',
        'supabase_synced': true,
      });
    } catch (e) {
      debugPrint('logIndividualPlanExport error: $e');
    }
  }

  // ─── OCR / IMAGE READING PIPELINE ────────────────────────────────────────────

  /// Extract structured Branch Plan data from an uploaded image using OpenAI Vision.
  /// Returns a list of plan rows compatible with _applyParsedBranchPlanToDb.
  /// Each row: { indicator_name, indicator_category, indicator_order, is_percentage,
  ///             july_value..june_value, bbf_value, cascade_indicator_key }
  Future<List<Map<String, dynamic>>?> extractPlanDataFromImageOcr(
    Uint8List imageBytes,
    String mimeType, {
    void Function(String status)? onStatus,
  }) async {
    try {
      // Check if OpenAI API key is configured
      const openAiKey = String.fromEnvironment(
        'OPENAI_API_KEY',
        defaultValue: '',
      );
      if (openAiKey.isEmpty || openAiKey == 'your-openai-api-key-here') {
        onStatus?.call(
          '⚠ OpenAI API key not configured — document saved as reference only. Set OPENAI_API_KEY to enable auto-extraction.',
        );
        return null;
      }

      onStatus?.call('Reading document with AI...');
      final base64Image = base64Encode(imageBytes);
      final dataUri = 'data:$mimeType;base64,$base64Image';

      const systemPrompt =
          '''You are a financial plan data extractor for a bank branch.
You will receive an image of a Financial & Non-Financial Plan table.
Extract ALL indicators/rows with their monthly targets.

Return ONLY valid JSON in this exact format (no markdown, no explanation):
{
  "indicators": [
    {
      "indicator_name": "Total Deposit",
      "indicator_category": "Deposit",
      "is_percentage": false,
      "months": {
        "July": 0,
        "August": 0,
        "September": 10000000,
        "October": 0,
        "November": 0,
        "December": 0,
        "January": 0,
        "February": 0,
        "March": 0,
        "April": 0,
        "May": 0,
        "June": 0
      },
      "annual_value": 0
    }
  ]
}

Rules:
- Extract every row/indicator visible in the table
- For monetary values: extract the raw number (e.g., 10000000 not "10,000,000")
- For percentage indicators: set is_percentage to true
- indicator_category: "Deposit", "Loan", "Account", "Non-Financial", or "General"
- If a month column is missing or blank, use 0
- CRITICAL: Preserve the EXACT indicator name as shown in the document — do NOT rename, merge, or combine indicators
- CANONICAL DEPOSIT: "Deposit", "Deposit Mobilization", and "Total Deposit" are treated as the SAME canonical deposit indicator. If the document shows any of these, use the exact name shown — the system will normalize them automatically.
- CRITICAL: "Total Deposit" and "Incremental Deposit" are DIFFERENT indicators — extract both separately with their exact names
- CRITICAL: "Total Deposit", "Incremental Deposit", "Deposit Growth", "IFB Deposit", "IFB Incremental Deposit" are ALL separate indicators — never merge them
- If the document shows "Total Deposit", use indicator_name = "Total Deposit" exactly
- If the document shows "Deposit Mobilization", use indicator_name = "Deposit Mobilization" exactly
- If the document shows "Deposit" (without qualifiers), use indicator_name = "Deposit" exactly
- If the document shows "Incremental Deposit", use indicator_name = "Incremental Deposit" exactly
- If the image shows Ethiopian months (Hamle, Nehase, etc.), map them: Hamle=July, Nehase=August, Meskerem=September, Tikimt=October, Hidar=November, Tahsas=December, Tir=January, Yekatit=February, Megabit=March, Miazia=April, Ginbot=May, Sene=June
- IMPORTANT: The Branch Plan values must be extracted EXACTLY as shown — do NOT divide or modify them''';

      final response = await getChatCompletion(
        'OPEN_AI',
        'gpt-4o',
        [
          {'role': 'system', 'content': systemPrompt},
          {
            'role': 'user',
            'content': [
              {
                'type': 'text',
                'text':
                    'Extract all financial and non-financial plan indicators from this image. Return only JSON.',
              },
              {
                'type': 'image_url',
                'image_url': {'url': dataUri, 'detail': 'high'},
              },
            ],
          },
        ],
        parameters: {'max_completion_tokens': 4000},
      );

      // Check for API error in response
      if (response.containsKey('error')) {
        final errMsg = response['error']?.toString() ?? 'Unknown error';
        onStatus?.call(
          '⚠ AI extraction failed: $errMsg — document saved as reference only.',
        );
        debugPrint('extractPlanDataFromImageOcr API error: $errMsg');
        return null;
      }

      onStatus?.call('Parsing extracted plan data...');
      final content =
          response['choices']?[0]?['message']?['content'] as String? ?? '';
      if (content.isEmpty) {
        onStatus?.call(
          '⚠ AI returned empty response — document saved as reference only.',
        );
        return null;
      }

      // Extract JSON from response (handle markdown code blocks)
      String jsonStr = content.trim();
      if (jsonStr.contains('```')) {
        final match = RegExp(
          r'```(?:json)?\s*([\s\S]*?)```',
        ).firstMatch(jsonStr);
        if (match != null) jsonStr = match.group(1)!.trim();
      }

      final parsed = jsonDecode(jsonStr) as Map<String, dynamic>;
      final indicators = parsed['indicators'] as List? ?? [];

      final rows = <Map<String, dynamic>>[];
      int order = 1;
      for (final ind in indicators) {
        final indMap = ind as Map<String, dynamic>;
        final months = indMap['months'] as Map<String, dynamic>? ?? {};
        final indicatorName = indMap['indicator_name'] as String? ?? '';
        if (indicatorName.isEmpty) continue;

        rows.add({
          'indicator_name': indicatorName,
          'indicator_category':
              indMap['indicator_category'] as String? ?? 'General',
          'indicator_order': order++,
          'is_percentage': indMap['is_percentage'] as bool? ?? false,
          'bbf_value': 0.0,
          'july_value': _parseOcrNumber(months['July']),
          'august_value': _parseOcrNumber(months['August']),
          'september_value': _parseOcrNumber(months['September']),
          'october_value': _parseOcrNumber(months['October']),
          'november_value': _parseOcrNumber(months['November']),
          'december_value': _parseOcrNumber(months['December']),
          'january_value': _parseOcrNumber(months['January']),
          'february_value': _parseOcrNumber(months['February']),
          'march_value': _parseOcrNumber(months['March']),
          'april_value': _parseOcrNumber(months['April']),
          'may_value': _parseOcrNumber(months['May']),
          'june_value': _parseOcrNumber(months['June']),
          'annual_value': _parseOcrNumber(indMap['annual_value']),
          'cascade_indicator_key': _inferCascadeKeyFromName(indicatorName),
        });
      }

      debugPrint(
        'extractPlanDataFromImageOcr: extracted ${rows.length} indicators',
      );
      if (rows.isEmpty) {
        onStatus?.call(
          '⚠ No indicators found in document — document saved as reference only.',
        );
        return null;
      }
      return rows;
    } catch (e) {
      debugPrint('extractPlanDataFromImageOcr error: $e');
      onStatus?.call(
        '⚠ AI extraction error: ${e.toString().length > 80 ? e.toString().substring(0, 80) : e.toString()} — document saved as reference only.',
      );
      return null;
    }
  }

  /// Extract structured Cascading Guidelines data from an uploaded image using OpenAI Vision.
  /// Returns a list of cascade rows compatible with _applyParsedCascadeRulesToDb.
  /// Each row: { indicator_key, indicator_name, position_title, cascade_percentage,
  ///             applicable_month, original_cso_percentage }
  Future<List<Map<String, dynamic>>?> extractCascadeDataFromImageOcr(
    Uint8List imageBytes,
    String mimeType, {
    void Function(String status)? onStatus,
  }) async {
    try {
      // Check if OpenAI API key is configured
      const openAiKey = String.fromEnvironment(
        'OPENAI_API_KEY',
        defaultValue: '',
      );
      if (openAiKey.isEmpty || openAiKey == 'your-openai-api-key-here') {
        onStatus?.call(
          '⚠ OpenAI API key not configured — document saved as reference only. Set OPENAI_API_KEY to enable auto-extraction.',
        );
        return null;
      }

      onStatus?.call('Reading cascading guidelines with AI...');
      final base64Image = base64Encode(imageBytes);
      final dataUri = 'data:$mimeType;base64,$base64Image';

      const systemPrompt =
          '''You are a cascading guidelines data extractor for a bank branch KPI system.
You will receive an image of a Cascading Point / Guidelines table.
Extract ALL rows showing: Position, Indicator, Point/Percentage, and optionally Month.

Return ONLY valid JSON in this exact format (no markdown, no explanation):
{
  "cascade_rules": [
    {
      "position": "Customer Service Officer",
      "indicator_name": "Total Deposit",
      "cascade_percentage": 30.0,
      "applicable_month": null
    }
  ]
}

Rules:
- Extract every row visible in the table
- position: use full name (e.g., "Customer Service Officer", "Branch Manager", "Operations Manager", "Relationship Officer")
- Normalize position abbreviations: CSO = Customer Service Officer, BM = Branch Manager, OM = Operations Manager, RO = Relationship Officer
- cascade_percentage: extract as a number (e.g., 30.0 not "30%")
- applicable_month: if shown in the table, include it; otherwise use null
- If Ethiopian months shown: Hamle=July, Nehase=August, Meskerem=September, Tikimt=October, Hidar=November, Tahsas=December, Tir=January, Yekatit=February, Megabit=March, Miazia=April, Ginbot=May, Sene=June
- CRITICAL: Preserve the EXACT indicator name as shown in the document — do NOT rename or merge indicators
- CANONICAL DEPOSIT: "Deposit", "Deposit Mobilization", and "Total Deposit" are treated as the SAME canonical deposit indicator. If the document shows any of these, use the exact name shown — the system will normalize them automatically.
- CRITICAL: "Total Deposit" and "Incremental Deposit" are DIFFERENT indicators — extract both separately with their exact names
- CRITICAL: "Total Deposit", "Incremental Deposit", "Deposit Growth", "IFB Deposit", "IFB Incremental Deposit" are ALL separate indicators — never merge them
- If the document shows "Total Deposit", use indicator_name = "Total Deposit" exactly
- If the document shows "Deposit Mobilization", use indicator_name = "Deposit Mobilization" exactly
- If the document shows "Deposit" (without qualifiers), use indicator_name = "Deposit" exactly
- If a row has a point value (not percentage), still include it as cascade_percentage
- IMPORTANT: Extract the ORIGINAL percentage as shown — do NOT divide by employee count''';

      final response = await getChatCompletion(
        'OPEN_AI',
        'gpt-4o',
        [
          {'role': 'system', 'content': systemPrompt},
          {
            'role': 'user',
            'content': [
              {
                'type': 'text',
                'text':
                    'Extract all cascading guidelines from this image. Return only JSON.',
              },
              {
                'type': 'image_url',
                'image_url': {'url': dataUri, 'detail': 'high'},
              },
            ],
          },
        ],
        parameters: {'max_completion_tokens': 4000},
      );

      // Check for API error in response
      if (response.containsKey('error')) {
        final errMsg = response['error']?.toString() ?? 'Unknown error';
        onStatus?.call(
          '⚠ AI extraction failed: $errMsg — document saved as reference only.',
        );
        debugPrint('extractCascadeDataFromImageOcr API error: $errMsg');
        return null;
      }

      onStatus?.call('Parsing extracted cascading data...');
      final content =
          response['choices']?[0]?['message']?['content'] as String? ?? '';
      if (content.isEmpty) {
        onStatus?.call(
          '⚠ AI returned empty response — document saved as reference only.',
        );
        return null;
      }

      // Extract JSON from response
      String jsonStr = content.trim();
      if (jsonStr.contains('```')) {
        final match = RegExp(
          r'```(?:json)?\s*([\s\S]*?)```',
        ).firstMatch(jsonStr);
        if (match != null) jsonStr = match.group(1)!.trim();
      }

      final parsed = jsonDecode(jsonStr) as Map<String, dynamic>;
      final rules = parsed['cascade_rules'] as List? ?? [];

      final rows = <Map<String, dynamic>>[];
      for (final rule in rules) {
        final ruleMap = rule as Map<String, dynamic>;
        final position = _normalizePositionForCascade(
          ruleMap['position'] as String? ?? '',
        );
        final indicatorName = ruleMap['indicator_name'] as String? ?? '';
        if (position == null || position.isEmpty || indicatorName.isEmpty) {
          continue;
        }

        final cascadePct = _parseOcrNumber(ruleMap['cascade_percentage']);
        final indicatorKey =
            _inferCascadeKeyFromName(indicatorName) ??
            indicatorName.toLowerCase().replaceAll(RegExp(r'[\s\-]+'), '_');
        final applicableMonth = ruleMap['applicable_month'] as String?;
        final isCso = position == 'Customer Service Officer';

        rows.add({
          'indicator_key': indicatorKey,
          'indicator_name': indicatorName,
          'indicator_display_name': indicatorName,
          'position_title': position,
          'cascade_percentage': cascadePct,
          'applicable_month': applicableMonth,
          // Store original CSO percentage (pre-division) for traceability
          'original_cso_percentage': isCso ? cascadePct : null,
          'unit': '%',
        });
      }

      debugPrint(
        'extractCascadeDataFromImageOcr: extracted ${rows.length} cascade rules',
      );
      if (rows.isEmpty) {
        onStatus?.call(
          '⚠ No cascading rules found in document — document saved as reference only.',
        );
        return null;
      }
      return rows;
    } catch (e) {
      debugPrint('extractCascadeDataFromImageOcr error: $e');
      onStatus?.call(
        '⚠ AI extraction error: ${e.toString().length > 80 ? e.toString().substring(0, 80) : e.toString()} — document saved as reference only.',
      );
      return null;
    }
  }

  /// Re-process OCR for an already-saved document.
  /// Used when OCR failed during initial upload (e.g., API key was missing).
  /// Fetches the file from storage, runs OCR again, and updates the DB.
  Future<Map<String, dynamic>> reprocessDocumentOcr({
    required String uploadId,
    required String branchName,
    required String planPeriod,
    required String uploadType,
    required String filePath,
    required String mimeType,
    void Function(String status)? onStatus,
  }) async {
    try {
      onStatus?.call('Downloading document from storage...');
      // Download file bytes from Supabase Storage
      final fileBytes = await client.storage
          .from('plan-documents')
          .download(filePath);

      List<Map<String, dynamic>>? parsed;
      final isFinancialPlan =
          uploadType == 'financial_nonfinancial_plan' ||
          uploadType == 'annual_branch_plan' ||
          uploadType == 'non_financial_plan';

      if (isFinancialPlan) {
        parsed = await extractPlanDataFromImageOcr(
          fileBytes,
          mimeType,
          onStatus: onStatus,
        );
        if (parsed != null && parsed.isNotEmpty) {
          await _applyParsedBranchPlanToDb(
            uploadId: uploadId,
            branchName: branchName,
            planPeriod: planPeriod,
            rows: parsed,
          );
          onStatus?.call(
            'Extracted ${parsed.length} indicators ✓ — recalculating plans...',
          );
        }
      } else {
        parsed = await extractCascadeDataFromImageOcr(
          fileBytes,
          mimeType,
          onStatus: onStatus,
        );
        if (parsed != null && parsed.isNotEmpty) {
          await _applyParsedCascadeRulesToDb(
            uploadId: uploadId,
            branchName: branchName,
            planPeriod: planPeriod,
            rows: parsed,
          );
          onStatus?.call(
            'Extracted ${parsed.length} cascading rules ✓ — recalculating plans...',
          );
        }
      }

      if (parsed == null || parsed.isEmpty) {
        return {'success': false, 'error': 'OCR extraction returned no data'};
      }

      // Recalculate all individual plans after re-processing
      await calculateAllIndividualPlans(
        branchName: branchName,
        planPeriod: planPeriod,
        month: 'July',
      );
      onStatus?.call('Plans recalculated ✓');

      return {'success': true, 'extracted_count': parsed.length};
    } catch (e) {
      debugPrint('reprocessDocumentOcr error: $e');
      return {'success': false, 'error': e.toString()};
    }
  }

  /// Parse a number from OCR output (handles strings, ints, doubles, null).
  double _parseOcrNumber(dynamic value) {
    if (value == null) return 0.0;
    if (value is num) return value.toDouble();
    final str = value
        .toString()
        .replaceAll(RegExp(r'[,\s]'), '')
        .replaceAll('%', '');
    return double.tryParse(str) ?? 0.0;
  }

  /// Returns the canonical CSO pool percentage for a given indicator key.
  /// INDICATOR-SPECIFIC CSO POOL RATES (authoritative):
  ///   Deposit                          → 25%
  ///   Customer Base / Account Opening  → 40%
  ///   Digital / Digital Channel        → 35%
  ///   All other indicators             → 0% (no CSO pool)
  double _getIndicatorCsoPoolPct(String indicatorKey) {
    final k = indicatorKey.toLowerCase().trim();
    // DEPOSIT: 25%
    if (k == 'deposit' ||
        _canonicalDepositKey(k.replaceAll(RegExp(r'[\s_\-]+'), '')) != null) {
      return 25.0;
    }
    // CUSTOMER BASE / ACCOUNT: 40%
    if (k == 'customer_base' ||
        k == 'accounts_birr_1000' ||
        k == 'new_accounts_birr_50' ||
        k == 'account_opening' ||
        k.contains('customer_base') ||
        k.contains('account')) {
      return 40.0;
    }
    // DIGITAL: 35%
    if (k.startsWith('digital') ||
        k == 'digital_recruitment' ||
        k == 'digital_activation' ||
        k == 'digital_txn_value' ||
        k == 'digital_txn_volume' ||
        k.contains('digital')) {
      return 35.0;
    }
    return 0.0;
  }

  /// Returns true if the given position is a CSO (Customer Service Officer).
  bool _isCsoPosition(String position) {
    final p = position.toLowerCase().trim();
    return p.contains('customer service officer') || p == 'cso';
  }

  /// Returns true if the raw indicator name is a canonical DEPOSIT alias.
  bool _isCanonicalDepositName(String name) {
    final n = name.toLowerCase().trim();
    final nClean = n.replaceAll(RegExp(r'[\s_\-]+'), '');
    return _canonicalDepositKey(nClean) != null;
  }

  /// Returns true if the cleaned/lowercased indicator name or key is a
  /// canonical DEPOSIT alias (Deposit / Deposit Mobilization / Total Deposit).
  /// Returns null if it is NOT a canonical deposit alias.
  String? _canonicalDepositKey(String cleaned) {
    const canonicalDepositAliases = {
      'deposit',
      'depositmobilization',
      'depositmobilisation',
      'totaldeposit',
      'totaldeposits',
      'totaldepositamount',
      'totaldepositbalance',
      'totaldeposittarget',
      'depositamount',
      'deposittarget',
      'depositmobilizationtarget',
      'depositmobilisationtarget',
      'resourcemobilization',
      'resourcemobilisation',
      // Also handle underscore-separated keys from old DB records
      'total_deposit',
      'deposit_mobilization',
      'deposit_mobilisation',
      'resource_mobilization',
      'resource_mobilisation',
    };
    if (canonicalDepositAliases.contains(cleaned)) return 'deposit';
    return null;
  }

  /// Infer cascade indicator key from indicator name.
  /// CANONICAL DEPOSIT: "Deposit", "Deposit Mobilization", "Total Deposit" and
  /// their variants all map to the same canonical key 'deposit'.
  /// Other deposit variants (Incremental Deposit, IFB Deposit, etc.) remain separate.
  String? _inferCascadeKeyFromName(String indicatorName) {
    final n = indicatorName.toLowerCase().trim();
    final nClean = n.replaceAll(RegExp(r'[\s_\-]+'), '');

    // CANONICAL DEPOSIT: Deposit / Deposit Mobilization / Total Deposit / Resource Mobilization → 'deposit'
    if (_canonicalDepositKey(nClean) != null) {
      return 'deposit';
    }
    // Incremental Deposit — separate key, must NOT be mapped to deposit
    if (n == 'incremental deposit' ||
        n == 'deposit increment' ||
        n == 'deposit growth' ||
        n.contains('incremental deposit')) {
      return 'incremental_deposit';
    }
    // IFB Deposit variants — separate key
    if (n.contains('ifb deposit') || n.contains('ifb incremental')) {
      return 'ifb_deposit';
    }
    if (n.contains('loan') ||
        n.contains('financing') ||
        n.contains('advance')) {
      return 'loan_disbursement';
    }
    if (n.contains('customer base') || n == 'customer') return 'customer_base';
    if (n.contains('deposit account')) return 'deposit_account';
    if (n.contains('account')) return 'account_opening';
    if (n.contains('saving')) return 'saving_mobilization';
    if (n.contains('wadiah') || n.contains('amana')) return 'wadiah_amana';
    if (n.contains('a-birr') || n.contains('abirr') || n.contains('mobile')) {
      return 'abirr_recruitment';
    }
    if (n.contains('insurance')) return 'insurance';
    if (n.contains('forex') || n.contains('foreign')) return 'forex';
    if (n.contains('collection')) return 'cash_collection';
    // Generate a key from the name
    return n
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'_+'), '_')
        .replaceAll(RegExp(r'^_|_$'), '');
  }

  /// Normalize an indicator name for robust matching.
  /// Lowercases, trims, collapses whitespace.
  String _normalizeIndicatorName(String name) {
    return name.toLowerCase().trim().replaceAll(RegExp(r'\s+'), ' ');
  }

  /// Robust indicator NAME matching: handles capitalization, spacing differences.
  /// CANONICAL DEPOSIT: "Deposit", "Deposit Mobilization", "Total Deposit" and
  /// their variants are treated as the same canonical DEPOSIT indicator and will match.
  /// Other deposit variants (Incremental Deposit, IFB Deposit, etc.) remain separate.
  bool _indicatorNamesMatch(
    String planIndicatorName,
    String cascadeIndicatorName,
  ) {
    if (planIndicatorName.isEmpty || cascadeIndicatorName.isEmpty) return false;
    final p = _normalizeIndicatorName(planIndicatorName);
    final c = _normalizeIndicatorName(cascadeIndicatorName);
    if (p == c) return true;
    // Remove all spaces/underscores/hyphens and compare (handles formatting differences)
    final pClean = p.replaceAll(RegExp(r'[\s_\-/]+'), '');
    final cClean = c.replaceAll(RegExp(r'[\s_\-/]+'), '');
    if (pClean == cClean) return true;
    // CANONICAL DEPOSIT: treat Deposit / Deposit Mobilization / Total Deposit as equivalent
    final pCanon = _canonicalDepositKey(pClean);
    final cCanon = _canonicalDepositKey(cClean);
    if (pCanon != null && cCanon != null && pCanon == cCanon) return true;
    // NOTE: Partial/contains matching is intentionally REMOVED to prevent
    // "Total Deposit" from matching "Incremental Deposit", etc.
    return false;
  }
}

// ─── KPI RATING ENUM ─────────────────────────────────────────────────────────

enum KpiRating {
  poor, // 0–39%   — Red
  fair, // 40–59%  — Yellow
  good, // 60–79%  — Pink
  veryGood, // 80–99%  — Blue
  excellent, // 100%+   — Green
  noData, // threshold = 0 or no data
}

extension KpiRatingExtension on KpiRating {
  String get label {
    switch (this) {
      case KpiRating.poor:
        return 'Poor';
      case KpiRating.fair:
        return 'Fair';
      case KpiRating.good:
        return 'Good';
      case KpiRating.veryGood:
        return 'Very Good';
      case KpiRating.excellent:
        return 'Excellent';
      case KpiRating.noData:
        return '—';
    }
  }

  Color get color {
    switch (this) {
      case KpiRating.poor:
        return const Color(0xFFE53935); // Red
      case KpiRating.fair:
        return const Color(0xFFFDD835); // Yellow
      case KpiRating.good:
        return const Color(0xFF7B1FA2); // Purple (was Pink)
      case KpiRating.veryGood:
        return const Color(0xFF1E88E5); // Blue
      case KpiRating.excellent:
        return const Color(0xFF43A047); // Green
      case KpiRating.noData:
        return const Color(0xFF9E9E9E); // Grey
    }
  }

  Color get textColor {
    switch (this) {
      case KpiRating.fair:
        return const Color(0xFF795548); // dark on yellow
      default:
        return Colors.white;
    }
  }
}

// ─── EMPLOYEE MENU PERMISSIONS EXTENSION ────────────────────────────────────
extension EmployeeMenuPermissionsExtension on SupabaseService {
  /// Fetch all menu permissions for a specific employee username.
  /// Returns list of {menu_key, menu_label, is_active} maps.
  Future<List<Map<String, dynamic>>> getEmployeeMenuPermissions(
    String employeeUsername,
  ) async {
    try {
      final result = await client
          .from('employee_menu_permissions')
          .select('menu_key, menu_label, is_active')
          .eq('employee_username', employeeUsername)
          .timeout(const Duration(seconds: 10));
      return List<Map<String, dynamic>>.from(result as List);
    } catch (e) {
      debugPrint('getEmployeeMenuPermissions error: $e');
      return [];
    }
  }

  /// Fetch all menu permissions for all employees in a branch.
  /// Returns list of {employee_username, menu_key, menu_label, is_active} maps.
  Future<List<Map<String, dynamic>>> getBranchEmployeeMenuPermissions(
    String branchName,
  ) async {
    try {
      final result = await client
          .from('employee_menu_permissions')
          .select('employee_username, menu_key, menu_label, is_active')
          .eq('employee_branch', branchName)
          .timeout(const Duration(seconds: 10));
      return List<Map<String, dynamic>>.from(result as List);
    } catch (e) {
      debugPrint('getBranchEmployeeMenuPermissions error: $e');
      return [];
    }
  }

  /// Grant a menu permission to an employee.
  /// Any Branch Manager can call this for their own branch employees.
  Future<String?> grantEmployeeMenuPermission({
    required String employeeUsername,
    required String employeeBranch,
    required String menuKey,
    required String menuLabel,
  }) async {
    final grantedBy = _currentUser?.username ?? 'manager';
    try {
      await client
          .from('employee_menu_permissions')
          .upsert({
            'employee_username': employeeUsername,
            'employee_branch': employeeBranch,
            'menu_key': menuKey,
            'menu_label': menuLabel,
            'granted_by': grantedBy,
            'is_active': true,
            'updated_at': DateTime.now().toIso8601String(),
          }, onConflict: 'employee_username,menu_key')
          .timeout(const Duration(seconds: 10));
      return null; // success
    } catch (e) {
      debugPrint('grantEmployeeMenuPermission error: $e');
      return e.toString();
    }
  }

  /// Revoke a menu permission from an employee.
  /// Any Branch Manager can revoke permissions they granted.
  Future<String?> revokeEmployeeMenuPermission({
    required String employeeUsername,
    required String menuKey,
  }) async {
    try {
      await client
          .from('employee_menu_permissions')
          .update({
            'is_active': false,
            'updated_at': DateTime.now().toIso8601String(),
          })
          .eq('employee_username', employeeUsername)
          .eq('menu_key', menuKey)
          .timeout(const Duration(seconds: 10));
      return null; // success
    } catch (e) {
      debugPrint('revokeEmployeeMenuPermission error: $e');
      return e.toString();
    }
  }

  /// Check if a specific employee has a specific menu permission active.
  Future<bool> hasEmployeeMenuPermission({
    required String employeeUsername,
    required String menuKey,
  }) async {
    try {
      final result = await client
          .from('employee_menu_permissions')
          .select('is_active')
          .eq('employee_username', employeeUsername)
          .eq('menu_key', menuKey)
          .eq('is_active', true)
          .maybeSingle()
          .timeout(const Duration(seconds: 8));
      return result != null;
    } catch (e) {
      return false;
    }
  }

  // ─── PLAN MAPPED AMOUNTS ──────────────────────────────────────────────────

  /// Fetch all mapped amounts for a given branch, period, and month.
  /// Scoped to user_id + employee_id + branch_id for isolated persistence.
  /// Returns a map of indicatorKey → mappedAmount.
  Future<Map<String, double>> getMappedAmounts({
    required String branchName,
    required String planPeriod,
    required String monthName,
    String? userId,
    String? employeeId,
    String? branchId,
  }) async {
    try {
      var query = client
          .from('plan_mapped_amounts')
          .select('indicator_key, mapped_amount')
          .eq('branch_name', branchName)
          .eq('plan_period', planPeriod)
          .eq('month_name', monthName);

      // Apply scoped filters when provided
      if (userId != null && userId.isNotEmpty) {
        query = query.eq('user_id', userId);
      }
      if (employeeId != null && employeeId.isNotEmpty) {
        query = query.eq('employee_id', employeeId);
      }
      if (branchId != null && branchId.isNotEmpty) {
        query = query.eq('branch_id', branchId);
      }

      final rows = await query.timeout(const Duration(seconds: 10));
      final result = <String, double>{};
      for (final row in rows as List) {
        final key = row['indicator_key'] as String? ?? '';
        final amount = (row['mapped_amount'] as num?)?.toDouble() ?? 0.0;
        if (key.isNotEmpty) result[key] = amount;
      }
      return result;
    } catch (e) {
      debugPrint('getMappedAmounts error: $e');
      return {};
    }
  }

  /// Upsert a single mapped amount for a branch/period/month/indicator.
  /// Scoped to user_id + employee_id + branch_id for isolated persistence.
  /// Returns true on success.
  Future<bool> saveMappedAmount({
    required String branchName,
    required String planPeriod,
    required String monthName,
    required String indicatorKey,
    required double mappedAmount,
    String? updatedBy,
    String? userId,
    String? employeeId,
    String? branchId,
  }) async {
    try {
      final payload = <String, dynamic>{
        'branch_name': branchName,
        'plan_period': planPeriod,
        'month_name': monthName,
        'indicator_key': indicatorKey,
        'mapped_amount': mappedAmount,
        'updated_by': updatedBy,
        'updated_at': DateTime.now().toIso8601String(),
      };
      if (userId != null && userId.isNotEmpty) payload['user_id'] = userId;
      if (employeeId != null && employeeId.isNotEmpty) {
        payload['employee_id'] = employeeId;
      }
      if (branchId != null && branchId.isNotEmpty) {
        payload['branch_id'] = branchId;
      }

      // Use scoped upsert — conflict on the new scoped unique index
      await client
          .from('plan_mapped_amounts')
          .upsert(
            payload,
            onConflict: 'branch_name,plan_period,month_name,indicator_key',
          );
      return true;
    } catch (e) {
      debugPrint('saveMappedAmount error: $e');
      return false;
    }
  }

  Future> buildIndividualPlanFromUploadedDocs({
    required Map<String, dynamic> empData,
    required String employeeBranch,
    required String normalizedPosition,
    required String month,
    required String planPeriod,
    required List> positionCascadeRows,
    required List> branchPlan,
    Map<String, double> monthlyOverrides = const {},
  }) async {
    try {
      final isCsoPos = _isCsoPosition(normalizedPosition);
      final activeCsoCount =
          isCsoPos ? await getActiveCsoCount(employeeBranch) : 0;

      final uploadedPlanResp = await client
          .from('uploaded_branch_plan_rows')
          .select()
          .eq('branch_name', employeeBranch)
          .eq('plan_period', planPeriod)
          .eq('is_active', true);
      final uploadedPlanRows = List>.from(
        uploadedPlanResp as List,
      );
      final sourcePlanRows =
          uploadedPlanRows.isNotEmpty ? uploadedPlanRows : branchPlan;

      final monthCol = _monthToColumn(month);
      final rows = >[];

      for (final rule in positionCascadeRows) {
        final applicableMonth = rule['applicable_month']?.toString();
        if (applicableMonth != null &&
            applicableMonth.isNotEmpty &&
            applicableMonth.toLowerCase() != month.toLowerCase()) {
          continue;
        }

        final indicatorKey = (rule['indicator_key']?.toString() ?? '').trim();
        final ruleIndicatorName =
            (rule['indicator_name']?.toString() ?? '').trim();
        final rawPct = (rule['cascade_percentage'] as num?)?.toDouble() ?? 0.0;
        final storedOriginalCsoPct =
            (rule['original_cso_percentage'] as num?)?.toDouble();

        double effectivePct = rawPct;
        double? originalCsoPct = storedOriginalCsoPct;

        if (isCsoPos) {
          final poolPct = storedOriginalCsoPct ??
              (rawPct > 0 ? rawPct : _getIndicatorCsoPoolPct(indicatorKey));
          originalCsoPct = poolPct;
          effectivePct =
              activeCsoCount > 0 ? (poolPct / activeCsoCount) : 0.0;
        }

        final matchingPlanRows = sourcePlanRows.where((bp) {
          final bpKey =
              (bp['cascade_indicator_key']?.toString() ?? '').trim();
          final bpName = (bp['indicator_name']?.toString() ?? '').trim();
          final keyMatch = indicatorKey.isNotEmpty && bpKey == indicatorKey;
          final nameMatch = _indicatorKeyMatches(bpName, indicatorKey) ||
              (ruleIndicatorName.isNotEmpty &&
                  bpName.toLowerCase() == ruleIndicatorName.toLowerCase());
          return keyMatch || nameMatch;
        }).toList();

        for (final planRow in matchingPlanRows) {
          final cat =
              (planRow['indicator_category'] as String? ?? '').toLowerCase();
          final indName = (planRow['indicator_name'] as String? ?? '');
          if (cat == 'deposit' && !_isCanonicalDepositName(indName)) continue;

          final rawMonthly =
              (planRow[monthCol] as num?)?.toDouble() ?? 0.0;
          final rawActual =
              (planRow['actual_value'] as num?)?.toDouble() ?? 0.0;

          final overrideKey = '$indName|$month';
          final effectiveMonthly = monthlyOverrides.containsKey(overrideKey)
              ? monthlyOverrides[overrideKey]!
              : rawMonthly;

          final normalizedMonthly =
              applyAccountDivRule(effectiveMonthly, indName);
          final normalizedActual = applyAccountDivRule(rawActual, indName);

          rows.add({
            'indicator_key': indicatorKey,
            'indicator_name': indName,
            'indicator_display_name':
                rule['indicator_display_name'] ?? indName,
            'indicator_category': planRow['indicator_category'] ?? '',
            'branch_monthly_target': normalizedMonthly,
            'branch_actual': normalizedActual,
            'cascade_percentage': effectivePct,
            'original_cso_percentage': originalCsoPct,
            'cso_count_at_calculation': isCsoPos ? activeCsoCount : null,
            'individual_target': normalizedMonthly * effectivePct / 100.0,
            'individual_actual': normalizedActual * effectivePct / 100.0,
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
        'employee': empData,
        'rows': [],
      };
    }
  }

  String _monthToColumn(String month) {
    switch (month.trim().toLowerCase()) {
      case 'july':
        return 'july_value';
      case 'august':
        return 'august_value';
      case 'september':
        return 'september_value';
      case 'october':
        return 'october_value';
      case 'november':
        return 'november_value';
      case 'december':
        return 'december_value';
      case 'january':
        return 'january_value';
      case 'february':
        return 'february_value';
      case 'march':
        return 'march_value';
      case 'april':
        return 'april_value';
      case 'may':
        return 'may_value';
      case 'june':
        return 'june_value';
      default:
        return 'july_value';
    }
  }

  bool _isCsoPosition(String pos) {
    final lower = pos.trim().toLowerCase();
    return lower == 'cso' || lower.contains('customer service officer');
  }

  double _getIndicatorCsoPoolPct(String indicatorKey) {
    switch (indicatorKey.trim().toLowerCase()) {
      case 'deposit':
      case 'deposit_mobilization':
        return 25.0;
      default:
        return 0.0;
    }
  }

  bool _indicatorKeyMatches(String indicatorName, String key) {
    final nameLower = indicatorName.trim().toLowerCase();
    final keyLower = key.trim().toLowerCase();
    if (nameLower.isEmpty || keyLower.isEmpty) return false;
    return nameLower == keyLower ||
        nameLower.contains(keyLower.replaceAll('_', ' '));
  }

  bool _isCanonicalDepositName(String name) {
    final lower = name.trim().toLowerCase();
    return lower == 'deposit' ||
        lower == 'deposit mobilization' ||
        lower == 'total deposit';
  }}
