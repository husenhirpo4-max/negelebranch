import 'package:flutter/material.dart';

import '../../services/deposit_performance_service.dart';
import './deposit_ui.dart';

/// Result of the review sheet: the corrected rows and performance date.
class DepositReviewResult {
  final List<DepositDraftRow> rows;
  final DateTime? performanceDate;
  DepositReviewResult(this.rows, this.performanceDate);
}

/// Lets the Branch Manager check and correct the values read from the saved
/// document BEFORE they are linked to employees. Unreadable values stay empty
/// (never zero) and are highlighted.
Future<DepositReviewResult?> showDepositExtractionReview(
  BuildContext context, {
  required String filename,
  required DepositExtraction extraction,
}) {
  return showModalBottomSheet<DepositReviewResult>(
    context: context,
    isScrollControlled: true,
    backgroundColor: DepColors.bg,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(18.0)),
    ),
    builder: (ctx) => _ReviewSheet(filename: filename, extraction: extraction),
  );
}

class _RowCtl {
  final TextEditingController id;
  final TextEditingController name;
  final TextEditingController deposit;
  final TextEditingController june30;
  final TextEditingController position;
  final TextEditingController branch;
  final TextEditingController region;
  final TextEditingController mapped;
  final TextEditingController yesterday;
  final TextEditingController diffYesterday;
  final TextEditingController diffJune30;
  final TextEditingController monthEnd;
  final TextEditingController target;
  final String rowDate;
  _RowCtl(DepositDraftRow r)
    : id = TextEditingController(text: r.staffId),
      name = TextEditingController(text: r.name),
      deposit = TextEditingController(text: r.deposit),
      june30 = TextEditingController(text: r.june30),
      position = TextEditingController(text: r.position),
      branch = TextEditingController(text: r.branch),
      region = TextEditingController(text: r.region),
      mapped = TextEditingController(text: r.mappedAccounts),
      yesterday = TextEditingController(text: r.yesterdayDeposit),
      diffYesterday = TextEditingController(text: r.diffYesterday),
      diffJune30 = TextEditingController(text: r.diffJune30),
      monthEnd = TextEditingController(text: r.monthEnd),
      target = TextEditingController(text: r.targetPlan),
      rowDate = r.rowDate;

  void dispose() {
    id.dispose();
    name.dispose();
    deposit.dispose();
    june30.dispose();
    position.dispose();
    branch.dispose();
    region.dispose();
    mapped.dispose();
    yesterday.dispose();
    diffYesterday.dispose();
    diffJune30.dispose();
    monthEnd.dispose();
    target.dispose();
  }
}

class _ReviewSheet extends StatefulWidget {
  final String filename;
  final DepositExtraction extraction;
  const _ReviewSheet({required this.filename, required this.extraction});

  @override
  State<_ReviewSheet> createState() => _ReviewSheetState();
}

class _ReviewSheetState extends State<_ReviewSheet> {
  late final List<_RowCtl> _rows = widget.extraction.rows
      .map((r) => _RowCtl(r))
      .toList();
  DateTime? _date;

  @override
  void initState() {
    super.initState();
    _date = widget.extraction.performanceDate;
  }

  @override
  void dispose() {
    for (final r in _rows) {
      r.dispose();
    }
    super.dispose();
  }

  InputDecoration _dec(String label) => InputDecoration(
    labelText: label,
    isDense: true,
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10.0)),
  );

  bool _unreadable(String v) =>
      v.trim().isNotEmpty && Money.tryParse(v) == null;

  void _submit() {
    final out = <DepositDraftRow>[];
    for (final c in _rows) {
      if (c.id.text.trim().isEmpty && c.name.text.trim().isEmpty) continue;
      out.add(
        DepositDraftRow(
          staffId: c.id.text,
          name: c.name.text,
          deposit: c.deposit.text,
          june30: c.june30.text,
          position: c.position.text,
          branch: c.branch.text,
          region: c.region.text,
          mappedAccounts: c.mapped.text,
          yesterdayDeposit: c.yesterday.text,
          diffYesterday: c.diffYesterday.text,
          diffJune30: c.diffJune30.text,
          monthEnd: c.monthEnd.text,
          targetPlan: c.target.text,
          rowDate: c.rowDate,
        ),
      );
    }
    if (out.isEmpty) {
      depSnack(context, 'There are no rows to save.', error: true);
      return;
    }
    Navigator.pop(context, DepositReviewResult(out, _date));
  }

  @override
  Widget build(BuildContext context) {
    final h = MediaQuery.of(context).size.height;
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SizedBox(
        height: h * 0.9,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Review values read from the document',
                    style: DepText.h2,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${widget.filename} • ${_rows.length} rows. Correct anything that does not match the picture. Empty means unreadable (not zero).',
                    style: DepText.muted,
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          style: depSecondaryButton(),
                          onPressed: () async {
                            final d = await showDatePicker(
                              context: context,
                              initialDate: _date ?? DateTime.now(),
                              firstDate: DateTime(2020),
                              lastDate: DateTime(2100),
                            );
                            if (d != null) setState(() => _date = d);
                          },
                          icon: const Icon(Icons.event_rounded, size: 18),
                          label: Text(
                            _date == null
                                ? 'Performance date (optional)'
                                : 'Performance: ${depFormatDate(_date!.toIso8601String())}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton.icon(
                        style: depSecondaryButton(),
                        onPressed: () => setState(
                          () => _rows.add(_RowCtl(DepositDraftRow())),
                        ),
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: const Text('Add row'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                itemCount: _rows.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (_, i) {
                  final c = _rows[i];
                  final bad =
                      _unreadable(c.deposit.text) ||
                      _unreadable(c.june30.text) ||
                      _unreadable(c.diffJune30.text) ||
                      _unreadable(c.monthEnd.text) ||
                      _unreadable(c.target.text) ||
                      (c.mapped.text.trim().isNotEmpty &&
                          int.tryParse(
                                c.mapped.text.trim().replaceAll(',', ''),
                              ) ==
                              null) ||
                      Money.tryParse(c.deposit.text) == null;
                  return DepCard(
                    color: bad ? DepColors.orangeSoft : DepColors.surface,
                    child: Column(
                      children: [
                        Row(
                          children: [
                            SizedBox(
                              width: 96,
                              child: TextField(
                                controller: c.id,
                                decoration: _dec('Employee ID'),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: TextField(
                                controller: c.name,
                                decoration: _dec('Employee name'),
                              ),
                            ),
                            IconButton(
                              tooltip: 'Remove row',
                              icon: const Icon(
                                Icons.delete_outline_rounded,
                                color: DepColors.muted,
                              ),
                              onPressed: () => setState(() {
                                _rows.removeAt(i).dispose();
                              }),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: c.deposit,
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                      decimal: true,
                                    ),
                                onChanged: (_) => setState(() {}),
                                decoration: _dec("Today's deposit"),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: TextField(
                                controller: c.june30,
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                      decimal: true,
                                    ),
                                onChanged: (_) => setState(() {}),
                                decoration: _dec('June 30 balance'),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: c.position,
                                decoration: _dec('Position'),
                              ),
                            ),
                            const SizedBox(width: 8),
                            SizedBox(
                              width: 90,
                              child: TextField(
                                controller: c.mapped,
                                keyboardType: TextInputType.number,
                                onChanged: (_) => setState(() {}),
                                decoration: _dec('Mapped accts'),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: c.diffJune30,
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                      decimal: true,
                                      signed: true,
                                    ),
                                onChanged: (_) => setState(() {}),
                                decoration: _dec('Diff vs June 30'),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: TextField(
                                controller: c.monthEnd,
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                      decimal: true,
                                    ),
                                onChanged: (_) => setState(() {}),
                                decoration: _dec('Month-end balance'),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: TextField(
                                controller: c.target,
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                      decimal: true,
                                    ),
                                onChanged: (_) => setState(() {}),
                                decoration: _dec('Target plan'),
                              ),
                            ),
                          ],
                        ),
                        if (bad)
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: Text(
                                'A value is missing or unreadable. This row will not be shown to the employee until fixed.',
                                style: DepText.muted,
                              ),
                            ),
                          ),
                      ],
                    ),
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      style: depSecondaryButton(),
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Cancel'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton.icon(
                      style: depPrimaryButton(),
                      onPressed: _submit,
                      icon: const Icon(Icons.check_circle_rounded),
                      label: const Text('Confirm & save'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
