import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../routes/app_routes.dart';
import '../../services/supabase_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/watermark_background.dart';
import './widgets/deposit_finance_section_widget.dart';
import './widgets/digital_activations_section_widget.dart';
import './widgets/documentation_section_widget.dart';
import './widgets/ekub_collection_section_widget.dart';

// TODO: Replace with Riverpod/Bloc for production
class DailyReportScreen extends StatefulWidget {
  const DailyReportScreen({super.key});

  @override
  State<DailyReportScreen> createState() => _DailyReportScreenState();
}

class _DailyReportScreenState extends State<DailyReportScreen> {
  final _formKey = GlobalKey<FormState>();
  bool _isSubmitting = false;
  final int _currentSection = 0;

  // KPI field controllers
  final _incrementalDepositCtrl = TextEditingController();
  final _incrementalIfbDepositCtrl = TextEditingController();
  final _depositCtrl = TextEditingController(); // non-Girdeg deposit
  final _cashCollectionCtrl = TextEditingController();
  final _customerBaseCtrl = TextEditingController();
  final _dailyIncrementalCtrl = TextEditingController();
  final _aBirrProCtrl = TextEditingController();
  final _aBirrActivationCtrl = TextEditingController();
  final _atmCardCtrl = TextEditingController();
  final _cardActivationCtrl = TextEditingController();
  final _billerActivationCtrl = TextEditingController();
  final _billerRecruitmentCtrl = TextEditingController();
  final _agentActivationCtrl = TextEditingController();
  final _posActivationCtrl = TextEditingController();
  final _signatureCapturedCtrl = TextEditingController();
  final _eSchoolCtrl = TextEditingController();

  // Ekub Collection fields
  String? _selectedEkubName;
  final _ekubAmountCtrl = TextEditingController();

  // Activity detail values collected from widgets
  List<String> _customerBaseDetails = [];
  List<String> _aBirrRecruitmentDetails = [];
  List<String> _aBirrActivationDetails = [];
  List<String> _cardRecruitmentDetails = [];
  List<String> _cardActivationDetails = [];
  List<String> _billerActivationDetails = [];
  List<String> _billerRecruitmentDetails = [];
  List<String> _agentActivationDetails = [];
  List<String> _cashCollectionAccountNumbers = [];

  /// Whether the current user is GIRDEG — controls Girdeg-only sections
  bool get _isGirdeg => SupabaseService.instance.currentUser?.isGirdeg ?? false;

  /// Whether the current user is REDGIR — controls Redgir-only sections (Dilla branch)
  bool get _isRedgir => SupabaseService.instance.currentUser?.isRedgir ?? false;

  /// Whether the current user is BINMAR — controls Binmar deposit exception (Amaro Kele branch)
  bool get _isBinmar => SupabaseService.instance.currentUser?.isBinmar ?? false;

  /// Whether Ekub features should be hidden for this branch (Dilla & Amaro Kele)
  bool get _isEkubDisabledBranch {
    final branch = SupabaseService.instance.currentUser?.branch ?? '';
    return branch == 'Dilla Branch' || branch == 'Amaro Kele Branch';
  }

  @override
  void dispose() {
    _incrementalDepositCtrl.dispose();
    _incrementalIfbDepositCtrl.dispose();
    _depositCtrl.dispose();
    _cashCollectionCtrl.dispose();
    _customerBaseCtrl.dispose();
    _dailyIncrementalCtrl.dispose();
    _aBirrProCtrl.dispose();
    _aBirrActivationCtrl.dispose();
    _atmCardCtrl.dispose();
    _cardActivationCtrl.dispose();
    _billerActivationCtrl.dispose();
    _billerRecruitmentCtrl.dispose();
    _agentActivationCtrl.dispose();
    _posActivationCtrl.dispose();
    _signatureCapturedCtrl.dispose();
    _eSchoolCtrl.dispose();
    _ekubAmountCtrl.dispose();
    super.dispose();
  }

  Future<void> _handleSubmit() async {
    if (!_formKey.currentState!.validate()) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please check the form for errors'),
          backgroundColor: AppTheme.error,
        ),
      );
      return;
    }

    // Ekub cross-field validation (only for branches where Ekub is enabled)
    final hasEkub = _selectedEkubName != null && _selectedEkubName!.isNotEmpty;
    final hasAmount = _ekubAmountCtrl.text.trim().isNotEmpty;
    if (!_isEkubDisabledBranch && hasAmount && !hasEkub) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please select an Ekub name when entering an amount'),
          backgroundColor: AppTheme.error,
        ),
      );
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text(
          'Submit Daily Report',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        content: const Text(
          'Are you sure you want to submit your daily activity report?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text(
              'Cancel',
              style: TextStyle(color: AppTheme.textSecondary),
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
            child: const Text('Submit'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    setState(() => _isSubmitting = true);

    // Build report data from logged-in user
    final user = SupabaseService.instance.currentUser;
    final now = DateTime.now();
    final dateKey =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    final submittedAt = now.toIso8601String();

    // Use timestamp-based unique ID to allow multiple submissions per day
    final uniqueId =
        '${user?.username ?? 'unknown'}-$dateKey-${now.millisecondsSinceEpoch}';

    final reportData = {
      'id': uniqueId,
      'employee_name': user?.fullName ?? '',
      'username': user?.username ?? '',
      'date': dateKey,
      'submitted_at': submittedAt,
      // Girdeg-only deposit fields
      'incremental_deposit': _isGirdeg
          ? (double.tryParse(_incrementalDepositCtrl.text) ?? 0)
          : _isRedgir
          ? (double.tryParse(_incrementalDepositCtrl.text) ?? 0)
          : _isBinmar
          ? (double.tryParse(_incrementalDepositCtrl.text) ?? 0)
          : 0,
      'incremental_ifb_deposit': _isGirdeg
          ? (double.tryParse(_incrementalIfbDepositCtrl.text) ?? 0)
          : _isRedgir
          ? (double.tryParse(_incrementalIfbDepositCtrl.text) ?? 0)
          : _isBinmar
          ? (double.tryParse(_incrementalIfbDepositCtrl.text) ?? 0)
          : 0,
      'daily_incremental': _isGirdeg
          ? (double.tryParse(_dailyIncrementalCtrl.text) ?? 0)
          : 0,
      // Non-Girdeg/Non-Redgir/Non-Binmar deposit field (stored in incremental_deposit for non-special users)
      if (!_isGirdeg && !_isRedgir && !_isBinmar)
        'incremental_deposit': double.tryParse(_depositCtrl.text) ?? 0,
      // Attendance & wellbeing — removed from form, use defaults
      'hours_logged': 0,
      'attendance_type': 'Present',
      'summary': '',
      'mood': 'happy',
      // Common fields for all employees
      'cash_collection': double.tryParse(_cashCollectionCtrl.text) ?? 0,
      'customer_base': double.tryParse(_customerBaseCtrl.text) ?? 0,
      'a_birr_pro_activation': double.tryParse(_aBirrProCtrl.text) ?? 0,
      'a_birr_activation': double.tryParse(_aBirrActivationCtrl.text) ?? 0,
      'atm_card_activation': double.tryParse(_atmCardCtrl.text) ?? 0,
      'card_activation': double.tryParse(_cardActivationCtrl.text) ?? 0,
      'biller_activation': double.tryParse(_billerActivationCtrl.text) ?? 0,
      'biller_recruitment': double.tryParse(_billerRecruitmentCtrl.text) ?? 0,
      'agent_activation': double.tryParse(_agentActivationCtrl.text) ?? 0,
      'pos_activation': double.tryParse(_posActivationCtrl.text) ?? 0,
      'signature_captured': double.tryParse(_signatureCapturedCtrl.text) ?? 0,
      'e_school': double.tryParse(_eSchoolCtrl.text) ?? 0,
      // Ekub Collection fields
      if (hasEkub) 'ekub_name': _selectedEkubName,
      if (hasEkub && hasAmount)
        'ekub_amount': double.tryParse(_ekubAmountCtrl.text) ?? 0,
      // Activity detail fields
      if (_customerBaseDetails.isNotEmpty)
        'customer_base_details': _customerBaseDetails,
      if (_aBirrRecruitmentDetails.isNotEmpty)
        'a_birr_recruitment_details': _aBirrRecruitmentDetails,
      if (_aBirrActivationDetails.isNotEmpty)
        'a_birr_activation_details': _aBirrActivationDetails,
      if (_cardRecruitmentDetails.isNotEmpty)
        'card_recruitment_details': _cardRecruitmentDetails,
      if (_cardActivationDetails.isNotEmpty)
        'card_activation_details': _cardActivationDetails,
      if (_billerActivationDetails.isNotEmpty)
        'biller_activation_details': _billerActivationDetails,
      if (_billerRecruitmentDetails.isNotEmpty)
        'biller_recruitment_details': _billerRecruitmentDetails,
      if (_agentActivationDetails.isNotEmpty)
        'agent_activation_details': _agentActivationDetails,
      // Cash Collection account numbers
      if (_cashCollectionAccountNumbers.isNotEmpty)
        'cash_collection_account_numbers': _cashCollectionAccountNumbers,
    };

    final success = await SupabaseService.instance.submitDailyReport(
      reportData,
    );

    setState(() => _isSubmitting = false);

    if (!mounted) return;

    if (!success) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Row(
            children: [
              Icon(Icons.error_outline_rounded, color: Colors.white, size: 18),
              SizedBox(width: 8),
              Text(
                'Failed to submit report. Please try again.',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
            ],
          ),
          backgroundColor: AppTheme.error,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      );
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Row(
          children: [
            Icon(Icons.check_circle_rounded, color: Colors.white, size: 18),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'Report submitted! Pending Branch Manager approval.',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
        backgroundColor: AppTheme.success,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
    context.go(AppRoutes.homeScreen);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final now = DateTime.now();
    final dateStr = '${now.day} ${_monthName(now.month)} ${now.year}';

    return Scaffold(
      backgroundColor: AppTheme.backgroundLight,
      appBar: AppBar(
        backgroundColor: const Color(0xFF0A1628),
        elevation: 0,
        scrolledUnderElevation: 2,
        shadowColor: AppTheme.cardShadowColor,
        leading: IconButton(
          onPressed: () => context.go(AppRoutes.homeScreen),
          icon: const Icon(
            Icons.arrow_back_rounded,
            color: AppTheme.textPrimary,
          ),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Daily Activity Report',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
                color: AppTheme.textPrimary,
              ),
            ),
            Text(
              dateStr,
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppTheme.textSecondary,
              ),
            ),
          ],
        ),
        actions: [
          Container(
            margin: const EdgeInsets.only(right: 12),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: AppTheme.warningContainer,
              borderRadius: BorderRadius.circular(100),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.pending_outlined,
                  color: AppTheme.warning,
                  size: 13,
                ),
                const SizedBox(width: 4),
                Text(
                  'Draft',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: AppTheme.warning,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      body: WatermarkBackground(
        child: SafeArea(
          child: Form(
            key: _formKey,
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildSectionProgress(theme),
                  const SizedBox(height: 16),
                  // Approval notice banner
                  _buildApprovalNoticeBanner(theme),
                  const SizedBox(height: 16),
                  DepositFinanceSectionWidget(
                    incrementalDepositCtrl: _incrementalDepositCtrl,
                    incrementalIfbDepositCtrl: _incrementalIfbDepositCtrl,
                    cashCollectionCtrl: _cashCollectionCtrl,
                    customerBaseCtrl: _customerBaseCtrl,
                    dailyIncrementalCtrl: _dailyIncrementalCtrl,
                    depositCtrl: (_isGirdeg || _isRedgir || _isBinmar)
                        ? null
                        : _depositCtrl,
                    showGirdegOnlyFields: _isGirdeg,
                    showRedgirOnlyFields: _isRedgir || _isBinmar,
                    onCustomerBaseDetailsChanged: (vals) =>
                        _customerBaseDetails = vals,
                    onCashCollectionAccountNumbersChanged: (vals) =>
                        _cashCollectionAccountNumbers = vals,
                  ),
                  const SizedBox(height: 16),
                  DigitalActivationsSectionWidget(
                    aBirrProCtrl: _aBirrProCtrl,
                    aBirrActivationCtrl: _aBirrActivationCtrl,
                    atmCardCtrl: _atmCardCtrl,
                    cardActivationCtrl: _cardActivationCtrl,
                    billerActivationCtrl: _billerActivationCtrl,
                    billerRecruitmentCtrl: _billerRecruitmentCtrl,
                    agentActivationCtrl: _agentActivationCtrl,
                    posActivationCtrl: _posActivationCtrl,
                    allowNegative: _isGirdeg,
                    onABirrRecruitmentDetailsChanged: (vals) =>
                        _aBirrRecruitmentDetails = vals,
                    onABirrActivationDetailsChanged: (vals) =>
                        _aBirrActivationDetails = vals,
                    onCardRecruitmentDetailsChanged: (vals) =>
                        _cardRecruitmentDetails = vals,
                    onCardActivationDetailsChanged: (vals) =>
                        _cardActivationDetails = vals,
                    onBillerActivationDetailsChanged: (vals) =>
                        _billerActivationDetails = vals,
                    onBillerRecruitmentDetailsChanged: (vals) =>
                        _billerRecruitmentDetails = vals,
                    onAgentActivationDetailsChanged: (vals) =>
                        _agentActivationDetails = vals,
                  ),
                  const SizedBox(height: 16),
                  DocumentationSectionWidget(
                    signatureCapturedCtrl: _signatureCapturedCtrl,
                    eSchoolCtrl: _eSchoolCtrl,
                  ),
                  const SizedBox(height: 16),
                  // ── Ekub Collection Section (hidden for Dilla & Amaro Kele) ──
                  if (!_isEkubDisabledBranch) ...[
                    EkubCollectionSectionWidget(
                      selectedEkubName: _selectedEkubName,
                      ekubAmountCtrl: _ekubAmountCtrl,
                      onEkubNameChanged: (name) =>
                          setState(() => _selectedEkubName = name),
                    ),
                    const SizedBox(height: 24),
                  ],
                  if (_isEkubDisabledBranch) const SizedBox(height: 24),
                  _buildSubmitButton(theme),
                  const SizedBox(height: 32),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildApprovalNoticeBanner(ThemeData theme) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: AppTheme.warningContainer,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.warning.withAlpha(80)),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.info_outline_rounded,
            color: AppTheme.warning,
            size: 16,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Your report will be submitted as Pending and requires Branch Manager approval.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppTheme.warning,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionProgress(ThemeData theme) {
    // Sections: Deposits, Activations, Docs, Ekub (removed Attendance, Details)
    const sections = ['Deposits', 'Activations', 'Docs', 'Ekub'];
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.surfaceLight,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: AppTheme.cardShadowColor,
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: sections.asMap().entries.map((e) {
          final i = e.key;
          final label = e.value;
          final isLast = i == sections.length - 1;
          return Expanded(
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    children: [
                      Container(
                        width: 24,
                        height: 24,
                        decoration: BoxDecoration(
                          color: AppTheme.primary,
                          shape: BoxShape.circle,
                        ),
                        child: Center(
                          child: Text(
                            '${i + 1}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        label,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: AppTheme.primary,
                          fontWeight: FontWeight.w600,
                          fontSize: 9,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
                if (!isLast)
                  Container(
                    width: 16,
                    height: 2,
                    color: AppTheme.primary.withAlpha(77),
                  ),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildSubmitButton(ThemeData theme) {
    return SizedBox(
      height: 52,
      child: ElevatedButton.icon(
        onPressed: _isSubmitting ? null : _handleSubmit,
        style: ElevatedButton.styleFrom(
          backgroundColor: AppTheme.primary,
          foregroundColor: Colors.white,
          disabledBackgroundColor: AppTheme.primary.withAlpha(153),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          elevation: 4,
          shadowColor: AppTheme.primary.withAlpha(102),
        ),
        icon: _isSubmitting
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: Colors.white,
                ),
              )
            : const Icon(Icons.send_rounded, size: 20),
        label: Text(
          _isSubmitting ? 'Submitting...' : 'Submit Daily Report',
          style: theme.textTheme.titleMedium?.copyWith(
            color: Colors.white,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }

  String _monthName(int m) {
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
    return months[m - 1];
  }
}
