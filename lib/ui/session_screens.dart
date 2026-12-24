import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/skill.dart';
import '../state/app_state.dart';
import '../state/progress.dart';
import 'step_runner.dart';
import 'theme.dart';
import 'widgets.dart';

// ── Lesson ───────────────────────────────────────────────────────────────────

class LessonScreen extends ConsumerStatefulWidget {
  final Skill skill;
  final Lesson lesson;

  const LessonScreen({super.key, required this.skill, required this.lesson});

  @override
  ConsumerState<LessonScreen> createState() => _LessonScreenState();
}

class _LessonScreenState extends ConsumerState<LessonScreen> {
  late final List<int> _queue = [
    for (final s in widget.lesson.steps) s.index,
  ];
  int _pos = 0;
  final _finished = <int>{};
  final _mistakes = <int>{};
  final _results = <int, Rating>{};
  final _logged = <String, double>{};
  final _drills = <DrillRecord>[];
  int _quizzes = 0, _firstTry = 0;
  bool _saving = false;

  Color get _accent => skillColor(widget.skill.color);

  void _onDone(StepOutcome o) async {
    final idx = _queue[_pos];
    final step = widget.lesson.steps[idx];
    if (step is QuizStep) {
      final firstAttempt = !_mistakes.contains(idx);
      if (firstAttempt) _quizzes++;
      if (o.correct == true) {
        if (firstAttempt) _firstTry++;
        _results[idx] = firstAttempt ? Rating.ok : Rating.hard;
        _finished.add(idx);
      } else {
        _mistakes.add(idx);
        _queue.add(idx); // try again at the end
      }
    } else {
      if (o.rating != null) _results[idx] = o.rating!;
      if (o.logged != null && step is DrillStep && step.logMetric != null) {
        _logged[step.logMetric!] = o.logged!;
      }
      if (o.record(step,
              skillId: widget.skill.id,
              name: step.title ?? widget.lesson.title,
              day: ref.read(todayProvider))
          case final d?) {
        _drills.add(d);
      }
      _finished.add(idx);
    }

    if (_pos + 1 < _queue.length) {
      setState(() => _pos++);
      return;
    }

    setState(() => _saving = true);
    final notifier = ref.read(appProvider.notifier);
    final before = ref.read(appProvider).requireValue;
    final today = ref.read(todayProvider);
    final xp = await notifier.completeLesson(widget.skill, widget.lesson,
        results: _results, perfect: _mistakes.isEmpty);
    await notifier.recordDrills(_drills);
    if (_logged.isNotEmpty) {
      await notifier.addLog(
          skillId: widget.skill.id,
          lessonId: widget.lesson.id,
          values: _logged);
    }
    final after = ref.read(appProvider).requireValue;
    if (!mounted) return;
    Navigator.of(context).pushReplacement(MaterialPageRoute(
      builder: (_) => CompleteScreen(
        title: 'Lesson complete!',
        accent: _accent,
        icon: Icons.emoji_events_rounded,
        xp: xp,
        streak: after.streak(today),
        goalJustReached: before.xpOn(today) < before.dailyGoal &&
            after.xpOn(today) >= after.dailyGoal,
        stats: [
          if (_quizzes > 0)
            ('Accuracy', '${(_firstTry * 100 / _quizzes).round()}%'),
          if (widget.lesson.practiceSteps.isNotEmpty)
            ('To practice', '${widget.lesson.practiceSteps.length}'),
          if (_logged.isNotEmpty) ('Logged', '${_logged.length}'),
        ],
      ),
    ));
  }

  Future<bool> _confirmQuit() async {
    if (_pos == 0) return true;
    final quit = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Quit this lesson?'),
        content: const Text('Your progress in this lesson will be lost.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Keep learning')),
          TextButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Quit', style: TextStyle(color: C.bad))),
        ],
      ),
    );
    return quit ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final total = widget.lesson.steps.length;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _confirmQuit() && context.mounted) Navigator.pop(context);
      },
      child: Scaffold(
        body: SafeArea(
          bottom: false,
          child: Column(children: [
            _SessionTopBar(
              progress: _finished.length / total,
              accent: _accent,
              onClose: () async {
                if (await _confirmQuit() && context.mounted) {
                  Navigator.pop(context);
                }
              },
              trailing: _mistakes.isNotEmpty && _pos >= total
                  ? const Tooltip(
                      message: 'Reviewing mistakes',
                      child: Icon(Icons.replay_rounded, color: C.streak))
                  : null,
            ),
            Expanded(
              child: _saving
                  ? const Center(child: CircularProgressIndicator())
                  : AnimatedSwitcher(
                      duration: const Duration(milliseconds: 220),
                      transitionBuilder: _slide,
                      child: StepRunner(
                        key: ValueKey(_pos),
                        step: widget.lesson.steps[_queue[_pos]],
                        accent: _accent,
                        metrics: widget.skill.metrics,
                        previous: ref.read(appProvider).requireValue.lastDrill(
                            widget.skill.id,
                            widget.lesson.steps[_queue[_pos]].title ??
                                widget.lesson.title),
                        onDone: _onDone,
                      ),
                    ),
            ),
          ]),
        ),
      ),
    );
  }
}

Widget _slide(Widget child, Animation<double> a) => FadeTransition(
      opacity: a,
      child: SlideTransition(
        position: Tween(begin: const Offset(0.06, 0), end: Offset.zero)
            .animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)),
        child: child,
      ),
    );

class _SessionTopBar extends StatelessWidget {
  final double progress;
  final Color accent;
  final VoidCallback onClose;
  final Widget? trailing;

  const _SessionTopBar({
    required this.progress,
    required this.accent,
    required this.onClose,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 20, 8),
      child: Row(children: [
        IconButton(
          tooltip: 'Close',
          icon: const Icon(Icons.close_rounded, color: C.inkFaint, size: 28),
          onPressed: onClose,
        ),
        const SizedBox(width: 4),
        Expanded(child: ProgressPill(value: progress, color: accent, height: 16)),
        if (trailing != null) ...[const SizedBox(width: 12), trailing!],
      ]),
    );
  }
}

// ── Practice ─────────────────────────────────────────────────────────────────

class PracticeScreen extends ConsumerStatefulWidget {
  final List<PracticeItem> items;

  const PracticeScreen({super.key, required this.items});

  @override
  ConsumerState<PracticeScreen> createState() => _PracticeScreenState();
}

class _PracticeScreenState extends ConsumerState<PracticeScreen> {
  int _pos = 0;
  final _results = <String, Rating>{};
  final _logged = <PracticeItem, double>{};
  final _drills = <DrillRecord>[];
  int _correct = 0, _quizzes = 0;
  bool _saving = false;

  PracticeItem get _item => widget.items[_pos];

  void _onDone(StepOutcome o) async {
    final item = _item;
    if (item.step is QuizStep) {
      _quizzes++;
      if (o.correct == true) _correct++;
      _results[item.key] = o.correct == true ? Rating.ok : Rating.hard;
    } else if (o.rating != null) {
      _results[item.key] = o.rating!;
    }
    if (o.logged != null) _logged[item] = o.logged!;
    if (o.record(item.step,
            skillId: item.skill.id,
            name: item.step.title ?? item.lesson.title,
            day: ref.read(todayProvider))
        case final d?) {
      _drills.add(d);
    }
    if (_pos + 1 < widget.items.length) {
      setState(() => _pos++);
      return;
    }
    await _finish();
  }

  Future<void> _finish() async {
    setState(() => _saving = true);
    final before = ref.read(appProvider).requireValue;
    final today = ref.read(todayProvider);
    final notifier = ref.read(appProvider.notifier);
    final xp = await notifier.recordPractice(_results);
    await notifier.recordDrills(_drills);
    for (final e in _logged.entries) {
      final step = e.key.step as DrillStep;
      await notifier.addLog(
          skillId: e.key.skill.id,
          lessonId: e.key.lesson.id,
          values: {step.logMetric!: e.value});
    }
    final after = ref.read(appProvider).requireValue;
    if (!mounted) return;
    if (_results.isEmpty) {
      Navigator.pop(context);
      return;
    }
    Navigator.of(context).pushReplacement(MaterialPageRoute(
      builder: (_) => CompleteScreen(
        title: 'Practice complete!',
        accent: C.primary,
        icon: Icons.bolt_rounded,
        xp: xp,
        streak: after.streak(today),
        goalJustReached: before.xpOn(today) < before.dailyGoal &&
            after.xpOn(today) >= after.dailyGoal,
        stats: [
          ('Practised', '${_results.length}'),
          if (_quizzes > 0)
            ('Accuracy', '${(_correct * 100 / _quizzes).round()}%'),
        ],
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final item = _item;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(children: [
          _SessionTopBar(
            progress: _pos / widget.items.length,
            accent: C.primary,
            onClose: () => _results.isEmpty ? Navigator.pop(context) : _finish(),
          ),
          Expanded(
            child: _saving
                ? const Center(child: CircularProgressIndicator())
                : AnimatedSwitcher(
                    duration: const Duration(milliseconds: 220),
                    transitionBuilder: _slide,
                    child: StepRunner(
                      key: ValueKey(_pos),
                      step: item.step,
                      accent: skillColor(item.skill.color),
                      mode: StepMode.practice,
                      metrics: item.skill.metrics,
                      previous: ref.read(appProvider).requireValue.lastDrill(
                          item.skill.id, item.step.title ?? item.lesson.title),
                      contextLabel:
                          '${item.skill.name} · ${item.lesson.title}',
                      onDone: _onDone,
                    ),
                  ),
          ),
        ]),
      ),
    );
  }
}

// ── Completion ───────────────────────────────────────────────────────────────

class CompleteScreen extends StatelessWidget {
  final String title;
  final Color accent;
  final IconData icon;
  final int xp;
  final int streak;
  final bool goalJustReached;
  final List<(String, String)> stats;

  /// Extra line under the title, e.g. a new personal best.
  final String? message;

  const CompleteScreen({
    super.key,
    this.message,
    required this.title,
    required this.accent,
    required this.icon,
    required this.xp,
    required this.streak,
    required this.goalJustReached,
    required this.stats,
  });

  @override
  Widget build(BuildContext context) {
    final boxes = [
      ('XP earned', '+$xp', C.xp, Icons.bolt_rounded),
      ('Day streak', '$streak', C.streak, Icons.local_fire_department_rounded),
      for (final s in stats) (s.$1, s.$2, accent, Icons.check_circle_rounded),
    ];
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(children: [
            const Spacer(),
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0.4, end: 1),
              duration: const Duration(milliseconds: 700),
              curve: Curves.elasticOut,
              builder: (_, v, child) => Transform.scale(scale: v, child: child),
              child: Container(
                width: 132,
                height: 132,
                decoration: BoxDecoration(
                  color: accent,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(color: shade(accent), offset: const Offset(0, 8)),
                  ],
                ),
                child: Icon(icon, color: Colors.white, size: 72),
              ),
            ),
            const SizedBox(height: 32),
            Text(title,
                textAlign: TextAlign.center,
                style: Theme.of(context)
                    .textTheme
                    .headlineMedium
                    ?.copyWith(color: accent)),
            if (message != null) ...[
              const SizedBox(height: 8),
              Text(message!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      fontWeight: FontWeight.w800, color: C.ink, fontSize: 17)),
            ],
            if (goalJustReached) ...[
              const SizedBox(height: 8),
              const Text('🎯  Daily goal reached!',
                  style: TextStyle(
                      fontWeight: FontWeight.w800,
                      color: C.good,
                      fontSize: 17)),
            ],
            const SizedBox(height: 28),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              alignment: WrapAlignment.center,
              children: [
                for (final b in boxes)
                  _StatBox(label: b.$1, value: b.$2, color: b.$3, icon: b.$4),
              ],
            ),
            const Spacer(flex: 2),
            ChunkyButton(
              label: 'Continue',
              color: accent,
              onPressed: () => Navigator.pop(context),
            ),
          ]),
        ),
      ),
    );
  }
}

class _StatBox extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  final IconData icon;

  const _StatBox(
      {required this.label,
      required this.value,
      required this.color,
      required this.icon});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 104,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(16),
      ),
      padding: const EdgeInsets.all(2),
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Text(label.toUpperCase(),
              style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                  fontSize: 11,
                  letterSpacing: 0.6)),
        ),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: C.surface,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: color, size: 20),
              const SizedBox(width: 4),
              Text(value,
                  style: TextStyle(
                      color: color, fontWeight: FontWeight.w800, fontSize: 20)),
            ],
          ),
        ),
      ]),
    );
  }
}
