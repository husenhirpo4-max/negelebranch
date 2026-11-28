import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Official Awash Bank Inter-Office Memo letter card.
/// Supports: recognition, underperformance_reminder, failure_to_submit_report,
///           false_reports, low_engagement
class LetterCard extends StatelessWidget {
  final String letterType;
  final String date;
  final String branch;
  final String managerName;
  final String toEmployee;
  final List<String> ccList;
  final List<Map<String, dynamic>> employees;
  final String fromDate;
  final String toDate;
  final Uint8List? signatureBytes;

  /// Reminder number (1 = first, 2 = 2nd, 3 = 3rd, etc.)
  final int reminderNumber;

  /// Branch manager contact footer fields (optional)
  final String managerAddress;
  final String managerPhone;
  final String managerEmail;

  const LetterCard({
    super.key,
    required this.letterType,
    required this.date,
    required this.branch,
    required this.managerName,
    this.toEmployee = '',
    this.ccList = const [],
    this.employees = const [],
    this.fromDate = '',
    this.toDate = '',
    this.signatureBytes,
    this.reminderNumber = 1,
    this.managerAddress = '',
    this.managerPhone = '',
    this.managerEmail = '',
  });

  bool get _isRecognition => letterType == 'recognition';

  /// Build the reminder prefix: "", "2nd ", "3rd ", "4th ", etc.
  static String reminderPrefix(int number) {
    if (number <= 1) return '';
    if (number == 2) return '2nd ';
    if (number == 3) return '3rd ';
    return '${number}th ';
  }

  /// Subject line text for each letter type
  String get _subjectText {
    final prefix = reminderPrefix(reminderNumber);
    switch (letterType) {
      case 'recognition':
        return 'Subject: Letter of Recognition for Best Performance';
      case 'underperformance_reminder':
        return 'Subject: ${prefix}Reminder on Underperformance During the Current Month';
      case 'failure_to_submit_report':
        return 'Subject: ${prefix}Reminder on Failure to Submit Report on Time';
      case 'false_reports':
        return 'Subject: ${prefix}Reminder on Repeated Submission of Inaccurate or False Reports';
      case 'low_engagement':
        return 'Subject: ${prefix}Reminder on Low Daily Activity and Engagement';
      default:
        return 'Subject: ${prefix}Reminder on Underperformance During the Current Month';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      color: Colors.white,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [_buildLetterhead(), _buildBody()],
      ),
    );
  }

  Widget _buildLetterhead() {
    // Logo: top-right corner, fixed aspect ratio, no stretching
    return Padding(
      padding: const EdgeInsets.fromLTRB(40, 16, 40, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Logo aligned to top-right
          Align(alignment: Alignment.topRight, child: _AwashBankLogoWidget()),
          const SizedBox(height: 4),
          Center(
            child: Text(
              'INTER OFFICE MEMO',
              style: GoogleFonts.tinos(
                fontSize: 15,
                fontWeight: FontWeight.bold,
                color: const Color(0xFF1A1A1A),
                letterSpacing: 0.5,
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],
      ),
    );
  }

  Widget _buildBody() {
    final branchShort = branch.replaceAll(' Branch', '');
    return Padding(
      padding: const EdgeInsets.fromLTRB(40, 0, 40, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _FieldRow(label: 'Date:', value: date),
          const SizedBox(height: 8),
          _FieldRow(
            label: 'To:',
            value: toEmployee.isNotEmpty ? toEmployee : '',
          ),
          const SizedBox(height: 8),
          _FieldRow(label: 'Branch:', value: branch.isNotEmpty ? branch : ''),
          const SizedBox(height: 18),
          _SubjectLine(text: _subjectText),
          const SizedBox(height: 14),
          if (_isRecognition) ..._recognitionBody() else ..._reminderBody(),
          const SizedBox(height: 2),
          _ApprovalBlock(
            managerName: managerName,
            branchShort: branchShort,
            signatureBytes: signatureBytes,
          ),
          const SizedBox(height: 8),
          if (managerAddress.isNotEmpty ||
              managerPhone.isNotEmpty ||
              managerEmail.isNotEmpty)
            _ManagerContactFooter(
              address: managerAddress,
              phone: managerPhone,
              email: managerEmail,
            ),
        ],
      ),
    );
  }

  List<Widget> _recognitionBody() => [
    _BodyPara(
      spans: [
        const TextSpan(text: 'This letter is issued to formally '),
        _bold('recognize and appreciate'),
        const TextSpan(
          text:
              ' the commitment, dedication, and positive contribution of the team toward the achievement of the Branch\'s objectives during the current month.',
        ),
      ],
    ),
    const SizedBox(height: 10),
    _BodyPara(
      spans: [
        const TextSpan(
          text:
              'Based on the performance results recorded to date, the efforts of the team in the assigned key performance areas have demonstrated a ',
        ),
        _bold('positive contribution'),
        const TextSpan(
          text:
              ' toward the Branch\'s overall business performance. The commitment, customer follow-up, and consistent engagement in business development activities are highly appreciated.',
        ),
      ],
    ),
    const SizedBox(height: 10),
    _BodyPara(
      spans: [
        const TextSpan(
          text:
              'In particular, the team\'s efforts and contribution are recognized in the following areas:',
        ),
      ],
    ),
    const SizedBox(height: 8),
    _NumberedItem(
      1,
      'Strengthening deposit and resource mobilization efforts;',
    ),
    _NumberedItem(
      2,
      'Following up existing customers and identifying new business opportunities;',
    ),
    _NumberedItem(
      3,
      'Actively working on Digital Channel (DC) acquisition, activation, and utilization;',
    ),
    _NumberedItem(
      4,
      'Maintaining consistent and productive daily activities and reporting; and',
    ),
    _NumberedItem(
      5,
      'Demonstrating commitment toward achieving the Branch\'s assigned targets.',
    ),
    const SizedBox(height: 10),
    _BodyPara(
      spans: [
        const TextSpan(
          text:
              'The dedication and willingness to take responsibility have contributed positively to the Branch\'s performance. Such commitment is highly valued and serves as a good example of the importance of teamwork, customer engagement, and focused effort in achieving organizational objectives.',
        ),
      ],
    ),
    const SizedBox(height: 10),
    _BodyPara(
      spans: [
        const TextSpan(text: 'We encourage the team to '),
        _bold('maintain this positive momentum'),
        const TextSpan(
          text:
              ', continue strengthening performance, and remain committed to achieving and exceeding assigned targets during the remaining period of the month and beyond.',
        ),
      ],
    ),
    const SizedBox(height: 10),
    _BodyPara(
      spans: [
        const TextSpan(
          text:
              'On behalf of the Branch, I sincerely appreciate the hard work, commitment, and valuable contribution of the entire team.',
        ),
      ],
    ),
    const SizedBox(height: 10),
    _BodyPara(
      spans: [
        _bold('Keep up the good work and continue striving for excellence.'),
      ],
    ),
  ];

  List<Widget> _reminderBody() {
    switch (letterType) {
      case 'failure_to_submit_report':
        return _failureToSubmitBody();
      case 'false_reports':
        return _falseReportsBody();
      case 'low_engagement':
        return _lowEngagementBody();
      default:
        return _underperformanceBody();
    }
  }

  List<Widget> _underperformanceBody() {
    final fromDisplay = fromDate.isNotEmpty ? fromDate : '_____________';
    final toDisplay = toDate.isNotEmpty ? toDate : '_____________';
    return [
      _BodyPara(
        spans: [
          const TextSpan(
            text:
                'This letter is issued to formally bring to your attention the ',
          ),
          _bold(
            'underperformance observed from date $fromDisplay to $toDisplay',
          ),
          const TextSpan(
            text:
                ' in relation to your assigned responsibilities and expected performance targets.',
          ),
        ],
      ),
      const SizedBox(height: 10),
      _BodyPara(
        spans: [
          const TextSpan(
            text:
                'Based on the performance results recorded during this period, your achievement in the assigned key performance areas has remained ',
          ),
          _bold('below the expected level'),
          const TextSpan(
            text:
                '. This requires your immediate attention, particularly considering the remaining working days of the month and the importance of achieving the Branch\'s monthly objectives.',
          ),
        ],
      ),
      const SizedBox(height: 10),
      _BodyPara(
        spans: [
          const TextSpan(text: 'You are therefore advised to take '),
          _bold('immediate corrective measures'),
          const TextSpan(
            text:
                ', strengthen your daily activities, and give particular attention to the areas where performance gaps have been identified. You are expected to make every reasonable effort to improve your performance and demonstrate measurable progress before the end of the month.',
          ),
        ],
      ),
      const SizedBox(height: 10),
      _BodyPara(
        spans: [
          const TextSpan(text: 'Particular attention should be given to:'),
        ],
      ),
      const SizedBox(height: 8),
      _NumberedItem(
        1,
        'Strengthening deposit and resource mobilization efforts;',
      ),
      _NumberedItem(
        2,
        'Following up existing customers and identifying new business opportunities;',
      ),
      _NumberedItem(
        3,
        'Actively working on Digital Channel (DC) acquisition, activation, and utilization;',
      ),
      _NumberedItem(
        4,
        'Maintaining consistent and productive daily activities and reporting; and',
      ),
      _NumberedItem(
        5,
        'Taking timely corrective action to address the identified performance gaps.',
      ),
      const SizedBox(height: 10),
      _BodyPara(
        spans: [
          const TextSpan(text: 'Your performance will be '),
          _bold('closely monitored during the remaining days of the month'),
          const TextSpan(
            text:
                '. You are expected to demonstrate immediate and sustained improvement and make every effort to achieve your assigned targets.',
          ),
        ],
      ),
      const SizedBox(height: 10),
      _BodyPara(
        spans: [
          const TextSpan(
            text:
                'We believe that through increased commitment, proper customer follow-up, focused business development activities, active engagement in Digital Channel activities, and effective utilization of the remaining working days, the identified performance gap can be substantially improved.',
          ),
        ],
      ),
      const SizedBox(height: 10),
      _BodyPara(
        spans: [
          _bold(
            'Your immediate attention, commitment, and cooperation are highly expected.',
          ),
        ],
      ),
    ];
  }

  List<Widget> _failureToSubmitBody() => [
    _BodyPara(
      spans: [
        const TextSpan(
          text:
              'This letter is issued to formally remind you regarding the failure to submit your Activity/Ekub report within the required reporting time.',
        ),
      ],
    ),
    const SizedBox(height: 10),
    _BodyPara(
      spans: [
        const TextSpan(
          text:
              'Timely reporting is an important responsibility and is necessary for accurate monitoring, timely follow-up, and effective Branch performance management.',
        ),
      ],
    ),
    const SizedBox(height: 10),
    _BodyPara(
      spans: [
        const TextSpan(
          text:
              'It has been observed that your report was not submitted on time. You are therefore reminded to:',
        ),
      ],
    ),
    const SizedBox(height: 8),
    _NumberedItem(
      1,
      'Submit your Activity/Ekub report within the prescribed time;',
    ),
    _NumberedItem(2, 'Ensure all information is accurate and complete;'),
    _NumberedItem(3, 'Avoid unnecessary delays; and'),
    _NumberedItem(
      4,
      'Immediately communicate any genuine reason preventing timely submission.',
    ),
    const SizedBox(height: 10),
    _BodyPara(
      spans: [
        const TextSpan(
          text:
              'Your report submission will be monitored closely. You are expected to take immediate corrective action and ensure that similar delays do not occur again.',
        ),
      ],
    ),
    const SizedBox(height: 10),
    _BodyPara(
      spans: [
        _bold(
          'Your immediate attention, commitment, and cooperation are highly expected.',
        ),
      ],
    ),
  ];

  List<Widget> _falseReportsBody() => [
    _BodyPara(
      spans: [
        const TextSpan(
          text:
              'This letter is issued to formally remind you regarding the repeated submission of inaccurate, incomplete, or falsely reported Activity/Ekub reports.',
        ),
      ],
    ),
    const SizedBox(height: 10),
    _BodyPara(
      spans: [
        const TextSpan(
          text:
              'Accurate and truthful reporting is essential for reliable performance monitoring, proper follow-up, and effective Branch management.',
        ),
      ],
    ),
    const SizedBox(height: 10),
    _BodyPara(
      spans: [
        const TextSpan(
          text:
              'It has been observed that you have repeatedly submitted reports that do not accurately reflect the activities performed. You are therefore reminded to:',
        ),
      ],
    ),
    const SizedBox(height: 8),
    _NumberedItem(
      1,
      'Report only activities that have actually been performed;',
    ),
    _NumberedItem(
      2,
      'Ensure all submitted information is accurate, complete, and truthful;',
    ),
    _NumberedItem(
      3,
      'Avoid fabricated, duplicated, or misleading information; and',
    ),
    _NumberedItem(
      4,
      'Correct any errors before or immediately after submission.',
    ),
    const SizedBox(height: 10),
    _BodyPara(
      spans: [
        const TextSpan(
          text:
              'Your reporting will be closely monitored. You are expected to take immediate corrective action and ensure that inaccurate or false reporting does not recur.',
        ),
      ],
    ),
    const SizedBox(height: 10),
    _BodyPara(
      spans: [
        _bold(
          'Your immediate attention, honesty, commitment, and cooperation are highly expected.',
        ),
      ],
    ),
  ];

  List<Widget> _lowEngagementBody() => [
    _BodyPara(
      spans: [
        const TextSpan(
          text:
              'This letter is issued to formally remind you regarding the low level of daily activity and engagement observed in relation to your assigned responsibilities.',
        ),
      ],
    ),
    const SizedBox(height: 10),
    _BodyPara(
      spans: [
        const TextSpan(
          text:
              'Consistent daily engagement is essential for achieving Branch objectives, serving customers, mobilizing resources, developing business, and achieving assigned targets.',
        ),
      ],
    ),
    const SizedBox(height: 10),
    _BodyPara(
      spans: [
        const TextSpan(
          text:
              'Your level of daily activity has remained below the expected standard. You are therefore reminded to:',
        ),
      ],
    ),
    const SizedBox(height: 8),
    _NumberedItem(
      1,
      'Increase your daily productive activities and customer engagement;',
    ),
    _NumberedItem(
      2,
      'Strengthen customer follow-up and identify new business opportunities;',
    ),
    _NumberedItem(
      3,
      'Actively work on Digital Channel (DC) acquisition, activation, and utilization;',
    ),
    _NumberedItem(
      4,
      'Strengthen deposit and resource mobilization activities; and',
    ),
    _NumberedItem(
      5,
      'Maintain consistent daily performance and timely reporting.',
    ),
    const SizedBox(height: 10),
    _BodyPara(
      spans: [
        const TextSpan(
          text:
              'Your daily activity and performance will be closely monitored. You are expected to demonstrate immediate and sustained improvement and make effective use of each working day.',
        ),
      ],
    ),
    const SizedBox(height: 10),
    _BodyPara(
      spans: [
        _bold(
          'Your immediate attention, commitment, and cooperation are highly expected.',
        ),
      ],
    ),
  ];

  static TextSpan _bold(String text) => TextSpan(
    text: text,
    style: const TextStyle(fontWeight: FontWeight.bold),
  );
}

/// Official Awash Bank logo widget — top-right aligned, correct aspect ratio, no distortion.
/// Size increased by 30% proportionally (original 337×121 → 438×157).
class _AwashBankLogoWidget extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 438,
      height: 157,
      child: Image.asset(
        'assets/images/FBA53F37-6FC6-4BFB-AD5B-8C1E7017227C-1786557022560.jpg',
        fit: BoxFit.contain,
        alignment: Alignment.centerRight,
        filterQuality: FilterQuality.high,
        semanticLabel: 'Awash Bank official letterhead logo',
      ),
    );
  }
}

/// Universal approval block: stamp + signature + manager name/designation
class _ApprovalBlock extends StatelessWidget {
  final String managerName;
  final String branchShort;
  final Uint8List? signatureBytes;

  const _ApprovalBlock({
    required this.managerName,
    required this.branchShort,
    this.signatureBytes,
  });

  @override
  Widget build(BuildContext context) {
    const double stampW = 110.0;
    const double stampH = 110.0;
    const double sigW = 150.0;
    const double sigH = 70.0;
    const double overlapX = 30.0;
    const double rowW = stampW + sigW - overlapX;
    const double sigOffsetY = stampH * 0.30;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: rowW,
          height: stampH + sigH * 0.5,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                left: 0,
                top: 0,
                child: SizedBox(
                  width: stampW,
                  height: stampH,
                  child: Image.asset(
                    'assets/images/804E5BE2-C11C-4951-A960-378171D8FBA3-1786560276235.jpg',
                    fit: BoxFit.contain,
                    alignment: Alignment.centerLeft,
                    semanticLabel: 'Official Awash Bank stamp',
                  ),
                ),
              ),
              if (signatureBytes != null)
                Positioned(
                  left: stampW - overlapX,
                  top: sigOffsetY,
                  child: SizedBox(
                    width: sigW,
                    height: sigH,
                    child: Image.memory(
                      signatureBytes!,
                      fit: BoxFit.contain,
                      alignment: Alignment.centerLeft,
                      filterQuality: FilterQuality.high,
                      isAntiAlias: true,
                      semanticLabel: 'Branch Manager digital signature',
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 2),
        Text(
          managerName.isNotEmpty ? managerName : 'Branch Manager',
          style: GoogleFonts.tinos(
            fontSize: 12,
            fontWeight: FontWeight.bold,
            color: const Color(0xFF1A1A1A),
          ),
        ),
        Text(
          'Manager, ${branchShort.isNotEmpty ? branchShort : 'Branch'} Branch',
          style: GoogleFonts.tinos(
            fontSize: 11.5,
            color: const Color(0xFF1A1A1A),
          ),
        ),
        Text(
          'Awash Bank',
          style: GoogleFonts.tinos(
            fontSize: 11.5,
            color: const Color(0xFF1A1A1A),
          ),
        ),
      ],
    );
  }
}

/// Branch manager contact footer — displayed at the bottom of every letter.
class _ManagerContactFooter extends StatelessWidget {
  final String address;
  final String phone;
  final String email;

  const _ManagerContactFooter({
    required this.address,
    required this.phone,
    required this.email,
  });

  @override
  Widget build(BuildContext context) {
    final items = <Widget>[];
    if (address.isNotEmpty) {
      items.add(_footerRow(Icons.location_on_outlined, address));
    }
    if (phone.isNotEmpty) {
      items.add(_footerRow(Icons.phone_outlined, phone));
    }
    if (email.isNotEmpty) {
      items.add(_footerRow(Icons.email_outlined, email));
    }
    if (items.isEmpty) return const SizedBox.shrink();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(color: const Color(0xFF1A1A1A), width: 0.8),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: items,
      ),
    );
  }

  Widget _footerRow(IconData icon, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 10, color: const Color(0xFF555555)),
          const SizedBox(width: 4),
          Expanded(
            child: Text(
              text,
              style: GoogleFonts.tinos(
                fontSize: 10,
                color: const Color(0xFF555555),
                height: 1.4,
              ),
              overflow: TextOverflow.ellipsis,
              maxLines: 2,
            ),
          ),
        ],
      ),
    );
  }
}

class _FieldRow extends StatelessWidget {
  final String label;
  final String value;
  const _FieldRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    const double minUnderlineWidth = 80.0;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Text(
          label,
          style: GoogleFonts.tinos(
            fontSize: 12,
            fontWeight: FontWeight.bold,
            color: const Color(0xFF1A1A1A),
          ),
        ),
        const SizedBox(width: 6),
        ConstrainedBox(
          constraints: const BoxConstraints(minWidth: minUnderlineWidth),
          child: IntrinsicWidth(
            child: Container(
              decoration: const BoxDecoration(
                border: Border(
                  bottom: BorderSide(color: Color(0xFF1A1A1A), width: 0.8),
                ),
              ),
              padding: const EdgeInsets.only(bottom: 2),
              child: Text(
                value.isNotEmpty ? value : ' ',
                style: GoogleFonts.tinos(
                  fontSize: 12,
                  color: const Color(0xFF1A1A1A),
                ),
                softWrap: false,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _SubjectLine extends StatelessWidget {
  final String text;
  const _SubjectLine({required this.text});

  @override
  Widget build(BuildContext context) {
    final colonIdx = text.indexOf(': ');
    final prefix = colonIdx >= 0 ? text.substring(0, colonIdx + 2) : '';
    final rest = colonIdx >= 0 ? text.substring(colonIdx + 2) : text;
    return RichText(
      text: TextSpan(
        style: GoogleFonts.tinos(fontSize: 12, color: const Color(0xFF1A1A1A)),
        children: [
          TextSpan(
            text: prefix,
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          TextSpan(
            text: rest,
            style: const TextStyle(
              fontWeight: FontWeight.bold,
              decoration: TextDecoration.underline,
            ),
          ),
        ],
      ),
    );
  }
}

class _BodyPara extends StatelessWidget {
  final List<InlineSpan> spans;
  const _BodyPara({required this.spans});

  @override
  Widget build(BuildContext context) {
    return RichText(
      textAlign: TextAlign.justify,
      text: TextSpan(
        style: GoogleFonts.tinos(
          fontSize: 11.5,
          color: const Color(0xFF1A1A1A),
          height: 1.55,
        ),
        children: spans,
      ),
    );
  }
}

class _NumberedItem extends StatelessWidget {
  final int number;
  final String text;
  const _NumberedItem(this.number, this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4, left: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$number.  ',
            style: GoogleFonts.tinos(
              fontSize: 11.5,
              fontWeight: FontWeight.bold,
              color: const Color(0xFF1A1A1A),
            ),
          ),
          Expanded(
            child: Text(
              text,
              style: GoogleFonts.tinos(
                fontSize: 11.5,
                fontWeight: FontWeight.bold,
                color: const Color(0xFF1A1A1A),
                height: 1.5,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// Legacy compatibility exports
class LetterMetaRow extends StatelessWidget {
  final String label;
  final String value;
  const LetterMetaRow({super.key, required this.label, required this.value});

  @override
  Widget build(BuildContext context) =>
      _FieldRow(label: '$label:', value: value);
}

class LetterBodyPara extends StatelessWidget {
  final String text;
  const LetterBodyPara(this.text, {super.key});

  @override
  Widget build(BuildContext context) =>
      _BodyPara(spans: [TextSpan(text: text)]);
}

class LetterNumberedItem extends StatelessWidget {
  final int number;
  final String text;
  const LetterNumberedItem(this.number, this.text, {super.key});

  @override
  Widget build(BuildContext context) => _NumberedItem(number, text);
}
