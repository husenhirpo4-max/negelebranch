import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../theme/app_theme.dart';

class DetailEntriesSectionWidget extends StatefulWidget {
  final List<Map<String, dynamic>> entries;
  final ValueChanged<Map<String, dynamic>> onAddEntry;
  final ValueChanged<int> onRemoveEntry;

  const DetailEntriesSectionWidget({
    super.key,
    required this.entries,
    required this.onAddEntry,
    required this.onRemoveEntry,
  });

  @override
  State<DetailEntriesSectionWidget> createState() =>
      _DetailEntriesSectionWidgetState();
}

class _DetailEntriesSectionWidgetState
    extends State<DetailEntriesSectionWidget> {
  bool _isExpanded = false;

  static const List<String> _entryTypes = [
    'deposit',
    'withdrawal',
    'transfer',
    'activation',
    'other',
  ];

  void _showAddEntrySheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _AddEntryBottomSheet(
        onAdd: (entry) {
          widget.onAddEntry(entry);
          Navigator.pop(ctx);
        },
      ),
    );
  }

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
          InkWell(
            onTap: () => setState(() => _isExpanded = !_isExpanded),
            borderRadius: BorderRadius.circular(16),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFF3E5F5).withAlpha(128),
                borderRadius: _isExpanded
                    ? const BorderRadius.vertical(top: Radius.circular(16))
                    : BorderRadius.circular(16),
              ),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: const Color(0xFF7B1FA2),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.list_alt_rounded,
                      color: Colors.white,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Detail Entries',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                        Text(
                          '${widget.entries.length} entr${widget.entries.length == 1 ? 'y' : 'ies'} added',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: AppTheme.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  AnimatedRotation(
                    turns: _isExpanded ? 0.5 : 0,
                    duration: const Duration(milliseconds: 250),
                    child: const Icon(
                      Icons.keyboard_arrow_down_rounded,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOutCubic,
            child: _isExpanded
                ? Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        ...widget.entries.asMap().entries.map(
                          (e) => _buildEntryCard(theme, e.key, e.value),
                        ),
                        if (widget.entries.isNotEmpty)
                          const SizedBox(height: 10),
                        OutlinedButton.icon(
                          onPressed: _showAddEntrySheet,
                          icon: const Icon(Icons.add_rounded, size: 18),
                          label: const Text('Add Another Entry'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppTheme.primary,
                            side: const BorderSide(
                              color: AppTheme.primary,
                              width: 1.5,
                            ),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                : widget.entries.isEmpty
                ? Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    child: OutlinedButton.icon(
                      onPressed: _showAddEntrySheet,
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: const Text('Add Detail Entry'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppTheme.primary,
                        side: const BorderSide(
                          color: AppTheme.primary,
                          width: 1.5,
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                  )
                : const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }

  Widget _buildEntryCard(
    ThemeData theme,
    int index,
    Map<String, dynamic> entry,
  ) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.backgroundLight,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.primary.withAlpha(38)),
      ),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: AppTheme.primaryContainer,
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(
              Icons.receipt_rounded,
              color: AppTheme.primary,
              size: 16,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  (entry['entry_type'] as String? ?? 'entry').toUpperCase(),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: AppTheme.primary,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.5,
                  ),
                ),
                if (entry['account_number'] != null &&
                    (entry['account_number'] as String).isNotEmpty)
                  Text(
                    'Acct: ${entry['account_number']}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppTheme.textPrimary,
                    ),
                  ),
                if (entry['amount'] != null &&
                    (entry['amount'] as String).isNotEmpty)
                  Text(
                    '${entry['amount']} ETB',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: AppTheme.textPrimary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
              ],
            ),
          ),
          IconButton(
            onPressed: () => widget.onRemoveEntry(index),
            icon: const Icon(
              Icons.delete_outline_rounded,
              color: AppTheme.error,
              size: 18,
            ),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
          ),
        ],
      ),
    );
  }
}

class _AddEntryBottomSheet extends StatefulWidget {
  final ValueChanged<Map<String, dynamic>> onAdd;

  const _AddEntryBottomSheet({required this.onAdd});

  @override
  State<_AddEntryBottomSheet> createState() => _AddEntryBottomSheetState();
}

class _AddEntryBottomSheetState extends State<_AddEntryBottomSheet> {
  final _formKey = GlobalKey<FormState>();
  String _entryType = 'deposit';
  final _accountNumberCtrl = TextEditingController();
  final _amountCtrl = TextEditingController();
  final _phoneNumberCtrl = TextEditingController();
  final _panNumberCtrl = TextEditingController();
  final _billerIdCtrl = TextEditingController();
  final _agentIdCtrl = TextEditingController();

  static const List<String> _entryTypes = [
    'deposit',
    'withdrawal',
    'transfer',
    'activation',
    'other',
  ];

  @override
  void dispose() {
    _accountNumberCtrl.dispose();
    _amountCtrl.dispose();
    _phoneNumberCtrl.dispose();
    _panNumberCtrl.dispose();
    _billerIdCtrl.dispose();
    _agentIdCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      decoration: const BoxDecoration(
        color: AppTheme.surfaceLight,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppTheme.primary.withAlpha(51),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Add Detail Entry',
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: AppTheme.textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Line-item detail for this report',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppTheme.textSecondary,
                ),
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                initialValue: _entryType,
                decoration: const InputDecoration(
                  labelText: 'Entry Type *',
                  prefixIcon: Icon(
                    Icons.category_outlined,
                    color: AppTheme.textSecondary,
                    size: 18,
                  ),
                ),
                items: _entryTypes
                    .map(
                      (t) => DropdownMenuItem(
                        value: t,
                        child: Text(
                          t[0].toUpperCase() + t.substring(1),
                          style: const TextStyle(fontSize: 14),
                        ),
                      ),
                    )
                    .toList(),
                onChanged: (v) => setState(() => _entryType = v ?? 'deposit'),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _accountNumberCtrl,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(
                  labelText: 'Account Number',
                  hintText: '1000XXXXXXXXXX',
                  prefixIcon: Icon(
                    Icons.account_box_outlined,
                    color: AppTheme.textSecondary,
                    size: 18,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _amountCtrl,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*')),
                ],
                decoration: const InputDecoration(
                  labelText: 'Amount (ETB)',
                  hintText: '0.00',
                  prefixIcon: Icon(
                    Icons.payments_outlined,
                    color: AppTheme.textSecondary,
                    size: 18,
                  ),
                  suffixText: 'ETB',
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _phoneNumberCtrl,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: 'Phone Number',
                  hintText: '+251 9XX XXX XXX',
                  prefixIcon: Icon(
                    Icons.phone_outlined,
                    color: AppTheme.textSecondary,
                    size: 18,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _panNumberCtrl,
                      decoration: const InputDecoration(
                        labelText: 'PAN Number',
                        hintText: '4XXX XXXX XXXX',
                        prefixIcon: Icon(
                          Icons.credit_card_outlined,
                          color: AppTheme.textSecondary,
                          size: 18,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _billerIdCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Biller ID',
                        hintText: 'BLR-XXXX',
                        prefixIcon: Icon(
                          Icons.receipt_outlined,
                          color: AppTheme.textSecondary,
                          size: 18,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      controller: _agentIdCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Agent ID',
                        hintText: 'AGT-XXXX',
                        prefixIcon: Icon(
                          Icons.support_agent_outlined,
                          color: AppTheme.textSecondary,
                          size: 18,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              ElevatedButton.icon(
                onPressed: () {
                  widget.onAdd({
                    'entry_type': _entryType,
                    'account_number': _accountNumberCtrl.text,
                    'amount': _amountCtrl.text,
                    'phone_number': _phoneNumberCtrl.text,
                    'pan_number': _panNumberCtrl.text,
                    'biller_id': _billerIdCtrl.text,
                    'agent_id': _agentIdCtrl.text,
                  });
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text(
                  'Add Entry',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
