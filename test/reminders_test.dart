import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:human_agent_protocol/main.dart';
import 'package:human_agent_protocol/models/skill.dart';
import 'package:human_agent_protocol/services/catalog.dart';
import 'package:human_agent_protocol/services/notifications.dart';
import 'package:human_agent_protocol/services/skill_parser.dart';
import 'package:human_agent_protocol/state/app_state.dart';
import 'package:human_agent_protocol/state/progress.dart';
import 'package:human_agent_protocol/state/reminders.dart';
import 'package:human_agent_protocol/ui/shell.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakeNotifications extends Notifications {
  bool grant = true, launched = false, settingsOpened = false;
  final calls = <List<PlannedReminder>>[];

  @override
  bool get supported => true;
  @override
  Future<bool> request() async => grant;
  @override
  Future<bool> allowed() async => grant;
  @override
  Future<bool> launchedApp() async => launched;
  @override
  Future<void> openSettings() async => settingsOpened = true;
  @override
  Future<void> schedule(List<PlannedReminder> plan) async => calls.add(plan);
}

void main() {
  final swimSource = File('skills/freestyle_swimming.md').readAsStringSync();
  final swim = const SkillParser().parse(swimSource);
  // A Saturday; the weekly routines have two days left in their week.
  final morning = DateTime(2026, 1, 10, 9);
  const at19 = AppData(reminderMinutes: 19 * 60);

  group('plan', () {
    test('one a day at the chosen time, starting today', () {
      final p = planReminders(at19, [swim], morning);
      expect(p.length, reminderDays);
      expect(p.first.when, DateTime(2026, 1, 10, 19));
      expect(p.last.when, DateTime(2026, 1, 23, 19));
      expect(p.first.title, 'Time to practise');
      expect(p.first.body, '2 routines waiting today.');
    });

    test('starts tomorrow once the time has passed or the goal is met', () {
      expect(planReminders(at19, [swim], DateTime(2026, 1, 10, 19)).first.when,
          DateTime(2026, 1, 11, 19));
      final met = at19.copyWith(xpByDay: {'2026-01-09': 5, '2026-01-10': 20});
      final p = planReminders(met, [swim], morning);
      expect(p.first.when, DateTime(2026, 1, 11, 19));
      expect(p.first.title, 'Keep your 2-day streak');
      expect(p[1].title, 'Time to practise'); // the streak would be over
    });

    test('counts what is due on each day', () {
      final id = swim.lessons.first.id;
      final steps = swim.lessons.first.practiceSteps.toList();
      final data = at19.copyWith(completedLessons: {
        swim.id: {id}
      }, reviews: {
        for (final (i, s) in steps.indexed)
          practiceKey(swim.id, id, s.index):
              ReviewState(box: 0, due: i == 0 ? '2026-01-10' : '2026-01-11'),
      });
      final p = planReminders(data, [swim], morning);
      expect(p[0].body, '2 routines and 1 exercise to review waiting today.');
      expect(p[1].body,
          '2 routines and ${steps.length} exercises to review waiting today.');
    });

    test('names the next lesson when nothing is due', () {
      final plain = const SkillParser()
          .parse('---\nid: x\nname: X\n---\n# X\n\n### First\nText.\n');
      expect(planReminders(at19, [plain], morning).first.body,
          'Next in X: First.');
      final done = at19.copyWith(completedLessons: {
        'x': {'first'}
      });
      expect(planReminders(done, [plain], morning), isEmpty);
    });

    test('nothing when off or without skills', () {
      expect(planReminders(const AppData(), [swim], morning), isEmpty);
      expect(planReminders(at19, [], morning), isEmpty);
    });
  });

  group('app', () {
    late ProviderContainer c;
    late FakeNotifications fake;
    late DateTime now;

    Future<void> open(WidgetTester tester, {int? reminder}) async {
      tester.view.physicalSize = const Size(400, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
      now = morning;
      SharedPreferences.setMockInitialValues({
        'hap.v2': AppData(
                installed: {swim.id: swimSource}, reminderMinutes: reminder)
            .toJsonString(),
      });
      c = ProviderContainer(overrides: [
        clockProvider.overrideWithValue(() => now),
        notificationsProvider.overrideWithValue(fake),
        catalogServiceProvider.overrideWithValue(CatalogService(
            client: MockClient((_) async => http.Response('offline', 503)))),
      ]);
      addTearDown(c.dispose);
      await tester.runAsync(() => c.read(catalogProvider.future));
      await tester.pumpWidget(UncontrolledProviderScope(
          container: c, child: const HumanAgentApp()));
      await tester.pumpAndSettle();
    }

    setUp(() => fake = FakeNotifications());

    testWidgets('turn on, change progress, turn off', (tester) async {
      await open(tester);
      expect(fake.calls, isEmpty);
      await tester.tap(find.text('Profile'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Daily reminder'));
      await tester.pumpAndSettle();
      expect(find.text('7:00 PM'), findsOneWidget);
      expect(fake.calls.last.first.when, DateTime(2026, 1, 10, 19));
      expect(find.textContaining('Notifications are off'), findsNothing);

      await c.read(appProvider.notifier).setDailyGoal(10);
      await c.read(appProvider.notifier).completeLesson(
          swim, swim.lessons.first, results: {}, perfect: true);
      await tester.pumpAndSettle();
      expect(fake.calls.last.first.when, DateTime(2026, 1, 11, 19));

      await tester.tap(find.text('Daily reminder'));
      await tester.pumpAndSettle();
      expect(fake.calls.last, isEmpty);
      expect(c.read(appProvider).requireValue.reminderMinutes, isNull);
    });

    testWidgets('refused permission leads to the settings', (tester) async {
      fake.grant = false;
      await open(tester);
      await tester.tap(find.text('Profile'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Daily reminder'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tap to turn them on in settings'));
      expect(fake.settingsOpened, isTrue);
    });

    testWidgets('a tapped reminder opens Today', (tester) async {
      fake.launched = true;
      await open(tester, reminder: 19 * 60);
      expect(c.read(tabProvider), AppTab.today);
      c.read(tabProvider.notifier).go(AppTab.log);
      fake.onTap!();
      expect(c.read(tabProvider), AppTab.today);
    });

    testWidgets('coming back the next day moves today on', (tester) async {
      await open(tester, reminder: 19 * 60);
      expect(c.read(todayProvider), '2026-01-10');
      now = DateTime(2026, 1, 11, 20);
      for (final s in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(s);
      }
      await tester.pumpAndSettle();
      expect(c.read(todayProvider), '2026-01-11');
      expect(fake.calls.last.first.when, DateTime(2026, 1, 12, 19));
    });
  });

  test('the reminder is saved, and kept when progress is reset', () async {
    SharedPreferences.setMockInitialValues({});
    final c = ProviderContainer();
    addTearDown(c.dispose);
    await c.read(appProvider.future);
    await c.read(appProvider.notifier).setReminder(450);
    await c.read(appProvider.notifier).resetProgress();
    final d = c.read(appProvider).requireValue;
    expect(AppData.fromJsonString(d.toJsonString()).reminderMinutes, 450);
  });
}
