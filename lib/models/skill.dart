/// A shareable human skill: a Markdown file with YAML frontmatter, organised
/// as units → lessons → steps (learn / quiz / drill).
///
/// This file is pure Dart (no Flutter imports) so tooling such as
/// `tool/build_index.dart` can use it.
library;

enum StepKind { learn, quiz, drill }

sealed class SkillStep {
  /// Position of this step inside its lesson (0-based).
  final int index;

  /// Optional heading text, e.g. "Bobbing" in `#### Drill: Bobbing`.
  final String? title;

  const SkillStep({required this.index, this.title});

  StepKind get kind;
}

class LearnStep extends SkillStep {
  /// Markdown body.
  final String body;

  const LearnStep({required super.index, super.title, required this.body});

  @override
  StepKind get kind => StepKind.learn;
}

class QuizStep extends SkillStep {
  /// Markdown question text.
  final String question;
  final List<String> options;
  final int correctIndex;
  final String? explanation;

  const QuizStep({
    required super.index,
    super.title,
    required this.question,
    required this.options,
    required this.correctIndex,
    this.explanation,
  });

  @override
  StepKind get kind => StepKind.quiz;
}

class DrillStep extends SkillStep {
  /// Markdown instructions.
  final String body;
  final int? reps;
  final int? sets;
  final Duration? time;

  const DrillStep({
    required super.index,
    super.title,
    required this.body,
    this.reps,
    this.sets,
    this.time,
  });

  @override
  StepKind get kind => StepKind.drill;

  /// Short human summary such as "3 × 10 reps" or "3 × 30s".
  String get targetLabel {
    final parts = <String>[];
    if (reps != null) parts.add('$reps reps');
    if (time != null) parts.add(formatDuration(time!));
    final core = parts.join(' · ');
    if (sets != null && sets! > 1) {
      return core.isEmpty ? '$sets sets' : '$sets × $core';
    }
    return core;
  }
}

class Lesson {
  /// Stable id inside the skill (slug of the title unless set via `{id:...}`).
  final String id;
  final String title;
  final int unitIndex;
  final List<SkillStep> steps;

  const Lesson({
    required this.id,
    required this.title,
    required this.unitIndex,
    required this.steps,
  });

  Iterable<SkillStep> get practiceSteps =>
      steps.where((s) => s is QuizStep || s is DrillStep);
}

class SkillUnit {
  final String title;
  final String description;
  final List<Lesson> lessons;

  const SkillUnit({
    required this.title,
    required this.description,
    required this.lessons,
  });
}

class Skill {
  final String id;
  final String name;
  final String description;
  final int version;
  final String? author;
  final String icon;

  /// 0xRRGGBB
  final int color;
  final String? level;
  final List<String> tags;

  /// Markdown between the `# Title` and the first unit.
  final String intro;
  final List<SkillUnit> units;

  /// The original Markdown this skill was parsed from.
  final String source;

  const Skill({
    required this.id,
    required this.name,
    required this.description,
    required this.version,
    required this.author,
    required this.icon,
    required this.color,
    required this.level,
    required this.tags,
    required this.intro,
    required this.units,
    required this.source,
  });

  List<Lesson> get lessons => [for (final u in units) ...u.lessons];

  Lesson? lessonById(String id) {
    for (final l in lessons) {
      if (l.id == id) return l;
    }
    return null;
  }

  int get drillCount =>
      lessons.fold(0, (n, l) => n + l.steps.whereType<DrillStep>().length);
}

/// "90s" → "1:30", "30s" → "30s", "2m" → "2 min".
String formatDuration(Duration d) {
  final m = d.inMinutes;
  final s = d.inSeconds % 60;
  if (m == 0) return '${s}s';
  if (s == 0) return '$m min';
  return '$m:${s.toString().padLeft(2, '0')}';
}

/// Key identifying one practisable step across all skills.
String practiceKey(String skillId, String lessonId, int stepIndex) =>
    '$skillId/$lessonId/$stepIndex';
