import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../theme/app_theme.dart';

/// Validation rules per detail field type
class _FieldValidator {
  static String? validate(
    String fieldKey,
    String value,
    String activityLabel,
    List existingValues,
    int currentIndex,
  ) {
    if (value.isEmpty) return null; // optional unless activity count > 0

    // Only digits allowed for all fields
    if (!RegExp(r'^\d+$').hasMatch(value)) {
      return 'Only numeric digits allowed';
    }

    switch (fieldKey) {
      case 'account_number':
        if (value.length < 14 || value.length > 15) {
          return 'Account Number must be 14 or 15 digits';
        }
        // Duplicate check within same report
        for (int i = 0; i < existingValues.length; i++) {
          if (i != currentIndex && existingValues[i] == value) {
            return 'Duplicate Account Number';
          }
        }
        return null;
      case 'phone_number':
        if (value.length != 10) {
          return 'Phone Number must be exactly 10 digits';
        }
        return null;
      case 'pan_number':
        if (value.length != 16) {
          return 'PAN Number must be exactly 16 digits';
        }
        return null;
      case 'biller_id':
        if (value.length != 10) {
          return 'Biller ID must be 10 digits';
        }
        return null;
      case 'agent_id':
        if (value.length != 6) {
          return 'Agent ID must be exactly 6 digits';
        }
        return null;
      default:
        return null;
    }
  }

  static String? validateRequired(
    String fieldKey,
    String value,
    String activityLabel,
  ) {
    if (value.isEmpty) {
      final label = _labelFor(fieldKey);
      return '$label is required for $activityLabel';
    }
    return null;
  }

  static String _labelFor(String fieldKey) {
    switch (fieldKey) {
      case 'account_number':
        return 'Account Number';
      case 'phone_number':
        return 'Phone Number';
      case 'pan_number':
        return 'PAN Number';
      case 'biller_id':
        return 'Biller ID';
      case 'agent_id':
        return 'Agent ID';
      default:
        return fieldKey;
    }
  }
}

/// A single activity field with optional dynamic detail rows.
/// Shows 1 detail row automatically when value != 0.
/// Add (+) button adds more rows; Remove (-) removes individual rows.
class _ActivityWithDetails extends StatefulWidget {
  final TextEditingController controller;
  final String label;
  final IconData icon;
  final Color color;
  final List detailFields;
  final Map detailFieldLabels;
  final ValueChanged? onDetailsChanged;
  final bool allowNegative;

  /// Maximum number of digits allowed (null = no limit). Used for 7-char limit on normal employees.
  final int? maxDigits;

  /// Optional maximum numeric value for this activity (e.g., 10 for Biller Recruitment/Activation).
  final double? maxValue;

  const _ActivityWithDetails({
    required this.controller,
    required this.label,
    required this.icon,
    required this.color,
    required this.detailFields,
    required this.detailFieldLabels,
    this.onDetailsChanged,
    this.allowNegative = false,
    this.maxDigits,
    this.maxValue,
  });

  @override
  State<_ActivityWithDetails> createState() => _ActivityWithDetailsState();
}

class _ActivityWithDetailsState extends State<_ActivityWithDetails> {
  final List _details = [];
  // Track validation errors per row per field
  final List _errors = [];

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onValueChanged);
  }

  List _getAllValues(String fieldKey) {
    return _details.map((row) {
      final ctrl = (row as Map)[fieldKey] as TextEditingController?;
      return ctrl?.text.trim() ?? '';
    }).toList();
  }

  void _validateRow(int index) {
    if (index >= _details.length) return;
    final row = _details[index] as Map;
    final rowErrors = {};
    final activityCount = double.tryParse(widget.controller.text.trim()) ?? 0;

    for (final field in widget.detailFields) {
      final key = field.toString();
      final ctrl = row[key] as TextEditingController?;
      final value = ctrl?.text.trim() ?? '';
      final allValues = _getAllValues(key);

      // Required check when activity count > 0 (positive only)
      if (activityCount > 0 && value.isEmpty) {
        rowErrors[key] = _FieldValidator.validateRequired(
          key,
          value,
          widget.label,
        );
      } else {
        rowErrors[key] = _FieldValidator.validate(
          key,
          value,
          widget.label,
          allValues,
          index,
        );
      }
    }

    setState(() {
      if (index < _errors.length) {
        _errors[index] = rowErrors;
      }
    });
  }

  void _notifyDetailsChanged() {
    if (widget.onDetailsChanged != null && widget.detailFields.isNotEmpty) {
      final primaryField = widget.detailFields.first.toString();
      final values = <String>[];
      for (final item in _details) {
        final row = item as Map;
        final ctrl = row[primaryField] as TextEditingController?;
        final txt = ctrl?.text.trim() ?? '';
        if (txt.isNotEmpty) values.add(txt);
      }
      widget.onDetailsChanged!(values);
    }
  }

  void _onValueChanged() {
    final v = double.tryParse(widget.controller.text.trim()) ?? 0;
    // Show detail rows only for positive values (not negative or zero)
    if (v > 0 && _details.isEmpty) {
      setState(() {
        _details.add(_newRow());
        _errors.add({});
      });
    } else if (v <= 0 && _details.isNotEmpty) {
      setState(() {
        for (final item in _details) {
          final row = item as Map;
          for (final c in row.values) {
            if (c is TextEditingController) c.dispose();
          }
        }
        _details.clear();
        _errors.clear();
      });
      _notifyDetailsChanged();
    } else {
      setState(() {});
    }
  }

  Map _newRow() {
    final row = {};
    for (final f in widget.detailFields) {
      final key = f.toString();
      final ctrl = TextEditingController();
      ctrl.addListener(_notifyDetailsChanged);
      row[key] = ctrl;
    }
    return row;
  }

  void _addRow() {
    setState(() {
      _details.add(_newRow());
      _errors.add({});
    });
  }

  void _removeRow(int index) {
    setState(() {
      final row = _details.removeAt(index) as Map;
      for (final c in row.values) {
        if (c is TextEditingController) c.dispose();
      }
      if (index < _errors.length) _errors.removeAt(index);
    });
    _notifyDetailsChanged();
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onValueChanged);
    for (final item in _details) {
      final row = item as Map;
      for (final c in row.values) {
        if (c is TextEditingController) c.dispose();
      }
    }
    super.dispose();
  }

  bool get _showDetails {
    final v = double.tryParse(widget.controller.text.trim()) ?? 0;
    return v > 0;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextFormField(
          controller: widget.controller,
          keyboardType: widget.allowNegative
              ? const TextInputType.numberWithOptions(signed: true)
              : TextInputType.number,
          inputFormatters: [
            if (widget.allowNegative)
              FilteringTextInputFormatter.allow(RegExp(r'^-?\d*'))
            else
              FilteringTextInputFormatter.digitsOnly,
          ],
          decoration: InputDecoration(
            labelText: widget.label,
            hintText: '0',
            prefixIcon: Icon(widget.icon, color: widget.color, size: 18),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 12,
            ),
          ),
          validator: (v) {
            if (v == null || v.isEmpty) return null;
            // No leading zero validation (applies to all users including exception users)
            final numPart = v.startsWith('-') ? v.substring(1) : v;
            if (numPart.length > 1 && numPart.startsWith('0')) {
              return 'No leading zeros allowed';
            }
            // Specific max value check (e.g., max 10 for Biller Recruitment & Activation)
            final parsed = double.tryParse(v.trim());
            if (widget.maxValue != null &&
                parsed != null &&
                parsed > widget.maxValue!) {
              final maxLabel = widget.maxValue!.truncateToDouble() ==
                      widget.maxValue!
                  ? widget.maxValue!.toInt().toString()
                  : widget.maxValue.toString();
              return 'Maximum value is $maxLabel';
            }
            // 3-digit limit for normal employees (non-exception users): 0–999
            if (widget.maxDigits != null &&
                numPart.length > widget.maxDigits!) {
              return 'Maximum ${widget.maxDigits} digits allowed (0–999)';
            }
            return null;
          },
        ),
        if (_showDetails) ...[
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: widget.color.withAlpha(15),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: widget.color.withAlpha(50)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.list_alt_rounded, color: widget.color, size: 14),
                    const SizedBox(width: 4),
                    Text(
                      '${widget.label} Details',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: widget.color,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const Spacer(),
                    GestureDetector(
                      onTap: _addRow,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: widget.color.withAlpha(20),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: widget.color.withAlpha(80)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.add_circle_outline_rounded,
                              color: widget.color,
                              size: 13,
                            ),
                            const SizedBox(width: 3),
                            Text(
                              'Add Details (+)',
                              style: TextStyle(
                                color: widget.color,
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                ..._details.asMap().entries.map((e) {
                  final idx = e.key;
                  final row = e.value as Map;
                  return _buildDetailRow(theme, idx, row);
                }),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildDetailRow(
    ThemeData theme,
    int index,
    Map row,
  ) {
    final rowErrors = index < _errors.length ? (_errors[index] as Map) : {};

    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: AppTheme.surfaceLight,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: widget.color.withAlpha(25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(
                  color: widget.color.withAlpha(20),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  'Row ${index + 1}',
                  style: TextStyle(
                    color: widget.color,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const Spacer(),
              GestureDetector(
                onTap: () => _removeRow(index),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: AppTheme.error.withAlpha(15),
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: AppTheme.error.withAlpha(60)),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.remove_circle_outline_rounded,
                        color: AppTheme.error,
                        size: 12,
                      ),
                      SizedBox(width: 2),
                      Text(
                        'Remove (-)',
                        style: TextStyle(
                          color: AppTheme.error,
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ...widget.detailFields.map((field) {
            final key = field.toString();
            final errorText = rowErrors[key]?.toString();
            final fieldLabel =
                widget.detailFieldLabels[key]?.toString() ?? key;
            final ctrl = row[key] as TextEditingController?;
            return Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextFormField(
                    controller: ctrl,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: InputDecoration(
                      labelText: fieldLabel,
                      hintText: fieldLabel,
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      errorText: errorText,
                      errorStyle: const TextStyle(
                        fontSize: 10,
                        color: Colors.red,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: BorderSide(
                          color: errorText != null
                              ? Colors.red
                              : widget.color.withAlpha(60),
                        ),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: BorderSide(
                          color: errorText != null
                              ? Colors.red
                              : widget.color.withAlpha(60),
                        ),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: BorderSide(
                          color: errorText != null ? Colors.red : widget.color,
                          width: 1.5,
                        ),
                      ),
                    ),
                    onChanged: (_) => _validateRow(index),
                    validator: (v) {
                      final value = v?.trim() ?? '';
                      final activityCount =
                          double.tryParse(widget.controller.text.trim()) ?? 0;
                      if (activityCount > 0 && value.isEmpty) {
                        return _FieldValidator.validateRequired(
                          key,
                          value,
                          widget.label,
                        );
                      }
                      final allValues = _getAllValues(key);
                      return _FieldValidator.validate(
                        key,
                        value,
                        widget.label,
                        allValues,
                        index,
                      );
                    },
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }
}

class DigitalActivationsSectionWidget extends StatelessWidget {
  final TextEditingController aBirrProCtrl;
  final TextEditingController aBirrActivationCtrl;
  final TextEditingController atmCardCtrl;
  final TextEditingController cardActivationCtrl;
  final TextEditingController billerActivationCtrl;
  final TextEditingController billerRecruitmentCtrl;
  final TextEditingController agentActivationCtrl;
  final TextEditingController posActivationCtrl;

  /// When true, all fields accept negative values (exception users only)
  final bool allowNegative;

  /// Maximum digits for numerical fields. Null = no limit (exception users). 7 = normal employees.
  final int? maxDigits;

  // Callbacks to expose detail values to parent
  final ValueChanged? onABirrRecruitmentDetailsChanged;
  final ValueChanged? onABirrActivationDetailsChanged;
  final ValueChanged? onCardRecruitmentDetailsChanged;
  final ValueChanged? onCardActivationDetailsChanged;
  final ValueChanged? onBillerActivationDetailsChanged;
  final ValueChanged? onBillerRecruitmentDetailsChanged;
  final ValueChanged? onAgentActivationDetailsChanged;

  /// Built-in field keys hidden by hussienh (inactive / not on employee forms)
  final Set hiddenFields;

  const DigitalActivationsSectionWidget({
    super.key,
    required this.aBirrProCtrl,
    required this.aBirrActivationCtrl,
    required this.atmCardCtrl,
    required this.cardActivationCtrl,
    required this.billerActivationCtrl,
    required this.billerRecruitmentCtrl,
    required this.agentActivationCtrl,
    required this.posActivationCtrl,
    this.hiddenFields = const {},
    this.allowNegative = false,
    this.maxDigits,
    this.onABirrRecruitmentDetailsChanged,
    this.onABirrActivationDetailsChanged,
    this.onCardRecruitmentDetailsChanged,
    this.onCardActivationDetailsChanged,
    this.onBillerActivationDetailsChanged,
    this.onBillerRecruitmentDetailsChanged,
    this.onAgentActivationDetailsChanged,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.surfaceLight,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: AppTheme.cardShadowColor,
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppTheme.secondaryContainer.withAlpha(128),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(16),
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: AppTheme.secondary,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.phone_android_rounded,
                    color: Colors.white,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 10),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Digital Banking Activations',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                    Text(
                      'Count of activations per channel',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                // A-Birr Recruitment — Phone Number only (10 digits)
                if (!hiddenFields.contains('a_birr_pro_activation')) ...[
                  _ActivityWithDetails(
                    controller: aBirrProCtrl,
                    label: 'A-Birr Recruitment',
                    icon: Icons.mobile_friendly_rounded,
                    color: AppTheme.primary,
                    detailFields: const ['phone_number'],
                    detailFieldLabels: const {'phone_number': 'Phone Number'},
                    onDetailsChanged: onABirrRecruitmentDetailsChanged,
                    allowNegative: allowNegative,
                    maxDigits: maxDigits,
                  ),
                  const SizedBox(height: 12),
                ],
                // A-Birr Activation — Phone Number (10 digits)
                if (!hiddenFields.contains('a_birr_activation')) ...[
                  _ActivityWithDetails(
                    controller: aBirrActivationCtrl,
                    label: 'A-Birr Activation',
                    icon: Icons.mobile_screen_share_rounded,
                    color: const Color(0xFF1565C0),
                    detailFields: const ['phone_number'],
                    detailFieldLabels: const {'phone_number': 'Phone Number'},
                    onDetailsChanged: onABirrActivationDetailsChanged,
                    allowNegative: allowNegative,
                    maxDigits: maxDigits,
                  ),
                  const SizedBox(height: 12),
                ],
                // Card Recruitment — PAN Number (16 digits)
                if (!hiddenFields.contains('atm_card_activation')) ...[
                  _ActivityWithDetails(
                    controller: atmCardCtrl,
                    label: 'Card Recruitment',
                    icon: Icons.credit_card_rounded,
                    color: AppTheme.secondary,
                    detailFields: const ['pan_number'],
                    detailFieldLabels: const {'pan_number': 'PAN Number'},
                    onDetailsChanged: onCardRecruitmentDetailsChanged,
                    allowNegative: allowNegative,
                    maxDigits: maxDigits,
                  ),
                  const SizedBox(height: 12),
                ],
                // Card Activation — PAN Number (16 digits)
                if (!hiddenFields.contains('card_activation')) ...[
                  _ActivityWithDetails(
                    controller: cardActivationCtrl,
                    label: 'Card Activation',
                    icon: Icons.credit_score_rounded,
                    color: const Color(0xFF00695C),
                    detailFields: const ['pan_number'],
                    detailFieldLabels: const {'pan_number': 'PAN Number'},
                    onDetailsChanged: onCardActivationDetailsChanged,
                    allowNegative: allowNegative,
                    maxDigits: maxDigits,
                  ),
                  const SizedBox(height: 12),
                ],
                // Biller Recruitment — Biller ID (10 digits), max count 10
                if (!hiddenFields.contains('biller_recruitment')) ...[
                  _ActivityWithDetails(
                    controller: billerRecruitmentCtrl,
                    label: 'Biller Recruitment',
                    icon: Icons.person_add_rounded,
                    color: const Color(0xFF00897B),
                    detailFields: const ['biller_id'],
                    detailFieldLabels: const {'biller_id': 'Biller ID'},
                    onDetailsChanged: onBillerRecruitmentDetailsChanged,
                    allowNegative: allowNegative,
                    maxDigits: maxDigits,
                    maxValue: 10,
                  ),
                  const SizedBox(height: 12),
                ],
                // Biller Activation — Biller ID (10 digits), max count 10
                if (!hiddenFields.contains('biller_activation')) ...[
                  _ActivityWithDetails(
                    controller: billerActivationCtrl,
                    label: 'Biller Activation',
                    icon: Icons.receipt_long_rounded,
                    color: const Color(0xFF7B1FA2),
                    detailFields: const ['biller_id'],
                    detailFieldLabels: const {'biller_id': 'Biller ID'},
                    onDetailsChanged: onBillerActivationDetailsChanged,
                    allowNegative: allowNegative,
                    maxDigits: maxDigits,
                    maxValue: 10,
                  ),
                  const SizedBox(height: 12),
                ],
                // Agent & POS Activations (one standard activity: agent_pos_activation)
                if (!hiddenFields.contains('agent_pos_activation')) ...[
                  // Agent Activation — Agent ID (6 digits)
                  _ActivityWithDetails(
                    controller: agentActivationCtrl,
                    label: 'Agent Activation',
                    icon: Icons.support_agent_rounded,
                    color: AppTheme.accent,
                    detailFields: const ['agent_id'],
                    detailFieldLabels: const {'agent_id': 'Agent ID'},
                    onDetailsChanged: onAgentActivationDetailsChanged,
                    allowNegative: allowNegative,
                    maxDigits: maxDigits,
                  ),
                  const SizedBox(height: 12),
                ],
                // POS — no detail rows
                if (!hiddenFields.contains('pos_activation')) ...[
                  TextFormField(
                    controller: posActivationCtrl,
                    keyboardType: allowNegative
                        ? const TextInputType.numberWithOptions(signed: true)
                        : TextInputType.number,
                    inputFormatters: allowNegative
                        ? [FilteringTextInputFormatter.allow(RegExp(r'^-?\d*'))]
                        : [FilteringTextInputFormatter.digitsOnly],
                    decoration: InputDecoration(
                      labelText: 'POS Activation',
                      hintText: '0',
                      prefixIcon: Icon(
                        Icons.point_of_sale_rounded,
                        color: AppTheme.warning,
                        size: 18,
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 12,
                      ),
                    ),
                    validator: (v) {
                      if (v == null || v.isEmpty) return null;
                      // No leading zero validation
                      final numPart = v.startsWith('-') ? v.substring(1) : v;
                      if (numPart.length > 1 && numPart.startsWith('0')) {
                        return 'No leading zeros allowed';
                      }
                      // 3-digit limit for normal employees (0–999)
                      if (maxDigits != null && numPart.length > maxDigits!) {
                        return 'Maximum $maxDigits digits allowed (0–999)';
                      }
                      return null;
                    },
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
