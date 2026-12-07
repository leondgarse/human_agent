import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/skill.dart';
import '../state/app_state.dart';
import '../state/progress.dart';
import 'session_screens.dart';
import 'shell.dart';
import 'theme.dart';
import 'widgets.dart';

class PracticeTab extends ConsumerWidget {
  const PracticeTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(appProvider).requireValue;
    final skills = ref.watch(installedSkillsProvider);
    final today = ref.watch(todayProvider);
    final deck = practiceDeck(data, skills);
    final due = dueItems(data, skills, today);

    void start(List<PracticeItem> items) {
      if (items.isEmpty) return;
      Navigator.of(context).push(MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => PracticeScreen(items: items),
      ));
    }

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 32),
          children: [
            Text('Practice', style: Theme.of(context).textTheme.headlineMedium),
            const SizedBox(height: 4),
            const Text(
              'Drills and quizzes from finished lessons come back just before you forget them.',
              style: TextStyle(color: C.inkSoft, fontSize: 15, height: 1.4),
            ),
            const SizedBox(height: 20),
            if (deck.isEmpty)
              Panel(
                child: EmptyState(
                  icon: Icons.fitness_center_rounded,
                  title: 'Nothing to practise yet',
                  message:
                      'Finish a lesson and its drills and quizzes will show up here.',
                  action: ChunkyButton(
                    label: 'Start a lesson',
                    expand: false,
                    onPressed: () =>
                        ref.read(tabProvider.notifier).go(AppTab.learn),
                  ),
                ),
              )
            else ...[
              _TodayCard(
                dueCount: due.length,
                deckSize: deck.length,
                onStart: () => start(planSession(data, skills, today)),
              ),
              const SizedBox(height: 24),
              const Text('BY SKILL',
                  style: TextStyle(
                      color: C.inkSoft,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.2,
                      fontSize: 13)),
              const SizedBox(height: 10),
              for (final s in skills)
                if (practiceDeck(data, [s]).isNotEmpty) ...[
                  _SkillPracticeRow(
                    skill: s,
                    due: dueItems(data, [s], today).length,
                    total: practiceDeck(data, [s]).length,
                    onTap: () => start(planSession(data, [s], today)),
                  ),
                  const SizedBox(height: 10),
                ],
              const SizedBox(height: 14),
              const _HowItWorks(),
            ],
          ],
        ),
      ),
    );
  }
}

class _TodayCard extends StatelessWidget {
  final int dueCount;
  final int deckSize;
  final VoidCallback onStart;

  const _TodayCard(
      {required this.dueCount, required this.deckSize, required this.onStart});

  @override
  Widget build(BuildContext context) {
    final allCaughtUp = dueCount == 0;
    return Container(
      decoration: BoxDecoration(
        color: shade(C.primary, 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      padding: const EdgeInsets.only(bottom: 4),
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: C.primary,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Icon(Icons.bolt_rounded, color: Colors.white, size: 28),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                allCaughtUp ? 'All caught up!' : "Today's practice",
                style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 22),
              ),
            ),
          ]),
          const SizedBox(height: 6),
          Text(
            allCaughtUp
                ? 'Nothing is due. Practise your weakest items anyway?'
                : '${plural(dueCount, 'item')} due · $deckSize in your deck',
            style: TextStyle(
                color: Colors.white.withValues(alpha: 0.9), fontSize: 16),
          ),
          const SizedBox(height: 18),
          ChunkyButton(
            label: allCaughtUp ? 'Extra practice' : 'Start practice',
            color: Colors.white,
            textColor: C.primary,
            onPressed: onStart,
          ),
        ]),
      ),
    );
  }
}

class _SkillPracticeRow extends StatelessWidget {
  final Skill skill;
  final int due;
  final int total;
  final VoidCallback onTap;

  const _SkillPracticeRow(
      {required this.skill,
      required this.due,
      required this.total,
      required this.onTap});

  @override
  Widget build(BuildContext context) {
    final color = skillColor(skill.color);
    return Panel(
      onTap: onTap,
      padding: const EdgeInsets.all(12),
      child: Row(children: [
        SkillIcon(icon: skill.icon, color: color, size: 44),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(skill.name,
                style:
                    const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            const SizedBox(height: 2),
            Text(total == 1 ? '1 item to practise' : '$total items to practise',
                style: const TextStyle(color: C.inkSoft)),
          ]),
        ),
        if (due > 0)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: tint(C.streak, 0.85),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text('$due due',
                style: TextStyle(
                    color: shade(C.streak, 0.1), fontWeight: FontWeight.w800)),
          )
        else
          const Icon(Icons.check_circle_rounded, color: C.good),
        const SizedBox(width: 4),
        const Icon(Icons.chevron_right_rounded, color: C.inkFaint),
      ]),
    );
  }
}

class _HowItWorks extends StatelessWidget {
  const _HowItWorks();

  @override
  Widget build(BuildContext context) {
    return const Panel(
      color: Colors.transparent,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('How practice works',
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
        SizedBox(height: 8),
        Text(
          'After each drill, rate it Hard, OK or Easy. Hard items come back '
          'tomorrow; the easier something feels, the longer it waits '
          '(up to a month). Quizzes you get right count as OK, misses as Hard.',
          style: TextStyle(color: C.inkSoft, height: 1.45),
        ),
      ]),
    );
  }
}
