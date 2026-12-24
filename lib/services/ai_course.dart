import 'dart:convert';

import '../models/skill.dart';
import 'skill_parser.dart';

/// Prompts for writing or adapting a course in any AI chat app, and reading
/// the answer back. The learner copies text both ways: nothing is sent from
/// here.

/// The skill format, for an AI. Keep in step with `skills/README.md`.
/// [aiFormatExample] is parsed by a test.
const _formatRules = '''
Format rules:
- The file starts with YAML frontmatter between two `---` lines. `id` uses lowercase letters, digits, - or _.
- `# ` is the course title (once), `## ` a unit, `### ` a lesson, `#### ` a step. Don't use these headings for anything else.
- Every step heading is `#### Learn`, `#### Quiz` or `#### Drill`, with an optional title: `#### Drill: Ten slow reps {reps: 10}`.
- A Quiz has a question, 2 to 4 options, exactly one marked `- [x]`, and a `> ` line explaining the answer.
- A Drill is something to physically do. Its only options are `reps`, `sets`, `time` (30s, 2m) and `log` (one metric id).
- `Check: I can …` under a unit heading says what someone can do who can skip that unit.
- `metrics` in the frontmatter is what learners can record. `type` is number or duration, `better` is higher or lower.
- `## Routines` comes last and holds repeated practice, one `### ` per routine, with the options `every` (day or week), `times`, `after` (a lesson id) and `log` (metric ids separated by spaces).
- A lesson id is its title in lowercase with dashes, unless set with `{id: my-lesson}` after the title.
''';

const aiFormatExample = '''
---
id: juggling
name: Juggling
description: From one ball to a steady three-ball cascade.
version: 1
icon: 🤹
color: "#F97316"
level: beginner
tags: [hobby]
metrics:
  - {id: catches, label: Catches in a row, better: higher}
---

# Juggling

Why this is worth learning, and how the course works.

## One and two balls

Check: I can swap two balls between my hands ten times without a drop.

### The basic throw

#### Learn
One idea, in a few short paragraphs. **Bold** the key point.

#### Quiz
How high should each throw go?
- [ ] As high as possible
- [x] About eye level
> A steady, low height gives every ball the same rhythm.

#### Drill: One ball, hand to hand {reps: 20}
Exactly what to do, and what it should look or feel like when it's right.

## Routines

### Daily juggling {every: day, after: the-basic-throw, log: catches}
Five minutes, over a bed so drops don't roll away.

#### Drill: Warm up {time: 1m}
One ball, slow and even.
''';

const _teachingRules = '''
How to teach:
- Go in a logical order. Never ask for something that hasn't been taught yet.
- In lessons you write: one idea each, 3 to 6 short steps, usually with a drill.
- Be concrete: numbers, what it should feel, look or sound like, and how to fix the common mistakes.
- Include safety notes where someone could get hurt.
''';

const _answerRules = '''
Answer with the whole course file and nothing else, inside one code block that starts with ````markdown and ends with ````. Don't shorten it or write "unchanged": anything you leave out is lost.''';

String _section(String title, String body) => '## $title\n${body.trim()}\n';

/// Asks for a version of [skill] that fits [request].
String adaptPrompt(Skill skill, String request, {String? progress}) => [
      'You are an expert teacher. Adapt the course at the end to one learner.\n',
      _section('What is different for this learner', request),
      if (progress != null) _section('Their progress so far', progress),
      _section('How to adapt it', '''
- Change every lesson, quiz, drill, routine, metric and unit check that doesn't fit this learner. Take out what they can't use and add what they need instead.
- If part of the course can't be done their way, say so honestly in the course and teach the closest thing that works.
- Copy lessons that already fit word for word, with the same title and any `{id: …}`. Their progress is kept only for lessons that stay the same, so if a lesson fits apart from a small detail, leave it alone and explain the detail in the unit's introduction.
- Give a lesson you rewrite a title that fits its new content. If a routine's `after` names a lesson you replaced, point it to the new one.
- If you don't know something about their equipment, don't ask: cover the likely options briefly.
- Leave `id`, `version` and `author` in the frontmatter as they are.
- Keep video lines (they start with ▶) only where they still show the right thing. Never add or invent a video link.
- Keep the course's language, unless the learner asks for another.'''),
      _teachingRules,
      _formatRules,
      _answerRules,
      '\n## The course\n````markdown\n${skill.source.trim()}\n````',
    ].join('\n');

/// Asks for a new course.
String createPrompt({
  required String goal,
  String level = '',
  String time = '',
  String setup = '',
}) =>
    [
      'You are an expert teacher. Write a practical course for one learner.\n',
      _section('The learner', [
        'What they want to learn: ${goal.trim()}',
        if (level.trim().isNotEmpty) 'What they can do now: ${level.trim()}',
        if (time.trim().isNotEmpty) 'Time they have: ${time.trim()}',
        if (setup.trim().isNotEmpty)
          'Equipment, place and limits: ${setup.trim()}',
      ].map((l) => '- $l').join('\n')),
      _section('What to write', '''
- 3 to 6 units with 2 to 4 lessons each, from where they are now to the goal.
- A `Check:` line for every unit, something they can test for themselves.
- 1 to 3 metrics that show progress, and routines that fit the time they have.
- No video links or image links: you can't check that they work.
- Write in the language the learner used above. Keep the words Learn, Quiz, Drill, Check and Routines in English.'''),
      _teachingRules,
      _formatRules,
      _section('Example of the format', '````markdown\n$aiFormatExample````'),
      _answerRules,
    ].join('\n');

/// Follow-up for the same chat when the answer can't be read.
String fixPrompt(String problem) => '''
The course app could not read your answer: $problem

Fix that and check the rest against the format rules.
$_answerRules''';

/// Finds the course file in an AI's [reply], which may have a code fence and
/// chat around it. Returns the reply itself if there is no frontmatter, so
/// the parser can explain what is missing.
String extractCourse(String reply) {
  final lines = const LineSplitter().convert(reply);
  for (var i = 0; i < lines.length; i++) {
    if (lines[i].trim() != '---') continue;
    final end = lines.indexWhere((l) => l.trim() == '---', i + 1);
    if (end < 0) break;
    if (!lines.sublist(i + 1, end).any((l) => l.startsWith('id:'))) continue;
    final fence = i == 0
        ? null
        : RegExp(r'^\s*(`{3,}|~{3,})').firstMatch(lines[i - 1])?.group(1);
    var last = lines.length;
    if (fence != null) {
      final close = lines.lastIndexWhere((l) => l.trim() == fence);
      if (close > end) last = close;
    }
    return '${lines.sublist(i, last).join('\n').trim()}\n';
  }
  return reply;
}

final _ownId = RegExp(r'_mine(_\d+)?$');

/// Whether [id] is a course made here, which can be changed in place.
bool isOwnCourse(String id) => _ownId.hasMatch(id);

/// An AI's answer, checked and ready to install.
class AiCourse {
  final Skill skill;

  /// Lessons that are the same as in the original.
  final int unchanged;

  /// Lessons of the original with no lesson of the same id here.
  final int removed;

  /// Videos that aren't in the original, so may not exist.
  final int newVideos;

  const AiCourse(this.skill,
      {this.unchanged = 0, this.removed = 0, this.newVideos = 0});
}

/// Reads an AI's [reply]. The course gets an id of its own ending in `_mine`,
/// so updates from the community never overwrite it; adapting such a course
/// again keeps its id. Throws [SkillFormatException].
AiCourse readAiCourse(String reply,
    {Skill? original, Iterable<String> taken = const []}) {
  const parser = SkillParser();
  final source = extractCourse(reply);
  final parsed = parser.parse(source);

  final String id;
  if (original != null && isOwnCourse(original.id)) {
    id = original.id;
  } else {
    final base =
        '${(original?.id ?? parsed.id).replaceFirst(_ownId, '')}_mine';
    var free = base;
    for (var n = 2; taken.contains(free); n++) {
      free = '${base}_$n';
    }
    id = free;
  }
  final name = original != null &&
          !isOwnCourse(original.id) &&
          parsed.name.trim() == original.name.trim()
      ? '${parsed.name} (mine)'
      : parsed.name;
  final skill = parser.parse(_setMeta(source, {
    'id': id,
    'name': jsonEncode(name),
  }));

  if (original == null) return AiCourse(skill, newVideos: skill.videoCount);
  final known = {for (final v in _videos(original)) v.youtubeId ?? v.url};
  return AiCourse(
    skill,
    unchanged: unchangedLessons(original, skill).length,
    removed:
        original.lessons.where((l) => skill.lessonById(l.id) == null).length,
    newVideos: _videos(skill)
        .where((v) => !known.contains(v.youtubeId ?? v.url))
        .length,
  );
}

Iterable<VideoRef> _videos(Skill s) => [
      for (final l in s.lessons)
        for (final st in l.steps) ...st.videos,
      for (final r in s.routines) ...r.videos,
    ];

/// Sets top-level frontmatter keys. [values] are written as they are.
String _setMeta(String source, Map<String, String> values) {
  final lines = source.split('\n');
  final end = lines.indexWhere((l) => l.trim() == '---', 1);
  final meta = lines
      .sublist(1, end)
      .where((l) => !values.keys.any((k) => l.startsWith('$k:')));
  return [
    lines.first,
    for (final e in values.entries) '${e.key}: ${e.value}',
    ...meta,
    ...lines.sublist(end),
  ].join('\n');
}

/// Ids of lessons whose content is the same in [a] and [b], so progress and
/// practice from one still fit the other.
Set<String> unchangedLessons(Skill a, Skill b) => {
      for (final l in b.lessons)
        if (a.lessonById(l.id) case final old?)
          if (_content(old) == _content(l)) l.id,
    };

/// Everything a lesson teaches, ignoring line breaks and videos.
String _content(Lesson l) => jsonEncode([
      for (final s in l.steps)
        [
          s.kind.name,
          s.title,
          ...switch (s) {
            LearnStep() => [s.body],
            QuizStep() => [
                s.question,
                s.options,
                s.correctIndex,
                s.explanation,
              ],
            DrillStep() => [
                s.body,
                s.reps,
                s.sets,
                s.time?.inSeconds,
                s.logMetric,
              ],
          },
        ],
    ]).replaceAll(RegExp(r'(\\n|\s)+'), ' ');
