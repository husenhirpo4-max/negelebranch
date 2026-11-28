import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../theme/app_theme.dart';

class EkubCollectionSectionWidget extends StatefulWidget {
  final String? selectedEkubName;
  final TextEditingController ekubAmountCtrl;
  final ValueChanged<String?> onEkubNameChanged;
  final bool requireAmount;

  const EkubCollectionSectionWidget({
    super.key,
    required this.selectedEkubName,
    required this.ekubAmountCtrl,
    required this.onEkubNameChanged,
    this.requireAmount = false,
  });

  static const List<String> ekubNames = [
    'Aschenaki Ekub',
    'Birtukan Worja/Tekalign',
    'Dereje Duguma',
    'Dirib/Fikir Hotel',
    'Fikade Grocer',
    'Fikir Neway',
    'Kebede Adugna',
    'Millineum Ekub',
    'Shalla Haik Ekub',
    'Teshome Bulbula',
    'Kemal Dibo',
  ];

  @override
  State<EkubCollectionSectionWidget> createState() =>
      _EkubCollectionSectionWidgetState();
}

class _EkubCollectionSectionWidgetState
    extends State<EkubCollectionSectionWidget> {
  final TextEditingController _searchController = TextEditingController();
  List<String> _filteredNames = EkubCollectionSectionWidget.ekubNames;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _filterNames(String query) {
    setState(() {
      _filteredNames = EkubCollectionSectionWidget.ekubNames
          .where((n) => n.toLowerCase().contains(query.toLowerCase()))
          .toList();
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasEkub =
        widget.selectedEkubName != null && widget.selectedEkubName!.isNotEmpty;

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
          // Section header
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.amber.shade50,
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
                    color: Colors.amber.shade700,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.savings_rounded,
                    color: Colors.white,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 10),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Ekub Collection',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                    Text(
                      widget.requireAmount
                          ? 'Required — select Ekub and enter amount'
                          : 'Optional — select Ekub and enter amount',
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
              children: [
                // Ekub Name searchable dropdown
                Text(
                  'Ekub Name',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: AppTheme.textPrimary,
                  ),
                ),
                const SizedBox(height: 6),
                _buildSearchableDropdown(theme),
                const SizedBox(height: 16),
                // Ekub Amount field
                TextFormField(
                  controller: widget.ekubAmountCtrl,
                  enabled: hasEkub,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*')),
                  ],
                  decoration: InputDecoration(
                    labelText: hasEkub ? 'Ekub Amount *' : 'Ekub Amount',
                    hintText: '0.00',
                    helperText: hasEkub
                        ? 'Required when Ekub is selected'
                        : 'Select an Ekub first',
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
                    filled: true,
                    fillColor: hasEkub ? null : Colors.grey.shade100,
                  ),
                  validator: (v) {
                    if (widget.requireAmount && (v == null || v.isEmpty)) {
                      return 'Ekub Amount is required';
                    }
                    if (!hasEkub) return null;
                    if (v == null || v.isEmpty) {
                      return 'Ekub Amount is required when Ekub is selected';
                    }
                    final parsed = double.tryParse(v);
                    if (parsed == null) return 'Enter a valid amount';
                    if (parsed <= 0) return 'Amount must be greater than zero';
                    return null;
                  },
                ),
                if (widget.ekubAmountCtrl.text.isNotEmpty && !hasEkub) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.error.withAlpha(20),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AppTheme.error.withAlpha(80)),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.warning_amber_rounded,
                          color: AppTheme.error,
                          size: 16,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'Please select an Ekub name when entering an amount.',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: AppTheme.error,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchableDropdown(ThemeData theme) {
    return GestureDetector(
      onTap: () => _showEkubPicker(theme),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
        decoration: BoxDecoration(
          border: Border.all(
            color: widget.selectedEkubName != null
                ? AppTheme.primary
                : Colors.grey.shade400,
          ),
          borderRadius: BorderRadius.circular(12),
          color: AppTheme.surfaceLight,
        ),
        child: Row(
          children: [
            Icon(
              Icons.savings_outlined,
              color: widget.selectedEkubName != null
                  ? AppTheme.primary
                  : AppTheme.textSecondary,
              size: 18,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                widget.selectedEkubName ?? 'Select Ekub (optional)',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: widget.selectedEkubName != null
                      ? AppTheme.textPrimary
                      : AppTheme.textSecondary,
                  fontWeight: widget.selectedEkubName != null
                      ? FontWeight.w600
                      : FontWeight.w400,
                ),
              ),
            ),
            if (widget.selectedEkubName != null)
              GestureDetector(
                onTap: () {
                  widget.onEkubNameChanged(null);
                  widget.ekubAmountCtrl.clear();
                },
                child: Icon(
                  Icons.close_rounded,
                  color: AppTheme.textSecondary,
                  size: 18,
                ),
              )
            else
              Icon(
                Icons.arrow_drop_down_rounded,
                color: AppTheme.textSecondary,
              ),
          ],
        ),
      ),
    );
  }

  void _showEkubPicker(ThemeData theme) {
    _searchController.clear();
    _filteredNames = EkubCollectionSectionWidget.ekubNames;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.6,
          maxChildSize: 0.85,
          builder: (_, scrollCtrl) => Column(
            children: [
              Container(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: Column(
                  children: [
                    Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.grey.shade300,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Select Ekub',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _searchController,
                      autofocus: true,
                      decoration: InputDecoration(
                        hintText: 'Search Ekub name...',
                        prefixIcon: const Icon(Icons.search_rounded),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          vertical: 10,
                        ),
                      ),
                      onChanged: (q) {
                        setModalState(() {
                          _filteredNames = EkubCollectionSectionWidget.ekubNames
                              .where(
                                (n) =>
                                    n.toLowerCase().contains(q.toLowerCase()),
                              )
                              .toList();
                        });
                      },
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView.builder(
                  controller: scrollCtrl,
                  itemCount: _filteredNames.length,
                  itemBuilder: (_, i) {
                    final name = _filteredNames[i];
                    final isSelected = name == widget.selectedEkubName;
                    return ListTile(
                      leading: Icon(
                        isSelected
                            ? Icons.check_circle_rounded
                            : Icons.savings_outlined,
                        color: isSelected
                            ? AppTheme.primary
                            : AppTheme.textSecondary,
                      ),
                      title: Text(
                        name,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: isSelected
                              ? FontWeight.w700
                              : FontWeight.w400,
                          color: isSelected
                              ? AppTheme.primary
                              : AppTheme.textPrimary,
                        ),
                      ),
                      onTap: () {
                        widget.onEkubNameChanged(name);
                        Navigator.pop(ctx);
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
