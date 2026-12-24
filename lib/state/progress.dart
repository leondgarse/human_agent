import 'dart:convert';

import '../models/skill.dart';

/// Self-rating after practising a quiz or drill.
enum Rating { hard, ok, easy }

/// Days until an item comes back, by Leitner box.
const reviewIntervals = [1, 2, 4, 8, 16, 32];

const xpPerLesson = 10;
const xpPerfectBonus = 5;
const xpPerPracticeItem = 2;
const xpPerRoutine = 10;
const xpPerLog = 5;

String dayKey(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

DateTime parseDay(String key) => DateTime.parse(key);

String addDays(String key, int days) {
  final d = parseDay(key);
  return dayKey(DateTime(d.year, d.month, d.day + days));
}

/// Monday of the week containing [day].
String weekStart(String day) => addDays(day, 1 - parseDay(day).weekday);

/// One entry in the training log: a routine done, a drill measured, or a
/// free-form session.
class LogEntry {
  /// Unique id (creation time in microseconds).
  final String id;
  final String skillId;

  /// yyyy-mm-dd
  final String day;
  final String? routineId;
  final String? lessonId;

  /// metric id → value (seconds for durations).
  final Map<String, double> values;
  final String? note;

  const LogEntry({
    required this.id,
    required this.skillId,
    required this.day,
    this.routineId,
    this.lessonId,
    this.values = const {},
    this.note,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'skill': skillId,
        'day': day,
        if (routineId != null) 'routine': routineId,
        if (lessonId != null) 'lesson': lessonId,
        if (values.isNotEmpty) 'values': values,
        if (note != null && note!.isNotEmpty) 'note': note,
      };

  factory LogEntry.fromJson(Map<String, dynamic> j) => LogEntry(
        id: j['id'] as String,
        skillId: j['skill'] as String,
        day: j['day'] as String,
        routineId: j['routine'] as String?,
        lessonId: j['lesson'] as String?,
        values: {
          for (final e in (j['values'] as Map? ?? {}).entries)
            e.key as String: (e.value as num).toDouble(),
        },
        note: j['note'] as String?,
      );
}

/// One time a drill was done, in a lesson, a review or a routine.
class DrillRecord {
  /// Unique id; empty until saved.
  final String id;
  final String skillId;

  /// The drill's title. Drills with the same title in a skill share a history,
  /// so "Push and glide" is one drill whether it's in a lesson or a routine.
  final String drill;

  /// yyyy-mm-dd
  final String day;

  /// Null in routines, which don't ask.
  final Rating? rating;

  /// Counted with the tracker; null if it wasn't used.
  final int? reps;
  final int? seconds;

  /// The number the drill asked for, with its metric id.
  final String? metricId;
  final double? value;
  final String? note;

  const DrillRecord({
    this.id = '',
    required this.skillId,
    required this.drill,
    required this.day,
    this.rating,
    this.reps,
    this.seconds,
    this.metricId,
    this.value,
    this.note,
  });

  DrillRecord saved(String id, {String? day}) => DrillRecord(
        id: id,
        skillId: skillId,
        drill: drill,
        day: day ?? this.day,
        rating: rating,
        reps: reps,
        seconds: seconds,
        metricId: metricId,
        value: value,
        note: note,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'skill': skillId,
        'drill': drill,
        'day': day,
        if (rating != null) 'rating': rating!.name,
        if (reps != null) 'reps': reps,
        if (seconds != null) 'seconds': seconds,
        if (value != null) ...{'metric': metricId, 'value': value},
        if (note != null) 'note': note,
      };

  factory DrillRecord.fromJson(Map<String, dynamic> j) => DrillRecord(
        id: j['id'] as String,
        skillId: j['skill'] as String,
        drill: j['drill'] as String,
        day: j['day'] as String,
        rating: j['rating'] == null
            ? null
            : Rating.values.byName(j['rating'] as String),
        reps: j['reps'] as int?,
        seconds: j['seconds'] as int?,
        metricId: j['metric'] as String?,
        value: (j['value'] as num?)?.toDouble(),
        note: j['note'] as String?,
      );
}

/// [drills] by day, in the order they were done within a day.
List<DrillRecord> sortedDrills(Iterable<DrillRecord> drills) {
  final all = drills.indexed.toList()
    ..sort((a, b) {
      final c = a.$2.day.compareTo(b.$2.day);
      return c != 0 ? c : a.$1.compareTo(b.$1);
    });
  return [for (final (_, d) in all) d];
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

  /// skillId → lessons the learner says they already know. They unlock what
  /// follows, but earn no XP and aren't practised.
  final Map<String, Set<String>> knownLessons;

  /// practiceKey → review schedule.
  final Map<String, ReviewState> reviews;

  /// yyyy-mm-dd → XP earned that day.
  final Map<String, int> xpByDay;
  final int dailyGoal;

  /// Daily reminder time in minutes after midnight, or null for none.
  final int? reminderMinutes;

  /// Training log, oldest first.
  final List<LogEntry> logs;

  /// Every drill done, oldest first.
  final List<DrillRecord> drills;

  const AppData({
    this.installed = const {},
    this.currentSkillId,
    this.completedLessons = const {},
    this.knownLessons = const {},
    this.reviews = const {},
    this.xpByDay = const {},
    this.dailyGoal = 20,
    this.reminderMinutes,
    this.logs = const [],
    this.drills = const [],
  });

  AppData copyWith({
    Map<String, String>? installed,
    String? currentSkillId,
    bool clearCurrentSkill = false,
    Map<String, Set<String>>? completedLessons,
    Map<String, Set<String>>? knownLessons,
    Map<String, ReviewState>? reviews,
    Map<String, int>? xpByDay,
    int? dailyGoal,
    int? reminderMinutes,
    bool clearReminder = false,
    List<LogEntry>? logs,
    List<DrillRecord>? drills,
  }) =>
      AppData(
        installed: installed ?? this.installed,
        currentSkillId: currentSkillId ??
            (clearCurrentSkill ? null : this.currentSkillId),
        completedLessons: completedLessons ?? this.completedLessons,
        knownLessons: knownLessons ?? this.knownLessons,
        reviews: reviews ?? this.reviews,
        xpByDay: xpByDay ?? this.xpByDay,
        dailyGoal: dailyGoal ?? this.dailyGoal,
        reminderMinutes:
            clearReminder ? null : reminderMinutes ?? this.reminderMinutes,
        logs: logs ?? this.logs,
        drills: drills ?? this.drills,
      );

  // ── Queries ────────────────────────────────────────────────────────────────

  int get totalXp => xpByDay.values.fold(0, (a, b) => a + b);

  int xpOn(String day) => xpByDay[day] ?? 0;

  bool isLessonDone(String skillId, String lessonId) =>
      completedLessons[skillId]?.contains(lessonId) ?? false;

  /// Marked "I already know this" and not done since.
  bool isLessonKnown(String skillId, String lessonId) =>
      !isLessonDone(skillId, lessonId) &&
      (knownLessons[skillId]?.contains(lessonId) ?? false);

  /// Done or already known: the learner is past it.
  bool isLessonPassed(String skillId, String lessonId) =>
      isLessonDone(skillId, lessonId) || isLessonKnown(skillId, lessonId);

  int lessonsPassed(Skill skill) => skill.lessons
      .where((l) => isLessonPassed(skill.id, l.id))
      .length;

  /// First lesson not yet passed (lessons unlock in order), or null when the
  /// whole skill is.
  Lesson? nextLesson(Skill skill) {
    for (final l in skill.lessons) {
      if (!isLessonPassed(skill.id, l.id)) return l;
    }
    return null;
  }

  /// A lesson is open if it is passed or it is the next one.
  bool isLessonUnlocked(Skill skill, Lesson lesson) =>
      isLessonPassed(skill.id, lesson.id) || nextLesson(skill)?.id == lesson.id;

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

  // ── Drill history ──────────────────────────────────────────────────────────

  /// The history of one drill, oldest first.
  List<DrillRecord> drillHistory(String skillId, String drill) => drills
      .where((d) => d.skillId == skillId && d.drill == drill)
      .toList();

  DrillRecord? lastDrill(String skillId, String drill) {
    for (final d in drills.reversed) {
      if (d.skillId == skillId && d.drill == drill) return d;
    }
    return null;
  }

  // ── Routines and log ───────────────────────────────────────────────────────

  List<LogEntry> logsFor(String skillId) =>
      logs.where((e) => e.skillId == skillId).toList();

  /// Times [routine] was done in the current day/week containing [today].
  int routineCount(String skillId, Routine routine, String today) {
    final from = routine.period == RoutinePeriod.day ? today : weekStart(today);
    return logs
        .where((e) =>
            e.skillId == skillId &&
            e.routineId == routine.id &&
            e.day.compareTo(from) >= 0 &&
            e.day.compareTo(today) <= 0)
        .length;
  }

  bool isRoutineUnlocked(Skill skill, Routine routine) =>
      routine.afterLessonId == null ||
      isLessonPassed(skill.id, routine.afterLessonId!);

  /// Days of the current week (Mon–Sun) on which [routine] was done.
  Set<String> routineDaysThisWeek(String skillId, Routine routine, String today) {
    final from = weekStart(today);
    return {
      for (final e in logs)
        if (e.skillId == skillId &&
            e.routineId == routine.id &&
            e.day.compareTo(from) >= 0)
          e.day,
    };
  }

  /// Best value of [metric] so far, or null.
  double? best(String skillId, Metric metric) {
    double? b;
    for (final e in logs) {
      if (e.skillId != skillId) continue;
      final v = e.values[metric.id];
      if (v == null) continue;
      if (b == null || metric.isBetter(v, b)) b = v;
    }
    return metric.better == null ? null : b;
  }

  /// Most recent value of [metric], or null.
  double? latest(String skillId, String metricId) {
    for (final e in logs.reversed) {
      if (e.skillId == skillId && e.values.containsKey(metricId)) {
        return e.values[metricId];
      }
    }
    return null;
  }

  // ── JSON ───────────────────────────────────────────────────────────────────

  String toJsonString() => jsonEncode({
        'v': 2,
        'installed': installed,
        'current': currentSkillId,
        'completed': completedLessons.map((k, v) => MapEntry(k, v.toList())),
        if (knownLessons.isNotEmpty)
          'known': knownLessons.map((k, v) => MapEntry(k, v.toList())),
        'reviews': reviews.map((k, v) => MapEntry(k, v.toJson())),
        'xp': xpByDay,
        'goal': dailyGoal,
        if (reminderMinutes != null) 'reminder': reminderMinutes,
        'logs': [for (final e in logs) e.toJson()],
        if (drills.isNotEmpty) 'drills': [for (final d in drills) d.toJson()],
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
      knownLessons: {
        for (final e in (j['known'] as Map? ?? {}).entries)
          e.key as String: Set<String>.from(e.value as List),
      },
      reviews: {
        for (final e in (j['reviews'] as Map? ?? {}).entries)
          e.key as String:
              ReviewState.fromJson(Map<String, dynamic>.from(e.value as Map)),
      },
      xpByDay: Map<String, int>.from(j['xp'] as Map? ?? {}),
      dailyGoal: j['goal'] as int? ?? 20,
      reminderMinutes: j['reminder'] as int?,
      logs: [
        for (final e in (j['logs'] as List? ?? const []))
          LogEntry.fromJson(Map<String, dynamic>.from(e as Map)),
      ],
      drills: [
        for (final e in (j['drills'] as List? ?? const []))
          DrillRecord.fromJson(Map<String, dynamic>.from(e as Map)),
      ],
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

/// A routine with its status for today.
class RoutineStatus {
  final Skill skill;
  final Routine routine;

  /// Done so far in this period (day or week).
  final int done;
  final bool unlocked;

  const RoutineStatus(this.skill, this.routine, this.done, this.unlocked);

  bool get complete => done >= routine.times;

  /// Still to do in this period.
  bool get due => unlocked && !complete;
}

/// Every routine of [skills] with its progress, due ones first, daily before
/// weekly.
List<RoutineStatus> routineStatuses(
    AppData data, Iterable<Skill> skills, String today) {
  final out = [
    for (final s in skills)
      for (final r in s.routines)
        RoutineStatus(s, r, data.routineCount(s.id, r, today),
            data.isRoutineUnlocked(s, r)),
  ];
  int rank(RoutineStatus x) => x.due ? 0 : (x.unlocked ? 1 : 2);
  out.sort((a, b) {
    final c = rank(a).compareTo(rank(b));
    if (c != 0) return c;
    return a.routine.period.index.compareTo(b.routine.period.index);
  });
  return out;
}
