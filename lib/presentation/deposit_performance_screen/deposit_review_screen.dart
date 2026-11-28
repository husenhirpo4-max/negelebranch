import 'package:flutter/material.dart';

import './deposit_ui.dart';

/// Retired: the "Review extracted data" / employee-rows step was removed.
/// Documents are saved securely and confirmed as the branch's active reference
/// from the Deposit Performance page. Kept only as a harmless informational
/// screen so no stale import breaks.
class DepositReviewScreen extends StatelessWidget {
  final String filename;

  const DepositReviewScreen({super.key, this.filename = ''});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: DepColors.bg,
      body: Column(
        children: [
          DepHeader(title: 'Deposit Performance', subtitle: filename),
          const Expanded(
            child: DepEmpty(
              icon: Icons.verified_rounded,
              message:
                  'Documents are now saved securely and confirmed as the branch\'s active reference. No data extraction is required.',
            ),
          ),
        ],
      ),
    );
  }
}
