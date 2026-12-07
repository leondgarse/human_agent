import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_agent_protocol/models/skill.dart';
import 'package:human_agent_protocol/services/skill_parser.dart';
import 'package:human_agent_protocol/state/app_state.dart';
import 'package:human_agent_protocol/state/progress.dart';
import 'package:human_agent_protocol/ui/media.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _skill = '''---
id: plan
metrics:
  - {id: distance, label: Distance, unit: m, better: higher}
  - {id: t100, label: 100 m time, type: duration, better: lower}
  - {id: feel}
---

# Plan

## Basics

### Warm up
Text before steps.
▶ [Intro clip](https://youtu.be/abcDEF12345?t=1m5s) {to: 1:30}

#### Drill: Swim {reps: 4, log: distance}
Swim it.
▶ [Demo](https://www.youtube.com/watch?v=XYZ&t=34s)
▶ [Second](https://example.com/clip.mp4)

### Second lesson
Plain.

## Routines

Ignored text.

### Daily stretch {every: day}
Stretch for five minutes.

### Pool day {every: week, times: 3, after: second-lesson, log: distance t100}
Summary of the session.

#### Drill: Lengths {reps: 8, log: distance}
Swim lengths.

#### Learn
Rest.
''';

Skill _parse([String s = _skill]) => const SkillParser().parse(s);

void main() {
  group('parser', () {
    test('videos are pulled out of step text', () {
      final s = _parse();
      final lesson = s.lessons.first;
      // The preamble with a video becomes a leading Learn step.
      final intro = lesson.steps.first as LearnStep;
      expect(intro.body, 'Text before steps.');
      final v = intro.videos.single;
      expect(v.caption, 'Intro clip');
      expect(v.youtubeId, 'abcDEF12345');
      expect(v.start, const Duration(minutes: 1, seconds: 5));
      expect(v.end, const Duration(minutes: 1, seconds: 30));
      expect(v.rangeLabel, '1:05 – 1:30');
      expect(v.playUrl, 'https://www.youtube.com/watch?v=abcDEF12345&t=65s');

      final drill = lesson.steps[1] as DrillStep;
      expect(drill.body, 'Swim it.');
      expect(drill.logMetric, 'distance');
      expect(drill.videos.map((v) => v.caption), ['Demo', 'Second']);
      expect(drill.videos[0].start, const Duration(seconds: 34));
      expect(drill.videos[1].youtubeId, isNull);
      expect(drill.videos[1].playUrl, 'https://example.com/clip.mp4');
      expect(s.videoCount, 3);
    });

    test('a video line inside a code block stays text', () {
      final s = _parse(_skill.replaceFirst('Swim it.',
          'Swim it.\n```\n▶ [x](https://youtu.be/a)\n```'));
      final drill = s.lessons.first.steps[1] as DrillStep;
      expect(drill.videos.length, 2);
      expect(drill.body, contains('▶ [x]'));
    });

    test('metrics', () {
      final m = _parse().metrics;
      expect(m.map((x) => x.id), ['distance', 't100', 'feel']);
      expect(m[0].format(400), '400 m');
      expect(m[1].type, MetricType.duration);
      expect(m[1].format(95), '1:35');
      expect(m[1].isBetter(90, 95), isTrue);
      expect(m[2].label, 'feel');
      expect(m[2].better, isNull);
    });

    test('routines', () {
      final s = _parse();
      expect(s.units.single.title, 'Basics',
          reason: 'the Routines section is not a unit');
      expect(s.routines.map((r) => r.id), ['daily-stretch', 'pool-day']);

      final daily = s.routines[0];
      expect((daily.period, daily.times, daily.scheduleLabel),
          (RoutinePeriod.day, 1, 'Daily'));
      expect(daily.summary, 'Stretch for five minutes.');
      expect(daily.steps, isEmpty);

      final pool = s.routines[1];
      expect((pool.period, pool.times, pool.scheduleLabel),
          (RoutinePeriod.week, 3, '3× a week'));
      expect(pool.afterLessonId, 'second-lesson');
      expect(pool.logMetrics, ['distance', 't100']);
      expect(pool.summary, 'Summary of the session.');
      expect(pool.steps.map((x) => x.kind), [StepKind.drill, StepKind.learn]);
    });

    void bad(String from, String to, String message) {
      expect(
          () => _parse(_skill.replaceFirst(from, to)),
          throwsA(isA<SkillFormatException>()
              .having((e) => e.message, 'message', contains(message))));
    }

    test('errors', () {
      bad('after: second-lesson', 'after: nope', '`after: nope`');
      bad('log: distance t100', 'log: distance speed', '`log: speed`');
      bad('{reps: 4, log: distance}', '{reps: 4, log: pace}', '`log: pace`');
      bad('every: day', 'every: month', '`every: month`');
      bad('times: 3', 'times: 0', '`times`');
      bad('#### Learn\nRest.', '#### Learn {reps: 3}\nRest.', 'Unknown option `reps`');
      bad('{id: feel}', '{id: feel, type: colour}', 'type "colour"');
      bad('{id: feel}', '{id: distance}', 'declared twice');
      bad('(https://youtu.be/abcDEF12345?t=1m5s) {to: 1:30}',
          '(https://youtu.be/abcDEF12345?t=1m5s) {to: 0:30}', 'after its start');
      bad('(https://example.com/clip.mp4)', '(clip.mp4)', 'not a web address');
    });

    test('attribute values may contain colons', () {
      final s = _parse();
      expect(s.lessons.first.steps.first.videos.single.end!.inSeconds, 90);
    });

    test('the swimming skill uses the new features', () {
      final s = _parse(File('skills/freestyle_swimming.md').readAsStringSync());
      expect(s.videoCount, greaterThan(30));
      expect(s.metrics.map((m) => m.id), containsAll(['distance', 'strokes', 't100']));
      expect(s.routines.where((r) => r.period == RoutinePeriod.day), isNotEmpty);
      expect(s.routines.where((r) => r.period == RoutinePeriod.week), isNotEmpty);
    });
  });

  group('metric input', () {
    const dur = Metric(id: 't', label: 'T', type: MetricType.duration);
    const num = Metric(id: 'n', label: 'N', unit: 'm');
    test('durations', () {
      expect(parseMetricInput(dur, '1:45'), 105);
      expect(parseMetricInput(dur, '45'), 45 * 60, reason: 'plain = minutes');
      expect(parseMetricInput(dur, '1m30s'), 90);
      expect(parseMetricInput(dur, 'abc'), isNull);
      expect(metricInputText(dur, 105), '1:45');
    });
    test('numbers', () {
      expect(parseMetricInput(num, '12,5'), 12.5);
      expect(parseMetricInput(num, ''), isNull);
      expect(metricInputText(num, 400), '400');
    });
  });

  group('progress', () {
    final s = _parse();
    final daily = s.routines[0], pool = s.routines[1];
    LogEntry log(String day, Routine r, [Map<String, double> v = const {}]) =>
        LogEntry(id: '$day${r.id}', skillId: s.id, day: day, routineId: r.id, values: v);

    test('weekStart is Monday', () {
      expect(weekStart('2026-01-10'), '2026-01-05'); // Saturday
      expect(weekStart('2026-01-05'), '2026-01-05'); // Monday
      expect(weekStart('2026-01-04'), '2025-12-29'); // Sunday
    });

    test('routine counts reset each day / week', () {
      final data = AppData(logs: [
        log('2026-01-04', pool), // previous week
        log('2026-01-05', pool),
        log('2026-01-07', pool),
        log('2026-01-09', daily),
        log('2026-01-10', daily),
      ]);
      expect(data.routineCount(s.id, pool, '2026-01-10'), 2);
      expect(data.routineCount(s.id, daily, '2026-01-10'), 1);
      expect(data.routineCount(s.id, daily, '2026-01-11'), 0);
      expect(data.routineCount(s.id, pool, '2026-01-12'), 0); // new week
    });

    test('statuses: locked until the lesson is done, due first', () {
      var data = AppData(logs: [log('2026-01-10', daily)]);
      var st = routineStatuses(data, [s], '2026-01-10');
      expect(st.map((x) => (x.routine.id, x.due, x.unlocked)), [
        ('daily-stretch', false, true),
        ('pool-day', false, false),
      ]);
      data = data.copyWith(completedLessons: {
        s.id: {'second-lesson'},
      });
      st = routineStatuses(data, [s], '2026-01-10');
      expect(st.first.routine.id, 'pool-day');
      expect(st.first.due, isTrue);
    });

    test('best and latest', () {
      final m = s.metrics;
      final data = AppData(logs: [
        log('2026-01-05', pool, {'distance': 400, 't100': 130}),
        log('2026-01-07', pool, {'distance': 300, 't100': 120}),
        log('2026-01-09', pool, {'feel': 6}),
      ]);
      expect(data.best(s.id, m[0]), 400);
      expect(data.best(s.id, m[1]), 120);
      expect(data.best(s.id, m[2]), isNull, reason: 'no direction');
      expect(data.latest(s.id, 'distance'), 300);
      expect(data.latest(s.id, 'nope'), isNull);
    });

    test('logs survive JSON', () {
      final data = AppData(logs: [
        const LogEntry(
            id: '1',
            skillId: 'plan',
            day: '2026-01-05',
            routineId: 'pool-day',
            values: {'distance': 400, 't100': 95.5},
            note: 'felt good'),
        const LogEntry(id: '2', skillId: 'plan', day: '2026-01-06', lessonId: 'x'),
      ]);
      final back = AppData.fromJsonString(data.toJsonString()).logs;
      expect(back.length, 2);
      expect(back[0].values, {'distance': 400.0, 't100': 95.5});
      expect((back[0].routineId, back[0].note), ('pool-day', 'felt good'));
      expect(back[1].lessonId, 'x');
      expect(back[1].values, isEmpty);
    });
  });

  group('AppNotifier.addLog', () {
    late ProviderContainer c;
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      c = ProviderContainer(overrides: [
        clockProvider.overrideWithValue(() => DateTime(2026, 1, 10, 9)),
      ]);
      await c.read(appProvider.future);
    });
    tearDown(() => c.dispose());

    test('XP: routine 10, free session 5, inside a lesson 0', () async {
      final n = c.read(appProvider.notifier);
      expect(await n.addLog(skillId: 'plan', routineId: 'pool-day'), xpPerRoutine);
      expect(await n.addLog(skillId: 'plan', values: {'distance': 100}), xpPerLog);
      expect(await n.addLog(skillId: 'plan', lessonId: 'x', values: {'distance': 50}), 0);
      final data = c.read(appProvider).requireValue;
      expect(data.xpOn('2026-01-10'), xpPerRoutine + xpPerLog);
      expect(data.logs.length, 3);
    });

    test('back-dated entries sort by day; delete removes', () async {
      final n = c.read(appProvider.notifier);
      await n.addLog(skillId: 'plan', note: 'today');
      await n.addLog(skillId: 'plan', note: '  yesterday ', day: '2026-01-09');
      var logs = c.read(appProvider).requireValue.logs;
      expect(logs.map((e) => e.note), ['yesterday', 'today']);
      await n.deleteLog(logs.first.id);
      logs = c.read(appProvider).requireValue.logs;
      expect(logs.map((e) => e.note), ['today']);
    });
  });
}
