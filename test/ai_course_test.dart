import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_agent_protocol/models/skill.dart';
import 'package:human_agent_protocol/services/ai_course.dart';
import 'package:human_agent_protocol/services/skill_parser.dart';
import 'package:human_agent_protocol/state/app_state.dart';
import 'package:human_agent_protocol/state/progress.dart';
import 'package:human_agent_protocol/ui/ai_course_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final latteSource = File('skills/latte_art.md').readAsStringSync();
  final latte = const SkillParser().parse(latteSource);
  const steam = 'steam-silky-microfoam';

  /// Latte Art with the steaming lesson changed, as an AI might answer.
  final frother = latteSource.replaceFirst(
      'Steaming does two things', 'A handheld frother does two things');
  String chat(String md) =>
      'Sure! Here is your course:\n\n````markdown\n$md````\n\nEnjoy --- ask me anything.';

  group('reading an answer', () {
    test('finds the course inside chat and fences', () {
      expect(extractCourse(chat(frother)).trim(), frother.trim());
      expect(extractCourse(frother).trim(), frother.trim());
      const inner = '---\nid: x\n---\n# X\n### L\n```\ncode\n```\nEnd.';
      expect(extractCourse('Hi\n---\nHere:\n```md\n$inner\n```\nBye').trim(),
          inner);
    });

    test('an answer without a course explains what is missing', () {
      expect(() => readAiCourse('Sorry, I can’t do that.'),
          throwsA(isA<SkillFormatException>()));
    });

    test('an adapted course is a separate copy', () {
      final c = readAiCourse(chat(frother),
          original: latte, taken: ['latte_art', 'latte_art_mine']);
      expect(c.skill.id, 'latte_art_mine_2');
      expect(c.skill.name, 'Latte Art (mine)');
      expect(c.unchanged, latte.lessons.length - 1);
      expect(c.removed, 0);
      expect(c.newVideos, 0);
      // The saved file parses to the same thing.
      expect(const SkillParser().parse(c.skill.source).id, c.skill.id);
    });

    test('adapting your own copy keeps its id', () {
      final mine = readAiCourse(frother, original: latte).skill;
      final again = readAiCourse(mine.source,
          original: mine, taken: ['latte_art', mine.id]);
      expect(again.skill.id, mine.id);
      expect(again.skill.name, mine.name);
      expect(again.unchanged, mine.lessons.length);
    });

    test('counts videos the original does not have', () {
      final c = readAiCourse(
          frother.replaceFirst('v=NuR76h7j6pQ', 'v=madeUpByAI1'),
          original: latte);
      expect(c.newVideos, 1);
    });
  });

  group('prompts', () {
    test('adapt has the request, the progress and the whole course', () {
      final p = adaptPrompt(latte, 'I use a handheld frother',
          progress: '- Finished: What you need');
      expect(p, contains('I use a handheld frother'));
      expect(p, contains('- Finished: What you need'));
      expect(p, contains(latteSource.trim()));
    });

    test('create leaves out empty answers', () {
      final p = createPrompt(goal: 'Juggle', time: '10 min a day');
      expect(p, contains('What they want to learn: Juggle'));
      expect(p, contains('10 min a day'));
      expect(p, isNot(contains('What they can do now')));
    });

    test('the example in the prompt is a valid course', () {
      final s = const SkillParser().parse(aiFormatExample);
      expect(s.units.single.check, isNotNull);
      expect(s.routines.single.afterLessonId, 'the-basic-throw');
    });
  });

  group('saving', () {
    late ProviderContainer c;
    AppData data() => c.read(appProvider).requireValue;
    AppNotifier n() => c.read(appProvider.notifier);

    Future<void> start() async {
      SharedPreferences.setMockInitialValues({});
      c = ProviderContainer(overrides: [
        clockProvider.overrideWithValue(() => DateTime(2026, 1, 10, 9)),
      ]);
      addTearDown(c.dispose);
      await c.read(appProvider.future);
      await n().installSkill(latteSource);
      for (final id in ['what-you-need', steam]) {
        await n().completeLesson(latte, latte.lessonById(id)!,
            results: {}, perfect: true);
      }
      await n().setKnown(latte.id, add: ['read-your-milk']);
    }

    Set<String> keys(String id) => {
          for (final k in data().reviews.keys)
            if (k.startsWith('$id/')) k.substring(id.length + 1),
        };

    test('progress carries over for unchanged lessons only', () async {
      await start();
      final xp = data().totalXp;
      final mine = readAiCourse(frother, original: latte).skill;
      await n().installAiCourse(mine, original: latte);

      expect(data().currentSkillId, mine.id);
      expect(data().completedLessons[mine.id], {'what-you-need'});
      expect(data().knownLessons[mine.id], {'read-your-milk'});
      expect(data().nextLesson(mine)!.id, steam);
      expect(keys(mine.id), isNotEmpty);
      expect(keys(mine.id).where((k) => k.startsWith(steam)), isEmpty);
      expect(data().totalXp, xp);
      // The original isn't touched.
      expect(data().installed[latte.id], latteSource);
      expect(data().completedLessons[latte.id], {'what-you-need', steam});
      expect(keys(latte.id).where((k) => k.startsWith(steam)), isNotEmpty);
    });

    test('replacing your own copy resets the lessons that changed', () async {
      await start();
      final mine = readAiCourse(latteSource, original: latte).skill;
      await n().installAiCourse(mine, original: latte);
      expect(data().completedLessons[mine.id], {'what-you-need', steam});
      final next = readAiCourse(frother, original: mine).skill;
      await n().installAiCourse(next, original: mine);
      expect(next.id, mine.id);
      expect(data().completedLessons[mine.id], {'what-you-need'});
      expect(keys(mine.id).where((k) => k.startsWith(steam)), isEmpty);
      expect(keys(mine.id), isNotEmpty);
    });

    Future<String? Function()> open(WidgetTester tester, Skill? adapt) async {
      tester.view.physicalSize = const Size(400, 3000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      String? clip;
      final m = tester.binding.defaultBinaryMessenger;
      m.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          clip = (call.arguments as Map)['text'] as String;
        }
        if (call.method == 'Clipboard.getData') return {'text': chat(frother)};
        return null;
      });
      addTearDown(
          () => m.setMockMethodCallHandler(SystemChannels.platform, null));
      await start();
      await tester.pumpWidget(UncontrolledProviderScope(
          container: c, child: MaterialApp(home: AiCourseScreen(adapt: adapt))));
      await tester.pumpAndSettle();
      return () => clip;
    }

    testWidgets('adapt: copy the prompt, paste the answer, save',
        (tester) async {
      final clip = await open(tester, latte);
      await tester.tap(find.text('COPY PROMPT'));
      await tester.pump();
      expect(clip(), isNull); // nothing described yet
      await tester.enterText(
          find.byType(TextField).first, 'Handheld frother only');
      await tester.pump();
      await tester.tap(find.text('COPY PROMPT'));
      await tester.pumpAndSettle();
      expect(clip(), contains('Handheld frother only'));
      expect(clip(), contains('- Finished: What you need'));
      expect(clip(), contains('- Already knew: Read your milk'));

      await tester.tap(find.text('PASTE ANSWER'));
      await tester.pumpAndSettle();
      expect(find.text('Latte Art (mine)'), findsOneWidget);
      expect(find.textContaining('1 new or changed'), findsOneWidget);
      await tester.tap(find.text('SAVE COURSE'));
      await tester.pumpAndSettle();
      expect(data().installed.keys, ['latte_art', 'latte_art_mine']);
    });

    testWidgets('a broken answer offers a fix request', (tester) async {
      final clip = await open(tester, null);
      await tester.enterText(find.byType(TextField).last,
          aiFormatExample.replaceFirst('#### Quiz', '#### Test'));
      await tester.pumpAndSettle();
      expect(find.text('SAVE COURSE'), findsNothing);
      await tester.tap(find.text('COPY FIX REQUEST'));
      await tester.pumpAndSettle();
      expect(clip(), contains('Unknown step type "test"'));
    });
  });
}
