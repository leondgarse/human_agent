import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:human_agent_protocol/main.dart';
import 'package:human_agent_protocol/services/catalog.dart';
import 'package:human_agent_protocol/state/app_state.dart';
import 'package:human_agent_protocol/ui/log_tab.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Runs a guided pool session from the Today tab, records numbers on the way,
/// saves it, and checks the Log tab.
void main() {
  testWidgets('today → routine → log', (tester) async {
    tester.view.physicalSize = const Size(400, 860);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    SharedPreferences.setMockInitialValues({});

    final container = ProviderContainer(overrides: [
      clockProvider.overrideWithValue(() => DateTime(2026, 1, 10, 9)),
      catalogServiceProvider.overrideWithValue(CatalogService(
          client: MockClient((_) async => http.Response('offline', 503)))),
    ]);
    addTearDown(container.dispose);
    await container.read(appProvider.future);
    final notifier = container.read(appProvider.notifier);
    await notifier.installSkill(
        File('skills/freestyle_swimming.md').readAsStringSync());
    // An earlier session, so the Log tab has a trend to draw.
    await notifier.addLog(
        skillId: 'freestyle_swimming',
        routineId: 'pool-session-technique',
        values: {'distance': 400},
        day: '2026-01-06');

    // Load the catalog (real asset IO) outside the fake clock, so an Explore
    // loading spinner can't keep pumpAndSettle busy.
    await tester.runAsync(() => container.read(catalogProvider.future));
    await tester.pumpWidget(UncontrolledProviderScope(
        container: container, child: const HumanAgentApp()));
    await tester.pumpAndSettle();

    // Learn shows the training plan banner.
    expect(find.text('Training plan: 2 to do'), findsOneWidget);

    await tester.tap(find.text('Today'));
    await tester.pumpAndSettle();
    expect(find.text('1/2'), findsOneWidget); // technique: once this week
    await tester.tap(find.text('Pool session: technique'));
    await tester.pumpAndSettle();
    expect(find.text('Warm up'), findsOneWidget); // step list in the sheet
    await tester.tap(find.text('START'));
    await tester.pumpAndSettle();

    Future<void> done([String label = 'DONE']) async {
      await tester.ensureVisible(find.text(label));
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }

    // 1 Warm up
    expect(find.text('Warm up'), findsOneWidget);
    await done();
    // 2 Push and glide, with a glide distance to record
    expect(find.text('Push and glide'), findsOneWidget);
    expect(find.text('Record it'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField), '8');
    await done();
    // 3 Kick block: skipped
    await done('SKIP');
    // 4 Focus drills
    await done();
    // 5 Stroke count
    await tester.enterText(find.byType(TextFormField), '19');
    await done();
    // 6 Cool down
    await done();

    // Log form: glide and strokes are prefilled from the drills.
    expect(find.text('Log: Pool session: technique'), findsOneWidget);
    expect(find.text('Last time: 400 m'), findsOneWidget);
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Distance'), '600');
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Time in the water'), '35');
    await done('MARK DONE');

    expect(find.text('Pool session: technique done!'), findsOneWidget);
    expect(find.text('New best: Distance 600 m'), findsOneWidget);
    expect(find.text('+10'), findsOneWidget);
    expect(find.text('2/2'), findsOneWidget); // this week
    await done('CONTINUE');

    final logs = container.read(appProvider).requireValue.logs;
    expect(logs.length, 2);
    expect(logs.last.routineId, 'pool-session-technique');
    expect(logs.last.day, '2026-01-10');
    expect(logs.last.values,
        {'distance': 600.0, 'time': 2100.0, 'glide': 8.0, 'strokes': 19.0});

    // Log tab: trend for distance with the change and a best.
    await tester.tap(find.text('Log'));
    await tester.pumpAndSettle();
    expect(find.text('2 sessions'), findsNWidgets(2)); // this week + all time
    expect(find.text('Distance'), findsOneWidget);
    expect(find.text('+200 m vs last'), findsOneWidget);
    expect(find.text('Best 600 m'), findsOneWidget);
    expect(find.byType(TrendChart), findsOneWidget);
  });

  testWidgets('Learn offers to update an outdated installed skill', (tester) async {
    tester.view.physicalSize = const Size(400, 860);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    SharedPreferences.setMockInitialValues({});

    final container = ProviderContainer(overrides: [
      clockProvider.overrideWithValue(() => DateTime(2026, 1, 10, 9)),
      catalogServiceProvider.overrideWithValue(CatalogService(
          client: MockClient((_) async => http.Response('offline', 503)))),
    ]);
    addTearDown(container.dispose);
    await container.read(appProvider.future);
    final current = File('skills/freestyle_swimming.md').readAsStringSync();
    final version = RegExp(r'^version: (\d+)$', multiLine: true)
        .firstMatch(current)!
        .group(1)!;
    await container.read(appProvider.notifier).installSkill(current
        .replaceFirst('version: $version', 'version: 0'));

    // Load the catalog (real asset IO) outside the fake clock, so an Explore
    // loading spinner can't keep pumpAndSettle busy.
    await tester.runAsync(() => container.read(catalogProvider.future));
    await tester.pumpWidget(UncontrolledProviderScope(
        container: container, child: const HumanAgentApp()));
    await tester.pumpAndSettle();
    expect(find.text('Version $version is available'), findsOneWidget);
    await tester.tap(find.text('UPDATE'));
    await tester.pumpAndSettle();
    expect(find.text('Version $version is available'), findsNothing);
    expect(container.read(currentSkillProvider)!.version, int.parse(version));
  });
}
