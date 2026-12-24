/// A shareable human skill: a Markdown file with YAML frontmatter, organised
/// as units → lessons → steps (learn / quiz / drill).
///
/// This file is pure Dart (no Flutter imports) so tooling such as
/// `tool/build_index.dart` can use it.
library;

enum StepKind { learn, quiz, drill }

/// A video clip referenced from a step: `▶ [caption](url) {to: 1:20}`.
class VideoRef {
  final String url;
  final String caption;

  /// Where to start, from the URL's `t=` / `start=` parameter.
  final Duration? start;

  /// Where the relevant part ends (optional, informational).
  final Duration? end;

  const VideoRef({
    required this.url,
    required this.caption,
    this.start,
    this.end,
  });

  /// The YouTube video id, if this is a YouTube link.
  String? get youtubeId {
    final u = Uri.tryParse(url);
    if (u == null) return null;
    final host = u.host.replaceFirst('www.', '').replaceFirst('m.', '');
    if (host == 'youtu.be') {
      return u.pathSegments.isEmpty ? null : u.pathSegments.first;
    }
    if (host == 'youtube.com' || host == 'music.youtube.com') {
      if (u.queryParameters['v'] != null) return u.queryParameters['v'];
      final seg = u.pathSegments;
      if (seg.length >= 2 && (seg[0] == 'shorts' || seg[0] == 'embed' || seg[0] == 'live')) {
        return seg[1];
      }
    }
    return null;
  }

  String? get thumbnailUrl {
    final id = youtubeId;
    return id == null ? null : 'https://img.youtube.com/vi/$id/mqdefault.jpg';
  }

  /// URL that opens the video at [start].
  String get playUrl {
    final id = youtubeId;
    if (id == null) return url;
    final t = start?.inSeconds ?? 0;
    return 'https://www.youtube.com/watch?v=$id${t > 0 ? '&t=${t}s' : ''}';
  }

  /// "0:34 – 0:56", "from 2:10", or "".
  String get rangeLabel {
    if (start == null && end == null) return '';
    final a = formatClock(start ?? Duration.zero);
    return end == null ? 'from $a' : '$a – ${formatClock(end!)}';
  }
}

sealed class SkillStep {
  /// Position of this step inside its lesson (0-based).
  final int index;

  /// Optional heading text, e.g. "Bobbing" in `#### Drill: Bobbing`.
  final String? title;

  /// Video clips that show this step.
  final List<VideoRef> videos;

  const SkillStep({required this.index, this.title, this.videos = const []});

  StepKind get kind;
}

class LearnStep extends SkillStep {
  /// Markdown body.
  final String body;

  const LearnStep(
      {required super.index, super.title, super.videos, required this.body});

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
    super.videos,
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

  /// Id of a [Metric] the learner is asked to record after the drill.
  final String? logMetric;

  const DrillStep({
    required super.index,
    super.title,
    super.videos,
    required this.body,
    this.reps,
    this.sets,
    this.time,
    this.logMetric,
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

/// Something the learner records in their training log, declared in the
/// frontmatter under `metrics:`.
class Metric {
  final String id;
  final String label;

  /// Display unit, e.g. "m". Ignored for [MetricType.duration].
  final String? unit;
  final MetricType type;

  /// Which direction is an improvement; null if neither.
  final Better? better;

  const Metric({
    required this.id,
    required this.label,
    this.unit,
    this.type = MetricType.number,
    this.better,
  });

  /// Formats a stored value (seconds for durations).
  String format(double v) {
    if (type == MetricType.duration) {
      return formatClock(Duration(seconds: v.round()));
    }
    final n = v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(1);
    return unit == null ? n : '$n $unit';
  }

  /// True if [a] is better than [b].
  bool isBetter(double a, double b) => switch (better) {
        Better.higher => a > b,
        Better.lower => a < b,
        null => false,
      };
}

enum MetricType { number, duration }

enum Better { higher, lower }

enum RoutinePeriod { day, week }

/// A recurring task (daily or weekly), from the `## Routines` section.
class Routine {
  final String id;
  final String title;
  final RoutinePeriod period;

  /// How many times per [period].
  final int times;

  /// Lesson that unlocks this routine; null if always available.
  final String? afterLessonId;

  /// Metric ids to ask for when the routine is logged.
  final List<String> logMetrics;

  /// Markdown shown above the steps.
  final String summary;

  /// Guided steps (Learn / Drill). May be empty.
  final List<SkillStep> steps;

  const Routine({
    required this.id,
    required this.title,
    required this.period,
    required this.times,
    required this.afterLessonId,
    required this.logMetrics,
    required this.summary,
    required this.steps,
  });

  /// "Daily", "3× a week".
  String get scheduleLabel => switch ((period, times)) {
        (RoutinePeriod.day, 1) => 'Daily',
        (RoutinePeriod.day, final n) => '$n× a day',
        (RoutinePeriod.week, 1) => 'Weekly',
        (RoutinePeriod.week, final n) => '$n× a week',
      };

  Iterable<VideoRef> get videos => steps.expand((s) => s.videos);
}

class SkillUnit {
  final String title;
  final String description;

  /// What someone can do who doesn't need this unit, e.g. "I can swim 25 m
  /// breathing to the side." Null if the author didn't write one.
  final String? check;
  final List<Lesson> lessons;

  const SkillUnit({
    required this.title,
    required this.description,
    this.check,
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

  /// Things the learner can record in the training log.
  final List<Metric> metrics;

  /// Daily / weekly routines.
  final List<Routine> routines;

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
    this.metrics = const [],
    this.routines = const [],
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

  int get videoCount =>
      lessons.fold(0, (n, l) => n + l.steps.fold(0, (m, s) => m + s.videos.length)) +
      routines.fold(0, (n, r) => n + r.videos.length);

  Metric? metricById(String id) {
    for (final m in metrics) {
      if (m.id == id) return m;
    }
    return null;
  }

  Routine? routineById(String id) {
    for (final r in routines) {
      if (r.id == id) return r;
    }
    return null;
  }
}

/// "90s" → "1:30", "30s" → "30s", "2m" → "2 min".
String formatDuration(Duration d) {
  final m = d.inMinutes;
  final s = d.inSeconds % 60;
  if (m == 0) return '${s}s';
  if (s == 0) return '$m min';
  return '$m:${s.toString().padLeft(2, '0')}';
}

/// 34s → "0:34", 1h2m3s → "1:02:03".
String formatClock(Duration d) {
  final h = d.inHours, m = d.inMinutes % 60, s = d.inSeconds % 60;
  final ss = s.toString().padLeft(2, '0');
  return h > 0 ? '$h:${m.toString().padLeft(2, '0')}:$ss' : '$m:$ss';
}

/// Key identifying one practisable step across all skills.
String practiceKey(String skillId, String lessonId, int stepIndex) =>
    '$skillId/$lessonId/$stepIndex';
