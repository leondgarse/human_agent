import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:human_agent_protocol/services/markdown_parser_service.dart';

void main() {
  final parser = MarkdownParserService();

  const sample = '''---
id: guitar_v1
target_metrics:
  wisdom: 10
  strength: 2
  endurance: 8
tags:
  - Music
  - Practice
---

# Learn Guitar

Basic chords and strumming.
Second line of description.

- [ ] Tune the guitar {points:3}
- [ ] Practice chords {points:10, type:daily, repeat:2, dues:[08:00,20:00]}
  Switch between C, G and D.
  [image:https://example.com/chords.png]
  - [ ] C major {points:2}
  - [ ] G major {points:2, type:once}
- [ ] Jam session {points:15, type:weekly, weekdays:[6,7]}
- [ ] Morning scales {points:5, type:daily, due:07:15}
''';

  group('parseSkillFile', () {
    late final skill = parser.parseSkillFile(sample);

    test('reads frontmatter', () {
      expect(skill.id, 'guitar_v1');
      expect(skill.totalWisdom, 10);
      expect(skill.totalStrength, 2);
      expect(skill.totalEndurance, 8);
      expect(skill.tags, ['Music', 'Practice']);
    });

    test('reads title and joins description lines', () {
      expect(skill.title, 'Learn Guitar');
      expect(skill.description,
          'Basic chords and strumming. Second line of description.');
    });

    test('parses tasks with stable ids', () {
      expect(skill.tasks.map((t) => t.id), [
        'guitar_v1_task_0',
        'guitar_v1_task_1',
        'guitar_v1_task_2',
        'guitar_v1_task_3',
      ]);
    });

    test('defaults to a one-off task', () {
      final t = skill.tasks[0];
      expect(t.title, 'Tune the guitar');
      expect(t.points, 3);
      expect(t.scheduleType, 'once');
      expect(t.repeatCount, 1);
      expect(t.hasRichContent, isFalse);
    });

    test('parses repeat, per-instance dues, description, media, subtasks', () {
      final t = skill.tasks[1];
      expect(t.isDaily, isTrue);
      expect(t.repeatCount, 2);
      expect(t.instanceDueTimes, ['08:00', '20:00']);
      expect(t.instanceDueTime(1), '08:00');
      expect(t.instanceDueTime(2), '20:00');
      expect(t.description, 'Switch between C, G and D.');
      expect(t.mediaUrls, ['image:https://example.com/chords.png']);
      expect(t.subTasks.map((s) => s.title), ['C major', 'G major']);
      expect(t.subTasks[0].id, 'guitar_v1_task_1_sub_0');
      // Subtasks inherit the parent schedule unless set explicitly.
      expect(t.subTasks[0].scheduleType, 'daily');
      expect(t.subTasks[1].scheduleType, 'once');
    });

    test('parses weekdays and single due time', () {
      expect(skill.tasks[2].isWeekly, isTrue);
      expect(skill.tasks[2].weekdays, [6, 7]);
      expect(skill.tasks[3].dueTime, '07:15');
      expect(skill.tasks[3].instanceDueTime(1), '07:15');
    });

    test('instanceKey uses suffix only for multi-instance tasks', () {
      expect(skill.tasks[0].instanceKey(1), 'guitar_v1_task_0');
      expect(skill.tasks[1].instanceKey(2), 'guitar_v1_task_1_inst_2');
    });
  });

  test('infers schedule from legacy skill-level tags', () {
    final skill = parser.parseSkillFile('''---
id: legacy
tags:
  - Daily
---
# Legacy
- [ ] Old task {points:1}
''');
    expect(skill.tasks.single.scheduleType, 'daily');
  });

  test('throws without frontmatter', () {
    expect(() => parser.parseSkillFile('# No frontmatter'), throwsException);
  });

  test('toMarkdown round-trips through the parser', () {
    final original = parser.parseSkillFile(sample);
    final again = parser.parseSkillFile(original.toMarkdown());
    expect(again.id, original.id);
    expect(again.title, original.title);
    expect(again.targetMetrics, original.targetMetrics);
    expect(again.tags, original.tags);
    expect(again.tasks.length, original.tasks.length);
    for (var i = 0; i < original.tasks.length; i++) {
      final a = original.tasks[i], b = again.tasks[i];
      expect(b.title, a.title);
      expect(b.points, a.points);
      expect(b.scheduleType, a.scheduleType);
      expect(b.repeatCount, a.repeatCount);
      expect(b.dueTime, a.dueTime);
      expect(b.instanceDueTimes, a.instanceDueTimes);
      expect(b.weekdays, a.weekdays);
      expect(b.description, a.description);
      expect(b.mediaUrls, a.mediaUrls);
      expect(b.subTasks.length, a.subTasks.length);
    }
  });

  test('every bundled skill in assets/skills parses', () {
    final files = Directory('assets/skills')
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.md'));
    expect(files, isNotEmpty);
    for (final f in files) {
      final skill = parser.parseSkillFile(f.readAsStringSync());
      expect(skill.id, isNot('unknown_profile'), reason: f.path);
      expect(skill.tasks, isNotEmpty, reason: f.path);
    }
  });
}
