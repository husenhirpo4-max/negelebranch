import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../services/supabase_service.dart';
import '../../theme/app_theme.dart';

// ─── Activity definitions ────────────────────────────────────────────────────

class _ActivityField {
  final String key;
  final String label;
  final String hint;
  final TextInputType keyboardType;
  final List<TextInputFormatter> formatters;

  const _ActivityField({
    required this.key,
    required this.label,
    required this.hint,
    this.keyboardType = TextInputType.text,
    this.formatters = const [],
  });
}

class _ActivityDef {
  final String name;
  final List<_ActivityField> fields;

  const _ActivityDef({required this.name, required this.fields});
}

final List<_ActivityDef> _kActivities = [
  _ActivityDef(
    name: 'Customer Base',
    fields: [
      _ActivityField(
        key: 'customer_account_number',
        label: 'Customer Account Number',
        hint: 'Enter customer account number',
        keyboardType: TextInputType.number,
        formatters: [FilteringTextInputFormatter.digitsOnly],
      ),
    ],
  ),
  _ActivityDef(
    name: 'Deposit',
    fields: [
      _ActivityField(
        key: 'account_number',
        label: 'Account Number',
        hint: 'Enter account number',
        keyboardType: TextInputType.number,
        formatters: [FilteringTextInputFormatter.digitsOnly],
      ),
    ],
  ),
  _ActivityDef(
    name: 'Cash Collection',
    fields: [
      _ActivityField(
        key: 'account_number',
        label: 'Account Number',
        hint: 'Enter account number',
        keyboardType: TextInputType.number,
        formatters: [FilteringTextInputFormatter.digitsOnly],
      ),
    ],
  ),
  _ActivityDef(
    name: 'A-Birr Pro Recruitment',
    fields: [
      _ActivityField(
        key: 'phone_number',
        label: 'Phone Number',
        hint: 'Enter phone number',
        keyboardType: TextInputType.phone,
        formatters: [FilteringTextInputFormatter.digitsOnly],
      ),
    ],
  ),
  _ActivityDef(
    name: 'A-Birr Pro Activation',
    fields: [
      _ActivityField(
        key: 'phone_number',
        label: 'Phone Number',
        hint: 'Enter phone number',
        keyboardType: TextInputType.phone,
        formatters: [FilteringTextInputFormatter.digitsOnly],
      ),
    ],
  ),
  _ActivityDef(
    name: 'Card Recruitment',
    fields: [
      _ActivityField(
        key: 'card_number',
        label: 'Card Number',
        hint: 'Enter card number',
        keyboardType: TextInputType.number,
        formatters: [FilteringTextInputFormatter.digitsOnly],
      ),
    ],
  ),
  _ActivityDef(
    name: 'Card Activation',
    fields: [
      _ActivityField(
        key: 'card_number',
        label: 'Card Number',
        hint: 'Enter card number',
        keyboardType: TextInputType.number,
        formatters: [FilteringTextInputFormatter.digitsOnly],
      ),
    ],
  ),
  _ActivityDef(
    name: 'POS',
    fields: [
      _ActivityField(
        key: 'merchant_id',
        label: 'Merchant ID',
        hint: 'Enter merchant ID',
      ),
      _ActivityField(
        key: 'terminal_id',
        label: 'Terminal ID (optional)',
        hint: 'Enter terminal ID if applicable',
      ),
    ],
  ),
  _ActivityDef(
    name: 'Agent Activation',
    fields: [
      _ActivityField(
        key: 'agent_id',
        label: 'Agent ID',
        hint: 'Enter agent ID',
      ),
    ],
  ),
  _ActivityDef(
    name: 'Biller Recruitment',
    fields: [
      _ActivityField(
        key: 'customer_number',
        label: 'Customer Number',
        hint: 'Enter customer number',
        keyboardType: TextInputType.number,
        formatters: [FilteringTextInputFormatter.digitsOnly],
      ),
    ],
  ),
  _ActivityDef(
    name: 'Biller Activation',
    fields: [
      _ActivityField(
        key: 'customer_number',
        label: 'Customer Number',
        hint: 'Enter customer number',
        keyboardType: TextInputType.number,
        formatters: [FilteringTextInputFormatter.digitsOnly],
      ),
    ],
  ),
  _ActivityDef(
    name: 'E-School',
    fields: [
      _ActivityField(
        key: 'student_id',
        label: 'Student ID',
        hint: 'Enter student ID',
      ),
    ],
  ),
  _ActivityDef(
    name: 'Transaction',
    fields: [
      _ActivityField(
        key: 'account_number',
        label: 'Account Number',
        hint: 'Enter account number',
        keyboardType: TextInputType.number,
        formatters: [FilteringTextInputFormatter.digitsOnly],
      ),
    ],
  ),
];

// ─── Row model ───────────────────────────────────────────────────────────────

class _MappingRow {
  _ActivityDef? activity;
  final Map<String, TextEditingController> controllers = {};
  final Map<String, GlobalKey<FormFieldState>> fieldKeys = {};

  void setActivity(_ActivityDef def) {
    // Dispose old controllers
    for (final c in controllers.values) {
      c.dispose();
    }
    controllers.clear();
    fieldKeys.clear();
    activity = def;
    for (final f in def.fields) {
      controllers[f.key] = TextEditingController();
      fieldKeys[f.key] = GlobalKey<FormFieldState>();
    }
  }

  void dispose() {
    for (final c in controllers.values) {
      c.dispose();
    }
  }

  Map<String, dynamic> toDetails() {
    final map = <String, dynamic>{};
    if (activity == null) return map;
    for (final f in activity!.fields) {
      map[f.key] = controllers[f.key]?.text.trim() ?? '';
    }
    return map;
  }

  bool validate() {
    if (activity == null) return false;
    bool valid = true;
    for (final f in activity!.fields) {
      // Terminal ID is optional for POS
      if (f.key == 'terminal_id') continue;
      final val = controllers[f.key]?.text.trim() ?? '';
      if (val.isEmpty) {
        valid = false;
        fieldKeys[f.key]?.currentState?.validate();
      }
    }
    return valid;
  }
}

// ─── Screen ──────────────────────────────────────────────────────────────────

class MappingRequestScreen extends StatefulWidget {
  const MappingRequestScreen({super.key});

  @override
  State<MappingRequestScreen> createState() => _MappingRequestScreenState();
}

class _MappingRequestScreenState extends State<MappingRequestScreen> {
  final List<_MappingRow> _rows = [];
  bool _isSubmitting = false;
  String? _successMessage;
  String? _errorMessage;
  final String _activitySearch = '';

  @override
  void initState() {
    super.initState();
    _rows.add(_MappingRow());
  }

  @override
  void dispose() {
    for (final r in _rows) {
      r.dispose();
    }
    super.dispose();
  }

  void _addRow() {
    setState(() {
      _rows.add(_MappingRow());
      _successMessage = null;
      _errorMessage = null;
    });
  }

  void _removeRow(int index) {
    if (_rows.length <= 1) return;
    setState(() {
      _rows[index].dispose();
      _rows.removeAt(index);
    });
  }

  bool _validateAll() {
    bool valid = true;
    for (final row in _rows) {
      if (row.activity == null) {
        valid = false;
      } else if (!row.validate()) {
        valid = false;
      }
    }
    return valid;
  }

  Future<void> _submit() async {
    setState(() {
      _successMessage = null;
      _errorMessage = null;
    });

    if (!_validateAll()) {
      setState(() {
        _errorMessage = 'Please fill in all required fields for each activity.';
      });
      return;
    }

    final user = SupabaseService.instance.currentUser;
    if (user == null) return;

    setState(() => _isSubmitting = true);

    try {
      final now = DateTime.now();
      final dateStr =
          '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
      final timeStr =
          '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}';

      final records = _rows.map((row) {
        return {
          'employee_id': user.id,
          'employee_name': user.fullName,
          'branch': user.branch,
          'activity_type': row.activity!.name,
          'activity_details': row.toDetails(),
          'submission_date': dateStr,
          'submission_time': timeStr,
          'submitted_at': now.toIso8601String(),
          'status': 'pending',
        };
      }).toList();

      await SupabaseService.instance.submitMappingRequests(records);

      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _successMessage =
            '${_rows.length} mapping request${_rows.length > 1 ? 's' : ''} submitted successfully!';
        // Reset rows
        for (final r in _rows) {
          r.dispose();
        }
        _rows.clear();
        _rows.add(_MappingRow());
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _errorMessage = 'Failed to submit. Please try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: AppTheme.backgroundLight,
      appBar: AppBar(
        backgroundColor: AppTheme.primary,
        iconTheme: const IconThemeData(color: Colors.white),
        title: Text(
          'Mapping Request',
          style: GoogleFonts.inter(
            color: Colors.white,
            fontWeight: FontWeight.w600,
            fontSize: 16,
          ),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header card
              _buildHeaderCard(),
              const SizedBox(height: 16),

              // Status messages
              if (_successMessage != null) _buildSuccessBanner(),
              if (_errorMessage != null) _buildErrorBanner(),
              if (_successMessage != null || _errorMessage != null)
                const SizedBox(height: 12),

              // Activity rows
              ...List.generate(_rows.length, (i) => _buildActivityRow(i)),

              const SizedBox(height: 12),

              // Add row button
              _buildAddButton(),

              const SizedBox(height: 20),

              // Submit button
              _buildSubmitButton(),

              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeaderCard() {
    final user = SupabaseService.instance.currentUser;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppTheme.primary, AppTheme.primaryDark],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Colors.white.withAlpha(30),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(
              Icons.map_outlined,
              color: Colors.white,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  user?.fullName ?? '',
                  style: GoogleFonts.inter(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  '${user?.branch ?? ''} · ${user?.team ?? ''}',
                  style: GoogleFonts.inter(color: Colors.white60, fontSize: 11),
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          Text(
            _todayDisplay(),
            style: GoogleFonts.inter(
              color: AppTheme.accentLight,
              fontSize: 11,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  String _todayDisplay() {
    final now = DateTime.now();
    return '${now.month}/${now.day}/${now.year}';
  }

  Widget _buildSuccessBanner() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.green.shade50,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.green.shade300),
      ),
      child: Row(
        children: [
          Icon(
            Icons.check_circle_outline,
            color: Colors.green.shade700,
            size: 18,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              _successMessage!,
              style: GoogleFonts.inter(
                color: Colors.green.shade800,
                fontWeight: FontWeight.w500,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorBanner() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.red.shade50,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.red.shade300),
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline, color: Colors.red.shade700, size: 18),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              _errorMessage!,
              style: GoogleFonts.inter(
                color: Colors.red.shade800,
                fontWeight: FontWeight.w500,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActivityRow(int index) {
    final row = _rows[index];
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE0E4EF)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(8),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Row header
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: const BoxDecoration(
              color: Color(0xFFF5F7FF),
              borderRadius: BorderRadius.only(
                topLeft: Radius.circular(12),
                topRight: Radius.circular(12),
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    color: AppTheme.primary,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Center(
                    child: Text(
                      '${index + 1}',
                      style: GoogleFonts.inter(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  'Activity ${index + 1}',
                  style: GoogleFonts.inter(
                    color: AppTheme.textPrimary,
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
                const Spacer(),
                if (_rows.length > 1)
                  GestureDetector(
                    onTap: () => _removeRow(index),
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: Colors.red.shade50,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Icon(
                        Icons.close,
                        size: 16,
                        color: Colors.red.shade600,
                      ),
                    ),
                  ),
              ],
            ),
          ),

          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Activity dropdown
                _buildActivityDropdown(index, row),
                // Dynamic fields
                if (row.activity != null) ...[
                  const SizedBox(height: 12),
                  ...row.activity!.fields.map(
                    (f) => _buildDynamicField(row, f),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActivityDropdown(int index, _MappingRow row) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Activity Type',
          style: GoogleFonts.inter(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: AppTheme.textPrimary,
          ),
        ),
        const SizedBox(height: 6),
        GestureDetector(
          onTap: () => _showActivityPicker(index, row),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
            decoration: BoxDecoration(
              border: Border.all(
                color: row.activity == null
                    ? const Color(0xFFD9DDE5)
                    : AppTheme.primary,
              ),
              borderRadius: BorderRadius.circular(8),
              color: const Color(0xFFFAFBFF),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    row.activity?.name ?? 'Select activity...',
                    style: GoogleFonts.inter(
                      fontSize: 13,
                      color: row.activity == null
                          ? const Color(0xFF9AA5B4)
                          : AppTheme.textPrimary,
                      fontWeight: row.activity == null
                          ? FontWeight.w400
                          : FontWeight.w500,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Icon(
                  Icons.keyboard_arrow_down_rounded,
                  color: row.activity == null
                      ? const Color(0xFF9AA5B4)
                      : AppTheme.primary,
                  size: 20,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  void _showActivityPicker(int index, _MappingRow row) {
    String search = '';
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            final filtered = _kActivities
                .where(
                  (a) => a.name.toLowerCase().contains(search.toLowerCase()),
                )
                .toList();
            return Container(
              height: MediaQuery.of(context).size.height * 0.65,
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.only(
                  topLeft: Radius.circular(20),
                  topRight: Radius.circular(20),
                ),
              ),
              child: Column(
                children: [
                  // Handle
                  Container(
                    margin: const EdgeInsets.only(top: 10),
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: const Color(0xFFD9DDE5),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                    child: Text(
                      'Select Activity',
                      style: GoogleFonts.inter(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                  ),
                  // Search
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: TextField(
                      autofocus: true,
                      onChanged: (v) => setModalState(() => search = v),
                      style: GoogleFonts.inter(fontSize: 13),
                      decoration: InputDecoration(
                        hintText: 'Search activities...',
                        hintStyle: GoogleFonts.inter(
                          color: const Color(0xFF9AA5B4),
                          fontSize: 13,
                        ),
                        prefixIcon: const Icon(Icons.search, size: 18),
                        filled: true,
                        fillColor: const Color(0xFFF5F6F8),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: BorderSide.none,
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: ListView.builder(
                      itemCount: filtered.length,
                      itemBuilder: (ctx, i) {
                        final act = filtered[i];
                        final isSelected = row.activity?.name == act.name;
                        return ListTile(
                          dense: true,
                          title: Text(
                            act.name,
                            style: GoogleFonts.inter(
                              fontSize: 13,
                              fontWeight: isSelected
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                              color: isSelected
                                  ? AppTheme.primary
                                  : AppTheme.textPrimary,
                            ),
                          ),
                          trailing: isSelected
                              ? const Icon(
                                  Icons.check_circle,
                                  color: AppTheme.primary,
                                  size: 18,
                                )
                              : null,
                          onTap: () {
                            setState(() {
                              _rows[index].setActivity(act);
                            });
                            Navigator.pop(ctx);
                          },
                        );
                      },
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildDynamicField(_MappingRow row, _ActivityField field) {
    final isOptional = field.key == 'terminal_id';
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                field.label,
                style: GoogleFonts.inter(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.textPrimary,
                ),
              ),
              if (isOptional) ...[
                const SizedBox(width: 4),
                Text(
                  '(optional)',
                  style: GoogleFonts.inter(
                    fontSize: 11,
                    color: const Color(0xFF9AA5B4),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 6),
          TextFormField(
            key: row.fieldKeys[field.key],
            controller: row.controllers[field.key],
            keyboardType: field.keyboardType,
            inputFormatters: field.formatters,
            style: GoogleFonts.inter(fontSize: 13, color: AppTheme.textPrimary),
            decoration: InputDecoration(
              hintText: field.hint,
              hintStyle: GoogleFonts.inter(
                color: const Color(0xFF9AA5B4),
                fontSize: 12,
              ),
              filled: true,
              fillColor: const Color(0xFFFAFBFF),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(color: Color(0xFFD9DDE5)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(color: Color(0xFFD9DDE5)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: BorderSide(color: AppTheme.primary, width: 1.5),
              ),
              errorBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(color: Colors.redAccent),
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 12,
              ),
            ),
            validator: isOptional
                ? null
                : (v) => (v == null || v.trim().isEmpty)
                      ? '${field.label} is required'
                      : null,
          ),
        ],
      ),
    );
  }

  Widget _buildAddButton() {
    return GestureDetector(
      onTap: _addRow,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          border: Border.all(color: AppTheme.primary, style: BorderStyle.solid),
          borderRadius: BorderRadius.circular(10),
          color: AppTheme.primaryContainer,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.add_circle_outline, color: AppTheme.primary, size: 18),
            const SizedBox(width: 8),
            Text(
              '+ Add Another Activity',
              style: GoogleFonts.inter(
                color: AppTheme.primary,
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSubmitButton() {
    return SizedBox(
      width: double.infinity,
      height: 48,
      child: ElevatedButton(
        onPressed: _isSubmitting ? null : _submit,
        style: ElevatedButton.styleFrom(
          backgroundColor: AppTheme.primary,
          foregroundColor: Colors.white,
          disabledBackgroundColor: AppTheme.primary.withAlpha(120),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          elevation: 2,
        ),
        child: _isSubmitting
            ? Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    'Submitting...',
                    style: GoogleFonts.inter(
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                      color: Colors.white,
                    ),
                  ),
                ],
              )
            : Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.send_rounded, size: 18),
                  const SizedBox(width: 8),
                  Text(
                    'Submit ${_rows.length} Request${_rows.length > 1 ? 's' : ''}',
                    style: GoogleFonts.inter(
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}
