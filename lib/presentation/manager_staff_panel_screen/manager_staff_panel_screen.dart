import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../theme/app_theme.dart';
import '../../services/supabase_service.dart';

class ManagerStaffPanelScreen extends StatefulWidget {
  const ManagerStaffPanelScreen({super.key});

  @override
  State<ManagerStaffPanelScreen> createState() =>
      _ManagerStaffPanelScreenState();
}

class _ManagerStaffPanelScreenState extends State<ManagerStaffPanelScreen> {
  bool _isLoading = false;
  List<Map<String, dynamic>> _staffList = [];
  Map<String, String> _lastChangedMap = {}; // username -> changed_at
  String? _error;
  final Map<String, bool> _showPin = {};
  RealtimeChannel? _realtimeChannel;

  @override
  void initState() {
    super.initState();
    _loadStaff();
    _subscribeRealtime();
  }

  @override
  void dispose() {
    _realtimeChannel?.unsubscribe();
    super.dispose();
  }

  void _subscribeRealtime() {
    // Subscribe to staff_users changes so PIN updates reflect immediately
    _realtimeChannel = SupabaseService.instance.client
        .channel('staff_panel_changes_${DateTime.now().millisecondsSinceEpoch}')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'staff_users',
          callback: (_) => _loadStaff(),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'password_change_events',
          callback: (_) => _loadStaff(),
        )
        .subscribe();
  }

  Future<void> _loadStaff() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final data = await SupabaseService.instance.getAllStaffWithPasswords();

      // Load latest password change events per user
      Map<String, String> changedMap = {};
      try {
        final events = await SupabaseService.instance.getPasswordChangeEvents();
        for (final e in events) {
          final uname = (e['username']?.toString() ?? '').toUpperCase();
          if (!changedMap.containsKey(uname)) {
            changedMap[uname] = e['changed_at']?.toString() ?? '';
          }
        }
      } catch (_) {}

      if (mounted) {
        setState(() {
          _staffList = data;
          _lastChangedMap = changedMap;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = 'Failed to load staff data.';
          _isLoading = false;
        });
      }
    }
  }

  String _formatChangedAt(String? iso) {
    if (iso == null || iso.isEmpty) return '';
    try {
      final dt = DateTime.parse(iso).toLocal();
      final y = dt.year;
      final mo = dt.month.toString().padLeft(2, '0');
      final d = dt.day.toString().padLeft(2, '0');
      final h = dt.hour.toString().padLeft(2, '0');
      final mi = dt.minute.toString().padLeft(2, '0');
      return '$y-$mo-$d $h:$mi';
    } catch (_) {
      return iso;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.backgroundLight,
      appBar: AppBar(
        backgroundColor: const Color(0xFF0A1628),
        elevation: 1,
        iconTheme: const IconThemeData(color: Color(0xFFFF8C00)),
        leading: Padding(
          padding: const EdgeInsets.all(8.0),
          child: Image.asset(
            'assets/images/awash_logo-1784852610292.png',
            fit: BoxFit.contain,
            semanticLabel: 'Awash Bank logo',
          ),
        ),
        title: Text(
          'Staff Credentials',
          style: GoogleFonts.inter(
            fontWeight: FontWeight.w700,
            color: Colors.white,
            fontSize: 17,
          ),
        ),
        actions: [
          IconButton(
            onPressed: _loadStaff,
            icon: const Icon(Icons.refresh_rounded, color: Color(0xFFFF8C00)),
          ),
        ],
      ),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(color: AppTheme.primary),
            )
          : _error != null
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.error_outline_rounded,
                    color: AppTheme.error,
                    size: 48,
                  ),
                  const SizedBox(height: 12),
                  Text(_error!),
                  const SizedBox(height: 16),
                  ElevatedButton(
                    onPressed: _loadStaff,
                    child: const Text('Retry'),
                  ),
                ],
              ),
            )
          : Column(
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  color: AppTheme.primary.withAlpha(15),
                  child: Row(
                    children: [
                      Icon(
                        Icons.security_rounded,
                        color: AppTheme.primary,
                        size: 18,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Manager only — staff PIN credentials. Tap the eye icon to reveal a PIN.',
                          style: GoogleFonts.inter(
                            fontSize: 12,
                            color: AppTheme.primary,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: RefreshIndicator(
                    onRefresh: _loadStaff,
                    color: AppTheme.primary,
                    child: ListView.separated(
                      padding: const EdgeInsets.all(12),
                      itemCount: _staffList.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (context, index) {
                        final staff = _staffList[index];
                        final id = staff['id']?.toString() ?? '';
                        final show = _showPin[id] ?? false;
                        final pin = staff['password_hash']?.toString() ?? '—';
                        final team = staff['team']?.toString() ?? '';
                        final name = staff['full_name']?.toString() ?? '';
                        final username = staff['username']?.toString() ?? '';
                        final changedAt =
                            _lastChangedMap[username.toUpperCase()];
                        final hasChanged =
                            changedAt != null && changedAt.isNotEmpty;

                        return Container(
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            border: hasChanged
                                ? Border.all(
                                    color: Colors.green.shade300,
                                    width: 1.5,
                                  )
                                : null,
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withAlpha(12),
                                blurRadius: 6,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: ListTile(
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 8,
                            ),
                            leading: CircleAvatar(
                              radius: 22,
                              backgroundColor: team == 'Team A'
                                  ? Colors.blue.shade100
                                  : Colors.orange.shade100,
                              child: Text(
                                username.length >= 2
                                    ? username.substring(0, 2).toUpperCase()
                                    : 'ST',
                                style: GoogleFonts.inter(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                  color: team == 'Team A'
                                      ? Colors.blue.shade700
                                      : Colors.orange.shade700,
                                ),
                              ),
                            ),
                            title: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    name,
                                    style: GoogleFonts.inter(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 14,
                                      color: AppTheme.textPrimary,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                if (hasChanged)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.green.shade50,
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(
                                        color: Colors.green.shade300,
                                      ),
                                    ),
                                    child: Text(
                                      'PIN Updated',
                                      style: GoogleFonts.inter(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w600,
                                        color: Colors.green.shade700,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            subtitle: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const SizedBox(height: 2),
                                Text(
                                  '@$username  •  $team',
                                  style: GoogleFonts.inter(
                                    fontSize: 12,
                                    color: AppTheme.textSecondary,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Row(
                                  children: [
                                    Text(
                                      'PIN: ',
                                      style: GoogleFonts.inter(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: AppTheme.textPrimary,
                                      ),
                                    ),
                                    Text(
                                      show ? pin : '••••',
                                      style: GoogleFonts.inter(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: show ? 4 : 6,
                                        color: show
                                            ? AppTheme.primary
                                            : AppTheme.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                                if (hasChanged) ...[
                                  const SizedBox(height: 3),
                                  Row(
                                    children: [
                                      Icon(
                                        Icons.update_rounded,
                                        size: 11,
                                        color: Colors.green.shade600,
                                      ),
                                      const SizedBox(width: 3),
                                      Text(
                                        'Changed: ${_formatChangedAt(changedAt)}',
                                        style: GoogleFonts.inter(
                                          fontSize: 10,
                                          color: Colors.green.shade600,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ],
                            ),
                            trailing: IconButton(
                              icon: Icon(
                                show
                                    ? Icons.visibility_off_outlined
                                    : Icons.visibility_outlined,
                                color: AppTheme.primary,
                                size: 22,
                              ),
                              onPressed: () =>
                                  setState(() => _showPin[id] = !show),
                              tooltip: show ? 'Hide PIN' : 'Show PIN',
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}
