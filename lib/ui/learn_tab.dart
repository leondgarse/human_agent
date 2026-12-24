import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/skill.dart';
import '../services/catalog.dart';
import '../state/app_state.dart';
import '../state/progress.dart';
import 'ai_course_screen.dart';
import 'landscape.dart';
import 'level_sheet.dart';
import 'session_screens.dart';
import 'shell.dart';
import 'theme.dart';
import 'widgets.dart';

class LearnTab extends ConsumerWidget {
  const LearnTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(appProvider).requireValue;
    final skill = ref.watch(currentSkillProvider);
    final today = ref.watch(todayProvider);

    if (skill == null) return const _Onboarding();

    final next = data.nextLesson(skill);
    final done = data.lessonsPassed(skill);
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            _TopBar(skill: skill, data: data, today: today),
            _UpdateBanner(skill: skill),
            Expanded(
              child: SingleChildScrollView(
                key: ValueKey(skill.id),
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (next != null)
                      _NextLesson(skill: skill, lesson: next, done: done)
                    else
                      _SkillDone(skill: skill),
                    if (done == 0) ...[
                      const SizedBox(height: 10),
                      _LevelBanner(skill: skill),
                    ],
                    const SizedBox(height: 16),
                    _DailyGoalCard(data: data, today: today),
                    if (skill.routines.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      _PlanBanner(skill: skill, data: data, today: today),
                    ],
                    const SizedBox(height: 26),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Course outline',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                        ),
                        TextButton(
                          onPressed: () => showLevelSheet(context, skill),
                          child: const Text('My level'),
                        ),
                        TextButton(
                          onPressed: () => openAiCourse(context, adapt: skill),
                          child: const Text('Adapt'),
                        ),
                      ],
                    ),
                    for (final (index, unit) in skill.units.indexed)
                      _Unit(
                        skill: skill,
                        index: index,
                        unit: unit,
                        data: data,
                        next: next,
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Offers people who aren't beginners a later starting point.
class _LevelBanner extends StatelessWidget {
  final Skill skill;

  const _LevelBanner({required this.skill});

  @override
  Widget build(BuildContext context) => Panel(
    padding: const EdgeInsets.all(14),
    onTap: () => showLevelSheet(context, skill),
    child: const Row(
      children: [
        Icon(Icons.fast_forward_rounded, color: C.primary),
        SizedBox(width: 12),
        Expanded(
          child: Text(
            'Know the basics already? Start at your level',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
        Icon(Icons.chevron_right_rounded, color: C.inkSoft),
      ],
    ),
  );
}

/// Shown when the catalog (bundled or GitHub) has a newer version of [skill].
class _UpdateBanner extends ConsumerStatefulWidget {
  final Skill skill;

  const _UpdateBanner({required this.skill});

  @override
  ConsumerState<_UpdateBanner> createState() => _UpdateBannerState();
}

class _UpdateBannerState extends ConsumerState<_UpdateBanner> {
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final catalog = ref.watch(catalogProvider).value;
    CatalogEntry? entry;
    for (final e in catalog?.entries ?? const <CatalogEntry>[]) {
      if (e.id == widget.skill.id && e.version > widget.skill.version) {
        entry = e;
      }
    }
    if (entry == null) return const SizedBox.shrink();
    final newer = entry;
    final color = skillColor(widget.skill.color);

    Future<void> update() async {
      setState(() => _busy = true);
      try {
        final md =
            newer.markdown ??
            await ref.read(catalogServiceProvider).fetch(newer);
        await ref.read(appProvider.notifier).installSkill(md);
        if (context.mounted) {
          showToast(context, 'Updated ${newer.name} to v${newer.version}');
        }
      } catch (e) {
        if (context.mounted) showToast(context, 'Update failed: $e');
      } finally {
        if (mounted) setState(() => _busy = false);
      }
    }

    final extras = [
      if (newer.videos > 0) plural(newer.videos, 'video'),
      if (newer.routines > 0) plural(newer.routines, 'routine'),
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 2),
      child: Panel(
        color: tint(color, 0.9),
        borderColor: tint(color, 0.5),
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Icon(Icons.system_update_alt_rounded, color: shade(color, 0.1)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Version ${newer.version} is available',
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 16,
                    ),
                  ),
                  Text(
                    extras.isEmpty
                        ? 'You have v${widget.skill.version}.'
                        : 'Now with ${extras.join(' and ')}. You have v${widget.skill.version}.',
                    style: const TextStyle(color: C.inkSoft),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            ChunkyButton(
              label: 'Update',
              expand: false,
              color: color,
              onPressed: _busy ? null : update,
            ),
          ],
        ),
      ),
    );
  }
}

/// "Training plan: 2 to do" with a link to the Today tab.
class _PlanBanner extends ConsumerWidget {
  final Skill skill;
  final AppData data;
  final String today;

  const _PlanBanner({
    required this.skill,
    required this.data,
    required this.today,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final color = skillColor(skill.color);
    final statuses = routineStatuses(data, [skill], today);
    final due = statuses.where((r) => r.due).toList();
    final open = statuses.where((r) => r.unlocked).length;
    final String title;
    final String sub;
    if (open == 0) {
      title = 'Training plan';
      sub = 'Routines unlock as you finish lessons';
    } else if (due.isEmpty) {
      title = 'Training plan: all done';
      sub = 'Every routine is done for now. Nice!';
    } else {
      title = 'Training plan: ${due.length} to do';
      sub = due.map((r) => r.routine.title).join(' · ');
    }
    return Panel(
      onTap: () => ref.read(tabProvider.notifier).go(AppTab.today),
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          Icon(
            due.isEmpty && open > 0
                ? Icons.check_circle_rounded
                : Icons.event_repeat_rounded,
            color: due.isEmpty && open > 0 ? C.good : color,
            size: 28,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  sub,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: C.inkSoft),
                ),
              ],
            ),
          ),
          const Icon(Icons.chevron_right_rounded, color: C.inkFaint),
        ],
      ),
    );
  }
}

class _TopBar extends ConsumerWidget {
  final Skill skill;
  final AppData data;
  final String today;

  const _TopBar({required this.skill, required this.data, required this.today});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final streak = data.streak(today);
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 12, 16, 8),

      child: Row(
        children: [
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => showModalBottomSheet(
                context: context,
                isScrollControlled: true,
                builder: (_) => const _SkillSwitcher(),
              ),
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Row(
                  children: [
                    SkillIcon(
                      icon: skill.icon,
                      color: skillColor(skill.color),
                      size: 38,
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        skill.name,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 16,
                        ),
                      ),
                    ),
                    const Icon(Icons.expand_more_rounded, color: C.inkSoft),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 6),
          StatChip(
            icon: Icons.local_fire_department_rounded,
            color: streak > 0 ? C.streak : C.inkFaint,
            value: '$streak',
            tooltip: '$streak-day streak',
          ),
          const SizedBox(width: 8),
          StatChip(
            icon: Icons.bolt_rounded,
            color: C.xp,
            value: '${data.totalXp}',
            tooltip: 'Total XP',
          ),
        ],
      ),
    );
  }
}

class _DailyGoalCard extends StatelessWidget {
  final AppData data;
  final String today;

  const _DailyGoalCard({required this.data, required this.today});

  @override
  Widget build(BuildContext context) {
    final xp = data.xpOn(today);
    final goal = data.dailyGoal;
    final done = xp >= goal;
    return Panel(
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          Icon(
            done ? Icons.check_circle_rounded : Icons.flag_rounded,
            color: done ? C.good : C.primary,
            size: 28,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        done ? 'Daily goal reached' : 'Daily goal',
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 16,
                        ),
                      ),
                    ),
                    Text(
                      '${math.min(xp, goal)} / $goal XP',
                      style: const TextStyle(
                        color: C.inkSoft,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ProgressPill(
                  value: xp / goal,
                  color: done ? C.good : C.primary,
                  height: 7,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

enum _NodeState { done, known, current, locked }

void _showLesson(
  BuildContext context,
  Skill skill,
  Lesson lesson,
  _NodeState state,
) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    builder: (_) => SingleChildScrollView(
      child: _LessonSheet(skill: skill, lesson: lesson, state: state),
    ),
  );
}

class _NextLesson extends StatelessWidget {
  final Skill skill;
  final Lesson lesson;
  final int done;
  const _NextLesson({
    required this.skill,
    required this.lesson,
    required this.done,
  });

  @override
  Widget build(BuildContext context) {
    final total = skill.lessons.length;
    return Landscape(
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => _showLesson(context, skill, lesson, _NodeState.current),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'UNIT ${lesson.unitIndex + 1}   /   UP NEXT',
                style: const TextStyle(
                  color: Color(0xff9ae7d4),
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.4,
                  fontSize: 12,
                ),
              ),
              const SizedBox(height: 8),
              FractionallySizedBox(
                widthFactor: .7,
                child: Text(
                  lesson.title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 28,
                    height: 1.12,
                    letterSpacing: -.7,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                "${plural(lesson.steps.length, 'step')}  ·  +$xpPerLesson XP",
                style: const TextStyle(color: Colors.white),
              ),
              const SizedBox(height: 20),
              Container(
                padding: const EdgeInsets.fromLTRB(13, 12, 20, 12),
                decoration: BoxDecoration(
                  color: const Color(0xffb6f6dc),
                  borderRadius: BorderRadius.circular(30),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.play_arrow_rounded, color: C.ink),
                    SizedBox(width: 5),
                    Text(
                      'START',
                      style: TextStyle(
                        color: C.ink,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 22),
              Row(
                children: [
                  Expanded(
                    child: LinearProgressIndicator(
                      value: done / total,
                      backgroundColor: Colors.white24,
                      color: const Color(0xffb6f6dc),
                      borderRadius: BorderRadius.circular(6),
                      minHeight: 6,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    '$done of ${plural(total, 'lesson')}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Unit extends StatelessWidget {
  final Skill skill;
  final SkillUnit unit;
  final int index;
  final AppData data;
  final Lesson? next;
  const _Unit({
    required this.skill,
    required this.unit,
    required this.index,
    required this.data,
    required this.next,
  });

  @override
  Widget build(BuildContext context) {
    final current = next?.unitIndex == index;
    final count = unit.lessons
        .where((l) => data.isLessonPassed(skill.id, l.id))
        .length;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Panel(
        padding: EdgeInsets.zero,
        child: ExpansionTile(
          key: ValueKey((index, current)),
          initiallyExpanded: current,
          shape: const Border(),
          collapsedShape: const Border(),
          tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
          title: Text(
            'Unit ${index + 1}  ·  $count/${plural(unit.lessons.length, 'lesson')}',
            style: TextStyle(
              color: current ? C.primary : C.inkSoft,
              fontWeight: FontWeight.w600,
              fontSize: 13,
            ),
          ),
          subtitle: Text(
            unit.title,
            style: const TextStyle(
              color: C.ink,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
          children: [
            if (unit.description.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    unit.description,
                    style: const TextStyle(color: C.inkSoft),
                  ),
                ),
              ),
            for (final lesson in unit.lessons) ...[
              const Divider(indent: 16, endIndent: 16),
              _lessonRow(context, lesson),
            ],
          ],
        ),
      ),
    );
  }

  Widget _lessonRow(BuildContext context, Lesson lesson) {
    final state = data.isLessonDone(skill.id, lesson.id)
        ? _NodeState.done
        : data.isLessonKnown(skill.id, lesson.id)
        ? _NodeState.known
        : next?.id == lesson.id
        ? _NodeState.current
        : _NodeState.locked;
    final (icon, label, color) = switch (state) {
      _NodeState.current => (
        Icons.play_circle_fill_rounded,
        'Start',
        C.primary,
      ),
      _NodeState.done => (Icons.check_circle_rounded, 'Replay', C.good),
      _NodeState.known => (Icons.check_circle_outline_rounded, 'Known', C.good),
      _NodeState.locked => (Icons.lock_outline_rounded, 'Locked', C.inkSoft),
    };
    return ListTile(
      onTap: () => _showLesson(context, skill, lesson, state),
      leading: Icon(icon, color: color),
      title: Text(
        lesson.title,
        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
      ),
      trailing: Text(
        label,
        style: TextStyle(color: color, fontWeight: FontWeight.w600),
      ),
    );
  }
}

class _LessonSheet extends ConsumerWidget {
  final Skill skill;
  final Lesson lesson;
  final _NodeState state;

  const _LessonSheet({
    required this.skill,
    required this.lesson,
    required this.state,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(appProvider.notifier);
    final color = skillColor(skill.color);
    final counts = <StepKind, int>{};
    for (final s in lesson.steps) {
      counts[s.kind] = (counts[s.kind] ?? 0) + 1;
    }
    final videos = lesson.steps.fold(0, (n, s) => n + s.videos.length);
    final unit = skill.units[lesson.unitIndex];
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'UNIT ${lesson.unitIndex + 1} · ${unit.title}'.toUpperCase(),
              style: TextStyle(
                color: color,
                fontWeight: FontWeight.w800,
                fontSize: 12,
                letterSpacing: 1,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              lesson.title,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final k in StepKind.values)
                  if ((counts[k] ?? 0) > 0)
                    _KindChip(kind: k, count: counts[k]!, color: color),
                if (videos > 0)
                  _KindChip(kind: null, count: videos, color: color),
              ],
            ),
            const SizedBox(height: 22),
            if (state == _NodeState.locked) ...[
              const Text(
                'Finish the lessons before this one to unlock it, or start '
                'here if you already know them.',
                style: TextStyle(color: C.inkSoft, fontSize: 16),
              ),
              const SizedBox(height: 16),
              ChunkyButton(
                label: 'Start from here',
                color: color,
                onPressed: () {
                  notifier.setKnown(
                    skill.id,
                    add: skill.lessons
                        .takeWhile((l) => l.id != lesson.id)
                        .map((l) => l.id),
                  );
                  Navigator.pop(context);
                },
              ),
            ] else
              ChunkyButton(
                label: state == _NodeState.done
                    ? 'Practice again  +${xpPerLesson ~/ 2} XP'
                    : 'Start  +$xpPerLesson XP',
                color: color,
                onPressed: () {
                  Navigator.pop(context);
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      fullscreenDialog: true,
                      builder: (_) =>
                          LessonScreen(skill: skill, lesson: lesson),
                    ),
                  );
                },
              ),
            if (state != _NodeState.done) ...[
              const SizedBox(height: 8),
              Center(
                child: TextButton(
                  onPressed: () {
                    state == _NodeState.known
                        ? notifier.setKnown(skill.id, remove: [lesson.id])
                        : notifier.setKnown(skill.id, add: [lesson.id]);
                    Navigator.pop(context);
                  },
                  child: Text(
                    state == _NodeState.known
                        ? 'I don’t know this yet'
                        : 'I already know this',
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _KindChip extends StatelessWidget {
  /// Null means videos.
  final StepKind? kind;
  final int count;
  final Color color;

  const _KindChip({
    required this.kind,
    required this.count,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final (icon, label) = switch (kind) {
      null => (Icons.smart_display_rounded, count == 1 ? 'video' : 'videos'),
      StepKind.learn => (
        Icons.lightbulb_rounded,
        count == 1 ? 'card' : 'cards',
      ),
      StepKind.quiz => (Icons.quiz_rounded, count == 1 ? 'quiz' : 'quizzes'),
      StepKind.drill => (
        Icons.fitness_center_rounded,
        count == 1 ? 'drill' : 'drills',
      ),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: tint(color, 0.88),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 17, color: shade(color, 0.1)),
          const SizedBox(width: 6),
          Text(
            '$count $label',
            style: TextStyle(
              color: shade(color, 0.12),
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _SkillDone extends ConsumerWidget {
  final Skill skill;

  const _SkillDone({required this.skill});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Icon(Icons.emoji_events_rounded, color: C.xp, size: 56),
          const SizedBox(height: 8),
          Text(
            'You finished ${skill.name}!',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 6),
          const Text(
            'Keep it sharp with regular practice.',
            textAlign: TextAlign.center,
            style: TextStyle(color: C.inkSoft),
          ),
          const SizedBox(height: 16),
          ChunkyButton(
            label: 'Go to today',
            onPressed: () => ref.read(tabProvider.notifier).go(AppTab.today),
          ),
        ],
      ),
    );
  }
}

// ── Skill switcher ───────────────────────────────────────────────────────────

class _SkillSwitcher extends ConsumerWidget {
  const _SkillSwitcher();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final skills = ref.watch(installedSkillsProvider);
    final data = ref.watch(appProvider).requireValue;
    final current = ref.watch(currentSkillProvider);
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.75,
        ),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(8, 0, 8, 12),
              child: Text(
                'My skills',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 20),
              ),
            ),
            for (final s in skills) ...[
              Panel(
                borderColor: s.id == current?.id ? skillColor(s.color) : null,
                padding: const EdgeInsets.all(12),
                onTap: () {
                  ref.read(appProvider.notifier).selectSkill(s.id);
                  Navigator.pop(context);
                },
                child: Row(
                  children: [
                    SkillIcon(
                      icon: s.icon,
                      color: skillColor(s.color),
                      size: 44,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            s.name,
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 16,
                            ),
                          ),
                          const SizedBox(height: 6),
                          ProgressPill(
                            value: data.lessonsPassed(s) / s.lessons.length,
                            color: skillColor(s.color),
                            height: 10,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      '${data.lessonsPassed(s)}/${s.lessons.length}',
                      style: const TextStyle(
                        color: C.inkSoft,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
            ],
            const SizedBox(height: 6),
            ChunkyButton(
              label: 'Add a skill',
              icon: Icons.add_rounded,
              outlined: true,
              onPressed: () {
                Navigator.pop(context);
                ref.read(tabProvider.notifier).go(AppTab.explore);
              },
            ),
          ],
        ),
      ),
    );
  }
}

// ── First run ────────────────────────────────────────────────────────────────

class _Onboarding extends ConsumerWidget {
  const _Onboarding();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final catalog = ref.watch(catalogProvider);
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 32, 20, 32),
          children: [
            const Landscape(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'HUMAN SKILLS',
                    style: TextStyle(
                      color: Color(0xff9ae7d4),
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.6,
                      fontSize: 12,
                    ),
                  ),
                  SizedBox(height: 20),
                  FractionallySizedBox(
                    widthFactor: .72,
                    child: Text(
                      'What do you want to learn?',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 29,
                        height: 1.12,
                        letterSpacing: -.7,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            const Text(
              'Pick a skill to start. Learn in short lessons, then practise for real.',
              style: TextStyle(color: C.inkSoft, fontSize: 16, height: 1.4),
            ),
            const SizedBox(height: 24),
            ...catalog.when(
              loading: () => [
                const Padding(
                  padding: EdgeInsets.all(40),
                  child: Center(child: CircularProgressIndicator()),
                ),
              ],
              error: (e, _) => [Text('Could not load skills: $e')],
              data: (c) => [
                for (final e in c.entries) ...[
                  Panel(
                    padding: const EdgeInsets.all(14),
                    onTap: () async {
                      try {
                        final md = await ref
                            .read(catalogServiceProvider)
                            .fetch(e);
                        await ref.read(appProvider.notifier).installSkill(md);
                      } catch (err) {
                        if (context.mounted) {
                          showToast(context, 'Could not add skill: $err');
                        }
                      }
                    },
                    child: Row(
                      children: [
                        SkillIcon(icon: e.icon, color: skillColor(e.color)),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                e.name,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 17,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                e.description,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: C.inkSoft),
                              ),
                            ],
                          ),
                        ),
                        const Icon(
                          Icons.chevron_right_rounded,
                          color: C.inkFaint,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}
