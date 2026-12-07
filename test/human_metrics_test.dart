import 'package:flutter_test/flutter_test.dart';
import 'package:human_agent_protocol/state/human_agent_state.dart';

void main() {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day, 0, 1);
  final startOfWeek = DateTime(now.year, now.month, now.day - (now.weekday - 1));
  final lastWeek = startOfWeek.subtract(const Duration(days: 1));
  final lastYear = DateTime(now.year - 1, 6, 1);

  HumanMetrics withDates(Map<String, DateTime> d) => HumanMetrics(
      completedTasksDates: d.map((k, v) => MapEntry(k, v.toIso8601String())));

  test('daily completion only counts today', () {
    final m = withDates({'a': today, 'b': today.subtract(const Duration(days: 1))});
    expect(m.isTaskCompletedToday('a'), isTrue);
    expect(m.isTaskCompletedToday('b'), isFalse);
    expect(m.isTaskCompletedToday('missing'), isFalse);
  });

  test('weekly completion resets on Monday', () {
    final m = withDates({'a': startOfWeek, 'b': lastWeek});
    expect(m.isTaskCompletedThisWeek('a'), isTrue);
    expect(m.isTaskCompletedThisWeek('b'), isFalse);
  });

  test('monthly and yearly windows', () {
    final m = withDates({'a': today, 'b': lastYear});
    expect(m.isTaskCompletedThisMonth('a'), isTrue);
    expect(m.isTaskCompletedThisYear('a'), isTrue);
    expect(m.isTaskCompletedThisYear('b'), isFalse);
  });

  test('one-off tasks stay complete forever', () {
    final m = withDates({'a': lastYear});
    expect(m.checkIsTaskValidlyComplete('a', false, false), isTrue);
    expect(m.checkIsTaskValidlyComplete('a', true, false), isFalse);
  });

  test('completedInstanceCount counts only in-period instances', () {
    final m = withDates({
      't_inst_1': today,
      't_inst_2': lastWeek,
      't_inst_3': today,
      'single': today,
    });
    expect(m.completedInstanceCount('t', 3, false, true), 2);
    expect(m.completedInstanceCount('single', 1, true, false), 1);
  });

  test('due override wins over original', () {
    const m = HumanMetrics(taskDueOverrides: {'a': '09:00'});
    expect(m.effectiveDueTime('a', '08:00'), '09:00');
    expect(m.effectiveDueTime('b', '08:00'), '08:00');
  });
}
