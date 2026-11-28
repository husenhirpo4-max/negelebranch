import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../services/supabase_service.dart';
import '../../theme/app_theme.dart';

/// Report Layout Editor — hussienh (super admin) only
/// Allows drag-and-drop column reordering, font size, alignment adjustments
/// with Apply Changes confirmation before persisting to Supabase.
class ReportLayoutEditorScreen extends StatefulWidget {
  final String reportType;
  final String reportTitle;

  const ReportLayoutEditorScreen({
    super.key,
    required this.reportType,
    required this.reportTitle,
  });

  @override
  State<ReportLayoutEditorScreen> createState() =>
      _ReportLayoutEditorScreenState();
}

class _ReportLayoutEditorScreenState extends State<ReportLayoutEditorScreen> {
  bool _isLoading = true;
  bool _isSaving = false;
  Map<String, dynamic> _layoutData = {};
  List<_ColumnConfig> _columns = [];
  bool _hasUnsavedChanges = false;

  @override
  void initState() {
    super.initState();
    _loadLayout();
  }

  Future<void> _loadLayout() async {
    setState(() => _isLoading = true);
    try {
      final saved = await SupabaseService.instance.getReportLayoutPreferences(
        widget.reportType,
      );
      if (mounted) {
        setState(() {
          _layoutData = saved ?? {};
          _columns = _buildDefaultColumns();
          // Apply saved overrides
          if (saved != null) {
            final savedCols = saved['columns'] as List?;
            if (savedCols != null) {
              _columns = savedCols.map((c) {
                final m = c as Map<String, dynamic>;
                return _ColumnConfig(
                  key: m['key']?.toString() ?? '',
                  label: m['label']?.toString() ?? '',
                  width: (m['width'] as num?)?.toDouble() ?? 100.0,
                  fontSize: (m['fontSize'] as num?)?.toDouble() ?? 13.0,
                  alignment: _alignFromString(m['alignment']?.toString()),
                  fontWeight: m['bold'] == true
                      ? FontWeight.w700
                      : FontWeight.w500,
                );
              }).toList();
            }
          }
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  List<_ColumnConfig> _buildDefaultColumns() {
    switch (widget.reportType) {
      case 'kpi_report':
        return [
          _ColumnConfig(key: 'kpi_name', label: 'KPI Name', width: 160),
          _ColumnConfig(key: 'target', label: 'Target', width: 90),
          _ColumnConfig(key: 'actual', label: 'Actual', width: 90),
          _ColumnConfig(key: 'difference', label: 'Difference', width: 100),
          _ColumnConfig(key: 'rating', label: 'Rating', width: 80),
        ];
      case 'team_report':
        return [
          _ColumnConfig(key: 'staff_name', label: 'Staff Name', width: 210),
          _ColumnConfig(key: 'team', label: 'Team', width: 72),
          _ColumnConfig(key: 'deposit', label: 'Deposit', width: 130),
          _ColumnConfig(key: 'collection', label: 'Collection', width: 130),
          _ColumnConfig(key: 'c_base', label: 'C/Base', width: 80),
          _ColumnConfig(key: 'activation', label: 'Activation', width: 110),
          _ColumnConfig(key: 'recruitment', label: 'Recruitment', width: 110),
        ];
      case 'employee_activity':
        return [
          _ColumnConfig(key: 'employee', label: 'Employee', width: 150),
          _ColumnConfig(key: 'activity', label: 'Activity', width: 140),
          _ColumnConfig(key: 'value', label: 'Value', width: 90),
          _ColumnConfig(key: 'date', label: 'Date', width: 100),
          _ColumnConfig(key: 'status', label: 'Status', width: 90),
        ];
      case 'performer_ranking':
        return [
          _ColumnConfig(key: 'rank', label: 'Rank', width: 60),
          _ColumnConfig(key: 'name', label: 'Name', width: 160),
          _ColumnConfig(key: 'team', label: 'Team', width: 80),
          _ColumnConfig(key: 'score', label: 'Score', width: 90),
          _ColumnConfig(key: 'rating', label: 'Rating', width: 90),
        ];
      default:
        return [
          _ColumnConfig(key: 'col1', label: 'Column 1', width: 120),
          _ColumnConfig(key: 'col2', label: 'Column 2', width: 120),
        ];
    }
  }

  TextAlign _alignFromString(String? s) {
    switch (s) {
      case 'center':
        return TextAlign.center;
      case 'right':
        return TextAlign.right;
      default:
        return TextAlign.left;
    }
  }

  String _alignToString(TextAlign a) {
    switch (a) {
      case TextAlign.center:
        return 'center';
      case TextAlign.right:
        return 'right';
      default:
        return 'left';
    }
  }

  Future<void> _showApplyConfirmation() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: AppTheme.primary.withAlpha(20),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(
                Icons.check_circle_outline_rounded,
                color: AppTheme.primary,
                size: 22,
              ),
            ),
            const SizedBox(width: 10),
            Text(
              'Apply Layout Changes',
              style: GoogleFonts.inter(
                fontWeight: FontWeight.w700,
                fontSize: 16,
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Save the current layout configuration for "${widget.reportTitle}"?',
              style: GoogleFonts.inter(fontSize: 13),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.blue.shade50,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.blue.shade200),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.info_outline_rounded,
                    color: Colors.blue.shade700,
                    size: 16,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Formatting changes only. Underlying data and calculations are never modified.',
                      style: GoogleFonts.inter(
                        fontSize: 11,
                        color: Colors.blue.shade800,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(
              'Cancel',
              style: GoogleFonts.inter(color: AppTheme.textSecondary),
            ),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(
              backgroundColor: AppTheme.primary,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: Text(
              'Apply Changes',
              style: GoogleFonts.inter(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );

    if (confirmed != true) return;
    await _saveLayout();
  }

  Future<void> _saveLayout() async {
    setState(() => _isSaving = true);
    final user = SupabaseService.instance.currentUser;
    final layoutData = {
      'columns': _columns
          .map(
            (c) => {
              'key': c.key,
              'label': c.label,
              'width': c.width,
              'fontSize': c.fontSize,
              'alignment': _alignToString(c.alignment),
              'bold': c.fontWeight == FontWeight.w700,
            },
          )
          .toList(),
      'updated_at': DateTime.now().toIso8601String(),
    };

    final success = await SupabaseService.instance.saveReportLayoutPreferences(
      reportType: widget.reportType,
      layoutData: layoutData,
      savedBy: user?.username ?? 'hussienh',
    );

    if (mounted) {
      setState(() {
        _isSaving = false;
        _hasUnsavedChanges = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              Icon(
                success ? Icons.check_circle_rounded : Icons.error_rounded,
                color: Colors.white,
                size: 18,
              ),
              const SizedBox(width: 8),
              Text(
                success
                    ? 'Layout saved and applied to ${widget.reportTitle}'
                    : 'Failed to save layout',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ],
          ),
          backgroundColor: success ? AppTheme.success : AppTheme.error,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      );
      if (success) Navigator.pop(context, true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.backgroundLight,
      appBar: AppBar(
        backgroundColor: AppTheme.primary,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Layout Editor',
              style: GoogleFonts.inter(
                fontWeight: FontWeight.w700,
                color: Colors.white,
                fontSize: 17,
              ),
            ),
            Text(
              widget.reportTitle,
              style: GoogleFonts.inter(fontSize: 11, color: Colors.white70),
            ),
          ],
        ),
        actions: [
          if (_hasUnsavedChanges)
            TextButton.icon(
              onPressed: _isSaving ? null : _showApplyConfirmation,
              icon: _isSaving
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.save_rounded, size: 18),
              label: const Text(
                'Apply',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              style: TextButton.styleFrom(foregroundColor: Colors.white),
            ),
        ],
      ),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(color: AppTheme.primary),
            )
          : Column(
              children: [
                // Instructions banner
                Container(
                  color: Colors.orange.shade50,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.drag_indicator_rounded,
                        color: Colors.orange.shade700,
                        size: 18,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Drag rows to reorder columns. Tap a row to adjust font size and alignment.',
                          style: GoogleFonts.inter(
                            fontSize: 12,
                            color: Colors.orange.shade800,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                // Column list (reorderable)
                Expanded(
                  child: ReorderableListView.builder(
                    padding: const EdgeInsets.all(12),
                    buildDefaultDragHandles: false,
                    itemCount: _columns.length,
                    onReorder: (oldIndex, newIndex) {
                      setState(() {
                        if (newIndex > oldIndex) newIndex--;
                        final item = _columns.removeAt(oldIndex);
                        _columns.insert(newIndex, item);
                        _hasUnsavedChanges = true;
                      });
                    },
                    itemBuilder: (ctx, index) {
                      final col = _columns[index];
                      return _ColumnTile(
                        key: ValueKey(col.key),
                        index: index,
                        column: col,
                        onChanged: (updated) {
                          setState(() {
                            _columns[index] = updated;
                            _hasUnsavedChanges = true;
                          });
                        },
                      );
                    },
                  ),
                ),
                // Apply button
                SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: SizedBox(
                      width: double.infinity,
                      height: 50,
                      child: FilledButton.icon(
                        onPressed: _isSaving || !_hasUnsavedChanges
                            ? null
                            : _showApplyConfirmation,
                        icon: _isSaving
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.check_circle_rounded),
                        label: Text(
                          _hasUnsavedChanges
                              ? 'Apply Changes'
                              : 'No Changes to Apply',
                          style: GoogleFonts.inter(
                            fontWeight: FontWeight.w700,
                            fontSize: 15,
                          ),
                        ),
                        style: FilledButton.styleFrom(
                          backgroundColor: _hasUnsavedChanges
                              ? AppTheme.primary
                              : Colors.grey.shade400,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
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

class _ColumnConfig {
  final String key;
  final String label;
  final double width;
  final double fontSize;
  final TextAlign alignment;
  final FontWeight fontWeight;

  const _ColumnConfig({
    required this.key,
    required this.label,
    this.width = 100.0,
    this.fontSize = 13.0,
    this.alignment = TextAlign.left,
    this.fontWeight = FontWeight.w500,
  });

  _ColumnConfig copyWith({
    double? width,
    double? fontSize,
    TextAlign? alignment,
    FontWeight? fontWeight,
  }) {
    return _ColumnConfig(
      key: key,
      label: label,
      width: width ?? this.width,
      fontSize: fontSize ?? this.fontSize,
      alignment: alignment ?? this.alignment,
      fontWeight: fontWeight ?? this.fontWeight,
    );
  }
}

class _ColumnTile extends StatelessWidget {
  final int index;
  final _ColumnConfig column;
  final void Function(_ColumnConfig updated) onChanged;

  const _ColumnTile({
    super.key,
    required this.index,
    required this.column,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      elevation: 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            // Drag handle
            ReorderableDragStartListener(
              index: index,
              child: const Icon(
                Icons.drag_handle_rounded,
                color: Colors.grey,
                size: 22,
              ),
            ),
            const SizedBox(width: 10),
            // Column label
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    column.label,
                    style: GoogleFonts.inter(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  Text(
                    'Width: ${column.width.toInt()}px · Font: ${column.fontSize.toInt()}sp',
                    style: GoogleFonts.inter(
                      fontSize: 11,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            // Alignment toggle
            _AlignButton(
              current: column.alignment,
              onChanged: (a) => onChanged(column.copyWith(alignment: a)),
            ),
            const SizedBox(width: 6),
            // Bold toggle
            IconButton(
              onPressed: () => onChanged(
                column.copyWith(
                  fontWeight: column.fontWeight == FontWeight.w700
                      ? FontWeight.w500
                      : FontWeight.w700,
                ),
              ),
              icon: Icon(
                Icons.format_bold_rounded,
                color: column.fontWeight == FontWeight.w700
                    ? AppTheme.primary
                    : Colors.grey,
                size: 20,
              ),
              tooltip: 'Toggle Bold',
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            ),
            // Font size stepper
            _FontSizeStepper(
              value: column.fontSize,
              onChanged: (v) => onChanged(column.copyWith(fontSize: v)),
            ),
            // Width stepper
            _WidthStepper(
              value: column.width,
              onChanged: (v) => onChanged(column.copyWith(width: v)),
            ),
          ],
        ),
      ),
    );
  }
}

class _AlignButton extends StatelessWidget {
  final TextAlign current;
  final void Function(TextAlign) onChanged;

  const _AlignButton({required this.current, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final alignments = [TextAlign.left, TextAlign.center, TextAlign.right];
    final icons = [
      Icons.format_align_left_rounded,
      Icons.format_align_center_rounded,
      Icons.format_align_right_rounded,
    ];
    final idx = alignments.indexOf(current);
    final nextIdx = (idx + 1) % alignments.length;

    return IconButton(
      onPressed: () => onChanged(alignments[nextIdx]),
      icon: Icon(icons[idx], color: AppTheme.primary, size: 20),
      tooltip: 'Alignment: ${current.name}',
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
    );
  }
}

class _FontSizeStepper extends StatelessWidget {
  final double value;
  final void Function(double) onChanged;

  const _FontSizeStepper({required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        GestureDetector(
          onTap: value > 9 ? () => onChanged(value - 1) : null,
          child: Container(
            width: 24,
            height: 24,
            decoration: BoxDecoration(
              color: Colors.grey.shade200,
              borderRadius: BorderRadius.circular(4),
            ),
            child: const Icon(Icons.remove_rounded, size: 14),
          ),
        ),
        Container(
          width: 28,
          alignment: Alignment.center,
          child: Text(
            '${value.toInt()}',
            style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w700),
          ),
        ),
        GestureDetector(
          onTap: value < 24 ? () => onChanged(value + 1) : null,
          child: Container(
            width: 24,
            height: 24,
            decoration: BoxDecoration(
              color: Colors.grey.shade200,
              borderRadius: BorderRadius.circular(4),
            ),
            child: const Icon(Icons.add_rounded, size: 14),
          ),
        ),
      ],
    );
  }
}

class _WidthStepper extends StatelessWidget {
  final double value;
  final void Function(double) onChanged;

  const _WidthStepper({required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(width: 4),
        GestureDetector(
          onTap: value > 40 ? () => onChanged(value - 10) : null,
          child: Container(
            width: 24,
            height: 24,
            decoration: BoxDecoration(
              color: Colors.orange.shade100,
              borderRadius: BorderRadius.circular(4),
            ),
            child: const Icon(Icons.chevron_left_rounded, size: 14),
          ),
        ),
        Container(
          width: 36,
          alignment: Alignment.center,
          child: Text(
            '${value.toInt()}w',
            style: GoogleFonts.inter(fontSize: 10, color: Colors.grey.shade600),
          ),
        ),
        GestureDetector(
          onTap: value < 400 ? () => onChanged(value + 10) : null,
          child: Container(
            width: 24,
            height: 24,
            decoration: BoxDecoration(
              color: Colors.orange.shade100,
              borderRadius: BorderRadius.circular(4),
            ),
            child: const Icon(Icons.chevron_right_rounded, size: 14),
          ),
        ),
      ],
    );
  }
}
