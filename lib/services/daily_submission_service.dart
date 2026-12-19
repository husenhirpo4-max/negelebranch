import 'package:supabase_flutter/supabase_flutter.dart';

class DailySubmissionSummary {
  final List> submittedStaff;
  final List> notSubmittedStaff;

  const DailySubmissionSummary({
    required this.submittedStaff,
    required this.notSubmittedStaff,
  });

  int get submittedCount => submittedStaff.length;
  int get notSubmittedCount => notSubmittedStaff.length;
}

class DailySubmissionService {
  DailySubmissionService({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  /// Fetches active staff and splits them into submitted vs. not submitted
  /// for [targetDate] (local date YYYY-MM-DD). Pass [branchId] as null or
  /// empty when viewing "All Branches".
  Future<DailySubmissionSummary> fetchDailySubmissionSummary({
    required DateTime targetDate,
    String? branchId,
  }) async {
    final dateStr = _formatLocalDate(targetDate);
    final normalizedBranchId =
        (branchId != null && branchId.trim().isNotEmpty && branchId != 'ALL')
            ? branchId.trim()
            : null;

    // 1. Load active staff roster
    var staffQuery = _client
        .from('profiles') // Change to 'staff' or 'users' if your table differs
        .select('id, full_name, role, branch_id, team, is_active')
        .eq('is_active', true);

    if (normalizedBranchId != null) {
      staffQuery = staffQuery.eq('branch_id', normalizedBranchId);
    }

    final staffRows = List>.from(await staffQuery);

    // 2. Load daily activity reports submitted on dateStr
    // Change 'daily_activity_reports', 'staff_id', or 'report_date' if needed
    var reportsQuery = _client
        .from('daily_activity_reports')
        .select('id, staff_id, branch_id, report_date, created_at')
        .eq('report_date', dateStr);

    if (normalizedBranchId != null) {
      reportsQuery = reportsQuery.eq('branch_id', normalizedBranchId);
    }

    final reportRows = List>.from(await reportsQuery);

    final submittedIds = <String>{
      for (final row in reportRows)
        if (row['staff_id'] != null && row['staff_id'].toString().isNotEmpty)
          row['staff_id'].toString(),
    };

    final submittedStaff = >[];
    final notSubmittedStaff = >[];

    for (final member in staffRows) {
      final id = member['id']?.toString() ?? '';
      if (id.isEmpty) continue;

      if (submittedIds.contains(id)) {
        submittedStaff.add(member);
      } else {
        notSubmittedStaff.add(member);
      }
    }

    int compareByName(Map<String, dynamic> a, Map<String, dynamic> b) {
      final nameA = (a['full_name'] ?? '').toString().toLowerCase();
      final nameB = (b['full_name'] ?? '').toString().toLowerCase();
      return nameA.compareTo(nameB);
    }

    submittedStaff.sort(compareByName);
    notSubmittedStaff.sort(compareByName);

    return DailySubmissionSummary(
      submittedStaff: submittedStaff,
      notSubmittedStaff: notSubmittedStaff,
    );
  }

  String _formatLocalDate(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }
}
