import '../models/skill.dart';
import 'progress.dart';

/// Reminders are planned this many days ahead, every time something changes.
/// Someone who stops opening the app stops being reminded after that.
const reminderDays = 14;

class PlannedReminder {
  final DateTime when;
  final String title;
  final String body;

  const PlannedReminder(this.when, this.title, this.body);
}

/// The notifications to schedule at [now], each with what is waiting on its
/// day. Today is left out once the daily goal is met.
List<PlannedReminder> planReminders(
    AppData data, List<Skill> skills, DateTime now) {
  final minutes = data.reminderMinutes;
  if (minutes == null || skills.isEmpty) return const [];
  final out = <PlannedReminder>[];
  for (var i = 0; i < reminderDays; i++) {
    // Built from date parts, so the clock time holds across DST changes.
    final when = DateTime(
        now.year, now.month, now.day + i, minutes ~/ 60, minutes % 60);
    if (!when.isAfter(now)) continue;
    final day = dayKey(when);
    if (data.xpOn(day) >= data.dailyGoal) continue;
    final body = _body(data, skills, day);
    if (body == null) continue;
    final streak = data.streak(day);
    out.add(PlannedReminder(
      when,
      streak > 1 ? 'Keep your $streak-day streak' : 'Time to practise',
      body,
    ));
  }
  return out;
}

String? _body(AppData data, List<Skill> skills, String day) {
  String count(int n, String one) => '$n $one${n == 1 ? '' : 's'}';
  final practice = dueItems(data, skills, day).length;
  final routines = routineStatuses(data, skills, day).where((r) => r.due).length;
  if (practice + routines > 0) {
    return '${[
      if (routines > 0) count(routines, 'routine'),
      if (practice > 0) '${count(practice, 'exercise')} to review',
    ].join(' and ')} waiting today.';
  }
  final skill = skills.firstWhere((s) => s.id == data.currentSkillId,
      orElse: () => skills.first);
  final next = data.nextLesson(skill);
  return next == null ? null : 'Next in ${skill.name}: ${next.title}.';
}
