import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_agent_protocol/models/skill.dart';
import 'package:human_agent_protocol/services/skill_parser.dart';
import 'package:human_agent_protocol/state/app_state.dart';
import 'package:human_agent_protocol/state/backup.dart';
import 'package:human_agent_protocol/state/progress.dart';
import 'package:human_agent_protocol/ui/log_tab.dart';
import 'package:human_agent_protocol/ui/routines.dart';
import 'package:human_agent_protocol/ui/session_screens.dart';
import 'package:human_agent_protocol/ui/theme.dart';
import 'package:human_agent_protocol/ui/step_runner.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _source = '''
---
id: test
name: Test
metrics:
  - {id: far, label: Distance, unit: m, better: higher}
---
# Test

### One

#### Drill: Glide {reps: 3, sets: 2, log: far}
Go.

#### Drill: Hold {time: 5s}
Hold.

## Routines

### Session {every: day}

#### Drill: Glide {reps: 2}
Go.
''';

void main() {
  final skill = const SkillParser().parse(_source);
  late ProviderContainer c;
  AppData data() => c.read(appProvider).requireValue;
  AppNotifier n() => c.read(appProvider.notifier);

  Future<void> pump(WidgetTester tester, Widget home) async {
    tester.view.physicalSize = const Size(400, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    SharedPreferences.setMockInitialValues({});
    c = ProviderContainer(overrides: [
      clockProvider.overrideWithValue(() => DateTime(2026, 1, 10, 9)),
    ]);
    addTearDown(c.dispose);
    await c.read(appProvider.future);
    await n().installSkill(_source);
    await tester.pumpWidget(UncontrolledProviderScope(
        container: c, child: MaterialApp(theme: buildTheme(), home: home)));
    await tester.pumpAndSettle();
  }

  testWidgets('a lesson records reps, time, value, rating and note',
      (tester) async {
    await pump(tester, LessonScreen(skill: skill, lesson: skill.lessons.first));
    // One tapped rep, then two finished sets: 1 + 2 + 3 reps.
    await tester.tap(find.text('Tap for each rep'));
    await tester.pump();
    await tester.tap(find.text('Finish this set'));
    await tester.pump();
    await tester.tap(find.text('Finish this set'));
    await tester.pump();
    await tester.enterText(find.byType(TextField), '7.5');
    await tester.tap(find.text('Add a note'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, ' Legs sank ');
    await tester.tap(find.text('I DID IT'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('HARD'));
    await tester.pumpAndSettle();

    // Three seconds of the timer.
    await tester.tap(find.text('Tap to start'));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Tap to pause'));
    await tester.pump();
    expect(data().drills, isEmpty); // saved with the lesson
    await tester.tap(find.text('I DID IT'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    final [glide, hold] = data().drills;
    expect((glide.drill, glide.day), ('Glide', '2026-01-10'));
    expect((glide.reps, glide.seconds, glide.rating), (6, null, Rating.hard));
    expect((glide.metricId, glide.value, glide.note), ('far', 7.5, 'Legs sank'));
    expect((hold.reps, hold.seconds, hold.rating), (null, 3, Rating.ok));
    expect(glide.id, isNot(hold.id));
  });

  testWidgets('a deferred drill is not recorded', (tester) async {
    await pump(tester, LessonScreen(skill: skill, lesson: skill.lessons.first));
    for (var i = 0; i < 2; i++) {
      await tester.tap(find.text('LATER'));
      await tester.pumpAndSettle();
    }
    expect(data().isLessonDone('test', 'one'), isTrue);
    expect(data().drills, isEmpty);
  });

  testWidgets('a routine shows last time and records on the logged day',
      (tester) async {
    await pump(tester, const SizedBox());
    await n().recordDrills([
      const DrillRecord(
          skillId: 'test',
          drill: 'Glide',
          day: '2026-01-07',
          reps: 6,
          rating: Rating.ok,
          note: 'Legs sank'),
    ]);
    await tester.pumpWidget(UncontrolledProviderScope(
        container: c,
        child: MaterialApp(
            home: RoutineScreen(
                skill: skill, routine: skill.routines.single))));
    await tester.pumpAndSettle();
    expect(find.text('Last time: 7 Jan · 6 reps · OK · “Legs sank”'),
        findsOneWidget);
    await tester.tap(find.text('DONE'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Yesterday'));
    await tester.pump();
    await tester.tap(find.text('MARK DONE'));
    await tester.pumpAndSettle();
    expect(data().drills.last.day, '2026-01-09');
    expect(data().drills.last.rating, isNull);
    expect(data().drillHistory('test', 'Glide').length, 2);
  });

  testWidgets('Log lists drills and opens their history', (tester) async {
    await pump(tester, const LogTab());
    await n().recordDrills([
      for (final (day, reps) in [('2026-01-07', 6), ('2026-01-08', 10)])
        DrillRecord(skillId: 'test', drill: 'Glide', day: day, reps: reps),
    ]);
    await tester.pumpAndSettle();
    expect(find.text('2 times · last 8 Jan'), findsOneWidget);
    await tester.tap(find.text('Glide'));
    await tester.pumpAndSettle();
    expect(find.byType(TrendChart), findsOneWidget);
    expect(find.text('Best 10'), findsOneWidget);
    await tester.tap(find.byTooltip('Delete record').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(data().drills.single.reps, 6);
    expect(find.byType(TrendChart), findsNothing);
  });

  test('history survives a backup, in order', () {
    const d = AppData(drills: [
      DrillRecord(
          id: 'b', skillId: 's', drill: 'X', day: '2026-01-08', seconds: 30),
      DrillRecord(
          id: 'a',
          skillId: 's',
          drill: 'X',
          day: '2026-01-07',
          rating: Rating.easy,
          metricId: 'far',
          value: 2),
    ]);
    final back = decodeBackup(encodeBackup(d, DateTime(2026))).data.drills;
    expect(back.map((e) => e.id), ['a', 'b']);
    expect(back.first.toJson(), d.drills.last.toJson());
  });

  testWidgets('every bundled drill can be shown', (tester) async {
    await pump(tester, const SizedBox());
    for (final f in Directory('skills').listSync().whereType<File>()) {
      if (!f.path.endsWith('.md') || f.path.endsWith('README.md')) continue;
      final s = const SkillParser().parse(f.readAsStringSync());
      for (final step in [
        for (final l in s.lessons) ...l.steps,
        for (final r in s.routines) ...r.steps,
      ].whereType<DrillStep>().where((d) => d.videos.isEmpty)) {
        await tester.pumpWidget(MaterialApp(
            home: Scaffold(
                body: StepRunner(
                    key: UniqueKey(),
                    step: step,
                    accent: Colors.teal,
                    metrics: s.metrics,
                    onDone: (_) {}))));
        expect(tester.takeException(), isNull, reason: '${s.id}: ${step.title}');
      }
    }
  });
}
