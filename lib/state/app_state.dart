import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/skill.dart';
import '../services/ai_course.dart';
import '../services/skill_parser.dart';
import 'progress.dart';

/// Injectable clock so tests can control "today".
final clockProvider = Provider<DateTime Function()>((_) => DateTime.now);

final todayProvider = Provider<String>((ref) => dayKey(ref.watch(clockProvider)()));

const _prefsKey = 'hap.v2';

class AppNotifier extends AsyncNotifier<AppData> {
  late SharedPreferences _prefs;
  final _random = Random();

  String get _today => dayKey(ref.read(clockProvider)());

  @override
  Future<AppData> build() async {
    _prefs = await SharedPreferences.getInstance();
    final raw = _prefs.getString(_prefsKey);
    if (raw == null) return const AppData();
    try {
      return AppData.fromJsonString(raw);
    } catch (_) {
      return const AppData();
    }
  }

  Future<void> _save(AppData next) async {
    state = AsyncData(next);
    await _prefs.setString(_prefsKey, next.toJsonString());
  }

  AppData get _data => state.requireValue;

  /// Installs (or updates) a skill from Markdown. Throws [SkillFormatException]
  /// if the Markdown is invalid.
  Future<Skill> installSkill(String markdown, {bool select = true}) async {
    final skill = const SkillParser().parse(markdown);
    final installed = Map<String, String>.from(_data.installed)
      ..[skill.id] = markdown;
    await _save(_data.copyWith(
      installed: installed,
      currentSkillId: select ? skill.id : null,
    ));
    return skill;
  }

  /// Installs a course made with AI and selects it. Progress on [original]
  /// carries over for the lessons that stayed the same; changed ones start
  /// fresh, also when the course replaces [original].
  Future<void> installAiCourse(Skill course, {Skill? original}) async {
    final same =
        original == null ? <String>{} : unchangedLessons(original, course);
    Map<String, Set<String>> carry(Map<String, Set<String>> all) {
      final kept = {...?all[original?.id]}.intersection(same);
      final next = {...all}..remove(course.id);
      if (kept.isNotEmpty) next[course.id] = kept;
      return next;
    }

    final reviews = {..._data.reviews}
      ..removeWhere((k, _) => k.startsWith('${course.id}/'));
    if (original != null) {
      for (final l in course.lessons.where((l) => same.contains(l.id))) {
        for (final st in l.practiceSteps) {
          final r = _data.reviews[practiceKey(original.id, l.id, st.index)];
          if (r != null) reviews[practiceKey(course.id, l.id, st.index)] = r;
        }
      }
    }
    await _save(_data.copyWith(
      installed: {..._data.installed, course.id: course.source},
      currentSkillId: course.id,
      completedLessons: carry(_data.completedLessons),
      knownLessons: carry(_data.knownLessons),
      reviews: reviews,
    ));
  }

  Future<void> removeSkill(String id) async {
    final installed = Map<String, String>.from(_data.installed)..remove(id);
    final clear = _data.currentSkillId == id;
    await _save(_data.copyWith(
      installed: installed,
      clearCurrentSkill: clear,
      currentSkillId: clear && installed.isNotEmpty ? installed.keys.first : null,
    ));
  }

  Future<void> selectSkill(String id) =>
      _save(_data.copyWith(currentSkillId: id));

  Future<void> setDailyGoal(int xp) => _save(_data.copyWith(dailyGoal: xp));

  /// Sets the daily reminder time (minutes after midnight), or turns it off.
  Future<void> setReminder(int? minutes) => _save(_data.copyWith(
      reminderMinutes: minutes, clearReminder: minutes == null));

  /// Replaces everything with [data], e.g. from an imported backup.
  Future<void> restore(AppData data) => _save(data);

  Future<void> resetProgress() => _save(AppData(
        installed: _data.installed,
        currentSkillId: _data.currentSkillId,
        dailyGoal: _data.dailyGoal,
        reminderMinutes: _data.reminderMinutes,
      ));

  /// Marks lessons as already known, or takes the mark off.
  Future<void> setKnown(String skillId,
      {Iterable<String> add = const [], Iterable<String> remove = const []}) {
    final ids = {...?_data.knownLessons[skillId]}
      ..removeAll(remove)
      ..addAll(add.where((id) => !_data.isLessonDone(skillId, id)));
    final known = {..._data.knownLessons};
    if (ids.isEmpty) {
      known.remove(skillId);
    } else {
      known[skillId] = ids;
    }
    return _save(_data.copyWith(knownLessons: known));
  }

  /// Marks a lesson complete and schedules its quizzes/drills.
  ///
  /// [results] maps step index → rating; a step missing from it (e.g. a drill
  /// the learner deferred with "Later") becomes due today.
  /// Returns XP earned.
  Future<int> completeLesson(
    Skill skill,
    Lesson lesson, {
    required Map<int, Rating> results,
    required bool perfect,
  }) async {
    final today = _today;
    final firstTime = !_data.isLessonDone(skill.id, lesson.id);
    final completed = {
      for (final e in _data.completedLessons.entries) e.key: {...e.value},
    };
    (completed[skill.id] ??= {}).add(lesson.id);

    final reviews = Map<String, ReviewState>.from(_data.reviews);
    for (final step in lesson.practiceSteps) {
      final key = practiceKey(skill.id, lesson.id, step.index);
      final r = results[step.index];
      final prev = reviews[key] ?? ReviewState(box: 0, due: today);
      reviews[key] = r == null ? ReviewState(box: prev.box, due: today, reps: prev.reps) : prev.rate(r, today);
    }

    // Replaying a finished lesson still counts, at a lower rate.
    final xp = firstTime
        ? xpPerLesson + (perfect ? xpPerfectBonus : 0)
        : xpPerLesson ~/ 2;
    await _save(_data.copyWith(
      completedLessons: completed,
      reviews: reviews,
      xpByDay: _addXp(today, xp),
    ));
    return xp;
  }

  /// Records a finished practice session. Returns XP earned.
  Future<int> recordPractice(Map<String, Rating> results) async {
    if (results.isEmpty) return 0;
    final today = _today;
    final reviews = Map<String, ReviewState>.from(_data.reviews);
    results.forEach((key, r) {
      reviews[key] = (reviews[key] ?? ReviewState(box: 0, due: today)).rate(r, today);
    });
    final xp = results.length * xpPerPracticeItem;
    await _save(_data.copyWith(reviews: reviews, xpByDay: _addXp(today, xp)));
    return xp;
  }

  /// Adds a training-log entry. Returns XP earned: [xpPerRoutine] for a
  /// routine, otherwise [xpPerLog] (none for values recorded inside a lesson,
  /// which already earns lesson XP).
  Future<int> addLog({
    required String skillId,
    String? routineId,
    String? lessonId,
    Map<String, double> values = const {},
    String? note,
    String? day,
  }) async {
    final today = _today;
    final entry = LogEntry(
      id: _newId(),
      skillId: skillId,
      day: day ?? today,
      routineId: routineId,
      lessonId: lessonId,
      values: values,
      note: note?.trim().isEmpty == true ? null : note?.trim(),
    );
    final xp = routineId != null ? xpPerRoutine : (lessonId != null ? 0 : xpPerLog);
    final logs = [..._data.logs, entry]..sort((a, b) {
        final c = a.day.compareTo(b.day);
        return c != 0 ? c : a.id.compareTo(b.id);
      });
    await _save(_data.copyWith(
      logs: logs,
      xpByDay: xp > 0 ? _addXp(today, xp) : null,
    ));
    return xp;
  }

  Future<void> deleteLog(String id) => _save(
      _data.copyWith(logs: _data.logs.where((e) => e.id != id).toList()));

  /// Adds drills to the practice history, all on [day] if given.
  Future<void> recordDrills(List<DrillRecord> done, {String? day}) async {
    if (done.isEmpty) return;
    await _save(_data.copyWith(
        drills: sortedDrills([
      ..._data.drills,
      for (final d in done) d.saved(_newId(), day: day),
    ])));
  }

  Future<void> deleteDrill(String id) => _save(
      _data.copyWith(drills: _data.drills.where((d) => d.id != id).toList()));

  String _newId() =>
      '${ref.read(clockProvider)().microsecondsSinceEpoch}-${_random.nextInt(1 << 30)}';

  Map<String, int> _addXp(String day, int xp) =>
      Map<String, int>.from(_data.xpByDay)..update(day, (v) => v + xp, ifAbsent: () => xp);
}

final appProvider = AsyncNotifierProvider<AppNotifier, AppData>(AppNotifier.new);

/// Parsed installed skills, in install order. Invalid ones are skipped.
final installedSkillsProvider = Provider<List<Skill>>((ref) {
  final data = ref.watch(appProvider).value;
  if (data == null) return const [];
  const parser = SkillParser();
  final out = <Skill>[];
  for (final md in data.installed.values) {
    try {
      out.add(parser.parse(md));
    } catch (_) {}
  }
  return out;
});

final currentSkillProvider = Provider<Skill?>((ref) {
  final skills = ref.watch(installedSkillsProvider);
  if (skills.isEmpty) return null;
  final id = ref.watch(appProvider).value?.currentSkillId;
  return skills.firstWhere((s) => s.id == id, orElse: () => skills.first);
});

/// Practice items plus routines due today, for the tab badge.
final dueCountProvider = Provider<int>((ref) {
  final data = ref.watch(appProvider).value;
  if (data == null) return 0;
  final skills = ref.watch(installedSkillsProvider);
  final today = ref.watch(todayProvider);
  return dueItems(data, skills, today).length +
      routineStatuses(data, skills, today).where((r) => r.due).length;
});
