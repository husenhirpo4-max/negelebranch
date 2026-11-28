import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../services/notification_service.dart';
import '../../services/supabase_service.dart';
import '../../theme/app_theme.dart';

/// Unified Daily Note & Reminder workspace.
/// Dropdown selects between 📝 Daily Note and 🔔 Reminder.
/// Daily Note Reminder settings are accessible via a settings icon.
class DailyNotesScreen extends StatefulWidget {
  const DailyNotesScreen({super.key});

  @override
  State<DailyNotesScreen> createState() => _DailyNotesScreenState();
}

enum _WorkspaceType { dailyNote, reminder }

class _DailyNotesScreenState extends State<DailyNotesScreen> {
  _WorkspaceType _selectedType = _WorkspaceType.dailyNote;
  bool _isLoading = false;

  // ── Daily Note state ──────────────────────────────────────────────────────
  List<Map<String, dynamic>> _notes = [];
  Map<String, dynamic>? _editingNote;
  bool _isSavingNote = false;

  final _noteTitleCtrl = TextEditingController();
  final _noteNoteCtrl = TextEditingController();
  final _noteRemarkCtrl = TextEditingController();
  final _noteAdditionalCtrl = TextEditingController();
  DateTime _noteDate = DateTime.now();

  // ── Reminder state ────────────────────────────────────────────────────────
  List<Map<String, dynamic>> _reminders = [];
  Map<String, dynamic>? _editingReminder;
  bool _isSavingReminder = false;

  final _reminderWhatCtrl = TextEditingController();
  final _reminderDetailsCtrl = TextEditingController();
  DateTime _reminderDate = DateTime.now();
  TimeOfDay _reminderTime = const TimeOfDay(hour: 9, minute: 0);
  String _repeatType = 'none';
  bool _notificationOn = true;

  // ── Daily Note Reminder settings ──────────────────────────────────────────
  bool _dnrEnabled = true;
  TimeOfDay _dnrTime = const TimeOfDay(hour: 16, minute: 0);
  bool _isSavingDnr = false;

  // ── Reminder checker ──────────────────────────────────────────────────────
  Timer? _reminderCheckTimer;
  final Set<String> _alertedReminderIds = {};

  @override
  void initState() {
    super.initState();
    _loadAll();
    _startReminderChecker();
  }

  @override
  void dispose() {
    _reminderCheckTimer?.cancel();
    _noteTitleCtrl.dispose();
    _noteNoteCtrl.dispose();
    _noteRemarkCtrl.dispose();
    _noteAdditionalCtrl.dispose();
    _reminderWhatCtrl.dispose();
    _reminderDetailsCtrl.dispose();
    super.dispose();
  }

  void _startReminderChecker() {
    _reminderCheckTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      _checkReminders();
    });
  }

  void _checkReminders() {
    if (!mounted) return;
    final now = DateTime.now();
    final todayStr = _dateStr(now);
    final nowTimeStr =
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';

    // Check personal reminders — show in-app dialog as fallback when app is open
    for (final r in _reminders) {
      final id = r['id']?.toString() ?? '';
      if (_alertedReminderIds.contains(id)) continue;
      if (r['is_completed'] == true) continue;
      if (r['notification_on'] != true) continue;
      final rDate = r['reminder_date']?.toString() ?? '';
      final rTime = r['reminder_time']?.toString() ?? '';
      if (rDate == todayStr && rTime == nowTimeStr) {
        _alertedReminderIds.add(id);
        _showReminderAlert(r);
      }
    }

    // Check daily note reminder — show in-app dialog as fallback when app is open
    if (_dnrEnabled) {
      final dnrTimeStr =
          '${_dnrTime.hour.toString().padLeft(2, '0')}:${_dnrTime.minute.toString().padLeft(2, '0')}';
      final dnrKey = 'dnr_$todayStr';
      if (nowTimeStr == dnrTimeStr && !_alertedReminderIds.contains(dnrKey)) {
        _alertedReminderIds.add(dnrKey);
        _showDailyNoteReminderAlert();
      }
    }
  }

  void _showReminderAlert(Map<String, dynamic> reminder) {
    if (!mounted) return;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        backgroundColor: const Color(0xFFFFF3E0),
        title: Row(
          children: [
            Icon(Icons.alarm_rounded, color: Colors.orange.shade800, size: 28),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                '🔔 Reminder',
                style: GoogleFonts.inter(
                  fontWeight: FontWeight.w800,
                  fontSize: 17,
                  color: Colors.orange.shade900,
                ),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              reminder['what_to_remember']?.toString() ?? '',
              style: GoogleFonts.inter(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: const Color(0xFF1A1A1A),
              ),
            ),
            if ((reminder['additional_details']?.toString() ?? '').isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  reminder['additional_details'].toString(),
                  style: GoogleFonts.inter(
                    fontSize: 13,
                    color: Colors.grey.shade700,
                  ),
                ),
              ),
            const SizedBox(height: 8),
            Text(
              '${reminder['reminder_date']} at ${reminder['reminder_time']}',
              style: GoogleFonts.inter(
                fontSize: 12,
                color: Colors.orange.shade700,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              _markReminderCompleted(reminder['id'].toString());
            },
            child: Text(
              'Mark Done',
              style: GoogleFonts.inter(color: Colors.green.shade700),
            ),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.orange.shade700,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: Text(
              'Dismiss',
              style: GoogleFonts.inter(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }

  void _showDailyNoteReminderAlert() {
    if (!mounted) return;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        backgroundColor: const Color(0xFFE8F5E9),
        title: Row(
          children: [
            Icon(
              Icons.edit_note_rounded,
              color: Colors.green.shade800,
              size: 28,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                '📝 Daily Note Reminder',
                style: GoogleFonts.inter(
                  fontWeight: FontWeight.w800,
                  fontSize: 16,
                  color: Colors.green.shade900,
                ),
              ),
            ),
          ],
        ),
        content: Text(
          'Please complete and submit your Daily Note for today.',
          style: GoogleFonts.inter(
            fontSize: 14,
            color: const Color(0xFF1A1A1A),
          ),
        ),
        actions: [
          ElevatedButton(
            onPressed: () {
              Navigator.pop(ctx);
              setState(() => _selectedType = _WorkspaceType.dailyNote);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.green.shade700,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: Text(
              'Open Daily Note',
              style: GoogleFonts.inter(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _loadAll() async {
    if (!mounted) return;
    setState(() => _isLoading = true);
    try {
      final results = await Future.wait([
        SupabaseService.instance.getPersonalNotes(),
        SupabaseService.instance.getPersonalReminders(),
        SupabaseService.instance.getDailyNoteReminderSettings(),
      ]);
      if (mounted) {
        final notes = results[0] as List<Map<String, dynamic>>;
        final reminders = results[1] as List<Map<String, dynamic>>;
        final dnrSettings = results[2] as Map<String, dynamic>;
        final timeStr = dnrSettings['reminder_time']?.toString() ?? '16:00';
        final parts = timeStr.split(':');
        setState(() {
          _notes = notes;
          _reminders = reminders;
          _dnrEnabled = dnrSettings['enabled'] as bool? ?? true;
          _dnrTime = TimeOfDay(
            hour: int.tryParse(parts[0]) ?? 16,
            minute: int.tryParse(parts.length > 1 ? parts[1] : '0') ?? 0,
          );
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // ── Note helpers ──────────────────────────────────────────────────────────

  void _clearNoteForm() {
    setState(() {
      _editingNote = null;
      _noteTitleCtrl.clear();
      _noteNoteCtrl.clear();
      _noteRemarkCtrl.clear();
      _noteAdditionalCtrl.clear();
      _noteDate = DateTime.now();
    });
  }

  void _loadNoteForEdit(Map<String, dynamic> note) {
    setState(() {
      _editingNote = note;
      _noteTitleCtrl.text = note['title']?.toString() ?? '';
      _noteNoteCtrl.text = note['note']?.toString() ?? '';
      _noteRemarkCtrl.text = note['remark']?.toString() ?? '';
      _noteAdditionalCtrl.text = note['additional_note']?.toString() ?? '';
      final dateStr = note['note_date']?.toString() ?? _dateStr(DateTime.now());
      _noteDate = DateTime.tryParse(dateStr) ?? DateTime.now();
    });
  }

  Future<void> _saveNote() async {
    if (!mounted) return;
    setState(() => _isSavingNote = true);
    final data = {
      if (_editingNote?['id'] != null) 'id': _editingNote!['id'],
      'title': _noteTitleCtrl.text.trim(),
      'note_date': _dateStr(_noteDate),
      'note': _noteNoteCtrl.text.trim(),
      'remark': _noteRemarkCtrl.text.trim(),
      'additional_note': _noteAdditionalCtrl.text.trim(),
    };
    final result = await SupabaseService.instance.savePersonalNote(data);
    if (mounted) {
      if (result['success'] == true) {
        _clearNoteForm();
        final notes = await SupabaseService.instance.getPersonalNotes();
        if (mounted) setState(() => _notes = notes);
        _showSnack('Note saved!', Colors.green.shade600);
      } else {
        _showSnack('Save failed: ${result['error']}', AppTheme.error);
      }
      setState(() => _isSavingNote = false);
    }
  }

  Future<void> _deleteNote(String id) async {
    final confirmed = await _confirmDelete('Delete this note?');
    if (!confirmed) return;
    final ok = await SupabaseService.instance.deletePersonalNote(id);
    if (ok && mounted) {
      final notes = await SupabaseService.instance.getPersonalNotes();
      if (mounted) setState(() => _notes = notes);
      _showSnack('Note deleted.', Colors.green.shade600);
    }
  }

  // ── Reminder helpers ──────────────────────────────────────────────────────

  void _clearReminderForm() {
    setState(() {
      _editingReminder = null;
      _reminderWhatCtrl.clear();
      _reminderDetailsCtrl.clear();
      _reminderDate = DateTime.now();
      _reminderTime = const TimeOfDay(hour: 9, minute: 0);
      _repeatType = 'none';
      _notificationOn = true;
    });
  }

  void _loadReminderForEdit(Map<String, dynamic> r) {
    final dateStr = r['reminder_date']?.toString() ?? _dateStr(DateTime.now());
    final timeStr = r['reminder_time']?.toString() ?? '09:00';
    final timeParts = timeStr.split(':');
    setState(() {
      _editingReminder = r;
      _reminderWhatCtrl.text = r['what_to_remember']?.toString() ?? '';
      _reminderDetailsCtrl.text = r['additional_details']?.toString() ?? '';
      _reminderDate = DateTime.tryParse(dateStr) ?? DateTime.now();
      _reminderTime = TimeOfDay(
        hour: int.tryParse(timeParts[0]) ?? 9,
        minute: int.tryParse(timeParts.length > 1 ? timeParts[1] : '0') ?? 0,
      );
      _repeatType = r['repeat_type']?.toString() ?? 'none';
      _notificationOn = r['notification_on'] as bool? ?? true;
    });
  }

  Future<void> _saveReminder() async {
    if (_reminderWhatCtrl.text.trim().isEmpty) {
      _showSnack('Please enter what to remember.', AppTheme.error);
      return;
    }
    if (!mounted) return;
    setState(() => _isSavingReminder = true);
    final data = {
      if (_editingReminder?['id'] != null) 'id': _editingReminder!['id'],
      'what_to_remember': _reminderWhatCtrl.text.trim(),
      'additional_details': _reminderDetailsCtrl.text.trim(),
      'reminder_date': _dateStr(_reminderDate),
      'reminder_time':
          '${_reminderTime.hour.toString().padLeft(2, '0')}:${_reminderTime.minute.toString().padLeft(2, '0')}',
      'repeat_type': _repeatType,
      'notification_on': _notificationOn,
      'is_completed': _editingReminder?['is_completed'] ?? false,
    };
    final result = await SupabaseService.instance.savePersonalReminder(data);
    if (mounted) {
      if (result['success'] == true) {
        // Schedule real device notification if notification is on
        if (_notificationOn) {
          final savedId =
              result['data']?['id']?.toString() ??
              _editingReminder?['id']?.toString() ??
              '';
          final scheduledDateTime = DateTime(
            _reminderDate.year,
            _reminderDate.month,
            _reminderDate.day,
            _reminderTime.hour,
            _reminderTime.minute,
          );
          if (savedId.isNotEmpty) {
            // Cancel old notification if editing
            if (_editingReminder?['id'] != null) {
              await NotificationService.instance.cancelNotification(
                NotificationService.reminderIdToInt(
                  _editingReminder!['id'].toString(),
                ),
              );
            }
            await NotificationService.instance.scheduleReminderNotification(
              id: NotificationService.reminderIdToInt(savedId),
              title: '🔔 Reminder',
              body: _reminderWhatCtrl.text.trim(),
              scheduledDate: scheduledDateTime,
              payload: 'reminder:$savedId',
            );
          }
        } else if (_editingReminder?['id'] != null) {
          // Notification turned off — cancel any existing scheduled notification
          await NotificationService.instance.cancelNotification(
            NotificationService.reminderIdToInt(
              _editingReminder!['id'].toString(),
            ),
          );
        }
        _clearReminderForm();
        final reminders = await SupabaseService.instance.getPersonalReminders();
        if (mounted) setState(() => _reminders = reminders);
        _showSnack('Reminder set!', Colors.green.shade600);
      } else {
        _showSnack('Save failed: ${result['error']}', AppTheme.error);
      }
      setState(() => _isSavingReminder = false);
    }
  }

  Future<void> _deleteReminder(String id) async {
    final confirmed = await _confirmDelete('Delete this reminder?');
    if (!confirmed) return;
    // Cancel scheduled notification before deleting
    await NotificationService.instance.cancelNotification(
      NotificationService.reminderIdToInt(id),
    );
    final ok = await SupabaseService.instance.deletePersonalReminder(id);
    if (ok && mounted) {
      final reminders = await SupabaseService.instance.getPersonalReminders();
      if (mounted) setState(() => _reminders = reminders);
      _showSnack('Reminder deleted.', Colors.green.shade600);
    }
  }

  Future<void> _markReminderCompleted(String id) async {
    await SupabaseService.instance.togglePersonalReminderCompleted(id, true);
    final reminders = await SupabaseService.instance.getPersonalReminders();
    if (mounted) setState(() => _reminders = reminders);
  }

  Future<void> _toggleReminderCompleted(String id, bool current) async {
    await SupabaseService.instance.togglePersonalReminderCompleted(
      id,
      !current,
    );
    final reminders = await SupabaseService.instance.getPersonalReminders();
    if (mounted) setState(() => _reminders = reminders);
  }

  // ── DNR Settings ──────────────────────────────────────────────────────────

  Future<void> _saveDnrSettings() async {
    setState(() => _isSavingDnr = true);
    final timeStr =
        '${_dnrTime.hour.toString().padLeft(2, '0')}:${_dnrTime.minute.toString().padLeft(2, '0')}';
    final ok = await SupabaseService.instance.saveDailyNoteReminderSettings(
      enabled: _dnrEnabled,
      reminderTime: timeStr,
    );
    if (mounted) {
      if (ok) {
        // Cancel existing daily note reminder notification
        await NotificationService.instance.cancelNotification(999999);
        if (_dnrEnabled) {
          // Schedule for today if time hasn't passed, else tomorrow
          final now = DateTime.now();
          var scheduledDate = DateTime(
            now.year,
            now.month,
            now.day,
            _dnrTime.hour,
            _dnrTime.minute,
          );
          if (scheduledDate.isBefore(now)) {
            scheduledDate = scheduledDate.add(const Duration(days: 1));
          }
          await NotificationService.instance.scheduleDailyNoteReminder(
            scheduledDate: scheduledDate,
          );
        }
      }
      _showSnack(
        ok ? 'Settings saved!' : 'Save failed.',
        ok ? Colors.green.shade600 : AppTheme.error,
      );
      setState(() => _isSavingDnr = false);
    }
  }

  void _showDnrSettingsSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 20,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.edit_note_rounded, color: Colors.green.shade700),
                  const SizedBox(width: 8),
                  Text(
                    'Daily Note Reminder',
                    style: GoogleFonts.inter(
                      fontWeight: FontWeight.w700,
                      fontSize: 16,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Enable Reminder',
                    style: GoogleFonts.inter(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Switch(
                    value: _dnrEnabled,
                    onChanged: (v) {
                      setSheetState(() => _dnrEnabled = v);
                      setState(() => _dnrEnabled = v);
                    },
                    activeThumbColor: AppTheme.primary,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  'Reminder Time',
                  style: GoogleFonts.inter(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                subtitle: Text(
                  _dnrTime.format(context),
                  style: GoogleFonts.inter(
                    fontSize: 13,
                    color: AppTheme.primary,
                  ),
                ),
                trailing: const Icon(Icons.access_time_rounded),
                onTap: () async {
                  final picked = await showTimePicker(
                    context: context,
                    initialTime: _dnrTime,
                    builder: (c, child) => Theme(
                      data: Theme.of(c).copyWith(
                        colorScheme: const ColorScheme.light(
                          primary: AppTheme.primary,
                        ),
                      ),
                      child: child!,
                    ),
                  );
                  if (picked != null) {
                    setSheetState(() => _dnrTime = picked);
                    setState(() => _dnrTime = picked);
                  }
                },
              ),
              const SizedBox(height: 4),
              Text(
                'Notification: 📝 Daily Note Reminder — "Please complete and submit your Daily Note for today."',
                style: GoogleFonts.inter(
                  fontSize: 12,
                  color: Colors.grey.shade600,
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _isSavingDnr
                      ? null
                      : () async {
                          Navigator.pop(ctx);
                          await _saveDnrSettings();
                        },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.primary,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  child: Text(
                    'Save Settings',
                    style: GoogleFonts.inter(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Utilities ─────────────────────────────────────────────────────────────

  String _dateStr(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  String _displayDate(DateTime d) {
    const months = [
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
    return '${months[d.month - 1]} ${d.day}, ${d.year}';
  }

  void _showSnack(String msg, Color color) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          msg,
          style: GoogleFonts.inter(fontWeight: FontWeight.w600),
        ),
        backgroundColor: color,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<bool> _confirmDelete(String message) async {
    return await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            title: Text(
              'Confirm',
              style: GoogleFonts.inter(fontWeight: FontWeight.w700),
            ),
            content: Text(message, style: GoogleFonts.inter()),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                onPressed: () => Navigator.pop(ctx, true),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.error,
                ),
                child: Text(
                  'Delete',
                  style: GoogleFonts.inter(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ) ??
        false;
  }

  Future<void> _pickDate(bool isNote) async {
    final initial = isNote ? _noteDate : _reminderDate;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime(2030),
      builder: (c, child) => Theme(
        data: Theme.of(c).copyWith(
          colorScheme: const ColorScheme.light(primary: AppTheme.primary),
        ),
        child: child!,
      ),
    );
    if (picked != null) {
      setState(() {
        if (isNote) {
          _noteDate = picked;
        } else {
          _reminderDate = picked;
        }
      });
    }
  }

  Future<void> _pickReminderTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _reminderTime,
      builder: (c, child) => Theme(
        data: Theme.of(c).copyWith(
          colorScheme: const ColorScheme.light(primary: AppTheme.primary),
        ),
        child: child!,
      ),
    );
    if (picked != null) setState(() => _reminderTime = picked);
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final user = SupabaseService.instance.currentUser;
    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FA),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0A1628),
        iconTheme: const IconThemeData(color: Colors.white),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Daily Notes & Reminders',
              style: GoogleFonts.inter(
                color: Colors.white,
                fontWeight: FontWeight.w700,
                fontSize: 16,
              ),
            ),
            if (user?.fullName != null)
              Text(
                user!.fullName,
                style: GoogleFonts.inter(color: Colors.white70, fontSize: 11),
              ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(
              Icons.edit_notifications_rounded,
              color: Colors.white,
            ),
            tooltip: 'Daily Note Reminder Settings',
            onPressed: _showDnrSettingsSheet,
          ),
          IconButton(
            icon: const Icon(Icons.refresh_rounded, color: Colors.white),
            tooltip: 'Refresh',
            onPressed: _loadAll,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(color: AppTheme.primary),
            )
          : Column(
              children: [
                // ── Type Dropdown ──────────────────────────────────────────
                Container(
                  color: const Color(0xFF0A1628),
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: Container(
                    decoration: BoxDecoration(
                      color: Colors.white.withAlpha(20),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.white24),
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<_WorkspaceType>(
                        value: _selectedType,
                        isExpanded: true,
                        dropdownColor: const Color(0xFF0A1628),
                        style: GoogleFonts.inter(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                        ),
                        icon: const Icon(
                          Icons.keyboard_arrow_down_rounded,
                          color: Colors.white,
                        ),
                        items: const [
                          DropdownMenuItem(
                            value: _WorkspaceType.dailyNote,
                            child: Text('📝  Daily Note'),
                          ),
                          DropdownMenuItem(
                            value: _WorkspaceType.reminder,
                            child: Text('🔔  Reminder'),
                          ),
                        ],
                        onChanged: (v) {
                          if (v != null) setState(() => _selectedType = v);
                        },
                      ),
                    ),
                  ),
                ),
                // ── Content ────────────────────────────────────────────────
                Expanded(
                  child: _selectedType == _WorkspaceType.dailyNote
                      ? _buildDailyNoteSection()
                      : _buildReminderSection(),
                ),
              ],
            ),
    );
  }

  // ── Daily Note Section ────────────────────────────────────────────────────

  Widget _buildDailyNoteSection() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Form card
          _Card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.edit_note_rounded,
                      color: AppTheme.primary,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      _editingNote != null ? 'Edit Note' : 'New Daily Note',
                      style: GoogleFonts.inter(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                _Field(
                  controller: _noteTitleCtrl,
                  label: 'Title / Subject (optional)',
                ),
                const SizedBox(height: 10),
                // Date picker
                GestureDetector(
                  onTap: () => _pickDate(true),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      border: Border.all(color: Colors.grey.shade300),
                      borderRadius: BorderRadius.circular(8),
                      color: Colors.grey.shade50,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.calendar_today_rounded,
                          size: 16,
                          color: Colors.grey.shade600,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Date: ${_displayDate(_noteDate)}',
                          style: GoogleFonts.inter(
                            fontSize: 13,
                            color: const Color(0xFF1A1A1A),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                _Field(controller: _noteNoteCtrl, label: 'Note', maxLines: 5),
                const SizedBox(height: 10),
                _Field(
                  controller: _noteRemarkCtrl,
                  label: 'Remark (optional)',
                  maxLines: 2,
                ),
                const SizedBox(height: 10),
                _Field(
                  controller: _noteAdditionalCtrl,
                  label: 'Additional Note (optional)',
                  maxLines: 3,
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton(
                        onPressed: _isSavingNote ? null : _saveNote,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.primary,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                        child: _isSavingNote
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : Text(
                                'Save Note',
                                style: GoogleFonts.inter(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    OutlinedButton(
                      onPressed: _clearNoteForm,
                      style: OutlinedButton.styleFrom(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                        padding: const EdgeInsets.symmetric(
                          vertical: 12,
                          horizontal: 20,
                        ),
                      ),
                      child: Text(
                        'Clear',
                        style: GoogleFonts.inter(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          // Saved notes list
          if (_notes.isNotEmpty) ...[
            Text(
              'Saved Notes (${_notes.length})',
              style: GoogleFonts.inter(
                fontWeight: FontWeight.w700,
                fontSize: 14,
                color: const Color(0xFF1A1A1A),
              ),
            ),
            const SizedBox(height: 8),
            ..._notes.map(
              (n) => _NoteCard(
                note: n,
                onEdit: () => _loadNoteForEdit(n),
                onDelete: () => _deleteNote(n['id'].toString()),
              ),
            ),
          ] else
            Center(
              child: Padding(
                padding: const EdgeInsets.only(top: 24),
                child: Text(
                  'No saved notes yet.',
                  style: GoogleFonts.inter(
                    color: Colors.grey.shade500,
                    fontSize: 13,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  // ── Reminder Section ──────────────────────────────────────────────────────

  Widget _buildReminderSection() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Form card
          _Card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.alarm_add_rounded,
                      color: AppTheme.primary,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      _editingReminder != null
                          ? 'Edit Reminder'
                          : 'New Reminder',
                      style: GoogleFonts.inter(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                _Field(
                  controller: _reminderWhatCtrl,
                  label: 'What to Remember *',
                  maxLines: 2,
                ),
                const SizedBox(height: 10),
                _Field(
                  controller: _reminderDetailsCtrl,
                  label: 'Additional Details (optional)',
                  maxLines: 2,
                ),
                const SizedBox(height: 10),
                // Date
                GestureDetector(
                  onTap: () => _pickDate(false),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      border: Border.all(color: Colors.grey.shade300),
                      borderRadius: BorderRadius.circular(8),
                      color: Colors.grey.shade50,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.calendar_today_rounded,
                          size: 16,
                          color: Colors.grey.shade600,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Date: ${_displayDate(_reminderDate)}',
                          style: GoogleFonts.inter(
                            fontSize: 13,
                            color: const Color(0xFF1A1A1A),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                // Time
                GestureDetector(
                  onTap: _pickReminderTime,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      border: Border.all(color: Colors.grey.shade300),
                      borderRadius: BorderRadius.circular(8),
                      color: Colors.grey.shade50,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.access_time_rounded,
                          size: 16,
                          color: Colors.grey.shade600,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Time: ${_reminderTime.format(context)}',
                          style: GoogleFonts.inter(
                            fontSize: 13,
                            color: const Color(0xFF1A1A1A),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                // Repeat
                DropdownButtonFormField<String>(
                  initialValue: _repeatType,
                  decoration: InputDecoration(
                    labelText: 'Repeat',
                    labelStyle: GoogleFonts.inter(fontSize: 13),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                  ),
                  items: const [
                    DropdownMenuItem(value: 'none', child: Text('None')),
                    DropdownMenuItem(value: 'daily', child: Text('Daily')),
                    DropdownMenuItem(value: 'weekly', child: Text('Weekly')),
                    DropdownMenuItem(value: 'monthly', child: Text('Monthly')),
                  ],
                  onChanged: (v) => setState(() => _repeatType = v ?? 'none'),
                  style: GoogleFonts.inter(
                    fontSize: 13,
                    color: const Color(0xFF1A1A1A),
                  ),
                ),
                const SizedBox(height: 10),
                // Notification toggle
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Notification',
                      style: GoogleFonts.inter(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Switch(
                      value: _notificationOn,
                      onChanged: (v) => setState(() => _notificationOn = v),
                      activeThumbColor: AppTheme.primary,
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton(
                        onPressed: _isSavingReminder ? null : _saveReminder,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.primary,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                        child: _isSavingReminder
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : Text(
                                'Set Reminder',
                                style: GoogleFonts.inter(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    OutlinedButton(
                      onPressed: _clearReminderForm,
                      style: OutlinedButton.styleFrom(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                        padding: const EdgeInsets.symmetric(
                          vertical: 12,
                          horizontal: 20,
                        ),
                      ),
                      child: Text(
                        'Clear',
                        style: GoogleFonts.inter(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          // Saved reminders
          if (_reminders.isNotEmpty) ...[
            Text(
              'Upcoming Reminders (${_reminders.length})',
              style: GoogleFonts.inter(
                fontWeight: FontWeight.w700,
                fontSize: 14,
                color: const Color(0xFF1A1A1A),
              ),
            ),
            const SizedBox(height: 8),
            ..._reminders.map(
              (r) => _ReminderCard(
                reminder: r,
                onEdit: () => _loadReminderForEdit(r),
                onDelete: () => _deleteReminder(r['id'].toString()),
                onToggleComplete: () => _toggleReminderCompleted(
                  r['id'].toString(),
                  r['is_completed'] as bool? ?? false,
                ),
              ),
            ),
          ] else
            Center(
              child: Padding(
                padding: const EdgeInsets.only(top: 24),
                child: Text(
                  'No reminders yet.',
                  style: GoogleFonts.inter(
                    color: Colors.grey.shade500,
                    fontSize: 13,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ── Shared Widgets ────────────────────────────────────────────────────────────

class _Card extends StatelessWidget {
  final Widget child;
  const _Card({required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(12),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: child,
    );
  }
}

class _Field extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final int maxLines;

  const _Field({
    required this.controller,
    required this.label,
    this.maxLines = 1,
  });

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      maxLines: maxLines,
      style: GoogleFonts.inter(fontSize: 13, color: const Color(0xFF1A1A1A)),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: GoogleFonts.inter(
          fontSize: 13,
          color: Colors.grey.shade600,
        ),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 10,
        ),
        filled: true,
        fillColor: Colors.grey.shade50,
      ),
    );
  }
}

class _NoteCard extends StatelessWidget {
  final Map<String, dynamic> note;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _NoteCard({
    required this.note,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final title = note['title']?.toString() ?? '';
    final noteText = note['note']?.toString() ?? '';
    final dateStr = note['note_date']?.toString() ?? '';
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.grey.shade200),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(8),
            blurRadius: 4,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (title.isNotEmpty)
                      Text(
                        title,
                        style: GoogleFonts.inter(
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    Text(
                      dateStr,
                      style: GoogleFonts.inter(
                        fontSize: 11,
                        color: Colors.grey.shade500,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(
                  Icons.edit_rounded,
                  size: 18,
                  color: AppTheme.primary,
                ),
                onPressed: onEdit,
                tooltip: 'Edit',
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
              ),
              const SizedBox(width: 8),
              IconButton(
                icon: Icon(
                  Icons.delete_rounded,
                  size: 18,
                  color: Colors.red.shade400,
                ),
                onPressed: onDelete,
                tooltip: 'Delete',
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
              ),
            ],
          ),
          if (noteText.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              noteText,
              style: GoogleFonts.inter(
                fontSize: 13,
                color: const Color(0xFF333333),
              ),
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ],
      ),
    );
  }
}

class _ReminderCard extends StatelessWidget {
  final Map<String, dynamic> reminder;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback onToggleComplete;

  const _ReminderCard({
    required this.reminder,
    required this.onEdit,
    required this.onDelete,
    required this.onToggleComplete,
  });

  @override
  Widget build(BuildContext context) {
    final what = reminder['what_to_remember']?.toString() ?? '';
    final dateStr = reminder['reminder_date']?.toString() ?? '';
    final timeStr = reminder['reminder_time']?.toString() ?? '';
    final repeat = reminder['repeat_type']?.toString() ?? 'none';
    final notifOn = reminder['notification_on'] as bool? ?? true;
    final completed = reminder['is_completed'] as bool? ?? false;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: completed ? Colors.grey.shade50 : Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: completed ? Colors.grey.shade200 : Colors.blue.shade100,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(8),
            blurRadius: 4,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  what,
                  style: GoogleFonts.inter(
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                    color: completed
                        ? Colors.grey.shade500
                        : const Color(0xFF1A1A1A),
                    decoration: completed ? TextDecoration.lineThrough : null,
                  ),
                ),
              ),
              IconButton(
                icon: Icon(
                  completed
                      ? Icons.check_circle_rounded
                      : Icons.radio_button_unchecked_rounded,
                  size: 20,
                  color: completed
                      ? Colors.green.shade600
                      : Colors.grey.shade400,
                ),
                onPressed: onToggleComplete,
                tooltip: completed ? 'Mark Incomplete' : 'Mark Complete',
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
              ),
              const SizedBox(width: 4),
              IconButton(
                icon: const Icon(
                  Icons.edit_rounded,
                  size: 18,
                  color: AppTheme.primary,
                ),
                onPressed: onEdit,
                tooltip: 'Edit',
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
              ),
              const SizedBox(width: 4),
              IconButton(
                icon: Icon(
                  Icons.delete_rounded,
                  size: 18,
                  color: Colors.red.shade400,
                ),
                onPressed: onDelete,
                tooltip: 'Delete',
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              _Chip(
                icon: Icons.calendar_today_rounded,
                label: '$dateStr  $timeStr',
              ),
              if (repeat != 'none')
                _Chip(icon: Icons.repeat_rounded, label: repeat),
              _Chip(
                icon: notifOn
                    ? Icons.notifications_active_rounded
                    : Icons.notifications_off_rounded,
                label: notifOn ? 'On' : 'Off',
                color: notifOn ? Colors.orange.shade700 : Colors.grey.shade500,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color? color;

  const _Chip({required this.icon, required this.label, this.color});

  @override
  Widget build(BuildContext context) {
    final c = color ?? Colors.grey.shade600;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 12, color: c),
        const SizedBox(width: 3),
        Text(label, style: GoogleFonts.inter(fontSize: 11, color: c)),
      ],
    );
  }
}
