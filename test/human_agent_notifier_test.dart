import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:human_agent_protocol/state/human_agent_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late ProviderContainer container;

  Future<HumanMetrics> read() => container.read(humanAgentProvider.future);
  HumanAgentNotifier notifier() => container.read(humanAgentProvider.notifier);

  setUp(() {
    SharedPreferences.setMockInitialValues({
      'wisdom': 5,
      'active_skills': ['gym_workout_v1'],
    });
    container = ProviderContainer();
  });
  tearDown(() => container.dispose());

  test('build loads persisted values', () async {
    final m = await read();
    expect(m.wisdom, 5);
    expect(m.activeSkills, ['gym_workout_v1']);
  });

  test('toggling a task adds then removes points and persists', () async {
    await read();
    await notifier().toggleTaskCompletion('x', false, 10, 4, 0);
    var m = container.read(humanAgentProvider).requireValue;
    final mult = m.penaltyMultiplier;
    expect(m.wisdom, 5 + (10 * mult).round());
    expect(m.strength, (4 * mult).round());
    expect(m.isTaskCompletedToday('x'), isTrue);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('task_date_x'), isNotNull);

    await notifier().toggleTaskCompletion('x', true, 10, 4, 0);
    m = container.read(humanAgentProvider).requireValue;
    expect(m.isTaskCompletedToday('x'), isFalse);
    expect(prefs.getString('task_date_x'), isNull);
    expect(m.strength, 0); // clamped at zero
  });

  test('install / uninstall skills', () async {
    await read();
    await notifier().installSkill('guitar_v1');
    await notifier().installSkill('guitar_v1'); // idempotent
    expect(container.read(humanAgentProvider).requireValue.activeSkills,
        ['gym_workout_v1', 'guitar_v1']);
    await notifier().uninstallSkill('gym_workout_v1');
    expect(container.read(humanAgentProvider).requireValue.activeSkills,
        ['guitar_v1']);
  });

  test('removing a custom skill also deactivates it', () async {
    await read();
    await notifier().addCustomSkill('---\nid: mine_v1\n---\n# Mine');
    await notifier().installSkill('mine_v1');
    await notifier().removeCustomSkill('mine_v1');
    final m = container.read(humanAgentProvider).requireValue;
    expect(m.customSkillMarkdowns, isEmpty);
    expect(m.activeSkills, isNot(contains('mine_v1')));
  });
}
