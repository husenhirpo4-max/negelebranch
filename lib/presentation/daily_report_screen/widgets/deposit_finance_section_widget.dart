import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../theme/app_theme.dart';

class DepositFinanceSectionWidget extends StatefulWidget {
  final TextEditingController incrementalDepositCtrl;
  final TextEditingController incrementalIfbDepositCtrl;
  final TextEditingController cashCollectionCtrl;
  final TextEditingController customerBaseCtrl;
  final TextEditingController dailyIncrementalCtrl;

  /// Deposit field for non-exception employees
  final TextEditingController? depositCtrl;

  /// When true, shows Girdeg-only fields and allows negative values
  final bool showGirdegOnlyFields;

  /// When true, shows Redgir-only fields (Incremental Deposit + IFB Deposit) for Dilla/Amaro/Bulchana branch
  final bool showRedgirOnlyFields;

  /// When true, allows negative values in all numeric fields (exception users)
  final bool allowNegative;

  /// Called whenever customer base account numbers change
  final ValueChanged<List<String>>? onCustomerBaseDetailsChanged;

  /// Called whenever cash collection account numbers change
  final ValueChanged<List<String>>? onCashCollectionAccountNumbersChanged;

  /// Maximum digits for numerical fields. Null = no limit (exception users). 7 = normal employees.
  final int? maxDigits;

  /// Built-in field keys hidden by hussienh (inactive / not on employee forms)
  final Set<String> hiddenFields;

  const DepositFinanceSectionWidget({
    super.key,
    required this.incrementalDepositCtrl,
    required this.incrementalIfbDepositCtrl,
    required this.cashCollectionCtrl,
    required this.customerBaseCtrl,
    required this.dailyIncrementalCtrl,
    this.depositCtrl,
    this.showGirdegOnlyFields = false,
    this.showRedgirOnlyFields = false,
    this.allowNegative = false,
    this.onCustomerBaseDetailsChanged,
    this.onCashCollectionAccountNumbersChanged,
    this.maxDigits,
    this.hiddenFields = const {},
  });

  @override
  State<DepositFinanceSectionWidget> createState() =>
      _DepositFinanceSectionWidgetState();
}

class _DepositFinanceSectionWidgetState
    extends State<DepositFinanceSectionWidget> {
  // Generous scroll padding so focused fields stay clear of AppBar & keypad on mobile web
  static const EdgeInsets _kFieldScrollPadding = EdgeInsets.fromLTRB(
    24,
    140,
    24,
    240,
  );

  // Dynamic detail rows for Customer Base — only Account Number per spec §3
  final List> _customerBaseDetails = [];
  // Track validation errors per row
  final List<String?> _accountNumberErrors = [];

  // Dynamic detail rows for Cash Collection account numbers
  final List<TextEditingController> _cashCollectionAccounts = [];
  final List<String?> _cashCollectionAccountErrors = [];

  bool get _showCustomerBaseDetails {
    final v = double.tryParse(widget.customerBaseCtrl.text.trim()) ?? 0;
    return v != 0;
  }

  bool get _showCashCollectionDetails {
    final v = double.tryParse(widget.cashCollectionCtrl.text.trim()) ?? 0;
    return v != 0;
  }

  @override
  void initState() {
    super.initState();
    widget.customerBaseCtrl.addListener(_onCustomerBaseChanged);
    widget.cashCollectionCtrl.addListener(_onCashCollectionChanged);
  }

  void _ensureVisibleOnFocus(BuildContext fieldContext) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!fieldContext.mounted) return;
      Scrollable.ensureVisible(
        fieldContext,
        alignment: 0.2,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
      );
    });
  }

  void _notifyDetailsChanged() {
    if (widget.onCustomerBaseDetailsChanged != null) {
      final values = _customerBaseDetails
          .map((row) => row['account_number']?.text.trim() ?? '')
          .where((s) => s.isNotEmpty)
          .toList();
      widget.onCustomerBaseDetailsChanged!(values);
    }
  }

  void _notifyCashCollectionAccountsChanged() {
    if (widget.onCashCollectionAccountNumbersChanged != null) {
      final values = _cashCollectionAccounts
          .map((c) => c.text.trim())
          .where((s) => s.isNotEmpty)
          .toList();
      widget.onCashCollectionAccountNumbersChanged!(values);
    }
  }

  void _onCustomerBaseChanged() {
    final v = double.tryParse(widget.customerBaseCtrl.text.trim()) ?? 0;
    if (v != 0 && _customerBaseDetails.isEmpty) {
      setState(() {
        _customerBaseDetails.add(_newDetailRow());
        _accountNumberErrors.add(null);
      });
    } else if (v == 0 && _customerBaseDetails.isNotEmpty) {
      setState(() {
        for (final row in _customerBaseDetails) {
          for (var c in row.values) {
            c.dispose();
          }
        }
        _customerBaseDetails.clear();
        _accountNumberErrors.clear();
      });
      _notifyDetailsChanged();
    } else {
      setState(() {});
    }
  }

  void _onCashCollectionChanged() {
    final v = double.tryParse(widget.cashCollectionCtrl.text.trim()) ?? 0;
    if (v != 0 && _cashCollectionAccounts.isEmpty) {
      final ctrl = TextEditingController();
      ctrl.addListener(_notifyCashCollectionAccountsChanged);
      setState(() {
        _cashCollectionAccounts.add(ctrl);
        _cashCollectionAccountErrors.add(null);
      });
    } else if (v == 0 && _cashCollectionAccounts.isNotEmpty) {
      setState(() {
        for (final c in _cashCollectionAccounts) {
          c.dispose();
        }
        _cashCollectionAccounts.clear();
        _cashCollectionAccountErrors.clear();
      });
      _notifyCashCollectionAccountsChanged();
    } else {
      setState(() {});
    }
  }

  // Customer Base detail: Account Number only (spec §3)
  Map<String, TextEditingController> _newDetailRow() {
    final ctrl = TextEditingController();
    ctrl.addListener(_notifyDetailsChanged);
    return {'account_number': ctrl};
  }

  void _addCustomerBaseDetail() {
    setState(() {
      _customerBaseDetails.add(_newDetailRow());
      _accountNumberErrors.add(null);
    });
  }

  void _removeCustomerBaseDetail(int index) {
    setState(() {
      final row = _customerBaseDetails.removeAt(index);
      for (var c in row.values) {
        c.dispose();
      }
      if (index < _accountNumberErrors.length) {
        _accountNumberErrors.removeAt(index);
      }
    });
    _notifyDetailsChanged();
  }

  void _addCashCollectionAccount() {
    final ctrl = TextEditingController();
    ctrl.addListener(_notifyCashCollectionAccountsChanged);
    setState(() {
      _cashCollectionAccounts.add(ctrl);
      _cashCollectionAccountErrors.add(null);
    });
  }

  void _removeCashCollectionAccount(int index) {
    setState(() {
      _cashCollectionAccounts[index].dispose();
      _cashCollectionAccounts.removeAt(index);
      if (index < _cashCollectionAccountErrors.length) {
        _cashCollectionAccountErrors.removeAt(index);
      }
    });
    _notifyCashCollectionAccountsChanged();
  }

  String? _validateAccountNumber(String value, int index) {
    if (value.isEmpty) return null;
    if (!RegExp(r'^\d+$').hasMatch(value)) {
      return 'Only numeric digits allowed';
    }
    if (value.length < 14 || value.length > 15) {
      return 'Account number must contain 14 or 15 digits';
    }
    // Duplicate check
    for (int i = 0; i < _customerBaseDetails.length; i++) {
      if (i != index) {
        final other =
            _customerBaseDetails[i]['account_number']?.text.trim() ?? '';
        if (other == value) {
          return 'Duplicate Account Number';
        }
      }
    }
    return null;
  }

  String? _validateCashCollectionAccountNumber(String value, int index) {
    if (value.isEmpty) return 'Account Number is required';
    if (!RegExp(r'^\d+$').hasMatch(value)) {
      return 'Only numeric digits allowed';
    }
    if (value.length < 14 || value.length > 15) {
      return 'Account number must contain 14 or 15 digits';
    }
    // Duplicate check within cash collection accounts
    for (int i = 0; i < _cashCollectionAccounts.length; i++) {
      if (i != index) {
        final other = _cashCollectionAccounts[i].text.trim();
        if (other == value) {
          return 'Duplicate Account Number';
        }
      }
    }
    return null;
  }

  void _onAccountNumberChanged(int index) {
    final value =
        _customerBaseDetails[index]['account_number']?.text.trim() ?? '';
    final error = _validateAccountNumber(value, index);
    setState(() {
      if (index < _accountNumberErrors.length) {
        _accountNumberErrors[index] = error;
      }
    });
    _notifyDetailsChanged();
  }

  void _onCashCollectionAccountChanged(int index) {
    final value = _cashCollectionAccounts[index].text.trim();
    final error = _validateCashCollectionAccountNumber(value, index);
    setState(() {
      if (index < _cashCollectionAccountErrors.length) {
        _cashCollectionAccountErrors[index] = error;
      }
    });
    _notifyCashCollectionAccountsChanged();
  }

  @override
  void dispose() {
    widget.customerBaseCtrl.removeListener(_onCustomerBaseChanged);
    widget.cashCollectionCtrl.removeListener(_onCashCollectionChanged);
    for (final row in _customerBaseDetails) {
      for (var c in row.values) {
        c.dispose();
      }
    }
    for (final c in _cashCollectionAccounts) {
      c.dispose();
    }
    super.dispose();
  }

  bool get _isGirdeg => widget.showGirdegOnlyFields;

  /// True when Redgir-only fields should be shown (Dilla branch)
  bool get _isRedgir => widget.showRedgirOnlyFields;

  /// True when negative values are allowed (all exception users)
  bool get _allowNegative => widget.allowNegative || _isGirdeg;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return _buildSection(
      theme,
      icon: Icons.account_balance_wallet_rounded,
      title: 'Deposit & Finance',
      subtitle: 'Daily banking KPIs in ETB',
      color: AppTheme.primary,
      bgColor: AppTheme.primaryContainer,
      children: [
        // Girdeg-only: Incremental Deposit
        if (_isGirdeg && !widget.hiddenFields.contains('deposit')) ...[
          _buildDepositField(context),
          const SizedBox(height: 12),
          // Girdeg-only: Incremental IFB Deposit
          _buildSignedEtbField(
            context,
            controller: widget.incrementalIfbDepositCtrl,
            label: 'Incremental IFB Deposit',
            hint: '0.00',
            helperText: 'Interest-Free Banking deposit',
          ),
          const SizedBox(height: 12),
        ],
        // Redgir-only (Dilla branch): Incremental Deposit + Incremental IFB Deposit
        // Both accept positive AND negative values
        if (_isRedgir && !widget.hiddenFields.contains('deposit')) ...[
          _buildSignedEtbField(
            context,
            controller: widget.incrementalDepositCtrl,
            label: 'Incremental Deposit',
            hint: '0.00',
            helperText: 'Enter positive or negative value in ETB',
          ),
          const SizedBox(height: 12),
          _buildSignedEtbField(
            context,
            controller: widget.incrementalIfbDepositCtrl,
            label: 'Incremental IFB Deposit',
            hint: '0.00',
            helperText: 'Enter positive or negative value in ETB',
          ),
          const SizedBox(height: 12),
        ],
        // Non-Girdeg/Non-Redgir: Deposit field (below Deposit & Finance header, above Cash Collection)
        if (!_isGirdeg &&
            !_isRedgir &&
            widget.depositCtrl != null &&
            !widget.hiddenFields.contains('deposit')) ...[
          _allowNegative
              ? _buildSignedEtbField(
                  context,
                  controller: widget.depositCtrl!,
                  label: 'Deposit',
                  hint: '0.00',
                  helperText: 'Daily deposit amount in ETB',
                )
              : _buildEtbField(
                  context,
                  controller: widget.depositCtrl!,
                  label: 'Deposit',
                  hint: '0.00',
                  helperText: 'Daily deposit amount in ETB',
                ),
          const SizedBox(height: 12),
        ],
        if (!widget.hiddenFields.contains('cash_collection'))
          _allowNegative
              ? _buildSignedEtbField(
                  context,
                  controller: widget.cashCollectionCtrl,
                  label: 'Cash Collection',
                  hint: '0.00',
                )
              : _buildEtbField(
                  context,
                  controller: widget.cashCollectionCtrl,
                  label: 'Cash Collection',
                  hint: '0.00',
                ),
        // Cash Collection Account Numbers section — shown when Cash Collection > 0
        if (_showCashCollectionDetails &&
            !widget.hiddenFields.contains('cash_collection')) ...[
          const SizedBox(height: 8),
          _buildCashCollectionAccountSection(theme),
        ],
        const SizedBox(height: 12),
        if (!widget.hiddenFields.contains('customer_base'))
          _allowNegative
              ? _buildSignedNumberField(
                  context,
                  controller: widget.customerBaseCtrl,
                  label: 'Customer Base',
                  hint: 'Number of customers',
                )
              : _buildNumberField(
                  context,
                  controller: widget.customerBaseCtrl,
                  label: 'Customer Base',
                  hint: 'Number of customers',
                  maxDigits: widget.maxDigits,
                ),
        if (_showCustomerBaseDetails &&
            !widget.hiddenFields.contains('customer_base')) ...[
          const SizedBox(height: 8),
          _buildDetailSection(
            theme,
            label: 'Customer Base Details',
            details: _customerBaseDetails,
            onAdd: _addCustomerBaseDetail,
            onRemove: _removeCustomerBaseDetail,
            // Account Number only per spec §3
            fields: const ['account_number'],
            fieldLabels: const {'account_number': 'Account Number'},
          ),
        ],
        // Girdeg-only: Daily Incremental
        if (_isGirdeg) ...[
          const SizedBox(height: 12),
          _buildSignedEtbField(
            context,
            controller: widget.dailyIncrementalCtrl,
            label: 'Daily Incremental',
            hint: '0.00',
          ),
        ],
      ],
    );
  }

  /// Cash Collection Account Numbers section
  Widget _buildCashCollectionAccountSection(ThemeData theme) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppTheme.primary.withAlpha(15),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.primary.withAlpha(60)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.credit_card_rounded,
                color: AppTheme.primary,
                size: 14,
              ),
              const SizedBox(width: 4),
              Text(
                'Cash Collection Account Numbers',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: AppTheme.primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Spacer(),
              GestureDetector(
                onTap: _addCashCollectionAccount,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: AppTheme.primary.withAlpha(20),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: AppTheme.primary.withAlpha(80)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.add_circle_outline_rounded,
                        color: AppTheme.primary,
                        size: 13,
                      ),
                      const SizedBox(width: 3),
                      Text(
                        'Add (+)',
                        style: TextStyle(
                          color: AppTheme.primary,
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
          const SizedBox(height: 4),
          Text(
            'Enter 14 or 15 digit account number(s)',
            style: theme.textTheme.labelSmall?.copyWith(
              color: AppTheme.textSecondary,
              fontSize: 10,
            ),
          ),
          const SizedBox(height: 8),
          ..._cashCollectionAccounts.asMap().entries.map((e) {
            final idx = e.key;
            final ctrl = e.value;
            final errorText = idx < _cashCollectionAccountErrors.length
                ? _cashCollectionAccountErrors[idx]
                : null;
            return Container(
              margin: const EdgeInsets.only(bottom: 6),
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: AppTheme.surfaceLight,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppTheme.primary.withAlpha(25)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: AppTheme.primary.withAlpha(20),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          'Account ${idx + 1}',
                          style: TextStyle(
                            color: AppTheme.primary,
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const Spacer(),
                      GestureDetector(
                        onTap: () => _removeCashCollectionAccount(idx),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: AppTheme.error.withAlpha(15),
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(
                              color: AppTheme.error.withAlpha(60),
                            ),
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
                  Builder(
                    builder: (fieldCtx) => Focus(
                      onFocusChange: (hasFocus) {
                        if (hasFocus) _ensureVisibleOnFocus(fieldCtx);
                      },
                      child: TextFormField(
                        controller: ctrl,
                        scrollPadding: _kFieldScrollPadding,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                        maxLength: 15,
                        decoration: InputDecoration(
                          labelText: 'Account Number',
                          hintText: '14 or 15 digit account number',
                          isDense: true,
                          counterText: '',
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
                                  : AppTheme.primary.withAlpha(60),
                            ),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                            borderSide: BorderSide(
                              color: errorText != null
                                  ? Colors.red
                                  : AppTheme.primary.withAlpha(60),
                            ),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                            borderSide: BorderSide(
                              color: errorText != null
                                  ? Colors.red
                                  : AppTheme.primary,
                              width: 1.5,
                            ),
                          ),
                        ),
                        onTap: () => _ensureVisibleOnFocus(fieldCtx),
                        onChanged: (_) => _onCashCollectionAccountChanged(idx),
                        validator: (v) => _validateCashCollectionAccountNumber(
                          v?.trim() ?? '',
                          idx,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildDepositField(BuildContext context) {
    return Builder(
      builder: (fieldCtx) => Focus(
        onFocusChange: (hasFocus) {
          if (hasFocus) _ensureVisibleOnFocus(fieldCtx);
        },
        child: TextFormField(
          controller: widget.incrementalDepositCtrl,
          scrollPadding: _kFieldScrollPadding,
          keyboardType: const TextInputType.numberWithOptions(
            decimal: true,
            signed: true,
          ),
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'^-?\d*\.?\d*')),
          ],
          decoration: const InputDecoration(
            labelText: 'Incremental Deposit',
            hintText: '0.00',
            prefixIcon: Padding(
              padding: EdgeInsets.only(left: 12, right: 8),
              child: Text(
                'ETB',
                style: TextStyle(
                  color: AppTheme.primary,
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                ),
              ),
            ),
            prefixIconConstraints: BoxConstraints(minWidth: 0, minHeight: 0),
          ),
          onTap: () => _ensureVisibleOnFocus(fieldCtx),
          validator: (v) {
            if (v == null || v.isEmpty) return null;
            if (double.tryParse(v) == null) return 'Enter a valid amount';
            // No leading zero validation
            final numPart = v.startsWith('-') ? v.substring(1) : v;
            if (numPart.length > 1 &&
                numPart.startsWith('0') &&
                !numPart.startsWith('0.')) {
              return 'No leading zeros allowed';
            }
            return null;
          },
        ),
      ),
    );
  }

  /// Signed ETB field — allows negative values (exception users only)
  Widget _buildSignedEtbField(
    BuildContext context, {
    required TextEditingController controller,
    required String label,
    required String hint,
    String? helperText,
  }) {
    return Builder(
      builder: (fieldCtx) => Focus(
        onFocusChange: (hasFocus) {
          if (hasFocus) _ensureVisibleOnFocus(fieldCtx);
        },
        child: TextFormField(
          controller: controller,
          scrollPadding: _kFieldScrollPadding,
          keyboardType: const TextInputType.numberWithOptions(
            decimal: true,
            signed: true,
          ),
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'^-?\d*\.?\d*')),
          ],
          decoration: InputDecoration(
            labelText: label,
            hintText: hint,
            helperText: helperText,
            prefixIcon: const Padding(
              padding: EdgeInsets.only(left: 12, right: 8),
              child: Text(
                'ETB',
                style: TextStyle(
                  color: AppTheme.primary,
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                ),
              ),
            ),
            prefixIconConstraints: const BoxConstraints(
              minWidth: 0,
              minHeight: 0,
            ),
          ),
          onTap: () => _ensureVisibleOnFocus(fieldCtx),
          validator: (v) {
            if (v == null || v.isEmpty) return null;
            if (double.tryParse(v) == null) return 'Enter a valid amount';
            // No leading zero validation (applies to everyone including exception users)
            final numPart = v.startsWith('-') ? v.substring(1) : v;
            if (numPart.length > 1 &&
                numPart.startsWith('0') &&
                !numPart.startsWith('0.')) {
              return 'No leading zeros allowed';
            }
            return null;
          },
        ),
      ),
    );
  }

  /// Signed number field — allows negative integers (exception users only)
  Widget _buildSignedNumberField(
    BuildContext context, {
    required TextEditingController controller,
    required String label,
    required String hint,
  }) {
    return Builder(
      builder: (fieldCtx) => Focus(
        onFocusChange: (hasFocus) {
          if (hasFocus) _ensureVisibleOnFocus(fieldCtx);
        },
        child: TextFormField(
          controller: controller,
          scrollPadding: _kFieldScrollPadding,
          keyboardType: const TextInputType.numberWithOptions(signed: true),
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'^-?\d*')),
          ],
          decoration: InputDecoration(
            labelText: label,
            hintText: hint,
            prefixIcon: const Icon(
              Icons.people_rounded,
              color: AppTheme.textSecondary,
              size: 18,
            ),
          ),
          onTap: () => _ensureVisibleOnFocus(fieldCtx),
          validator: (v) {
            if (v == null || v.isEmpty) return null;
            // No leading zero validation
            final numPart = v.startsWith('-') ? v.substring(1) : v;
            if (numPart.length > 1 && numPart.startsWith('0')) {
              return 'No leading zeros allowed';
            }
            return null;
          },
        ),
      ),
    );
  }

  Widget _buildEtbField(
    BuildContext context, {
    required TextEditingController controller,
    required String label,
    required String hint,
    String? helperText,
  }) {
    return Builder(
      builder: (fieldCtx) => Focus(
        onFocusChange: (hasFocus) {
          if (hasFocus) _ensureVisibleOnFocus(fieldCtx);
        },
        child: TextFormField(
          controller: controller,
          scrollPadding: _kFieldScrollPadding,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*')),
          ],
          decoration: InputDecoration(
            labelText: label,
            hintText: hint,
            helperText: helperText,
            prefixIcon: const Padding(
              padding: EdgeInsets.only(left: 12, right: 8),
              child: Text(
                'ETB',
                style: TextStyle(
                  color: AppTheme.primary,
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                ),
              ),
            ),
            prefixIconConstraints: const BoxConstraints(
              minWidth: 0,
              minHeight: 0,
            ),
          ),
          onTap: () => _ensureVisibleOnFocus(fieldCtx),
          validator: (v) {
            if (v == null || v.isEmpty) return null;
            if (double.tryParse(v) == null) return 'Enter a valid amount';
            // No leading zero validation
            if (v.length > 1 && v.startsWith('0') && !v.startsWith('0.')) {
              return 'No leading zeros allowed';
            }
            return null;
          },
        ),
      ),
    );
  }

  Widget _buildNumberField(
    BuildContext context, {
    required TextEditingController controller,
    required String label,
    required String hint,
    int? maxDigits,
  }) {
    return Builder(
      builder: (fieldCtx) => Focus(
        onFocusChange: (hasFocus) {
          if (hasFocus) _ensureVisibleOnFocus(fieldCtx);
        },
        child: TextFormField(
          controller: controller,
          scrollPadding: _kFieldScrollPadding,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: InputDecoration(
            labelText: label,
            hintText: hint,
            prefixIcon: const Icon(
              Icons.people_rounded,
              color: AppTheme.textSecondary,
              size: 18,
            ),
          ),
          onTap: () => _ensureVisibleOnFocus(fieldCtx),
          validator: (v) {
            if (v == null || v.isEmpty) return null;
            // No leading zero validation
            if (v.length > 1 && v.startsWith('0')) {
              return 'No leading zeros allowed';
            }
            // 7-character limit for normal employees
            if (maxDigits != null && v.length > maxDigits) {
              return 'Maximum $maxDigits digits allowed';
            }
            return null;
          },
        ),
      ),
    );
  }

  Widget _buildSection(
    ThemeData theme, {
    required IconData icon,
    required String title,
    required String subtitle,
    required Color color,
    required Color bgColor,
    required List<Widget> children,
  }) {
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
              color: bgColor.withAlpha(102),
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
                    color: color,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(icon, color: Colors.white, size: 20),
                ),
                const SizedBox(width: 10),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                    Text(
                      subtitle,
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
              crossAxisAlignment: CrossAxisAlignment.start,
              children: children,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDetailSection(
    ThemeData theme, {
    required String label,
    required List> details,
    required VoidCallback onAdd,
    required ValueChanged<int> onRemove,
    required List<String> fields,
    required Map<String, String> fieldLabels,
  }) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppTheme.primary.withAlpha(15),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.primary.withAlpha(50)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.list_alt_rounded, color: AppTheme.primary, size: 14),
              const SizedBox(width: 4),
              Text(
                label,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: AppTheme.primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Spacer(),
              GestureDetector(
                onTap: onAdd,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: AppTheme.primary.withAlpha(20),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: AppTheme.primary.withAlpha(80)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.add_circle_outline_rounded,
                        color: AppTheme.primary,
                        size: 13,
                      ),
                      const SizedBox(width: 3),
                      Text(
                        'Add (+)',
                        style: TextStyle(
                          color: AppTheme.primary,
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
          ...details.asMap().entries.map((e) {
            final idx = e.key;
            final row = e.value;
            final isAccountNumber = fields.contains('account_number');
            final errorText =
                isAccountNumber && idx < _accountNumberErrors.length
                ? _accountNumberErrors[idx]
                : null;
            return Container(
              margin: const EdgeInsets.only(bottom: 6),
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: AppTheme.surfaceLight,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppTheme.primary.withAlpha(25)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: AppTheme.primary.withAlpha(20),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          'Row ${idx + 1}',
                          style: TextStyle(
                            color: AppTheme.primary,
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const Spacer(),
                      GestureDetector(
                        onTap: () => onRemove(idx),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: AppTheme.error.withAlpha(15),
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(
                              color: AppTheme.error.withAlpha(60),
                            ),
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
                  ...fields.map(
                    (field) => Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Builder(
                        builder: (fieldCtx) => Focus(
                          onFocusChange: (hasFocus) {
                            if (hasFocus) _ensureVisibleOnFocus(fieldCtx);
                          },
                          child: TextFormField(
                            controller: row[field],
                            scrollPadding: _kFieldScrollPadding,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                            ],
                            decoration: InputDecoration(
                              labelText: fieldLabels[field] ?? field,
                              hintText: fieldLabels[field] ?? field,
                              isDense: true,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 8,
                              ),
                              errorText: field == 'account_number'
                                  ? errorText
                                  : null,
                              errorStyle: const TextStyle(
                                fontSize: 10,
                                color: Colors.red,
                              ),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(8),
                                borderSide: BorderSide(
                                  color:
                                      (field == 'account_number' &&
                                          errorText != null)
                                      ? Colors.red
                                      : AppTheme.primary.withAlpha(60),
                                ),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(8),
                                borderSide: BorderSide(
                                  color:
                                      (field == 'account_number' &&
                                          errorText != null)
                                      ? Colors.red
                                      : AppTheme.primary.withAlpha(60),
                                ),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(8),
                                borderSide: BorderSide(
                                  color:
                                      (field == 'account_number' &&
                                          errorText != null)
                                      ? Colors.red
                                      : AppTheme.primary,
                                  width: 1.5,
                                ),
                              ),
                            ),
                            onTap: () => _ensureVisibleOnFocus(fieldCtx),
                            onChanged: field == 'account_number'
                                ? (_) => _onAccountNumberChanged(idx)
                                : null,
                            validator: field == 'account_number'
                                ? (v) {
                                    final value = v?.trim() ?? '';
                                    final activityCount =
                                        double.tryParse(
                                          widget.customerBaseCtrl.text.trim(),
                                        ) ??
                                        0;
                                    if (activityCount > 0 && value.isEmpty) {
                                      return 'Account Number is required for Customer Base';
                                    }
                                    return _validateAccountNumber(value, idx);
                                  }
                                : null,
                          ),
                        ),
                      ),
                    ),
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
