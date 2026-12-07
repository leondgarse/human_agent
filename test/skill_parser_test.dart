import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:human_agent_protocol/models/skill.dart';
import 'package:human_agent_protocol/services/skill_index.dart';
import 'package:human_agent_protocol/services/skill_parser.dart';

const _sample = '''---
id: test_skill
name: Test Skill
description: For tests.
version: 3
author: someone
icon: 🧪
color: "#112233"
level: beginner
tags: [a, b]
---

# Test Skill

Intro text.

## Unit one

Unit description.

### First lesson

#### Learn: Idea
Some **markdown**.

```
#### not a heading inside code
```

#### Quiz
Which?
- [ ] No
- [x] Yes
> Because.

#### Drill: Bob {reps: 10, sets: 3}
Do it.

#### Drill {time: 1m30s}
Hold.

### Plain lesson
Just text, no steps.

## 单元二

### 中文 课程 {id: zh}

#### 学习
内容

#### 练习: 漂浮 {time: 20s}
漂
''';

void main() {
  const parser = SkillParser();

  group('parse', () {
    final s = parser.parse(_sample);

    test('frontmatter', () {
      expect(s.id, 'test_skill');
      expect(s.name, 'Test Skill');
      expect(s.version, 3);
      expect(s.author, 'someone');
      expect(s.icon, '🧪');
      expect(s.color, 0x112233);
      expect(s.level, 'beginner');
      expect(s.tags, ['a', 'b']);
      expect(s.intro, 'Intro text.');
    });

    test('units and lessons', () {
      expect(s.units.map((u) => u.title), ['Unit one', '单元二']);
      expect(s.units.first.description, 'Unit description.');
      expect(s.lessons.map((l) => l.id), ['first-lesson', 'plain-lesson', 'zh']);
      expect(s.lessons[2].title, '中文 课程');
      expect(s.lessons[2].unitIndex, 1);
    });

    test('steps', () {
      final steps = s.lessons.first.steps;
      expect(steps.map((x) => x.kind),
          [StepKind.learn, StepKind.quiz, StepKind.drill, StepKind.drill]);
      expect(steps.map((x) => x.index), [0, 1, 2, 3]);

      final learn = steps[0] as LearnStep;
      expect(learn.title, 'Idea');
      expect(learn.body, contains('#### not a heading inside code'));

      final quiz = steps[1] as QuizStep;
      expect(quiz.question, 'Which?');
      expect(quiz.options, ['No', 'Yes']);
      expect(quiz.correctIndex, 1);
      expect(quiz.explanation, 'Because.');

      final drill = steps[2] as DrillStep;
      expect(drill.title, 'Bob');
      expect((drill.reps, drill.sets, drill.time), (10, 3, null));
      expect(drill.targetLabel, '3 × 10 reps');
      expect((steps[3] as DrillStep).time, const Duration(seconds: 90));
      expect((steps[3] as DrillStep).targetLabel, '1:30');
    });

    test('plain-text lesson becomes one learn step', () {
      final l = s.lessons[1];
      expect(l.steps, hasLength(1));
      expect((l.steps.single as LearnStep).body, 'Just text, no steps.');
    });

    test('chinese step aliases', () {
      final l = s.lessons[2];
      expect(l.steps.map((x) => x.kind), [StepKind.learn, StepKind.drill]);
      expect(l.steps[1].title, '漂浮');
    });

    test('counts', () {
      expect(s.drillCount, 3);
      expect(s.lessons.first.practiceSteps, hasLength(3));
    });
  });

  test('lesson preamble before steps becomes a leading learn step', () {
    final s = parser.parse('''---
id: x
---
# X
## U
### L
Intro paragraph.
#### Drill: Go {reps: 2}
Go.
''');
    final steps = s.lessons.single.steps;
    expect(steps.map((x) => x.kind), [StepKind.learn, StepKind.drill]);
    expect(steps.map((x) => x.index), [0, 1]);
  });

  test('duplicate lesson titles get unique ids', () {
    final s = parser.parse('---\nid: x\n---\n# X\n### A\nt\n### A\nt\n');
    expect(s.lessons.map((l) => l.id), ['a', 'a-2']);
    expect(s.units.single.title, 'Basics');
  });

  test('durations', () {
    expect(SkillParser.parseDuration('30s'), const Duration(seconds: 30));
    expect(SkillParser.parseDuration('2m'), const Duration(minutes: 2));
    expect(SkillParser.parseDuration('2 min'), const Duration(minutes: 2));
    expect(SkillParser.parseDuration('45'), const Duration(seconds: 45));
    expect(SkillParser.parseDuration('soon'), isNull);
  });

  group('errors', () {
    void bad(String body, String msg, {String fm = 'id: x'}) {
      expect(
        () => parser.parse('---\n$fm\n---\n# X\n$body'),
        throwsA(isA<SkillFormatException>()
            .having((e) => e.toString(), 'message', contains(msg))),
      );
    }

    test('no frontmatter', () {
      expect(() => parser.parse('# Hi'),
          throwsA(isA<SkillFormatException>()));
    });
    test('bad id', () => bad('### L\nt', 'id', fm: 'id: Bad Id'));
    test('no lessons', () => bad('## Unit only', 'at least one lesson'));
    test('unknown step', () => bad('### L\n#### Dance\nx', 'Unknown step type'));
    test('step outside lesson', () => bad('## U\n#### Learn\nx', 'inside a lesson'));
    test('quiz without answer',
        () => bad('### L\n#### Quiz\nQ?\n- [ ] a\n- [ ] b', 'exactly one correct'));
    test('quiz with one option',
        () => bad('### L\n#### Quiz\nQ?\n- [x] a', 'at least two'));
    test('bad time', () => bad('### L\n#### Drill {time: soon}\nx', '`time`'));
    test('bad reps', () => bad('### L\n#### Drill {reps: 0}\nx', '`reps`'));
    test('reports line numbers', () {
      try {
        parser.parse('---\nid: x\n---\n# X\n### L\n#### Dance\n');
        fail('should throw');
      } on SkillFormatException catch (e) {
        expect(e.line, 6);
      }
    });
  });

  group('registry', () {
    test('every skill in skills/ is valid and index.json is up to date', () {
      final result = buildIndex(Directory('skills'));
      expect(result.errors, isEmpty);
      expect(result.count, greaterThanOrEqualTo(6));
      final onDisk = File('skills/index.json').readAsStringSync();
      for (final e in result.index['skills'] as List) {
        expect(onDisk, contains('"id": "${(e as Map)['id']}"'));
      }
      // Run `dart run tool/build_index.dart --check` for an exact check.
    });
  });
}
