import 'package:flutter_test/flutter_test.dart';
import 'package:human_agent_protocol/services/skill_parser.dart';
import 'package:human_agent_protocol/state/progress.dart';

void main() {
  test('day helpers', () {
    expect(dayKey(DateTime(2026, 3, 5, 23, 59)), '2026-03-05');
    expect(addDays('2026-02-28', 1), '2026-03-01');
    expect(addDays('2026-01-01', -1), '2025-12-31');
  });

  group('ReviewState.rate', () {
    const s = ReviewState(box: 2, due: '2026-01-01');
    test('hard resets to box 0, due tomorrow', () {
      final r = s.rate(Rating.hard, '2026-01-10');
      expect((r.box, r.due, r.reps), (0, '2026-01-11', 1));
    });
    test('ok moves up one box', () {
      final r = s.rate(Rating.ok, '2026-01-10');
      expect((r.box, r.due), (3, '2026-01-18'));
    });
    test('easy moves up two boxes, capped', () {
      expect(s.rate(Rating.easy, '2026-01-10').box, 4);
      const top = ReviewState(box: 5, due: '2026-01-01');
      expect(top.rate(Rating.easy, '2026-01-10').box, 5);
    });
    test('isDue', () {
      expect(s.isDue('2026-01-01'), isTrue);
      expect(s.isDue('2025-12-31'), isFalse);
    });
  });

  group('streaks', () {
    AppData xp(List<String> days) =>
        AppData(xpByDay: {for (final d in days) d: 10});

    test('counts back from today', () {
      expect(xp(['2026-01-08', '2026-01-09', '2026-01-10']).streak('2026-01-10'), 3);
    });
    test('still alive if only yesterday is done', () {
      expect(xp(['2026-01-08', '2026-01-09']).streak('2026-01-10'), 2);
    });
    test('broken by a gap', () {
      expect(xp(['2026-01-07', '2026-01-10']).streak('2026-01-10'), 1);
      expect(xp(['2026-01-07']).streak('2026-01-10'), 0);
    });
    test('longest streak', () {
      expect(
          xp(['2026-01-01', '2026-01-02', '2026-01-03', '2026-01-05', '2026-01-06'])
              .longestStreak,
          3);
      expect(const AppData().longestStreak, 0);
    });
  });

  test('JSON round trip', () {
    final d = AppData(
      installed: {'a': 'md'},
      currentSkillId: 'a',
      completedLessons: {'a': {'l1', 'l2'}},
      reviews: {'a/l1/1': const ReviewState(box: 2, due: '2026-01-02', reps: 4)},
      xpByDay: {'2026-01-01': 15},
      dailyGoal: 30,
    );
    final r = AppData.fromJsonString(d.toJsonString());
    expect(r.installed, {'a': 'md'});
    expect(r.currentSkillId, 'a');
    expect(r.completedLessons['a'], {'l1', 'l2'});
    expect(r.reviews['a/l1/1']!.box, 2);
    expect(r.reviews['a/l1/1']!.reps, 4);
    expect(r.totalXp, 15);
    expect(r.dailyGoal, 30);
  });

  group('lessons and practice', () {
    final skill = const SkillParser().parse('''---
id: s
---
# S
## U
### One
#### Learn
x
#### Quiz
q
- [x] a
- [ ] b
#### Drill: d {reps: 3}
x
### Two
#### Drill: e
x
''');

    test('lessons unlock in order', () {
      const empty = AppData();
      expect(empty.nextLesson(skill)!.id, 'one');
      expect(empty.isLessonUnlocked(skill, skill.lessons[1]), isFalse);
      final d = AppData(completedLessons: {'s': {'one'}});
      expect(d.nextLesson(skill)!.id, 'two');
      expect(d.isLessonUnlocked(skill, skill.lessons[1]), isTrue);
      expect(d.lessonsPassed(skill), 1);
      final all = AppData(completedLessons: {'s': {'one', 'two'}});
      expect(all.nextLesson(skill), isNull);
    });

    test('deck only includes quizzes and drills of finished lessons', () {
      final d = AppData(completedLessons: {'s': {'one'}});
      expect(practiceDeck(d, [skill]).map((i) => i.key), ['s/one/1', 's/one/2']);
    });

    test('due items and session planning', () {
      final d = AppData(
        completedLessons: {'s': {'one', 'two'}},
        reviews: {
          's/one/1': const ReviewState(box: 3, due: '2026-01-20'),
          's/one/2': const ReviewState(box: 0, due: '2026-01-05'),
          's/two/0': const ReviewState(box: 1, due: '2026-01-10'),
        },
      );
      expect(dueItems(d, [skill], '2026-01-10').map((i) => i.key),
          ['s/one/2', 's/two/0']);
      // Topped up with not-yet-due items when fewer than size are due.
      expect(planSession(d, [skill], '2026-01-10', size: 3).map((i) => i.key),
          ['s/one/2', 's/two/0', 's/one/1']);
      expect(planSession(d, [skill], '2026-01-10', size: 1), hasLength(1));
    });
  });
}
