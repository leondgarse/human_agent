import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_agent_protocol/services/backup_files.dart';
import 'package:human_agent_protocol/state/app_state.dart';
import 'package:human_agent_protocol/state/backup.dart';
import 'package:human_agent_protocol/state/progress.dart';
import 'package:human_agent_protocol/ui/profile_tab.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakeFiles extends BackupFiles {
  String? name, saved, toOpen;

  @override
  Future<bool> save(String name, String text) async {
    this.name = name;
    saved = text;
    return true;
  }

  @override
  Future<String?> open() async => toOpen;
}

void main() {
  final now = DateTime(2026, 1, 10, 9);
  final data = AppData(
    installed: {
      'freestyle_swimming':
          File('skills/freestyle_swimming.md').readAsStringSync(),
    },
    currentSkillId: 'freestyle_swimming',
    completedLessons: const {
      'freestyle_swimming': {'a', 'b'}
    },
    reviews: const {
      'freestyle_swimming/a/1': ReviewState(box: 2, due: '2026-01-12', reps: 3)
    },
    xpByDay: const {'2026-01-09': 15, '2026-01-10': 10},
    dailyGoal: 30,
    logs: const [
      LogEntry(
          id: '1',
          skillId: 'freestyle_swimming',
          day: '2026-01-09',
          routineId: 'r',
          values: {'distance': 400},
          note: '游泳 👍'),
    ],
  );

  /// The backup of [data] with [change] applied to its JSON.
  String edited(void Function(Map<String, dynamic> root) change) {
    final j = jsonDecode(encodeBackup(data, now)) as Map<String, dynamic>;
    change(j);
    return jsonEncode(j);
  }

  test('round trip keeps everything', () {
    final b = decodeBackup(encodeBackup(data, now));
    expect(b.data.toJsonString(), data.toJsonString());
    expect(b.exportedAt, now);
    expect(backupFileName(now), 'human-skills-2026-01-10.json');
  });

  test('an empty profile and a file with a BOM are fine', () {
    final b = decodeBackup('\uFEFF${encodeBackup(const AppData(), now)}');
    expect(b.data.totalXp, 0);
  });

  test('log entries are put in order', () {
    final b = decodeBackup(edited((j) => j['data']['logs'] = [
          {'id': '2', 'skill': 's', 'day': '2026-01-09'},
          {'id': '1', 'skill': 's', 'day': '2026-01-02'},
        ]));
    expect(b.data.logs.map((e) => e.id), ['1', '2']);
  });

  test('a skill that no longer parses does not block the import', () {
    final b = decodeBackup(
        edited((j) => j['data']['installed']['old'] = 'not a skill'));
    expect(b.data.totalXp, 25);
  });

  group('rejects', () {
    void rejects(String name, String text, String message) => test(
        name,
        () => expect(
            () => decodeBackup(text),
            throwsA(isA<BackupException>()
                .having((e) => e.message, 'message', contains(message)))));

    rejects('text', 'hello', 'not a Human Skills backup');
    rejects('empty file', '', 'not a Human Skills backup');
    rejects('other JSON', '{}', 'not a Human Skills backup');
    rejects('a list', '[]', 'not a Human Skills backup');
    rejects('newer version', edited((j) => j['version'] = 2), 'newer version');
    rejects('missing data', edited((j) => j.remove('data')), 'damaged');
    rejects('wrong types', edited((j) => j['data']['xp'] = {'2026-01-09': 'x'}),
        'damaged');
    rejects('bad xp day', edited((j) => j['data']['xp'] = {'2026-02-31': 5}),
        'damaged');
    rejects('bad due day',
        edited((j) => j['data']['reviews']['freestyle_swimming/a/1']['due'] = 'x'),
        'damaged');
    rejects('box out of range',
        edited((j) => j['data']['reviews']['freestyle_swimming/a/1']['box'] = 99),
        'damaged');
    rejects('zero goal', edited((j) => j['data']['goal'] = 0), 'damaged');
  });

  group('Profile', () {
    late ProviderContainer c;
    late FakeFiles files;

    Future<void> open(WidgetTester tester) async {
      tester.view.physicalSize = const Size(400, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({});
      files = FakeFiles();
      c = ProviderContainer(overrides: [
        clockProvider.overrideWithValue(() => now),
        backupFilesProvider.overrideWithValue(files),
      ]);
      addTearDown(c.dispose);
      await c.read(appProvider.future);
      await tester.pumpWidget(UncontrolledProviderScope(
          container: c, child: const MaterialApp(home: ProfileTab())));
      await tester.pumpAndSettle();
    }

    Finder button(String label) =>
        find.textContaining(RegExp('^$label\$', caseSensitive: false));

    testWidgets('export, then import after confirming', (tester) async {
      await open(tester);
      await c.read(appProvider.notifier).restore(data);
      await tester.pumpAndSettle();
      await tester.tap(button('Export progress'));
      await tester.pumpAndSettle();
      expect(files.name, 'human-skills-2026-01-10.json');
      expect(find.text('Progress exported'), findsOneWidget);

      await c.read(appProvider.notifier).restore(const AppData());
      files.toOpen = files.saved;
      await tester.pumpAndSettle();
      await tester.tap(button('Import progress'));
      await tester.pumpAndSettle();
      expect(
          find.textContaining('1 skill, 2 lessons done, 25 XP, 1 log entry'),
          findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(c.read(appProvider).requireValue.totalXp, 0);

      await tester.tap(button('Import progress'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Replace'));
      await tester.pumpAndSettle();
      expect(c.read(appProvider).requireValue.toJsonString(),
          data.toJsonString());
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('hap.v2'), data.toJsonString());
    });

    testWidgets('a bad file changes nothing', (tester) async {
      await open(tester);
      await c.read(appProvider.notifier).restore(data);
      files.toOpen = '{}';
      await tester.pumpAndSettle();
      await tester.tap(button('Import progress'));
      await tester.pumpAndSettle();
      expect(find.textContaining('not a Human Skills backup'), findsOneWidget);
      expect(find.byType(AlertDialog), findsNothing);
      expect(c.read(appProvider).requireValue.toJsonString(),
          data.toJsonString());
    });
  });
}
