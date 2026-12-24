import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:human_agent_protocol/services/catalog.dart';
import 'package:human_agent_protocol/services/skill_parser.dart';
import 'package:human_agent_protocol/state/app_state.dart';
import 'package:human_agent_protocol/state/progress.dart';
import 'package:human_agent_protocol/ui/learn_tab.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final swim = File('skills/freestyle_swimming.md').readAsStringSync();
  final skill = const SkillParser().parse(swim);
  late ProviderContainer c;

  AppData data() => c.read(appProvider).requireValue;
  AppNotifier n() => c.read(appProvider.notifier);

  Future<void> start() async {
    SharedPreferences.setMockInitialValues({});
    c = ProviderContainer(overrides: [
      clockProvider.overrideWithValue(() => DateTime(2026, 1, 10, 9)),
      catalogServiceProvider.overrideWithValue(CatalogService(
          client: MockClient((_) async => http.Response('offline', 503)))),
    ]);
    addTearDown(c.dispose);
    await c.read(appProvider.future);
    await n().installSkill(swim);
  }

  group('parser', () {
    Matcher message(String m) => throwsA(isA<SkillFormatException>()
        .having((e) => e.message, 'message', contains(m)));
    String unit(String intro) =>
        '---\nid: x\n---\n# X\n\n## U\n$intro\n\n### L\nText.\n';

    test('takes the check out of the unit description', () {
      final u = const SkillParser()
          .parse(unit('About it.\n\nCheck: I can do it.'))
          .units
          .single;
      expect(u.check, 'I can do it.');
      expect(u.description, 'About it.');
      expect(const SkillParser().parse(unit('自测：我会游泳')).units.single.check,
          '我会游泳');
      expect(
          const SkillParser().parse(unit('Check your kit.')).units.single.check,
          isNull);
    });

    test('rejects two checks in one unit',
        () => expect(() => const SkillParser().parse(unit('Check: a\nCheck: b')),
            message('two `Check:` lines')));
  });

  test('known lessons unlock the next without XP or practice', () async {
    await start();
    final first = skill.lessons.first;
    await n().setKnown(skill.id, add: [first.id]);
    expect(data().nextLesson(skill)!.id, skill.lessons[1].id);
    expect(data().lessonsPassed(skill), 1);
    expect(data().isLessonDone(skill.id, first.id), isFalse);
    expect(data().totalXp, 0);
    expect(practiceDeck(data(), [skill]), isEmpty);

    // It survives saving, and doing the lesson anyway counts in full.
    expect(
        AppData.fromJsonString(data().toJsonString())
            .isLessonKnown(skill.id, first.id),
        isTrue);
    final xp =
        await n().completeLesson(skill, first, results: {}, perfect: false);
    expect(xp, xpPerLesson);
    expect(data().isLessonKnown(skill.id, first.id), isFalse);
    expect(practiceDeck(data(), [skill]), isNotEmpty);

    // Done lessons are never marked known.
    await n().setKnown(skill.id, remove: [first.id]);
    await n().setKnown(skill.id, add: [first.id]);
    expect(data().knownLessons, isEmpty);
  });

  test('a routine unlocks after a known lesson', () async {
    await start();
    final r = skill.routines.firstWhere((r) => r.afterLessonId != null);
    expect(data().isRoutineUnlocked(skill, r), isFalse);
    await n().setKnown(skill.id, add: [r.afterLessonId!]);
    expect(data().isRoutineUnlocked(skill, r), isTrue);
  });

  group('Learn tab', () {
    Future<void> open(WidgetTester tester) async {
      tester.view.physicalSize = const Size(400, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
      await start();
      await tester.runAsync(() => c.read(catalogProvider.future));
      await tester.pumpWidget(UncontrolledProviderScope(
          container: c, child: const MaterialApp(home: LearnTab())));
      await tester.pumpAndSettle();
    }

    testWidgets('My level: tick units, then take one back', (tester) async {
      await open(tester);
      await tester.tap(find.textContaining('Start at your level'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(skill.units[0].check!));
      await tester.tap(find.text(skill.units[1].check!));
      await tester.pump();
      await tester.tap(find.text('SAVE MY LEVEL'));
      await tester.pumpAndSettle();
      expect(data().nextLesson(skill)!.id, skill.units[2].lessons.first.id);
      expect(find.textContaining('Start at your level'), findsNothing);

      // A single known lesson elsewhere survives a change of level.
      final single = skill.units[3].lessons.last.id;
      await n().setKnown(skill.id, add: [single]);
      await tester.pumpAndSettle();
      await tester.tap(find.text('My level'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(skill.units[1].check!));
      await tester.pump();
      await tester.tap(find.text('SAVE MY LEVEL'));
      await tester.pumpAndSettle();
      expect(data().nextLesson(skill)!.id, skill.units[1].lessons.first.id);
      expect(data().isLessonKnown(skill.id, single), isTrue);
    });

    testWidgets('lesson sheet: know this, start from here, undo',
        (tester) async {
      await open(tester);
      final l = skill.units.first.lessons;
      // The outline row; the next-lesson card shows the title too.
      Finder row(String title) => find.descendant(
          of: find.byType(ExpansionTile), matching: find.text(title));

      await tester.tap(row(l[0].title));
      await tester.pumpAndSettle();
      await tester.tap(find.text('I already know this'));
      await tester.pumpAndSettle();
      expect(data().nextLesson(skill)!.id, l[1].id);

      await tester.tap(row(l[2].title));
      await tester.pumpAndSettle();
      await tester.tap(find.text('START FROM HERE'));
      await tester.pumpAndSettle();
      expect(data().nextLesson(skill)!.id, l[2].id);

      await tester.tap(row(l[0].title));
      await tester.pumpAndSettle();
      await tester.tap(find.text('I don’t know this yet'));
      await tester.pumpAndSettle();
      expect(data().nextLesson(skill)!.id, l[0].id);
    });
  });
}
