import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/skill.dart';
import '../services/catalog.dart';
import '../state/app_state.dart';
import '../state/progress.dart';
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

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(children: [
          _TopBar(skill: skill, data: data, today: today),
          _UpdateBanner(skill: skill),
          Expanded(
            // Not a lazy ListView: every node is built so the current lesson
            // can scroll itself into view.
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              child: Column(children: [
                _DailyGoalCard(data: data, today: today),
                const SizedBox(height: 12),
                if (skill.routines.isNotEmpty) ...[
                  _PlanBanner(skill: skill, data: data, today: today),
                  const SizedBox(height: 12),
                ],
                const SizedBox(height: 8),
                for (var u = 0; u < skill.units.length; u++) ...[
                  _UnitBanner(skill: skill, index: u),
                  const SizedBox(height: 24),
                  _LessonPath(skill: skill, unit: skill.units[u], data: data),
                  const SizedBox(height: 28),
                ],
                if (data.nextLesson(skill) == null) _SkillDone(skill: skill),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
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
      if (e.id == widget.skill.id && e.version > widget.skill.version) entry = e;
    }
    if (entry == null) return const SizedBox.shrink();
    final newer = entry;
    final color = skillColor(widget.skill.color);

    Future<void> update() async {
      setState(() => _busy = true);
      try {
        final md = newer.markdown ??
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
        child: Row(children: [
          Icon(Icons.system_update_alt_rounded, color: shade(color, 0.1)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Version ${newer.version} is available',
                  style: const TextStyle(
                      fontWeight: FontWeight.w800, fontSize: 16)),
              Text(
                  extras.isEmpty
                      ? 'You have v${widget.skill.version}.'
                      : 'Now with ${extras.join(' and ')}. You have v${widget.skill.version}.',
                  style: const TextStyle(color: C.inkSoft)),
            ]),
          ),
          const SizedBox(width: 8),
          ChunkyButton(
            label: 'Update',
            expand: false,
            color: color,
            onPressed: _busy ? null : update,
          ),
        ]),
      ),
    );
  }
}

/// "Training plan: 2 to do" with a link to the Today tab.
class _PlanBanner extends ConsumerWidget {
  final Skill skill;
  final AppData data;
  final String today;

  const _PlanBanner(
      {required this.skill, required this.data, required this.today});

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
      child: Row(children: [
        Icon(
            due.isEmpty && open > 0
                ? Icons.check_circle_rounded
                : Icons.event_repeat_rounded,
            color: due.isEmpty && open > 0 ? C.good : color,
            size: 28),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title,
                style:
                    const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            const SizedBox(height: 2),
            Text(sub,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: C.inkSoft)),
          ]),
        ),
        const Icon(Icons.chevron_right_rounded, color: C.inkFaint),
      ]),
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
      padding: const EdgeInsets.fromLTRB(12, 6, 16, 6),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: C.line, width: 2)),
      ),
      child: Row(children: [
        InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => showModalBottomSheet(
            context: context,
            isScrollControlled: true,
            builder: (_) => const _SkillSwitcher(),
          ),
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: Row(children: [
              SkillIcon(
                  icon: skill.icon, color: skillColor(skill.color), size: 38),
              const SizedBox(width: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 150),
                child: Text(skill.name,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontWeight: FontWeight.w800, fontSize: 16)),
              ),
              const Icon(Icons.expand_more_rounded, color: C.inkSoft),
            ]),
          ),
        ),
        const Spacer(),
        StatChip(
          icon: Icons.local_fire_department_rounded,
          color: streak > 0 ? C.streak : C.inkFaint,
          value: '$streak',
          tooltip: '$streak-day streak',
        ),
        const SizedBox(width: 14),
        StatChip(
          icon: Icons.bolt_rounded,
          color: C.xp,
          value: '${data.totalXp}',
          tooltip: 'Total XP',
        ),
      ]),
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
      child: Row(children: [
        Icon(done ? Icons.check_circle_rounded : Icons.flag_rounded,
            color: done ? C.good : C.xp, size: 34),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(
                child: Text(done ? 'Daily goal reached' : 'Daily goal',
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontWeight: FontWeight.w800, fontSize: 16)),
              ),
              Text('${math.min(xp, goal)} / $goal XP',
                  style: const TextStyle(
                      color: C.inkSoft, fontWeight: FontWeight.w700)),
            ]),
            const SizedBox(height: 8),
            ProgressPill(value: xp / goal, color: done ? C.good : C.xp),
          ]),
        ),
      ]),
    );
  }
}

class _UnitBanner extends StatelessWidget {
  final Skill skill;
  final int index;

  const _UnitBanner({required this.skill, required this.index});

  @override
  Widget build(BuildContext context) {
    final unit = skill.units[index];
    final color = skillColor(skill.color);
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: shade(color, 0.12),
        borderRadius: BorderRadius.circular(18),
      ),
      padding: const EdgeInsets.only(bottom: 4),
      child: Container(
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 16),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('UNIT ${index + 1}',
              style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.85),
                  fontWeight: FontWeight.w800,
                  fontSize: 13,
                  letterSpacing: 1.2)),
          const SizedBox(height: 2),
          Text(unit.title,
              style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                  fontSize: 21)),
          if (unit.description.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(unit.description,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.92),
                    fontSize: 15,
                    height: 1.35)),
          ],
        ]),
      ),
    );
  }
}

/// Lessons of one unit as a winding column of round nodes.
class _LessonPath extends StatelessWidget {
  final Skill skill;
  final SkillUnit unit;
  final AppData data;

  const _LessonPath(
      {required this.skill, required this.unit, required this.data});

  static const _wave = [0.0, 0.55, 0.85, 0.55, 0.0, -0.55, -0.85, -0.55];

  @override
  Widget build(BuildContext context) {
    final current = data.nextLesson(skill);
    return Column(children: [
      for (var i = 0; i < unit.lessons.length; i++)
        Padding(
          padding: EdgeInsets.only(
            bottom: 18,
            left: math.max(0, _wave[i % _wave.length] * 140),
            right: math.max(0, -_wave[i % _wave.length] * 140),
          ),
          child: _LessonNode(
            skill: skill,
            lesson: unit.lessons[i],
            state: data.isLessonDone(skill.id, unit.lessons[i].id)
                ? _NodeState.done
                : current?.id == unit.lessons[i].id
                    ? _NodeState.current
                    : _NodeState.locked,
          ),
        ),
    ]);
  }
}

enum _NodeState { done, current, locked }

class _LessonNode extends StatefulWidget {
  final Skill skill;
  final Lesson lesson;
  final _NodeState state;

  const _LessonNode(
      {required this.skill, required this.lesson, required this.state});

  @override
  State<_LessonNode> createState() => _LessonNodeState();
}

class _LessonNodeState extends State<_LessonNode>
    with SingleTickerProviderStateMixin {
  late final _pulse = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1100));
  bool _down = false;

  @override
  void initState() {
    super.initState();
    if (widget.state == _NodeState.current) _scrollIntoView();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncPulse();
  }

  void _scrollIntoView() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Scrollable.ensureVisible(context, alignment: 0.45);
    });
  }

  @override
  void didUpdateWidget(covariant _LessonNode old) {
    super.didUpdateWidget(old);
    if (widget.state == _NodeState.current && old.state != _NodeState.current) {
      _scrollIntoView();
    }
    _syncPulse();
  }

  /// Bob the START bubble on the current lesson, unless reduce-motion is on.
  void _syncPulse() {
    final animate = widget.state == _NodeState.current &&
        !MediaQuery.disableAnimationsOf(context);
    if (animate) {
      if (!_pulse.isAnimating) _pulse.repeat(reverse: true);
    } else {
      _pulse.stop();
      _pulse.value = 0;
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = skillColor(widget.skill.color);
    final (face, icon) = switch (widget.state) {
      _NodeState.done => (color, Icons.check_rounded),
      _NodeState.current => (color, Icons.star_rounded),
      _NodeState.locked => (C.locked, Icons.lock_rounded),
    };
    const size = 76.0;
    final node = AnimatedContainer(
      duration: const Duration(milliseconds: 60),
      width: size,
      height: size,
      margin: EdgeInsets.only(top: _down ? 6 : 0),
      padding: EdgeInsets.only(bottom: _down ? 0 : 6),
      decoration: BoxDecoration(color: shade(face, 0.14), shape: BoxShape.circle),
      child: Container(
        decoration: BoxDecoration(color: face, shape: BoxShape.circle),
        child: Icon(icon,
            size: 38,
            color: widget.state == _NodeState.locked
                ? C.inkFaint
                : Colors.white),
      ),
    );

    return Semantics(
      button: true,
      label:
          '${widget.lesson.title}, ${widget.state == _NodeState.done ? 'completed' : widget.state == _NodeState.current ? 'start' : 'locked'}',
      child: GestureDetector(
        onTapDown: (_) => setState(() => _down = true),
        onTapCancel: () => setState(() => _down = false),
        onTapUp: (_) {
          setState(() => _down = false);
          _openSheet(context);
        },
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (widget.state == _NodeState.current)
            AnimatedBuilder(
              animation: _pulse,
              builder: (_, child) => Transform.translate(
                  offset: Offset(0, -4 * _pulse.value), child: child),
              child: Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                decoration: BoxDecoration(
                  color: C.surface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: C.line, width: 2),
                ),
                child: Text('START',
                    style: TextStyle(
                        color: color,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1)),
              ),
            ),
          SizedBox(height: size + 6, child: node),
          const SizedBox(height: 6),
          SizedBox(
            width: 150,
            child: Text(
              widget.lesson.title,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 14,
                color:
                    widget.state == _NodeState.locked ? C.inkFaint : C.ink,
              ),
            ),
          ),
        ]),
      ),
    );
  }

  void _openSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      builder: (_) => _LessonSheet(
          skill: widget.skill, lesson: widget.lesson, state: widget.state),
    );
  }
}

class _LessonSheet extends StatelessWidget {
  final Skill skill;
  final Lesson lesson;
  final _NodeState state;

  const _LessonSheet(
      {required this.skill, required this.lesson, required this.state});

  @override
  Widget build(BuildContext context) {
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
            Text('UNIT ${lesson.unitIndex + 1} · ${unit.title}'.toUpperCase(),
                style: TextStyle(
                    color: color,
                    fontWeight: FontWeight.w800,
                    fontSize: 12,
                    letterSpacing: 1)),
            const SizedBox(height: 4),
            Text(lesson.title,
                style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 14),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final k in StepKind.values)
                if ((counts[k] ?? 0) > 0)
                  _KindChip(kind: k, count: counts[k]!, color: color),
              if (videos > 0) _KindChip(kind: null, count: videos, color: color),
            ]),
            const SizedBox(height: 22),
            if (state == _NodeState.locked)
              const Text(
                'Finish the lessons before this one to unlock it.',
                style: TextStyle(color: C.inkSoft, fontSize: 16),
              )
            else
              ChunkyButton(
                label: state == _NodeState.done
                    ? 'Practice again  +${xpPerLesson ~/ 2} XP'
                    : 'Start  +$xpPerLesson XP',
                color: color,
                onPressed: () {
                  Navigator.pop(context);
                  Navigator.of(context).push(MaterialPageRoute(
                    fullscreenDialog: true,
                    builder: (_) => LessonScreen(skill: skill, lesson: lesson),
                  ));
                },
              ),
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

  const _KindChip(
      {required this.kind, required this.count, required this.color});

  @override
  Widget build(BuildContext context) {
    final (icon, label) = switch (kind) {
      null => (Icons.smart_display_rounded, count == 1 ? 'video' : 'videos'),
      StepKind.learn => (Icons.lightbulb_rounded, count == 1 ? 'card' : 'cards'),
      StepKind.quiz => (Icons.quiz_rounded, count == 1 ? 'quiz' : 'quizzes'),
      StepKind.drill =>
        (Icons.fitness_center_rounded, count == 1 ? 'drill' : 'drills'),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: tint(color, 0.88),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 17, color: shade(color, 0.1)),
        const SizedBox(width: 6),
        Text('$count $label',
            style: TextStyle(
                color: shade(color, 0.12), fontWeight: FontWeight.w700)),
      ]),
    );
  }
}

class _SkillDone extends ConsumerWidget {
  final Skill skill;

  const _SkillDone({required this.skill});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Icon(Icons.emoji_events_rounded, color: C.xp, size: 56),
        const SizedBox(height: 8),
        Text('You finished ${skill.name}!',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 6),
        const Text('Keep it sharp with regular practice.',
            textAlign: TextAlign.center,
            style: TextStyle(color: C.inkSoft)),
        const SizedBox(height: 16),
        ChunkyButton(
          label: 'Go to today',
          onPressed: () => ref.read(tabProvider.notifier).go(AppTab.today),
        ),
      ]),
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
            maxHeight: MediaQuery.sizeOf(context).height * 0.75),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(8, 0, 8, 12),
              child: Text('My skills',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 20)),
            ),
            for (final s in skills) ...[
              Panel(
                borderColor: s.id == current?.id ? skillColor(s.color) : null,
                padding: const EdgeInsets.all(12),
                onTap: () {
                  ref.read(appProvider.notifier).selectSkill(s.id);
                  Navigator.pop(context);
                },
                child: Row(children: [
                  SkillIcon(icon: s.icon, color: skillColor(s.color), size: 44),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(s.name,
                              style: const TextStyle(
                                  fontWeight: FontWeight.w800, fontSize: 16)),
                          const SizedBox(height: 6),
                          ProgressPill(
                            value: data.lessonsDone(s) / s.lessons.length,
                            color: skillColor(s.color),
                            height: 10,
                          ),
                        ]),
                  ),
                  const SizedBox(width: 12),
                  Text('${data.lessonsDone(s)}/${s.lessons.length}',
                      style: const TextStyle(
                          color: C.inkSoft, fontWeight: FontWeight.w700)),
                ]),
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
            Text('What do you want to learn?',
                style: Theme.of(context).textTheme.headlineMedium),
            const SizedBox(height: 8),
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
                        final md =
                            await ref.read(catalogServiceProvider).fetch(e);
                        await ref.read(appProvider.notifier).installSkill(md);
                      } catch (err) {
                        if (context.mounted) {
                          showToast(context, 'Could not add skill: $err');
                        }
                      }
                    },
                    child: Row(children: [
                      SkillIcon(icon: e.icon, color: skillColor(e.color)),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(e.name,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 17)),
                            const SizedBox(height: 2),
                            Text(e.description,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: C.inkSoft)),
                          ],
                        ),
                      ),
                      const Icon(Icons.chevron_right_rounded,
                          color: C.inkFaint),
                    ]),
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
