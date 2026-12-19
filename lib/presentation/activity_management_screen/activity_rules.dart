/// Validation rules for a configurable branch activity (stored as JSON in
/// `activity_types.validation_rules`). Mirrors the backend trigger
/// `enforce_custom_activity_rules`.
class ActivityRules {
  final bool required;
  final String inputType; // whole_number | decimal | text | date
  final double? minValue;
  final double? maxValue;
  final List allowedValues;
  final bool allowZero;
  final String duplicatePolicy; // allow | prevent
  final bool remarksRequired;
  final double? remarksThreshold;
  final String errorMessage;
  final String remarksMessage;

  const ActivityRules({
    this.required = false,
    this.inputType = 'whole_number',
    this.minValue,
    this.maxValue,
    this.allowedValues = const [],
    this.allowZero = true,
    this.duplicatePolicy = 'allow',
    this.remarksRequired = false,
    this.remarksThreshold,
    this.errorMessage = '',
    this.remarksMessage = '',
  });

  bool get isNumeric => inputType == 'whole_number' || inputType == 'decimal';

  static bool _isBillerTarget(String activityName) {
    final normalized = activityName.trim().toLowerCase();
    return normalized == 'biller activation' ||
        normalized == 'biller recruitment';
  }

  factory ActivityRules.fromJson(dynamic json) {
    if (json is! Map) return const ActivityRules();

    double? num0(dynamic v) {
      if (v == null) return null;
      if (v is num) return v.toDouble();
      return double.tryParse(v.toString());
    }

    final rawAllowed = json['allowed_values'];
    final parsedAllowed = [];
    if (rawAllowed is Iterable) {
      for (final item in rawAllowed) {
        if (item != null) parsedAllowed.add(item.toString());
      }
    }

    return ActivityRules(
      required: json['required'] == true,
      inputType: (json['input_type'] ?? 'whole_number').toString(),
      minValue: num0(json['min_value']),
      maxValue: num0(json['max_value']),
      allowedValues: parsedAllowed,
      allowZero: json['allow_zero'] != false,
      duplicatePolicy: (json['duplicate_policy'] ?? 'allow').toString(),
      remarksRequired: json['remarks_required'] == true,
      remarksThreshold: num0(json['remarks_threshold']),
      errorMessage: (json['error_message'] ?? '').toString(),
      remarksMessage: (json['remarks_message'] ?? '').toString(),
    );
  }

  Map<String, dynamic> toJson() => {
    'required': required,
    'input_type': inputType,
    'min_value': minValue,
    'max_value': maxValue,
    'allowed_values': allowedValues,
    'allow_zero': allowZero,
    'duplicate_policy': duplicatePolicy,
    'remarks_required': remarksRequired,
    'remarks_threshold': remarksThreshold,
    'error_message': errorMessage,
    'remarks_message': remarksMessage,
  };

  static String _fmt(double v) =>
      v.truncateToDouble() == v ? v.toInt().toString() : v.toString();

  /// Returns an error message, or null when [raw] is valid.
  /// [raw] is the text typed by the employee ('' = empty).
  String? validate(String name, String raw, {String remarks = ''}) {
    final text = raw.trim();
    final custom = errorMessage.trim().isEmpty ? null : errorMessage.trim();
    if (text.isEmpty) {
      return required ? (custom ?? '"$name" is required') : null;
    }

    final effectiveMax =
        maxValue ?? (_isBillerTarget(name) ? 10.0 : null);

    double? val;
    if (isNumeric) {
      val = double.tryParse(text);
      if (val == null) return custom ?? '"$name" must be a number';
      if (inputType == 'whole_number' && val != val.truncateToDouble()) {
        return custom ?? '"$name" must be a whole number';
      }
      if (val == 0 && !allowZero) return custom ?? '"$name" cannot be zero';
      if (minValue != null && val < minValue!) {
        return custom ?? '"$name" must be at least ${_fmt(minValue!)}';
      }
      if (effectiveMax != null && val > effectiveMax) {
        return custom ?? '"$name" must be at most ${_fmt(effectiveMax)}';
      }
    } else if (inputType == 'date' && DateTime.tryParse(text) == null) {
      return custom ?? '"$name" must be a valid date (YYYY-MM-DD)';
    }

    if (allowedValues.isNotEmpty && !allowedValues.contains(text)) {
      return custom ?? '"$name" must be one of: ${allowedValues.join(', ')}';
    }

    if (remarksRequired && remarks.trim().isEmpty) {
      final needs =
          remarksThreshold == null || (val != null && val >= remarksThreshold!);
      if (needs) {
        return remarksMessage.trim().isEmpty
            ? 'Remarks are required for "$name"'
            : remarksMessage.trim();
      }
    }

    return null;
  }
}

/// Where an activity appears. Stored in `activity_types.placements`.
class ActivityPlacements {
  static const List<List<String>> options = [
    ['employee_form', 'Employee Forms'],
    ['daily_report', 'Daily Reports'],
    ['kpi_report', 'KPI Reports'],
    ['dashboard', 'Dashboards'],
    ['export', 'Exports'],
  ];

  static Map<String, bool> parse(dynamic json) {
    final out = {for (final o in options) o[0]: true};
    if (json is Map) {
      for (final k in out.keys.toList()) {
        if (json[k] is bool) out[k] = json[k] as bool;
      }
    }
    return out;
  }
}
