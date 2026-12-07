import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

class HumanMetrics {
  final int wisdom;
  final int strength;
  final int endurance;
  final double penaltyMultiplier;
  final Map<String, String> completedTasksDates; // key -> ISO8601
  final Map<String, String> taskDueOverrides; // taskId -> "HH:MM"
  final List<String> activeSkills;
  final List<String> customSkillMarkdowns;

  const HumanMetrics({
    this.wisdom = 0,
    this.strength = 0,
    this.endurance = 0,
    this.penaltyMultiplier = 1.0,
    this.completedTasksDates = const {},
    this.taskDueOverrides = const {},
    this.activeSkills = const [],
    this.customSkillMarkdowns = const [],
  });

  HumanMetrics copyWith({
    int? wisdom,
    int? strength,
    int? endurance,
    double? penaltyMultiplier,
    Map<String, String>? completedTasksDates,
    Map<String, String>? taskDueOverrides,
    List<String>? activeSkills,
    List<String>? customSkillMarkdowns,
  }) {
    return HumanMetrics(
      wisdom: wisdom ?? this.wisdom,
      strength: strength ?? this.strength,
      endurance: endurance ?? this.endurance,
      penaltyMultiplier: penaltyMultiplier ?? this.penaltyMultiplier,
      completedTasksDates: completedTasksDates ?? this.completedTasksDates,
      taskDueOverrides: taskDueOverrides ?? this.taskDueOverrides,
      activeSkills: activeSkills ?? this.activeSkills,
      customSkillMarkdowns: customSkillMarkdowns ?? this.customSkillMarkdowns,
    );
  }

  // ── Pure query helpers ────────────────────────────────────────────────────

  bool isTaskCompletedToday(String taskId) {
    final dateStr = completedTasksDates[taskId];
    if (dateStr == null || dateStr.isEmpty) return false;
    final completed = DateTime.parse(dateStr);
    final now = DateTime.now();
    return completed.year == now.year &&
        completed.month == now.month &&
        completed.day == now.day;
  }

  bool isTaskCompletedThisWeek(String taskId) {
    final dateStr = completedTasksDates[taskId];
    if (dateStr == null || dateStr.isEmpty) return false;
    final completed = DateTime.parse(dateStr);
    final now = DateTime.now();
    final startOfWeek =
        DateTime(now.year, now.month, now.day - (now.weekday - 1));
    return !completed.isBefore(startOfWeek);
  }

  bool isTaskCompletedThisMonth(String taskId) {
    final dateStr = completedTasksDates[taskId];
    if (dateStr == null || dateStr.isEmpty) return false;
    final completed = DateTime.parse(dateStr);
    final now = DateTime.now();
    return completed.year == now.year && completed.month == now.month;
  }

  bool isTaskCompletedThisYear(String taskId) {
    final dateStr = completedTasksDates[taskId];
    if (dateStr == null || dateStr.isEmpty) return false;
    final completed = DateTime.parse(dateStr);
    return completed.year == DateTime.now().year;
  }

  bool checkIsTaskValidlyComplete(String taskId, bool isDaily, bool isWeekly,
      {bool isMonthly = false, bool isYearly = false}) {
    if (isDaily) return isTaskCompletedToday(taskId);
    if (isWeekly) return isTaskCompletedThisWeek(taskId);
    if (isMonthly) return isTaskCompletedThisMonth(taskId);
    if (isYearly) return isTaskCompletedThisYear(taskId);
    return completedTasksDates.containsKey(taskId);
  }

  int completedInstanceCount(
      String baseTaskId, int repeatCount, bool isDaily, bool isWeekly,
      {bool isMonthly = false, bool isYearly = false}) {
    if (repeatCount == 1) {
      return checkIsTaskValidlyComplete(baseTaskId, isDaily, isWeekly,
              isMonthly: isMonthly, isYearly: isYearly)
          ? 1
          : 0;
    }
    int count = 0;
    for (int i = 1; i <= repeatCount; i++) {
      if (checkIsTaskValidlyComplete(
          '${baseTaskId}_inst_$i', isDaily, isWeekly,
          isMonthly: isMonthly, isYearly: isYearly)) {
        count++;
      }
    }
    return count;
  }

  /// Effective due time for a task (override takes precedence).
  String? effectiveDueTime(String taskId, String? original) =>
      taskDueOverrides[taskId] ?? original;
}

// ── Notifier ──────────────────────────────────────────────────────────────────

class HumanAgentNotifier extends AsyncNotifier<HumanMetrics> {
  late SharedPreferences _prefs;

  @override
  Future<HumanMetrics> build() async {
    _prefs = await SharedPreferences.getInstance();

    final savedWisdom = _prefs.getInt('wisdom') ?? 0;
    final savedStrength = _prefs.getInt('strength') ?? 0;
    final savedEndurance = _prefs.getInt('endurance') ?? 0;
    final savedActiveSkills = _prefs.getStringList('active_skills') ?? [];
    final savedCustomSkills = _prefs.getStringList('custom_skills') ?? [];

    final Map<String, String> loadedTasks = {};
    final Map<String, String> loadedDues = {};
    for (final key in _prefs.getKeys()) {
      if (key.startsWith('task_date_')) {
        loadedTasks[key.substring(10)] = _prefs.getString(key) ?? '';
      } else if (key.startsWith('task_due_')) {
        loadedDues[key.substring(9)] = _prefs.getString(key) ?? '';
      }
    }

    final base = HumanMetrics(
      wisdom: savedWisdom,
      strength: savedStrength,
      endurance: savedEndurance,
      completedTasksDates: loadedTasks,
      taskDueOverrides: loadedDues,
      activeSkills: savedActiveSkills,
      customSkillMarkdowns: savedCustomSkills,
    );
    return _applyDailyPenalty(base);
  }

  HumanMetrics _applyDailyPenalty(HumanMetrics metrics) {
    final now = DateTime.now();
    final pastDeadline =
        now.hour > 7 || (now.hour == 7 && now.minute >= 30);

    final morningDone =
        metrics.isTaskCompletedToday('morning_routine_v1_task_0') &&
            metrics.isTaskCompletedToday('morning_routine_v1_task_1') &&
            metrics.isTaskCompletedToday('morning_routine_v1_task_2');

    final penalty = pastDeadline && !morningDone ? 0.8 : 1.0;
    return metrics.copyWith(penaltyMultiplier: penalty);
  }

  void evaluateDailyDaemon() {
    final current = state.value;
    if (current == null) return;
    state = AsyncData(_applyDailyPenalty(current));
  }

  Future<void> toggleTaskCompletion(
    String taskId,
    bool isCurrentlyConsideredComplete,
    int wisdomGain,
    int strengthGain,
    int enduranceGain,
  ) async {
    final current = state.requireValue;
    final targetState = !isCurrentlyConsideredComplete;

    final mult = targetState ? current.penaltyMultiplier : 1.0;
    final actualWisdom =
        targetState ? (wisdomGain * mult).round() : -wisdomGain;
    final actualStrength =
        targetState ? (strengthGain * mult).round() : -strengthGain;
    final actualEndurance =
        targetState ? (enduranceGain * mult).round() : -enduranceGain;

    final newWisdom = (current.wisdom + actualWisdom).clamp(0, 9999);
    final newStrength = (current.strength + actualStrength).clamp(0, 9999);
    final newEndurance = (current.endurance + actualEndurance).clamp(0, 9999);

    final updatedTasks =
        Map<String, String>.from(current.completedTasksDates);
    if (targetState) {
      final nowStr = DateTime.now().toIso8601String();
      updatedTasks[taskId] = nowStr;
      await _prefs.setString('task_date_$taskId', nowStr);
    } else {
      updatedTasks.remove(taskId);
      await _prefs.remove('task_date_$taskId');
    }

    await _prefs.setInt('wisdom', newWisdom);
    await _prefs.setInt('strength', newStrength);
    await _prefs.setInt('endurance', newEndurance);

    final updated = current.copyWith(
      wisdom: newWisdom,
      strength: newStrength,
      endurance: newEndurance,
      completedTasksDates: updatedTasks,
    );
    state = AsyncData(_applyDailyPenalty(updated));
  }

  Future<void> setTaskDueTime(String taskId, String? time) async {
    final current = state.requireValue;
    final updated = Map<String, String>.from(current.taskDueOverrides);
    if (time == null) {
      updated.remove(taskId);
      await _prefs.remove('task_due_$taskId');
    } else {
      updated[taskId] = time;
      await _prefs.setString('task_due_$taskId', time);
    }
    state = AsyncData(current.copyWith(taskDueOverrides: updated));
  }

  Future<void> installSkill(String skillId) async {
    final current = state.requireValue;
    if (!current.activeSkills.contains(skillId)) {
      final updated = List<String>.from(current.activeSkills)..add(skillId);
      await _prefs.setStringList('active_skills', updated);
      state = AsyncData(current.copyWith(activeSkills: updated));
    }
  }

  Future<void> uninstallSkill(String skillId) async {
    final current = state.requireValue;
    final updated = List<String>.from(current.activeSkills)..remove(skillId);
    await _prefs.setStringList('active_skills', updated);
    state = AsyncData(current.copyWith(activeSkills: updated));
  }

  Future<void> addCustomSkill(String markdownContent) async {
    final current = state.requireValue;
    final updated =
        List<String>.from(current.customSkillMarkdowns)..add(markdownContent);
    await _prefs.setStringList('custom_skills', updated);
    state = AsyncData(current.copyWith(customSkillMarkdowns: updated));
  }

  Future<void> removeCustomSkill(String skillId) async {
    final current = state.requireValue;
    // Remove the markdown whose id: line matches skillId.
    final updated = current.customSkillMarkdowns
        .where((md) => !md.contains('id: $skillId'))
        .toList();
    await _prefs.setStringList('custom_skills', updated);
    final updatedActive = List<String>.from(current.activeSkills)
      ..remove(skillId);
    await _prefs.setStringList('active_skills', updatedActive);
    state = AsyncData(current.copyWith(
      customSkillMarkdowns: updated,
      activeSkills: updatedActive,
    ));
  }
}

final humanAgentProvider =
    AsyncNotifierProvider<HumanAgentNotifier, HumanMetrics>(() {
  return HumanAgentNotifier();
});
