import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_agent_protocol/services/skill_parser.dart';
import 'package:human_agent_protocol/state/app_state.dart';
import 'package:human_agent_protocol/state/progress.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late ProviderContainer c;
  var now = DateTime(2026, 1, 10, 9);
  final swim = File('skills/freestyle_swimming.md').readAsStringSync();

  AppNotifier n() => c.read(appProvider.notifier);
  AppData data() => c.read(appProvider).requireValue;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    now = DateTime(2026, 1, 10, 9);
    c = ProviderContainer(overrides: [clockProvider.overrideWithValue(() => now)]);
    await c.read(appProvider.future);
  });
  tearDown(() => c.dispose());

  test('install selects the skill and persists', () async {
    final s = await n().installSkill(swim);
    expect(data().currentSkillId, s.id);
    expect(c.read(installedSkillsProvider).single.name, 'Freestyle Swimming');
    expect(c.read(currentSkillProvider)!.id, s.id);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('hap.v2'), contains('freestyle_swimming'));

    // A fresh container reloads from prefs.
    final c2 = ProviderContainer();
    addTearDown(c2.dispose);
    expect((await c2.read(appProvider.future)).installed.keys, ['freestyle_swimming']);
  });

  test('invalid markdown is rejected', () async {
    expect(() => n().installSkill('# nope'), throwsA(isA<SkillFormatException>()));
  });

  test('completing a lesson awards XP and schedules practice', () async {
    final s = await n().installSkill(swim);
    final lesson = s.lessons.first; // learn, learn, quiz(2), drill(3), drill(4)
    final xp = await n().completeLesson(s, lesson,
        results: {2: Rating.ok, 4: Rating.ok}, perfect: true); // drill 3 deferred
    expect(xp, xpPerLesson + xpPerfectBonus);
    expect(data().xpOn('2026-01-10'), xp);
    expect(data().streak('2026-01-10'), 1);
    expect(data().isLessonDone(s.id, lesson.id), isTrue);

    final quiz = data().reviews['${s.id}/${lesson.id}/2']!;
    expect((quiz.box, quiz.due), (1, '2026-01-12'));
    final drill = data().reviews['${s.id}/${lesson.id}/3']!;
    expect(drill.due, '2026-01-10', reason: 'deferred drill is due today');
    expect(dueItems(data(), [s], '2026-01-10').length, 1);
    // Plus the two routines with no prerequisite (dryland, technique session).
    expect(c.read(dueCountProvider), 1 + 2);

    // Replaying gives half XP.
    expect(await n().completeLesson(s, lesson, results: {}, perfect: true),
        xpPerLesson ~/ 2);
  });

  test('practice updates reviews and XP; streak continues next day', () async {
    final s = await n().installSkill(swim);
    final lesson = s.lessons.first;
    await n().completeLesson(s, lesson, results: {}, perfect: false);
    final key = '${s.id}/${lesson.id}/3';

    now = DateTime(2026, 1, 11, 8);
    final xp = await n().recordPractice({key: Rating.easy});
    expect(xp, xpPerPracticeItem);
    expect(data().reviews[key]!.box, 2);
    expect(data().reviews[key]!.due, '2026-01-15');
    expect(data().streak('2026-01-11'), 2);
  });

  test('remove skill keeps progress and picks another current skill', () async {
    final a = await n().installSkill(swim);
    final b = await n().installSkill(File('skills/guitar_basics.md').readAsStringSync());
    expect(data().currentSkillId, b.id);
    await n().completeLesson(b, b.lessons.first, results: {}, perfect: true);
    await n().removeSkill(b.id);
    expect(data().currentSkillId, a.id);
    expect(data().isLessonDone(b.id, b.lessons.first.id), isTrue);
  });

  test('reset progress keeps skills and goal', () async {
    await n().setDailyGoal(50);
    final s = await n().installSkill(swim);
    await n().completeLesson(s, s.lessons.first, results: {}, perfect: true);
    await n().resetProgress();
    expect(data().totalXp, 0);
    expect(data().completedLessons, isEmpty);
    expect(data().installed.keys, [s.id]);
    expect(data().dailyGoal, 50);
  });
}
