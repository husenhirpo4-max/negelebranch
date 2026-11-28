import 'package:flutter/material.dart';

import '../../services/deposit_performance_service.dart';
import './deposit_employee_dashboard.dart';
import './deposit_manager_dashboard.dart';
import './deposit_ui.dart';

/// Entry point for Deposit → Deposit Performance. Verifies the credential and
/// asks the server which dashboard this user is allowed to see.
class DepositPerformanceScreen extends StatefulWidget {
  const DepositPerformanceScreen({super.key});

  @override
  State<DepositPerformanceScreen> createState() =>
      _DepositPerformanceScreenState();
}

class _DepositPerformanceScreenState extends State<DepositPerformanceScreen> {
  bool _loading = true;
  bool? _isManager;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _init());
  }

  Future<void> _init() async {
    final ok = await depEnsureCredential(context);
    if (!ok) {
      if (mounted) Navigator.of(context).maybePop();
      return;
    }
    try {
      final a = await DepositPerformanceService.instance.access();
      if (!mounted) return;
      setState(() {
        _isManager = a['is_manager'] == true;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = DepositPerformanceService.friendly(e);
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(
        backgroundColor: DepColors.bg,
        body: Center(child: CircularProgressIndicator(color: DepColors.orange)),
      );
    }
    if (_error != null) {
      return Scaffold(
        backgroundColor: DepColors.bg,
        appBar: AppBar(
          backgroundColor: DepColors.navy,
          foregroundColor: Colors.white,
        ),
        body: Center(
          child: DepEmpty(icon: Icons.lock_outline_rounded, message: _error!),
        ),
      );
    }
    return _isManager == true
        ? const DepositManagerDashboard()
        : const DepositEmployeeDashboard();
  }
}
