import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../theme/app_theme.dart';
import '../../../services/supabase_service.dart';
import '../../activity_management_screen/activity_rules.dart';

/// Dynamically loaded custom activities section for the Daily Report screen.
/// Fetches active activity types for the employee's branch from Supabase and
/// applies each activity's configured validation rules.
class CustomActivitiesSectionWidget extends StatefulWidget {
  final String branch;
  final Map<String, double> values;
  final void Function(String activityName, double value) onValueChanged;

  /// Raw text + remarks per activity (used for text/date inputs and remarks).
  final void Function(String activityName, String raw, String remarks)?
  onRawChanged;

  const CustomActivitiesSectionWidget({
    super.key,
    required this.branch,
    required this.values,
    required this.onValueChanged,
    this.onRawChanged,
  });

  /// Validates raw inputs against the branch's active rules.
  /// Returns a list of error messages (empty = valid).
  static Future<List<String>> validateAll(
    String branch,
    Map<String, ({String raw, String remarks})> inputs,
  ) async {
    final activities = await SupabaseService.instance.getActivitiesForBranch(
      branch,
    );
    final errors = <String>[];
    for (final a in activities) {
      final placements = ActivityPlacements.parse(a['placements']);
      if (placements['employee_form'] != true) continue;
      final name = a['name']?.toString() ?? '';
      final rules = ActivityRules.fromJson(a['validation_rules']);
      final input = inputs[name];
      final err = rules.validate(
        name,
        input?.raw ?? '',
        remarks: input?.remarks ?? '',
      );
      if (err != null) errors.add(err);
    }
    return errors;
  }

  @override
  State<CustomActivitiesSectionWidget> createState() =>
      _CustomActivitiesSectionWidgetState();
}

class _CustomActivitiesSectionWidgetState
    extends State<CustomActivitiesSectionWidget>
    with AutomaticKeepAliveClientMixin {
  List<Map<String, dynamic>> _activities = [];
  bool _isLoading = true;
  final Map<String, TextEditingController> _controllers = {};
  final Map<String, TextEditingController> _remarkCtrls = {};
  final Map<String, FocusNode> _focusNodes = {};

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _loadActivities();
  }

  @override
  void didUpdateWidget(CustomActivitiesSectionWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.branch != widget.branch) {
      _loadActivities();
    }
  }

  Future<void> _loadActivities() async {
    if (!mounted) return;
    setState(() => _isLoading = true);
    try {
      final all = await SupabaseService.instance.getActivitiesForBranch(
        widget.branch,
      );
      // Only activities placed on employee forms
      final activities = all
          .where(
            (a) =>
                ActivityPlacements.parse(a['placements'])['employee_form'] ==
                true,
          )
          .toList();
      if (!mounted) return;
      setState(() {
        _activities = activities;
        _isLoading = false;
        for (final a in activities) {
          final name = a['name']?.toString() ?? '';
          if (!_controllers.containsKey(name)) {
            final existing = widget.values[name];
            _controllers[name] = TextEditingController(
              text: existing != null && existing != 0
                  ? existing.toStringAsFixed(
                      existing.truncateToDouble() == existing ? 0 : 2,
                    )
                  : '',
            );
          }
          _remarkCtrls.putIfAbsent(name, () => TextEditingController());
          if (!_focusNodes.containsKey(name)) {
            final focusNode = FocusNode();
            _focusNodes[name] = focusNode;
            focusNode.addListener(() {
              if (focusNode.hasFocus) {
                _scrollFieldIntoView(name);
              }
            });
          }
        }
      });
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _scrollFieldIntoView(String name) {
    Future.delayed(const Duration(milliseconds: 350), () {
      if (!mounted) return;
      final focusNode = _focusNodes[name];
      if (focusNode == null || !focusNode.hasFocus) return;
      final context = focusNode.context;
      if (context == null) return;
      Scrollable.ensureVisible(
        context,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
        alignment: 0.1,
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
      );
    });
  }

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    for (final c in _remarkCtrls.values) {
      c.dispose();
    }
    for (final f in _focusNodes.values) {
      f.dispose();
    }
    super.dispose();
  }

  void _emit(String name) {
    final raw = _controllers[name]?.text ?? '';
    final remarks = _remarkCtrls[name]?.text ?? '';
    widget.onValueChanged(name, double.tryParse(raw) ?? 0);
    widget.onRawChanged?.call(name, raw, remarks);
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);

    if (_isLoading) {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withAlpha(13),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          children: [
            const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: AppTheme.primary,
              ),
            ),
            const SizedBox(width: 10),
            Text(
              'Loading branch activities…',
              style: GoogleFonts.inter(
                fontSize: 13,
                color: AppTheme.textSecondary,
              ),
            ),
          ],
        ),
      );
    }

    if (_activities.isEmpty) return const SizedBox.shrink();

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(13),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: AppTheme.primary.withAlpha(15),
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(14),
                topRight: Radius.circular(14),
              ),
            ),
            child: Row(
              children: [
                Icon(Icons.category_rounded, color: AppTheme.primary, size: 18),
                const SizedBox(width: 8),
                Text(
                  'Branch Activities',
                  style: GoogleFonts.inter(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                    color: AppTheme.primary,
                  ),
                ),
                const Spacer(),
                GestureDetector(
                  onTap: _loadActivities,
                  child: Icon(
                    Icons.refresh_rounded,
                    color: AppTheme.primary.withAlpha(160),
                    size: 16,
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: _activities.asMap().entries.map((entry) {
                final i = entry.key;
                final activity = entry.value;
                final name = activity['name']?.toString() ?? '';
                final description = activity['description']?.toString() ?? '';
                final rules = ActivityRules.fromJson(
                  activity['validation_rules'],
                );
                final ctrl =
                    _controllers[name] ??
                    (_controllers[name] = TextEditingController());
                final remarkCtrl =
                    _remarkCtrls[name] ??
                    (_remarkCtrls[name] = TextEditingController());
                final focusNode =
                    _focusNodes[name] ??
                    () {
                      final fn = FocusNode();
                      _focusNodes[name] = fn;
                      fn.addListener(() {
                        if (fn.hasFocus) _scrollFieldIntoView(name);
                      });
                      return fn;
                    }();

                return Padding(
                  padding: EdgeInsets.only(
                    bottom: i < _activities.length - 1 ? 14 : 0,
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
                                Text(
                                  rules.required ? '$name *' : name,
                                  style: GoogleFonts.inter(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 13,
                                    color: AppTheme.textPrimary,
                                  ),
                                ),
                                if (description.isNotEmpty)
                                  Text(
                                    description,
                                    style: GoogleFonts.inter(
                                      fontSize: 11,
                                      color: AppTheme.textSecondary,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      TextFormField(
                        controller: ctrl,
                        focusNode: focusNode,
                        autovalidateMode: AutovalidateMode.onUserInteraction,
                        keyboardType: rules.isNumeric
                            ? TextInputType.numberWithOptions(
                                decimal: rules.inputType == 'decimal',
                                signed: false,
                              )
                            : (rules.inputType == 'date'
                                  ? TextInputType.datetime
                                  : TextInputType.text),
                        inputFormatters: rules.isNumeric
                            ? [
                                FilteringTextInputFormatter.allow(
                                  rules.inputType == 'decimal'
                                      ? RegExp(r'^\d*\.?\d*')
                                      : RegExp(r'^\d*'),
                                ),
                              ]
                            : null,
                        validator: (v) => rules.validate(
                          name,
                          v ?? '',
                          remarks: remarkCtrl.text,
                        ),
                        decoration: InputDecoration(
                          hintText: rules.inputType == 'date'
                              ? 'YYYY-MM-DD'
                              : (rules.isNumeric ? '0' : ''),
                          helperText:
                              rules.isNumeric &&
                                  (rules.minValue != null ||
                                      rules.maxValue != null)
                              ? 'Allowed: ${rules.minValue?.toString().replaceAll(RegExp(r'\.0$'), '') ?? '…'} – ${rules.maxValue?.toString().replaceAll(RegExp(r'\.0$'), '') ?? '…'}'
                              : null,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          suffixIcon: ctrl.text.isNotEmpty
                              ? IconButton(
                                  icon: const Icon(
                                    Icons.clear_rounded,
                                    size: 16,
                                  ),
                                  onPressed: () {
                                    ctrl.clear();
                                    _emit(name);
                                    setState(() {});
                                  },
                                )
                              : null,
                        ),
                        style: GoogleFonts.inter(fontSize: 14),
                        onChanged: (_) {
                          _emit(name);
                          setState(() {});
                        },
                      ),
                      if (rules.remarksRequired) ...[
                        const SizedBox(height: 6),
                        TextFormField(
                          controller: remarkCtrl,
                          decoration: InputDecoration(
                            hintText: 'Remarks',
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                          ),
                          style: GoogleFonts.inter(fontSize: 13),
                          onChanged: (_) => _emit(name),
                        ),
                      ],
                    ],
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}
