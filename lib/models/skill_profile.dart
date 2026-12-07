class SkillTask {
  final String id;
  final String title;
  final int points;
  /// 'once' | 'daily' | 'weekly' | 'monthly' | 'yearly'
  final String scheduleType;
  /// How many times this task must be done within the current period.
  final int repeatCount;
  /// "HH:MM" finish-by time (applies to all instances if instanceDueTimes empty).
  final String? dueTime;
  /// Per-instance due times for multi-rep daily tasks. Index 0 = rep 1.
  final List<String> instanceDueTimes;
  /// Weekdays (1=Mon..7=Sun) this weekly task should occur. Empty = any days.
  final List<int> weekdays;
  /// Long-form description / notes for this task.
  final String? description;
  /// Media URLs prefixed with 'image:' or 'video:'.
  final List<String> mediaUrls;
  /// Nested sub-tasks shown inside this task when expanded.
  final List<SkillTask> subTasks;

  const SkillTask({
    required this.id,
    required this.title,
    required this.points,
    this.scheduleType = 'once',
    this.repeatCount = 1,
    this.dueTime,
    this.instanceDueTimes = const [],
    this.weekdays = const [],
    this.description,
    this.mediaUrls = const [],
    this.subTasks = const [],
  });

  bool get isDaily => scheduleType == 'daily';
  bool get isWeekly => scheduleType == 'weekly';
  bool get isMonthly => scheduleType == 'monthly';
  bool get isYearly => scheduleType == 'yearly';
  bool get isMultiInstance => repeatCount > 1;
  bool get hasSubTasks => subTasks.isNotEmpty;
  bool get hasRichContent =>
      description != null || mediaUrls.isNotEmpty || hasSubTasks;

  /// Storage key for instance [n] (1-based).
  String instanceKey(int n) =>
      repeatCount == 1 ? id : '${id}_inst_$n';

  /// Due time for a specific instance (falls back to [dueTime]).
  String? instanceDueTime(int n) {
    final idx = n - 1;
    if (idx >= 0 && idx < instanceDueTimes.length) {
      return instanceDueTimes[idx];
    }
    return dueTime;
  }
}

class SkillProfile {
  final String id;
  final String title;
  final String description;
  final Map<String, int> targetMetrics;
  final List<String> tags;
  final List<SkillTask> tasks;

  const SkillProfile({
    required this.id,
    required this.title,
    required this.description,
    required this.targetMetrics,
    required this.tags,
    required this.tasks,
  });

  int get totalWisdom => targetMetrics['wisdom'] ?? 0;
  int get totalStrength => targetMetrics['strength'] ?? 0;
  int get totalEndurance => targetMetrics['endurance'] ?? 0;

  /// Serialize this profile back to the canonical markdown format.
  String toMarkdown() {
    final buf = StringBuffer();

    // ── YAML frontmatter ──────────────────────────────────────────────────────
    buf.writeln('---');
    buf.writeln('id: $id');
    if (targetMetrics.isNotEmpty) {
      buf.writeln('target_metrics:');
      for (final e in targetMetrics.entries) {
        buf.writeln('  ${e.key}: ${e.value}');
      }
    }
    if (tags.isNotEmpty) {
      buf.writeln('tags:');
      for (final t in tags) { buf.writeln('  - $t'); }
    }
    buf.writeln('---');
    buf.writeln();

    // ── Skill header ──────────────────────────────────────────────────────────
    buf.writeln('# $title');
    buf.writeln();
    if (description.isNotEmpty) {
      buf.writeln(description);
      buf.writeln();
    }

    // ── Tasks ─────────────────────────────────────────────────────────────────
    for (final task in tasks) {
      buf.write('- [ ] ${task.title} {points:${task.points}');
      if (task.scheduleType != 'once') buf.write(', type:${task.scheduleType}');
      if (task.repeatCount > 1) buf.write(', repeat:${task.repeatCount}');
      if (task.dueTime != null) buf.write(', due:${task.dueTime}');
      if (task.instanceDueTimes.isNotEmpty) {
        buf.write(', dues:[${task.instanceDueTimes.join(',')}]');
      }
      if (task.weekdays.isNotEmpty) {
        buf.write(', weekdays:[${task.weekdays.join(',')}]');
      }
      buf.writeln('}');

      if (task.description != null) buf.writeln('  ${task.description}');
      for (final url in task.mediaUrls) { buf.writeln('  [$url]'); }
      for (final sub in task.subTasks) {
        buf.write('  - [ ] ${sub.title} {points:${sub.points}');
        if (sub.scheduleType != 'once') {
          buf.write(', type:${sub.scheduleType}');
        }
        buf.writeln('}');
      }
    }

    return buf.toString();
  }
}
