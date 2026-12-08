/// Application forms brands attach to campaigns, and checks on creators'
/// answers. The rules match public.validate_application_questions and
/// public.clean_application_answers in the database, which has the final
/// say; checking here gives instant feedback in the form.
library;

enum QuestionType {
  shortText('Short answer'),
  longText('Paragraph'),
  singleChoice('One choice'),
  multiChoice('Several choices'),
  number('Number'),
  url('Link'),
  yesNo('Yes / no');

  const QuestionType(this.label);

  final String label;

  String get dbName => switch (this) {
    shortText => 'short_text',
    longText => 'long_text',
    singleChoice => 'single_choice',
    multiChoice => 'multi_choice',
    number => 'number',
    url => 'url',
    yesNo => 'yes_no',
  };

  bool get hasOptions => this == singleChoice || this == multiChoice;

  static QuestionType? fromDb(Object? value) {
    for (final t in values) {
      if (t.dbName == value) return t;
    }
    return null;
  }
}

class ApplicationQuestion {
  const ApplicationQuestion({
    required this.id,
    required this.label,
    required this.type,
    this.required = false,
    this.options = const [],
  });

  final String id;
  final String label;
  final QuestionType type;
  final bool required;

  /// Only for the two choice types.
  final List<String> options;

  static const maxQuestions = 10;

  /// Parses the campaign's stored questions, skipping anything malformed.
  static List<ApplicationQuestion> listFromJson(Object? value) {
    if (value is! List) return const [];
    return [
      for (final q in value)
        if (q is Map && QuestionType.fromDb(q['type']) != null)
          ApplicationQuestion(
            id: '${q['id']}',
            label: '${q['label'] ?? ''}',
            type: QuestionType.fromDb(q['type'])!,
            required: q['required'] == true,
            options: [
              if (q['options'] is List)
                for (final o in q['options'] as List) '$o',
            ],
          ),
    ];
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'label': label.trim(),
    'type': type.dbName,
    'required': required,
    if (type.hasOptions) 'options': [for (final o in options) o.trim()],
  };

  /// Why this question can't be saved, or null.
  String? get problem {
    final l = label.trim().length;
    if (l < 3 || l > 200) return 'Write a question of 3 to 200 characters.';
    if (type.hasOptions) {
      final clean = [for (final o in options) o.trim()];
      if (clean.length < 2 || clean.length > 10) {
        return 'Add 2 to 10 choices.';
      }
      if (clean.any((o) => o.isEmpty || o.length > 80)) {
        return 'Each choice needs 1 to 80 characters.';
      }
      if (clean.map((o) => o.toLowerCase()).toSet().length != clean.length) {
        return 'Choices must be different.';
      }
    }
    return null;
  }

  /// Why [answer] isn't acceptable, or null.
  String? check(Object? answer) {
    final blank =
        answer == null ||
        (answer is String && answer.trim().isEmpty) ||
        (answer is List && answer.isEmpty);
    if (blank) return required ? 'Please answer this question.' : null;
    switch (type) {
      case QuestionType.shortText || QuestionType.longText:
        if (answer is! String) return 'Answer with text.';
        final max = type == QuestionType.shortText ? 200 : 2000;
        return answer.trim().length > max
            ? 'Keep it under $max characters.'
            : null;
      case QuestionType.number:
        return answer is num ? null : 'Enter a number.';
      case QuestionType.url:
        final s = answer is String ? answer.trim() : '';
        final ok = RegExp(
          r'^https://[^\s/]+\.[^\s]+$',
          caseSensitive: false,
        ).hasMatch(s);
        return ok && s.length <= 500 ? null : 'Enter a full https:// link.';
      case QuestionType.yesNo:
        return answer is bool ? null : 'Choose yes or no.';
      case QuestionType.singleChoice:
        return answer is String && options.contains(answer)
            ? null
            : 'Pick one of the choices.';
      case QuestionType.multiChoice:
        return answer is List && answer.every(options.contains)
            ? null
            : 'Pick from the choices.';
    }
  }

  /// A readable version of an answer, for brands.
  String format(Object? answer) => switch (answer) {
    null => '—',
    true => 'Yes',
    false => 'No',
    final List<dynamic> l => l.join(', '),
    _ => '$answer',
  };
}

/// Checks every answer; returns the first problem as "label: problem".
String? checkAnswers(
  List<ApplicationQuestion> questions,
  Map<String, Object?> answers,
) {
  for (final q in questions) {
    final p = q.check(answers[q.id]);
    if (p != null) return '${q.label}: $p';
  }
  return null;
}
