import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:human_agent_protocol/main.dart';
import 'package:human_agent_protocol/services/catalog.dart';
import 'package:human_agent_protocol/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Drives the real UI: pick a skill, play the first lesson (answering the quiz
/// wrong once so it is repeated), finish, and check XP and practice.
void main() {
  testWidgets('onboarding → lesson → practice', (tester) async {
    tester.view.physicalSize = const Size(400, 860);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    // Reduce motion stops the looping START bubble so pumpAndSettle can settle.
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

    // Load the catalog (real asset IO) outside the fake clock, so an Explore
    // loading spinner can't keep pumpAndSettle busy.
    await tester.runAsync(() => container.read(catalogProvider.future));
    await tester.pumpWidget(
        UncontrolledProviderScope(container: container, child: const HumanAgentApp()));
    await tester.pumpAndSettle();

    // Onboarding lists bundled skills.
    expect(find.text('What do you want to learn?'), findsOneWidget);
    await tester.tap(find.text('Freestyle Swimming'));
    await tester.pumpAndSettle();

    // Path is shown with the first lesson as current.
    expect(find.text('Breathe out underwater'), findsOneWidget);
    expect(find.text('START'), findsOneWidget);
    await tester.tap(find.text('Breathe out underwater'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('START  +10 XP'));
    await tester.pumpAndSettle();

    // Steps 1–2: learn cards, each with a video.
    expect(find.text('LEARN'), findsOneWidget);
    expect(find.text('Breathe in with the mouth, out with the nose'),
        findsOneWidget);
    expect(find.textContaining('1:07 – 2:20'), findsOneWidget);
    await tester.tap(find.text('CONTINUE'));
    await tester.pumpAndSettle();
    expect(find.text('Calm breathing'), findsOneWidget);
    await tester.tap(find.text('CONTINUE'));
    await tester.pumpAndSettle();

    // Step 2: quiz, answered wrong.
    expect(find.text('QUIZ'), findsOneWidget);
    await tester.tap(find.text('Holding your breath so you stay buoyant'));
    await tester.pump();
    await tester.tap(find.text('CHECK'));
    await tester.pumpAndSettle();
    expect(find.text('Not quite'), findsOneWidget);
    await tester.tap(find.text('GOT IT'));
    await tester.pumpAndSettle();

    // Steps 4–5: drills with rep counters; tap the dial, then rate.
    expect(find.text('DRILL'), findsOneWidget);
    expect(find.text('0 / 10'), findsOneWidget);
    expect(find.text('Exhale like humming'), findsOneWidget);
    await tester.ensureVisible(find.text('0 / 10'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('0 / 10'));
    await tester.pump();
    expect(find.text('1 / 10'), findsOneWidget);
    await tester.tap(find.text('I DID IT'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.text('Bobbing'), findsOneWidget);
    await tester.tap(find.text('I DID IT'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('EASY'));
    await tester.pumpAndSettle();

    // The missed quiz comes back; answer it right this time.
    expect(find.text('QUIZ'), findsOneWidget);
    await tester.tap(find.text('Breathing out slowly through your nose and mouth'));
    await tester.pump();
    await tester.tap(find.text('CHECK'));
    await tester.pumpAndSettle();
    expect(find.text('Nicely done!'), findsOneWidget);
    await tester.tap(find.text('CONTINUE'));
    await tester.pumpAndSettle();

    // Completion screen: not perfect, so base XP only.
    expect(find.text('Lesson complete!'), findsOneWidget);
    expect(find.text('+10'), findsOneWidget);
    expect(find.text('0%'), findsOneWidget); // accuracy on first try
    await tester.tap(find.text('CONTINUE'));
    await tester.pumpAndSettle();

    final data = container.read(appProvider).requireValue;
    expect(data.totalXp, 10);
    expect(data.isLessonDone('freestyle_swimming', 'breathe-out-underwater'), isTrue);
    expect(find.text('Float and glide'), findsOneWidget);

    // Today lists the routines and the review deck; nothing due for review
    // yet, so "extra practice".
    await tester.tap(find.text('Today'));
    await tester.pumpAndSettle();
    expect(find.text('Dryland: rotation and mobility'), findsOneWidget);
    expect(find.text('Pool session: technique'), findsOneWidget);
    expect(find.text('Pool session: endurance'), findsOneWidget); // coming up
    await tester.scrollUntilVisible(find.text('All caught up!'), 200);
    expect(find.text('All caught up!'), findsOneWidget);
    await tester.tap(find.text('EXTRA PRACTICE'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Freestyle Swimming · Breathe out underwater'),
        findsOneWidget);
  });
}
