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

    final metrics = _parseMetrics(meta['metrics']);

    final bodyStartLine = '\n'.allMatches(text.substring(0, fm.end)).length + 1;
    final body = text.substring(fm.end).split('\n');
    final parsed = _parseBody(body, bodyStartLine, {for (final m in metrics) m.id});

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
      metrics: metrics,
      routines: parsed.routines,
      source: source,
    );
  }

  static List<Metric> _parseMetrics(Object? raw) {
    if (raw == null) return const [];
    if (raw is! YamlList) {
      throw const SkillFormatException(
          '`metrics` must be a list, e.g. `- {id: distance, label: Distance, unit: m}`.',
          2);
    }
    final out = <Metric>[];
    for (final item in raw) {
      if (item is! YamlMap) {
        throw const SkillFormatException(
            'Each metric needs at least an `id`, e.g. `- {id: distance, unit: m}`.',
            2);
      }
      final id = item['id']?.toString() ?? '';
      if (!RegExp(r'^[a-z0-9][a-z0-9_\-]*$').hasMatch(id)) {
        throw SkillFormatException(
            'Metric id "$id" must use lowercase letters, digits, - or _.', 2);
      }
      if (out.any((m) => m.id == id)) {
        throw SkillFormatException('Metric "$id" is declared twice.', 2);
      }
      final type = switch (item['type']?.toString()) {
        null || 'number' => MetricType.number,
        'duration' || 'time' => MetricType.duration,
        final t => throw SkillFormatException(
            'Metric "$id": type "$t" should be number or duration.', 2),
      };
      final better = switch (item['better']?.toString()) {
        null || 'none' => null,
        'higher' || 'more' => Better.higher,
        'lower' || 'less' => Better.lower,
        final b => throw SkillFormatException(
            'Metric "$id": better "$b" should be higher or lower.', 2),
      };
      out.add(Metric(
        id: id,
        label: item['label']?.toString() ?? id,
        unit: item['unit']?.toString(),
        type: type,
        better: better,
      ));
    }
    return List.unmodifiable(out);
  }

  static final _videoLine = RegExp(
      r'^\s*(?:▶️?|video\s*[:：]|视频\s*[:：])\s*\[([^\]]*)\]\((\S+?)\)\s*(\{[^{}]*\})?\s*$',
      caseSensitive: false);

  /// Pulls `▶ [caption](url) {to: 1:20}` lines out of [lines].
  static (List<String>, List<VideoRef>) _extractVideos(
      List<String> lines, int firstLine) {
    final rest = <String>[];
    final videos = <VideoRef>[];
    var inFence = false;
    for (var i = 0; i < lines.length; i++) {
      final l = lines[i];
      if (l.trimLeft().startsWith('```')) inFence = !inFence;
      final m = inFence ? null : _videoLine.firstMatch(l);
      if (m == null) {
        rest.add(l);
        continue;
      }
      final line = firstLine + i;
      final url = m.group(2)!;
      final uri = Uri.tryParse(url);
      if (uri == null || !uri.hasScheme || !uri.scheme.startsWith('http')) {
        throw SkillFormatException('Video link "$url" is not a web address.', line);
      }
      final attrs = m.group(3) == null
          ? const <String, String>{}
          : _splitAttrs('x ${m.group(3)}', line).$2;
      Duration? clock(String key) {
        if (!attrs.containsKey(key)) return null;
        final d = parseClock(attrs[key]);
        if (d == null) {
          throw SkillFormatException(
              '`$key` must look like 1:20, 80 or 1m20s.', line);
        }
        return d;
      }

      final start = clock('from') ??
          parseDuration(uri.queryParameters['t'] ?? uri.queryParameters['start']);
      final end = clock('to');
      if (start != null && end != null && end <= start) {
        throw SkillFormatException('Video `to` must be after its start.', line);
      }
      videos.add(VideoRef(
        url: url,
        caption: m.group(1)!.trim().isEmpty ? 'Video' : m.group(1)!.trim(),
        start: start,
        end: end,
      ));
    }
    return (rest, videos);
  }

  /// `Check: I can …` in a unit's description: skip the unit if you can.
  static final _checkLine =
      RegExp(r'^\s*(?:check|自测)\s*[:：]\s*(\S.*?)\s*$', caseSensitive: false);

  static const _routineWords = {'routine', 'routines', 'training plan', '日常', '训练计划'};

  // ── Body ───────────────────────────────────────────────────────────────────

  _Body _parseBody(List<String> lines, int firstLine, Set<String> metricIds) {
    String? title;
    final intro = <String>[];
    final units = <_UnitBuilder>[];
    final routines = <Routine>[];
    final routineAfter = <(String, int)>[]; // (lesson id, line) to validate
    var inRoutines = false;
    _LessonBuilder? lesson;
    _StepBuilder? step;
    final usedIds = <String>{};
    var inFence = false;

    void closeStep() {
      if (step != null && lesson != null) {
        final built = step!.build(lesson!.steps.length);
        if (built is DrillStep &&
            built.logMetric != null &&
            !metricIds.contains(built.logMetric)) {
          throw SkillFormatException(
              '`log: ${built.logMetric}` is not one of the skill\'s metrics.',
              step!.line);
        }
        lesson!.steps.add(built);
      }
      step = null;
    }

    void closeLesson() {
      closeStep();
      final b = lesson;
      lesson = null;
      if (b == null) return;
      final (preText, preVideos) =
          _extractVideos(b.preamble, b.line + 1);
      final pre = preText.join('\n').trim();

      if (b.routine) {
        final a = b.attrs;
        final period = switch (a['every']?.toLowerCase()) {
          null || 'week' || 'weekly' || '周' || '每周' => RoutinePeriod.week,
          'day' || 'daily' || '天' || '每天' => RoutinePeriod.day,
          final e => throw SkillFormatException(
              '`every: $e` should be day or week.', b.line),
        };
        final times = a.containsKey('times') ? int.tryParse(a['times']!) : 1;
        if (times == null || times < 1 || times > 14) {
          throw SkillFormatException(
              '`times` must be a whole number from 1 to 14.', b.line);
        }
        final log = (a['log'] ?? '')
            .split(RegExp(r'[\s|/]+'))
            .where((x) => x.isNotEmpty)
            .toList();
        for (final m in log) {
          if (!metricIds.contains(m)) {
            throw SkillFormatException(
                '`log: $m` is not one of the skill\'s metrics.', b.line);
          }
        }
        if (a['after'] != null) routineAfter.add((a['after']!, b.line));
        if (pre.isEmpty && b.steps.isEmpty && preVideos.isEmpty) {
          throw SkillFormatException(
              'Routine "${b.title}" has no content.', b.line);
        }
        final steps = b.steps.isEmpty && preVideos.isNotEmpty
            ? [LearnStep(index: 0, body: pre, videos: preVideos)]
            : b.steps;
        routines.add(Routine(
          id: b.id,
          title: b.title,
          period: period,
          times: times,
          afterLessonId: a['after'],
          logMetrics: List.unmodifiable(log),
          summary: b.steps.isEmpty && preVideos.isNotEmpty ? '' : pre,
          steps: List.unmodifiable(steps),
        ));
        return;
      }

      // A lesson written as plain text becomes one Learn step.
      if (b.steps.isEmpty) {
        if (pre.isEmpty) {
          throw SkillFormatException(
              'Lesson "${b.title}" has no content.', b.line);
        }
        b.steps.add(LearnStep(index: 0, body: pre, videos: preVideos));
      } else if (pre.isNotEmpty || preVideos.isNotEmpty) {
        b.steps.insert(0, LearnStep(index: 0, body: pre, videos: preVideos));
        for (var i = 0; i < b.steps.length; i++) {
          b.steps[i] = _reindex(b.steps[i], i);
        }
      }
      units.last.lessons.add(Lesson(
        id: b.id,
        title: b.title,
        unitIndex: units.length - 1,
        steps: List.unmodifiable(b.steps),
      ));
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
        } else if (inRoutines) {
          // Text under `## Routines` before the first routine is ignored.
        } else if (units.isNotEmpty) {
          final check = inFence ? null : _checkLine.firstMatch(raw);
          if (check == null) {
            units.last.description.add(raw);
          } else if (units.last.check != null) {
            throw SkillFormatException(
                'Unit "${units.last.title}" has two `Check:` lines.', lineNo);
          } else {
            units.last.check = check.group(1);
          }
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
          final word = text.split(RegExp(r'[:：]')).first.trim().toLowerCase();
          inRoutines = _routineWords.contains(word);
          if (!inRoutines) units.add(_UnitBuilder(text));
        case 3:
          closeLesson();
          if (!inRoutines && units.isEmpty) units.add(_UnitBuilder('Basics'));
          final (headTitle, attrs) = _splitAttrs(text, lineNo);
          var id = attrs['id'] ?? _slug(headTitle);
          if (id.isEmpty) id = 'lesson';
          var unique = id;
          for (var n = 2; usedIds.contains(unique); n++) {
            unique = '$id-$n';
          }
          usedIds.add(unique);
          lesson = _LessonBuilder(unique, headTitle, lineNo,
              routine: inRoutines, attrs: attrs);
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
          final allowed = switch (kind) {
            StepKind.drill => const {'reps', 'sets', 'time', 'log'},
            _ => const <String>{},
          };
          for (final k in attrs.keys) {
            if (!allowed.contains(k)) {
              throw SkillFormatException(
                  'Unknown option `$k` on a ${kind.name} step.', lineNo);
            }
          }
      }
    }
    if (inFence) {
      throw const SkillFormatException('Unclosed ``` code block.');
    }
    closeLesson();

    final lessonIds = {for (final u in units) ...u.lessons.map((l) => l.id)};
    for (final (id, line) in routineAfter) {
      if (!lessonIds.contains(id)) {
        throw SkillFormatException(
            '`after: $id` does not match any lesson id.', line);
      }
    }

    return _Body(
      title: title,
      routines: List.unmodifiable(routines),
      intro: intro.join('\n').trim(),
      units: [
        for (final u in units)
          if (u.lessons.isNotEmpty)
            SkillUnit(
              title: u.title,
              description: u.description.join('\n').trim(),
              check: u.check,
              lessons: List.unmodifiable(u.lessons),
            ),
      ],
    );
  }

  static SkillStep _reindex(SkillStep s, int i) => switch (s) {
        LearnStep() =>
          LearnStep(index: i, title: s.title, body: s.body, videos: s.videos),
        QuizStep() => QuizStep(
            index: i,
            title: s.title,
            videos: s.videos,
            question: s.question,
            options: s.options,
            correctIndex: s.correctIndex,
            explanation: s.explanation),
        DrillStep() => DrillStep(
            index: i,
            title: s.title,
            videos: s.videos,
            body: s.body,
            reps: s.reps,
            sets: s.sets,
            time: s.time,
            logMetric: s.logMetric),
      };

  /// Splits `Title {a:1, b:2}` into ("Title", {a: 1, b: 2}).
  static (String, Map<String, String>) _splitAttrs(String text, int line) {
    final m = RegExp(r'\{([^{}]*)\}\s*$').firstMatch(text);
    if (m == null) return (text, const {});
    final attrs = <String, String>{};
    for (final part in m.group(1)!.split(',')) {
      if (part.trim().isEmpty) continue;
      final colon = part.indexOf(':');
      if (colon <= 0 || part.substring(colon + 1).trim().isEmpty) {
        throw SkillFormatException(
            'Bad attribute "${part.trim()}"; expected key: value.', line);
      }
      attrs[part.substring(0, colon).trim().toLowerCase()] =
          part.substring(colon + 1).trim();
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

  /// "1:20", "1:02:03", or anything [parseDuration] accepts.
  static Duration? parseClock(String? s) {
    if (s == null) return null;
    final m = RegExp(r'^\s*(?:(\d+):)?(\d{1,2}):(\d{2})\s*$').firstMatch(s);
    if (m != null) {
      return Duration(
          hours: int.parse(m.group(1) ?? '0'),
          minutes: int.parse(m.group(2)!),
          seconds: int.parse(m.group(3)!));
    }
    return parseDuration(s);
  }

  /// "30s", "2m", "1m30s", "1h2m", "90" (seconds).
  static Duration? parseDuration(String? s) {
    if (s == null) return null;
    final t = s.trim().toLowerCase();
    if (RegExp(r'^\d+$').hasMatch(t)) return Duration(seconds: int.parse(t));
    final m = RegExp(
            r'^(?:(\d+)\s*h)?\s*(?:(\d+)\s*m(?:in)?)?\s*(?:(\d+)\s*s(?:ec)?)?$')
        .firstMatch(t);
    if (m == null ||
        (m.group(1) == null && m.group(2) == null && m.group(3) == null)) {
      return null;
    }
    return Duration(
        hours: int.parse(m.group(1) ?? '0'),
        minutes: int.parse(m.group(2) ?? '0'),
        seconds: int.parse(m.group(3) ?? '0'));
  }
}

class _Body {
  final String? title;
  final String intro;
  final List<SkillUnit> units;
  final List<Routine> routines;
  const _Body(
      {required this.title,
      required this.intro,
      required this.units,
      required this.routines});
}

class _UnitBuilder {
  final String title;
  final description = <String>[];
  String? check;
  final lessons = <Lesson>[];
  _UnitBuilder(this.title);
}

class _LessonBuilder {
  final String id;
  final String title;
  final int line;
  final bool routine;
  final Map<String, String> attrs;
  final preamble = <String>[];
  final steps = <SkillStep>[];
  _LessonBuilder(this.id, this.title, this.line,
      {this.routine = false, this.attrs = const {}});
}

class _StepBuilder {
  final StepKind kind;
  final String? title;
  final Map<String, String> attrs;
  final int line;
  final lines = <String>[];

  _StepBuilder(this.kind, this.title, this.attrs, this.line);

  SkillStep build(int index) {
    final (lines, videos) = SkillParser._extractVideos(this.lines, line + 1);
    final text = lines.join('\n').trim();
    switch (kind) {
      case StepKind.learn:
        if (text.isEmpty && videos.isEmpty) {
          throw SkillFormatException('Learn step is empty.', line);
        }
        return LearnStep(index: index, title: title, body: text, videos: videos);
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
          videos: videos,
          body: text,
          reps: intAttr('reps'),
          sets: intAttr('sets'),
          time: time,
          logMetric: attrs['log'],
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
          videos: videos,
          question: question.join('\n').trim(),
          options: List.unmodifiable(options),
          correctIndex: correct.single,
          explanation:
              explanation.isEmpty ? null : explanation.join(' ').trim(),
        );
    }
  }
}
