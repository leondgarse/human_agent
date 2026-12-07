import 'dart:convert';

import '../models/skill.dart';

/// Self-rating after practising a quiz or drill.
enum Rating { hard, ok, easy }

/// Days until an item comes back, by Leitner box.
const reviewIntervals = [1, 2, 4, 8, 16, 32];

const xpPerLesson = 10;
const xpPerfectBonus = 5;
const xpPerPracticeItem = 2;

String dayKey(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

DateTime parseDay(String key) => DateTime.parse(key);

String addDays(String key, int days) {
  final d = parseDay(key);
  return dayKey(DateTime(d.year, d.month, d.day + days));
}

class ReviewState {
  final int box;

  /// yyyy-mm-dd on or after which the item is due.
  final String due;
  final int reps;

  const ReviewState({required this.box, required this.due, this.reps = 0});

  bool isDue(String today) => due.compareTo(today) <= 0;

  /// Next state after rating, practised on [today].
  ReviewState rate(Rating r, String today) {
    final nextBox = switch (r) {
      Rating.hard => 0,
      Rating.ok => box + 1,
      Rating.easy => box + 2,
    }
        .clamp(0, reviewIntervals.length - 1);
    return ReviewState(
      box: nextBox,
      due: addDays(today, reviewIntervals[nextBox]),
      reps: reps + 1,
    );
  }

  Map<String, dynamic> toJson() => {'box': box, 'due': due, 'reps': reps};

  factory ReviewState.fromJson(Map<String, dynamic> j) => ReviewState(
        box: j['box'] as int? ?? 0,
        due: j['due'] as String,
        reps: j['reps'] as int? ?? 0,
      );
}

/// Everything the app persists.
class AppData {
  /// Installed skills: id → Markdown source. Insertion order = display order.
  final Map<String, String> installed;
  final String? currentSkillId;

  /// skillId → completed lesson ids.
  final Map<String, Set<String>> completedLessons;

  /// practiceKey → review schedule.
  final Map<String, ReviewState> reviews;

  /// yyyy-mm-dd → XP earned that day.
  final Map<String, int> xpByDay;
  final int dailyGoal;

  const AppData({
    this.installed = const {},
    this.currentSkillId,
    this.completedLessons = const {},
    this.reviews = const {},
    this.xpByDay = const {},
    this.dailyGoal = 20,
  });

  AppData copyWith({
    Map<String, String>? installed,
    String? currentSkillId,
    bool clearCurrentSkill = false,
    Map<String, Set<String>>? completedLessons,
    Map<String, ReviewState>? reviews,
    Map<String, int>? xpByDay,
    int? dailyGoal,
  }) =>
      AppData(
        installed: installed ?? this.installed,
        currentSkillId: currentSkillId ??
            (clearCurrentSkill ? null : this.currentSkillId),
        completedLessons: completedLessons ?? this.completedLessons,
        reviews: reviews ?? this.reviews,
        xpByDay: xpByDay ?? this.xpByDay,
        dailyGoal: dailyGoal ?? this.dailyGoal,
      );

  // ── Queries ────────────────────────────────────────────────────────────────

  int get totalXp => xpByDay.values.fold(0, (a, b) => a + b);

  int xpOn(String day) => xpByDay[day] ?? 0;

  bool isLessonDone(String skillId, String lessonId) =>
      completedLessons[skillId]?.contains(lessonId) ?? false;

  int lessonsDone(Skill skill) => skill.lessons
      .where((l) => isLessonDone(skill.id, l.id))
      .length;

  /// First lesson not yet completed (lessons unlock in order), or null when
  /// the whole skill is done.
  Lesson? nextLesson(Skill skill) {
    for (final l in skill.lessons) {
      if (!isLessonDone(skill.id, l.id)) return l;
    }
    return null;
  }

  /// A lesson is open if it is done or it is the next one.
  bool isLessonUnlocked(Skill skill, Lesson lesson) =>
      isLessonDone(skill.id, lesson.id) || nextLesson(skill)?.id == lesson.id;

  /// Consecutive days with XP, ending today, or yesterday if nothing yet today.
  int streak(String today) {
    var day = xpOn(today) > 0 ? today : addDays(today, -1);
    var n = 0;
    while (xpOn(day) > 0) {
      n++;
      day = addDays(day, -1);
    }
    return n;
  }

  int get longestStreak {
    final days = xpByDay.entries.where((e) => e.value > 0).map((e) => e.key).toList()
      ..sort();
    var best = 0, run = 0;
    String? prev;
    for (final d in days) {
      run = (prev != null && addDays(prev, 1) == d) ? run + 1 : 1;
      if (run > best) best = run;
      prev = d;
    }
    return best;
  }

  // ── JSON ───────────────────────────────────────────────────────────────────

  String toJsonString() => jsonEncode({
        'v': 2,
        'installed': installed,
        'current': currentSkillId,
        'completed': completedLessons.map((k, v) => MapEntry(k, v.toList())),
        'reviews': reviews.map((k, v) => MapEntry(k, v.toJson())),
        'xp': xpByDay,
        'goal': dailyGoal,
      });

  factory AppData.fromJsonString(String s) {
    final j = jsonDecode(s) as Map<String, dynamic>;
    return AppData(
      installed: Map<String, String>.from(j['installed'] as Map? ?? {}),
      currentSkillId: j['current'] as String?,
      completedLessons: {
        for (final e in (j['completed'] as Map? ?? {}).entries)
          e.key as String: Set<String>.from(e.value as List),
      },
      reviews: {
        for (final e in (j['reviews'] as Map? ?? {}).entries)
          e.key as String:
              ReviewState.fromJson(Map<String, dynamic>.from(e.value as Map)),
      },
      xpByDay: Map<String, int>.from(j['xp'] as Map? ?? {}),
      dailyGoal: j['goal'] as int? ?? 20,
    );
  }
}

/// One quiz or drill to practise, with where it comes from.
class PracticeItem {
  final Skill skill;
  final Lesson lesson;
  final SkillStep step;
  final ReviewState? review;

  const PracticeItem(this.skill, this.lesson, this.step, this.review);

  String get key => practiceKey(skill.id, lesson.id, step.index);
}

/// All practisable steps from completed lessons of [skills].
List<PracticeItem> practiceDeck(AppData data, Iterable<Skill> skills) => [
      for (final s in skills)
        for (final l in s.lessons)
          if (data.isLessonDone(s.id, l.id))
            for (final st in l.practiceSteps)
              PracticeItem(s, l, st,
                  data.reviews[practiceKey(s.id, l.id, st.index)]),
    ];

/// Items due on [today], most overdue and weakest first.
List<PracticeItem> dueItems(
    AppData data, Iterable<Skill> skills, String today) {
  final due = practiceDeck(data, skills)
      .where((i) => i.review == null || i.review!.isDue(today))
      .toList()
    ..sort((a, b) {
      final da = a.review?.due ?? '', db = b.review?.due ?? '';
      final c = da.compareTo(db);
      return c != 0 ? c : (a.review?.box ?? 0).compareTo(b.review?.box ?? 0);
    });
  return due;
}

/// A practice session: due items first, topped up with the weakest items when
/// fewer than [size] are due.
List<PracticeItem> planSession(
    AppData data, Iterable<Skill> skills, String today,
    {int size = 8}) {
  final due = dueItems(data, skills, today);
  if (due.length >= size) return due.take(size).toList();
  final dueKeys = due.map((i) => i.key).toSet();
  final rest = practiceDeck(data, skills)
      .where((i) => !dueKeys.contains(i.key))
      .toList()
    ..sort((a, b) {
      final c = (a.review?.box ?? 0).compareTo(b.review?.box ?? 0);
      return c != 0 ? c : (a.review?.due ?? '').compareTo(b.review?.due ?? '');
    });
  return [...due, ...rest.take(size - due.length)];
}
