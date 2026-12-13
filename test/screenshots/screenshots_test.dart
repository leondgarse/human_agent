// Renders app screens to docs/screenshots/*.png with real fonts.
// Skipped by default; run with:
//   SCREENSHOTS=1 flutter test test/screenshots
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:human_agent_protocol/main.dart';
import 'package:human_agent_protocol/services/catalog.dart';
import 'package:human_agent_protocol/state/app_state.dart';
import 'package:human_agent_protocol/state/progress.dart';
import 'package:human_agent_protocol/ui/media.dart';
import 'package:human_agent_protocol/ui/profile_tab.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _enabled = Platform.environment['SCREENSHOTS'] == '1';

Future<void> _loadFonts() async {
  final flutterRoot = File(Platform.resolvedExecutable).parent.parent.parent.parent.parent.parent.path;
  final dir = Directory('$flutterRoot/bin/cache/artifacts/material_fonts');
  expect(dir.existsSync(), isTrue, reason: dir.path);
  final roboto = FontLoader('Roboto');
  for (final w in ['Regular', 'Medium', 'Bold', 'Black']) {
    roboto.addFont(rootBundleBytes(File('${dir.path}/Roboto-$w.ttf')));
  }
  await roboto.load();
  await (FontLoader('MaterialIcons')
        ..addFont(rootBundleBytes(File('${dir.path}/MaterialIcons-Regular.otf'))))
      .load();
  // Stand-in for the editor's monospace font.
  const mono = '/System/Library/Fonts/Supplemental/Courier New.ttf';
  if (File(mono).existsSync()) {
    await (FontLoader('monospace')..addFont(rootBundleBytes(File(mono)))).load();
  }
}

// Sync read: async file IO never completes inside testWidgets' fake clock.
Future<ByteData> rootBundleBytes(File f) =>
    Future.value(ByteData.sublistView(f.readAsBytesSync()));

void main() {
  testWidgets('screenshots', skip: !_enabled, timeout: const Timeout(Duration(minutes: 2)), (tester) async {
    await _loadFonts();
    tester.view.physicalSize = const Size(390, 844) * 2;
    tester.view.devicePixelRatio = 2;
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);

    // Video thumbnails: download them first into build/thumbs/<id>.jpg
    // (see README); missing ones show the placeholder.
    thumbnailImage = (url) {
      final id = RegExp(r'/vi/([^/]+)/').firstMatch(url)?.group(1);
      final f = File('build/thumbs/$id.jpg');
      return f.existsSync()
          ? MemoryImage(f.readAsBytesSync())
          : MemoryImage(Uint8List(0));
    };
    addTearDown(() => thumbnailImage = NetworkImage.new);

    final swim = await rootBundle.loadString('skills/freestyle_swimming.md');
    final guitar = await rootBundle.loadString('skills/guitar_basics.md');
    final today = DateTime(2026, 1, 20, 9);
    final xp = <String, int>{
      for (var i = 1; i <= 40; i++)
        if (i % 7 != 3 && i % 11 != 0) dayKey(today.subtract(Duration(days: i))): 5 + (i * 7) % 30,
      dayKey(today): 12,
    };
    final data = AppData(
      installed: {'freestyle_swimming': swim, 'guitar_basics': guitar},
      currentSkillId: 'freestyle_swimming',
      completedLessons: {
        'freestyle_swimming': {'breathe-out-underwater', 'float-and-glide', 'head-and-body-line'},
        'guitar_basics': {'hold-the-guitar'},
      },
      reviews: {
        'freestyle_swimming/breathe-out-underwater/2': const ReviewState(box: 0, due: '2026-01-19'),
        'freestyle_swimming/float-and-glide/1': const ReviewState(box: 1, due: '2026-01-20'),
        'freestyle_swimming/float-and-glide/2': const ReviewState(box: 2, due: '2026-01-25'),
      },
      xpByDay: xp,
      logs: [
        for (final (i, (d, dist, glide, strokes)) in [
          (19, 300.0, 6.0, 25.0),
          (16, 350.0, 6.5, 24.0),
          (12, 400.0, 7.0, 24.0),
          (9, 400.0, 7.5, 22.0),
          (5, 500.0, 7.0, 22.0),
          (2, 550.0, 8.0, 21.0),
        ].indexed)
          LogEntry(
            id: 'seed$i',
            skillId: 'freestyle_swimming',
            day: dayKey(today.subtract(Duration(days: d))),
            routineId: 'pool-session-technique',
            values: {
              'distance': dist,
              'time': 1800 + i * 120.0,
              'glide': glide,
              'strokes': strokes,
              'effort': 6,
            },
            note: i == 5 ? 'Glide felt longer with chest pressed down.' : null,
          ),
        for (final d in [1, 2, 4, 5, 6])
          LogEntry(
            id: 'dry$d',
            skillId: 'freestyle_swimming',
            day: dayKey(today.subtract(Duration(days: d))),
            routineId: 'dryland-rotation-and-mobility',
          ),
      ],
    );
    SharedPreferences.setMockInitialValues({'hap.v2': data.toJsonString()});

    final container = ProviderContainer(overrides: [
      clockProvider.overrideWithValue(() => today),
      catalogServiceProvider.overrideWithValue(CatalogService(
          client: MockClient((_) async => http.Response('', 503)))),
    ]);
    addTearDown(container.dispose);
    final key = GlobalKey();
    await tester.pumpWidget(RepaintBoundary(
      key: key,
      child: UncontrolledProviderScope(
          container: container,
          child: Theme(
            data: ThemeData(fontFamily: 'Roboto'),
            child: const HumanAgentApp(),
          )),
    ));
    await tester.pumpAndSettle();

    Future<void> shot(String name) async {
      await tester.pumpAndSettle();
      // Let thumbnails decode (real async), then rebuild.
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 400)));
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        final b = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final img = await b.toImage(pixelRatio: 2);
        final png = await img.toByteData(format: ui.ImageByteFormat.png);
        final f = File('docs/screenshots/$name.png')..createSync(recursive: true);
        f.writeAsBytesSync(png!.buffer.asUint8List());
      });
    }

    await shot('learn');
    await tester.tap(find.text('START'));
    await tester.pumpAndSettle();
    await shot('lesson_sheet');
    await tester.tap(find.text('START  +10 XP'));
    await tester.pumpAndSettle();
    await shot('lesson_learn');
    await tester.tap(find.text('CONTINUE'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('The knees, bending them deeply'));
    await tester.pump();
    await tester.tap(find.text('CHECK'));
    await shot('lesson_quiz');
    await tester.tap(find.text('GOT IT'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('0 / 4'));
    await tester.pump();
    await tester.tap(find.text('1 / 4'));
    await shot('lesson_drill');
    await tester.tap(find.text('LATER'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('LATER')); // second drill
    await tester.pumpAndSettle();
    await tester.tap(find.text('The hips, with legs nearly straight'));
    await tester.pump();
    await tester.tap(find.text('CHECK'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('CONTINUE'));
    await tester.pumpAndSettle();
    await shot('lesson_complete');
    await tester.tap(find.text('CONTINUE'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Today'));
    await shot('today');
    await tester.tap(find.text('Pool session: technique'));
    await shot('routine_sheet');
    await tester.tap(find.text('START'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('DONE'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), '8.5');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await shot('routine_step');
    await tester.ensureVisible(find.text('DONE'));
    await tester.tap(find.text('DONE'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Log it'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextFormField, 'Distance'), '600');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await shot('log_form');
    await tester.tap(find.text('MARK DONE'));
    await tester.pumpAndSettle();
    await shot('routine_complete');
    await tester.tap(find.text('CONTINUE'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Log'));
    await shot('log');

    await tester.tap(find.text('Today'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('START PRACTICE'), 300,
        scrollable: find.byType(Scrollable).first);
    await tester.tap(find.text('START PRACTICE'));
    await tester.pumpAndSettle();
    await shot('practice_session');
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    if (find.text('CONTINUE').evaluate().isNotEmpty) {
      await tester.tap(find.text('CONTINUE'));
      await tester.pumpAndSettle();
    }

    await tester.tap(find.text('Explore'));
    await shot('explore');
    await tester.tap(find.text('Guitar Basics').first);
    await shot('explore_detail');
    await tester.tapAt(const Offset(200, 20));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Profile'));
    await shot('profile');
    await tester.scrollUntilVisible(find.text('CREATE A SKILL'), 300,
        scrollable: find
            .descendant(of: find.byType(ProfileTab), matching: find.byType(Scrollable))
            .first);
    await tester.tap(find.text('CREATE A SKILL'));
    await shot('editor');

    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Learn'));
    for (final id in data.installed.keys) {
      await container.read(appProvider.notifier).removeSkill(id);
    }
    await shot('onboarding');
    expect(find.text('What do you want to learn?'), findsOneWidget);
  });
}
