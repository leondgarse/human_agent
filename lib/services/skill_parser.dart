import 'package:yaml/yaml.dart';

import '../models/skill.dart';

class SkillFormatException implements Exception {
  final String message;

  /// 1-based line number in the source file, if known.
  final int? line;

  const SkillFormatException(this.message, [this.line]);

  @override
  String toString() => line == null ? message : 'Line $line: $message';
}

/// Parses the skill Markdown format described in `skills/README.md`.
class SkillParser {
  const SkillParser();

  static const _kindAliases = {
    'learn': StepKind.learn,
    'read': StepKind.learn,
    'tip': StepKind.learn,
    '学习': StepKind.learn,
    'quiz': StepKind.quiz,
    'question': StepKind.quiz,
    '测验': StepKind.quiz,
    'drill': StepKind.drill,
    'practice': StepKind.drill,
    'exercise': StepKind.drill,
    '练习': StepKind.drill,
  };

  static const _palette = [
    0x0EA5E9, 0xF97316, 0x8B5CF6, 0x10B981, 0xEC4899, 0xEAB308, 0x6366F1,
  ];

  Skill parse(String source) {
    final text = source.replaceAll('\r\n', '\n');
    final fm = RegExp(r'^\s*---\n([\s\S]*?)\n---[ \t]*(?:\n|$)').firstMatch(text);
    if (fm == null) {
      throw const SkillFormatException(
          'Missing YAML frontmatter (the file must start with ---).', 1);
    }
    final YamlMap meta;
    try {
      final y = loadYaml(fm.group(1)!);
      if (y is! YamlMap) throw const FormatException();
      meta = y;
    } catch (_) {
      throw const SkillFormatException('Frontmatter is not valid YAML.', 2);
    }

    final id = meta['id']?.toString().trim() ?? '';
    if (!RegExp(r'^[a-z0-9][a-z0-9_\-]*$').hasMatch(id)) {
      throw const SkillFormatException(
          'Frontmatter needs an `id` using lowercase letters, digits, - or _.',
          2);
    }

    final bodyStartLine = '\n'.allMatches(text.substring(0, fm.end)).length + 1;
    final body = text.substring(fm.end).split('\n');
    final parsed = _parseBody(body, bodyStartLine);

    final name = meta['name']?.toString() ?? parsed.title ?? id;
    final tags = <String>[
      if (meta['tags'] is YamlList)
        for (final t in meta['tags'] as YamlList) t.toString(),
    ];

    if (parsed.units.isEmpty ||
        parsed.units.every((u) => u.lessons.isEmpty)) {
      throw const SkillFormatException(
          'A skill needs at least one lesson (a `### Lesson title` heading).');
    }

    return Skill(
      id: id,
      name: name,
      description: meta['description']?.toString() ?? _firstSentence(parsed.intro),
      version: int.tryParse(meta['version']?.toString() ?? '') ?? 1,
      author: meta['author']?.toString(),
      icon: meta['icon']?.toString() ?? '⭐',
      color: _parseColor(meta['color']?.toString()) ??
          _palette[id.codeUnits.fold(0, (a, b) => a + b) % _palette.length],
      level: meta['level']?.toString(),
      tags: tags,
      intro: parsed.intro,
      units: parsed.units,
      source: source,
    );
  }

  // ── Body ───────────────────────────────────────────────────────────────────

  _Body _parseBody(List<String> lines, int firstLine) {
    String? title;
    final intro = <String>[];
    final units = <_UnitBuilder>[];
    _LessonBuilder? lesson;
    _StepBuilder? step;
    final usedIds = <String>{};
    var inFence = false;

    void closeStep() {
      if (step != null && lesson != null) {
        lesson!.steps.add(step!.build(lesson!.steps.length));
      }
      step = null;
    }

    void closeLesson() {
      closeStep();
      if (lesson != null) {
        // A lesson written as plain text becomes one Learn step.
        if (lesson!.steps.isEmpty) {
          final text = lesson!.preamble.join('\n').trim();
          if (text.isEmpty) {
            throw SkillFormatException(
                'Lesson "${lesson!.title}" has no content.', lesson!.line);
          }
          lesson!.steps.add(LearnStep(index: 0, body: text));
        } else if (lesson!.preamble.join().trim().isNotEmpty) {
          lesson!.steps.insert(
              0, LearnStep(index: 0, body: lesson!.preamble.join('\n').trim()));
          for (var i = 0; i < lesson!.steps.length; i++) {
            lesson!.steps[i] = _reindex(lesson!.steps[i], i);
          }
        }
        units.last.lessons.add(Lesson(
          id: lesson!.id,
          title: lesson!.title,
          unitIndex: units.length - 1,
          steps: List.unmodifiable(lesson!.steps),
        ));
      }
      lesson = null;
    }

    for (var i = 0; i < lines.length; i++) {
      final raw = lines[i];
      final lineNo = firstLine + i;
      if (raw.trimLeft().startsWith('```')) inFence = !inFence;
      final h = inFence ? null : RegExp(r'^(#{1,4})\s+(.*)$').firstMatch(raw);

      if (h == null) {
        if (step != null) {
          step!.lines.add(raw);
        } else if (lesson != null) {
          lesson!.preamble.add(raw);
        } else if (units.isNotEmpty) {
          units.last.description.add(raw);
        } else if (title != null) {
          intro.add(raw);
        }
        continue;
      }

      final level = h.group(1)!.length;
      final text = h.group(2)!.trim();
      switch (level) {
        case 1:
          if (title == null && units.isEmpty) {
            title = text;
          } else {
            throw SkillFormatException(
                'Only one `# Title` heading is allowed.', lineNo);
          }
        case 2:
          closeLesson();
          units.add(_UnitBuilder(text));
        case 3:
          closeLesson();
          if (units.isEmpty) units.add(_UnitBuilder('Basics'));
          final (headTitle, attrs) = _splitAttrs(text, lineNo);
          var id = attrs['id'] ?? _slug(headTitle);
          if (id.isEmpty) id = 'lesson';
          var unique = id;
          for (var n = 2; usedIds.contains(unique); n++) {
            unique = '$id-$n';
          }
          usedIds.add(unique);
          lesson = _LessonBuilder(unique, headTitle, lineNo);
        case 4:
          if (lesson == null) {
            throw SkillFormatException(
                'Step "$text" must be inside a lesson (### heading).', lineNo);
          }
          closeStep();
          final (head, attrs) = _splitAttrs(text, lineNo);
          final colon = head.indexOf(RegExp(r'[:：]'));
          final kindWord =
              (colon < 0 ? head : head.substring(0, colon)).trim().toLowerCase();
          final kind = _kindAliases[kindWord];
          if (kind == null) {
            throw SkillFormatException(
                'Unknown step type "$kindWord". Use Learn, Quiz or Drill.',
                lineNo);
          }
          final stepTitle =
              colon < 0 ? null : head.substring(colon + 1).trim();
          step = _StepBuilder(kind, stepTitle?.isEmpty == true ? null : stepTitle,
              attrs, lineNo);
      }
    }
    if (inFence) {
      throw const SkillFormatException('Unclosed ``` code block.');
    }
    closeLesson();

    return _Body(
      title: title,
      intro: intro.join('\n').trim(),
      units: [
        for (final u in units)
          if (u.lessons.isNotEmpty)
            SkillUnit(
              title: u.title,
              description: u.description.join('\n').trim(),
              lessons: List.unmodifiable(u.lessons),
            ),
      ],
    );
  }

  static SkillStep _reindex(SkillStep s, int i) => switch (s) {
        LearnStep() => LearnStep(index: i, title: s.title, body: s.body),
        QuizStep() => QuizStep(
            index: i,
            title: s.title,
            question: s.question,
            options: s.options,
            correctIndex: s.correctIndex,
            explanation: s.explanation),
        DrillStep() => DrillStep(
            index: i,
            title: s.title,
            body: s.body,
            reps: s.reps,
            sets: s.sets,
            time: s.time),
      };

  /// Splits `Title {a:1, b:2}` into ("Title", {a: 1, b: 2}).
  static (String, Map<String, String>) _splitAttrs(String text, int line) {
    final m = RegExp(r'\{([^{}]*)\}\s*$').firstMatch(text);
    if (m == null) return (text, const {});
    final attrs = <String, String>{};
    for (final part in m.group(1)!.split(',')) {
      if (part.trim().isEmpty) continue;
      final kv = part.split(':');
      if (kv.length != 2) {
        throw SkillFormatException(
            'Bad attribute "${part.trim()}"; expected key: value.', line);
      }
      attrs[kv[0].trim().toLowerCase()] = kv[1].trim();
    }
    return (text.substring(0, m.start).trim(), attrs);
  }

  static String _slug(String s) => s
      .toLowerCase()
      .replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), '-')
      .replaceAll(RegExp(r'^-+|-+$'), '');

  static int? _parseColor(String? s) {
    if (s == null) return null;
    final m = RegExp(r'^#?([0-9a-fA-F]{6})$').firstMatch(s.trim());
    return m == null ? null : int.parse(m.group(1)!, radix: 16);
  }

  static String _firstSentence(String md) {
    final plain = md.split('\n').firstWhere((l) => l.trim().isNotEmpty,
        orElse: () => '');
    return plain.trim();
  }

  /// "30s", "2m", "1m30s", "90" (seconds).
  static Duration? parseDuration(String? s) {
    if (s == null) return null;
    final t = s.trim().toLowerCase();
    if (RegExp(r'^\d+$').hasMatch(t)) return Duration(seconds: int.parse(t));
    final m = RegExp(r'^(?:(\d+)\s*m(?:in)?)?\s*(?:(\d+)\s*s(?:ec)?)?$')
        .firstMatch(t);
    if (m == null || (m.group(1) == null && m.group(2) == null)) return null;
    return Duration(
        minutes: int.parse(m.group(1) ?? '0'),
        seconds: int.parse(m.group(2) ?? '0'));
  }
}

class _Body {
  final String? title;
  final String intro;
  final List<SkillUnit> units;
  const _Body({required this.title, required this.intro, required this.units});
}

class _UnitBuilder {
  final String title;
  final description = <String>[];
  final lessons = <Lesson>[];
  _UnitBuilder(this.title);
}

class _LessonBuilder {
  final String id;
  final String title;
  final int line;
  final preamble = <String>[];
  final steps = <SkillStep>[];
  _LessonBuilder(this.id, this.title, this.line);
}

class _StepBuilder {
  final StepKind kind;
  final String? title;
  final Map<String, String> attrs;
  final int line;
  final lines = <String>[];

  _StepBuilder(this.kind, this.title, this.attrs, this.line);

  SkillStep build(int index) {
    final text = lines.join('\n').trim();
    switch (kind) {
      case StepKind.learn:
        if (text.isEmpty) {
          throw SkillFormatException('Learn step is empty.', line);
        }
        return LearnStep(index: index, title: title, body: text);
      case StepKind.drill:
        if (text.isEmpty && title == null) {
          throw SkillFormatException('Drill step needs a title or text.', line);
        }
        int? intAttr(String k) {
          if (!attrs.containsKey(k)) return null;
          final v = int.tryParse(attrs[k]!);
          if (v == null || v <= 0) {
            throw SkillFormatException(
                '`$k` must be a positive whole number.', line);
          }
          return v;
        }
        Duration? time;
        if (attrs.containsKey('time')) {
          time = SkillParser.parseDuration(attrs['time']);
          if (time == null || time == Duration.zero) {
            throw SkillFormatException(
                '`time` must look like 30s, 2m or 1m30s.', line);
          }
        }
        return DrillStep(
          index: index,
          title: title,
          body: text,
          reps: intAttr('reps'),
          sets: intAttr('sets'),
          time: time,
        );
      case StepKind.quiz:
        final question = <String>[];
        final explanation = <String>[];
        final options = <String>[];
        var correct = <int>[];
        final opt = RegExp(r'^\s*[-*]\s+\[([ xX])\]\s+(.*)$');
        for (final l in lines) {
          final m = opt.firstMatch(l);
          if (m != null) {
            if (m.group(1)!.toLowerCase() == 'x') correct.add(options.length);
            options.add(m.group(2)!.trim());
          } else if (l.trimLeft().startsWith('>')) {
            explanation.add(l.trimLeft().substring(1).trim());
          } else if (options.isEmpty) {
            question.add(l);
          }
        }
        if (question.join().trim().isEmpty) {
          throw SkillFormatException('Quiz needs a question.', line);
        }
        if (options.length < 2) {
          throw SkillFormatException(
              'Quiz needs at least two `- [ ]` options.', line);
        }
        if (correct.length != 1) {
          throw SkillFormatException(
              'Quiz needs exactly one correct option marked `- [x]`.', line);
        }
        return QuizStep(
          index: index,
          title: title,
          question: question.join('\n').trim(),
          options: List.unmodifiable(options),
          correctIndex: correct.single,
          explanation:
              explanation.isEmpty ? null : explanation.join(' ').trim(),
        );
    }
  }
}
