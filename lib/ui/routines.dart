import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/skill.dart';
import '../state/app_state.dart';
import '../state/progress.dart';
import 'media.dart';
import 'session_screens.dart';
import 'step_runner.dart';
import 'theme.dart';
import 'widgets.dart';

// ── Card ─────────────────────────────────────────────────────────────────────

/// A routine with this period's progress. Tap for details.
class RoutineCard extends StatelessWidget {
  final RoutineStatus status;
  final String today;
  final bool showSkill;

  const RoutineCard({
    super.key,
    required this.status,
    required this.today,
    this.showSkill = true,
  });

  @override
  Widget build(BuildContext context) {
    final r = status.routine;
    final color = skillColor(status.skill.color);
    final daily = r.period == RoutinePeriod.day;
    final locked = !status.unlocked;
    final after = r.afterLessonId == null
        ? null
        : status.skill.lessonById(r.afterLessonId!)?.title;

    return Panel(
      onTap: () => showRoutineSheet(context, status),
      padding: const EdgeInsets.all(14),
      borderColor: status.due ? tint(color, 0.45) : null,
      child: Row(children: [
        Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            color: locked
                ? C.locked
                : status.complete
                    ? C.good
                    : tint(color, 0.82),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Icon(
            locked
                ? Icons.lock_rounded
                : status.complete
                    ? Icons.check_rounded
                    : (daily ? Icons.wb_sunny_rounded : Icons.event_repeat_rounded),
            color: locked
                ? C.inkFaint
                : status.complete
                    ? Colors.white
                    : shade(color, 0.1),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(r.title,
                style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                    color: locked ? C.inkSoft : C.ink)),
            const SizedBox(height: 3),
            Text(
              [
                if (showSkill) status.skill.name,
                r.scheduleLabel,
                if (r.videos.isNotEmpty) plural(r.videos.length, 'video'),
              ].join(' · '),
              style: const TextStyle(color: C.inkSoft, fontSize: 13),
            ),
            if (locked && after != null) ...[
              const SizedBox(height: 3),
              Text('Unlocks after "$after"',
                  style: const TextStyle(
                      color: C.inkSoft,
                      fontSize: 13,
                      fontStyle: FontStyle.italic)),
            ],
            if (!locked && (r.times > 1 || r.period == RoutinePeriod.week)) ...[
              const SizedBox(height: 8),
              _PeriodDots(status: status, color: color),
            ],
          ]),
        ),
        const SizedBox(width: 8),
        if (!locked)
          Text('${status.done.clamp(0, r.times)}/${r.times}',
              style: TextStyle(
                  fontWeight: FontWeight.w800,
                  color: status.complete ? C.good : shade(color, 0.1),
                  fontSize: 16)),
      ]),
    );
  }
}

class _PeriodDots extends StatelessWidget {
  final RoutineStatus status;
  final Color color;

  const _PeriodDots({required this.status, required this.color});

  @override
  Widget build(BuildContext context) {
    final n = status.routine.times;
    return Semantics(
      label: '${status.done} of $n done this ${status.routine.period.name}',
      child: Row(children: [
        for (var i = 0; i < n; i++)
          Expanded(
            child: Container(
              height: 8,
              margin: EdgeInsets.only(right: i == n - 1 ? 0 : 4),
              decoration: BoxDecoration(
                color: i < status.done ? color : C.line,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
      ]),
    );
  }
}

// ── Detail sheet ─────────────────────────────────────────────────────────────

Future<void> showRoutineSheet(BuildContext context, RoutineStatus status) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => _RoutineSheet(status: status),
  );
}

class _RoutineSheet extends ConsumerWidget {
  final RoutineStatus status;

  const _RoutineSheet({required this.status});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = status.routine;
    final skill = status.skill;
    final color = skillColor(skill.color);
    final locked = !status.unlocked;

    void start() {
      Navigator.pop(context);
      Navigator.of(context).push(MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => RoutineScreen(skill: skill, routine: r),
      ));
    }

    void logOnly() {
      Navigator.pop(context);
      Navigator.of(context).push(MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => LogEntryScreen(skill: skill, routine: r),
      ));
    }

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.75,
      maxChildSize: 0.95,
      builder: (context, scroll) => Column(children: [
        Expanded(
          child: ListView(
            controller: scroll,
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            children: [
              Text('${skill.name} · ${r.scheduleLabel}',
                  style: const TextStyle(
                      color: C.inkSoft, fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              Text(r.title, style: Theme.of(context).textTheme.headlineSmall),
              const SizedBox(height: 6),
              Text(
                status.complete
                    ? 'Done for this ${r.period.name}. You can still do it again.'
                    : '${status.done} of ${r.times} done this ${r.period.name}.',
                style: TextStyle(
                    color: status.complete ? C.good : C.inkSoft,
                    fontWeight: FontWeight.w700),
              ),
              if (r.summary.isNotEmpty) ...[
                const SizedBox(height: 14),
                LessonMarkdown(r.summary, fontSize: 16),
              ],
              if (r.steps.isNotEmpty) ...[
                const SizedBox(height: 18),
                Text(plural(r.steps.length, 'step').toUpperCase(),
                    style: const TextStyle(
                        color: C.inkSoft,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.2,
                        fontSize: 13)),
                const SizedBox(height: 8),
                for (final (i, s) in r.steps.indexed)
                  _StepRow(number: i + 1, step: s, accent: color),
              ],
              if (r.logMetrics.isNotEmpty) ...[
                const SizedBox(height: 14),
                Text(
                  'You will log: ${r.logMetrics.map((id) => skill.metricById(id)?.label ?? id).join(', ')}',
                  style: const TextStyle(color: C.inkSoft),
                ),
              ],
            ],
          ),
        ),
        SafeArea(
          top: false,
          child: Container(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
            decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: C.line, width: 2))),
            child: locked
                ? Text(
                    'Finish "${skill.lessonById(r.afterLessonId!)?.title}" first: '
                    'this routine uses what that lesson teaches.',
                    style: const TextStyle(color: C.inkSoft, fontSize: 15))
                : Row(children: [
                    Expanded(
                      child: ChunkyButton(
                        label: 'Just log it',
                        outlined: true,
                        color: color,
                        onPressed: logOnly,
                      ),
                    ),
                    if (r.steps.isNotEmpty) ...[
                      const SizedBox(width: 12),
                      Expanded(
                        child: ChunkyButton(
                          label: 'Start',
                          icon: Icons.play_arrow_rounded,
                          color: color,
                          onPressed: start,
                        ),
                      ),
                    ],
                  ]),
          ),
        ),
      ]),
    );
  }
}

class _StepRow extends StatelessWidget {
  final int number;
  final SkillStep step;
  final Color accent;

  const _StepRow(
      {required this.number, required this.step, required this.accent});

  @override
  Widget build(BuildContext context) {
    final s = step;
    final target = s is DrillStep ? s.targetLabel : '';
    final title = s.title ??
        switch (s) {
          LearnStep() => 'Read',
          QuizStep() => 'Question',
          DrillStep() => 'Drill',
        };
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: 28,
          height: 28,
          alignment: Alignment.center,
          decoration: BoxDecoration(
              color: tint(accent, 0.85), shape: BoxShape.circle),
          child: Text('$number',
              style: TextStyle(
                  fontWeight: FontWeight.w800, color: shade(accent, 0.15))),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const SizedBox(height: 3),
            Text(title,
                style:
                    const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
            if (target.isNotEmpty)
              Text(target, style: const TextStyle(color: C.inkSoft)),
            for (final v in s.videos)
              InkWell(
                onTap: () => openVideo(v),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(children: [
                    Icon(Icons.play_circle_fill_rounded,
                        size: 16, color: shade(accent, 0.1)),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                          v.rangeLabel.isEmpty
                              ? v.caption
                              : '${v.caption} (${v.rangeLabel})',
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              color: shade(accent, 0.15),
                              fontWeight: FontWeight.w600)),
                    ),
                  ]),
                ),
              ),
          ]),
        ),
      ]),
    );
  }
}

// ── Guided run ───────────────────────────────────────────────────────────────

/// Walks through a routine's steps, then asks for the log values.
class RoutineScreen extends ConsumerStatefulWidget {
  final Skill skill;
  final Routine routine;

  const RoutineScreen({super.key, required this.skill, required this.routine});

  @override
  ConsumerState<RoutineScreen> createState() => _RoutineScreenState();
}

class _RoutineScreenState extends ConsumerState<RoutineScreen> {
  int _pos = 0;
  int _done = 0;
  final _logged = <String, double>{};
  final _drills = <DrillRecord>[];

  Color get _accent => skillColor(widget.skill.color);

  void _onDone(StepOutcome o) {
    final step = widget.routine.steps[_pos];
    if (!o.deferred) _done++;
    if (o.logged != null && step is DrillStep && step.logMetric != null) {
      _logged[step.logMetric!] = o.logged!;
    }
    if (o.record(step,
            skillId: widget.skill.id,
            name: step.title ?? widget.routine.title,
            day: ref.read(todayProvider))
        case final d?) {
      _drills.add(d);
    }
    if (_pos + 1 < widget.routine.steps.length) {
      setState(() => _pos++);
      return;
    }
    Navigator.of(context).pushReplacement(MaterialPageRoute(
      builder: (_) => LogEntryScreen(
        skill: widget.skill,
        routine: widget.routine,
        initialValues: _logged,
        drills: _drills,
        stepsDone: _done,
      ),
    ));
  }

  Future<void> _close() async {
    if (_pos == 0) {
      Navigator.pop(context);
      return;
    }
    final choice = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Stop here?'),
        content: const Text(
            'You can still log this session with what you did so far.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, 'continue'),
              child: const Text('Keep going')),
          TextButton(
              onPressed: () => Navigator.pop(c, 'log'),
              child: const Text('Log it')),
          TextButton(
              onPressed: () => Navigator.pop(c, 'quit'),
              child: const Text('Discard', style: TextStyle(color: C.bad))),
        ],
      ),
    );
    if (!mounted) return;
    if (choice == 'quit') Navigator.pop(context);
    if (choice == 'log') {
      Navigator.of(context).pushReplacement(MaterialPageRoute(
        builder: (_) => LogEntryScreen(
          skill: widget.skill,
          routine: widget.routine,
          initialValues: _logged,
        drills: _drills,
          stepsDone: _done,
        ),
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final steps = widget.routine.steps;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      child: Scaffold(
        body: SafeArea(
          bottom: false,
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 20, 0),
              child: Row(children: [
                IconButton(
                  tooltip: 'Close',
                  icon: const Icon(Icons.close_rounded,
                      color: C.inkFaint, size: 28),
                  onPressed: _close,
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: ProgressPill(
                      value: _pos / steps.length, color: _accent, height: 16),
                ),
                const SizedBox(width: 12),
                Text('${_pos + 1}/${steps.length}',
                    style: const TextStyle(
                        fontWeight: FontWeight.w800, color: C.inkSoft)),
              ]),
            ),
            Expanded(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                child: StepRunner(
                  key: ValueKey(_pos),
                  step: steps[_pos],
                  accent: _accent,
                  mode: StepMode.routine,
                  metrics: widget.skill.metrics,
                  previous: ref.read(appProvider).requireValue.lastDrill(
                      widget.skill.id,
                      steps[_pos].title ?? widget.routine.title),
                  contextLabel: widget.routine.title,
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

// ── Log form ─────────────────────────────────────────────────────────────────

/// Records a session in the training log: a routine, or a free session when
/// [routine] is null (the learner can pick one).
class LogEntryScreen extends ConsumerStatefulWidget {
  final Skill skill;
  final Routine? routine;
  final Map<String, double> initialValues;

  /// Set when coming from a guided routine, for the summary.
  final int? stepsDone;

  /// Drills done in the guided routine, saved with the entry.
  final List<DrillRecord> drills;

  const LogEntryScreen({
    super.key,
    required this.skill,
    this.routine,
    this.initialValues = const {},
    this.stepsDone,
    this.drills = const [],
  });

  @override
  ConsumerState<LogEntryScreen> createState() => _LogEntryScreenState();
}

class _LogEntryScreenState extends ConsumerState<LogEntryScreen> {
  final _form = GlobalKey<FormState>();
  late Routine? _routine = widget.routine;
  late final _fields = {
    for (final m in widget.skill.metrics)
      m.id: TextEditingController(
          text: widget.initialValues[m.id] == null
              ? ''
              : metricInputText(m, widget.initialValues[m.id]!)),
  };
  final _note = TextEditingController();
  bool _yesterday = false;
  bool _showAll = false;
  bool _saving = false;

  @override
  void dispose() {
    for (final c in _fields.values) {
      c.dispose();
    }
    _note.dispose();
    super.dispose();
  }

  Color get _accent => skillColor(widget.skill.color);

  /// Metrics shown first: the routine's, or all of them for a free session.
  List<Metric> get _primary {
    final r = _routine;
    if (r == null) return widget.skill.metrics;
    return [
      for (final m in widget.skill.metrics)
        if (r.logMetrics.contains(m.id) || widget.initialValues.containsKey(m.id))
          m,
    ];
  }

  Future<void> _save() async {
    if (!(_form.currentState?.validate() ?? true)) return;
    final values = <String, double>{};
    for (final m in widget.skill.metrics) {
      final v = parseMetricInput(m, _fields[m.id]!.text);
      if (v != null) values[m.id] = v;
    }
    if (_routine == null && values.isEmpty && _note.text.trim().isEmpty) {
      showToast(context, 'Fill in at least one value or a note.');
      return;
    }
    setState(() => _saving = true);
    final today = ref.read(todayProvider);
    final before = ref.read(appProvider).requireValue;
    final day = _yesterday ? addDays(today, -1) : today;
    final xp = await ref.read(appProvider.notifier).addLog(
          skillId: widget.skill.id,
          routineId: _routine?.id,
          values: values,
          note: _note.text,
          day: day,
        );
    await ref
        .read(appProvider.notifier)
        .recordDrills(widget.drills, day: day);
    final after = ref.read(appProvider).requireValue;
    if (!mounted) return;

    final bests = [
      for (final m in widget.skill.metrics)
        if (values[m.id] != null &&
            m.better != null &&
            before.best(widget.skill.id, m) != null &&
            m.isBetter(values[m.id]!, before.best(widget.skill.id, m)!))
          m,
    ];

    Navigator.of(context).pushReplacement(MaterialPageRoute(
      builder: (_) => CompleteScreen(
        title: _routine == null ? 'Session logged!' : '${_routine!.title} done!',
        accent: _accent,
        icon: bests.isNotEmpty
            ? Icons.military_tech_rounded
            : Icons.check_circle_rounded,
        message: bests.isEmpty
            ? null
            : 'New best: ${bests.map((m) => '${m.label} ${m.format(values[m.id]!)}').join(', ')}',
        xp: xp,
        streak: after.streak(today),
        goalJustReached: before.xpOn(today) < before.dailyGoal &&
            after.xpOn(today) >= after.dailyGoal,
        stats: [
          if (widget.stepsDone != null) ('Steps done', '${widget.stepsDone}'),
          if (_routine != null)
            (
              'This ${_routine!.period.name}',
              '${after.routineCount(widget.skill.id, _routine!, today)}/${_routine!.times}'
            ),
        ],
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final skill = widget.skill;
    final data = ref.watch(appProvider).requireValue;
    final primary = _primary;
    final others =
        skill.metrics.where((m) => !primary.contains(m)).toList();

    Widget field(Metric m) => Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: MetricField(
            metric: m,
            controller: _fields[m.id]!,
            accent: _accent,
            last: data.latest(skill.id, m.id),
          ),
        );

    return Scaffold(
      appBar: AppBar(
        title: Text(_routine == null ? 'Log a session' : 'Log: ${_routine!.title}',
            style: const TextStyle(fontWeight: FontWeight.w800)),
      ),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          children: [
            if (widget.routine == null && skill.routines.isNotEmpty) ...[
              const _Label('What did you do?'),
              Wrap(spacing: 8, runSpacing: 8, children: [
                ChoiceChip(
                  label: const Text('Free session'),
                  selected: _routine == null,
                  onSelected: (_) => setState(() => _routine = null),
                ),
                for (final r in skill.routines)
                  ChoiceChip(
                    label: Text(r.title),
                    selected: _routine?.id == r.id,
                    onSelected: (_) => setState(() => _routine = r),
                  ),
              ]),
              const SizedBox(height: 20),
            ],
            const _Label('When?'),
            Wrap(spacing: 8, children: [
              ChoiceChip(
                label: const Text('Today'),
                selected: !_yesterday,
                onSelected: (_) => setState(() => _yesterday = false),
              ),
              ChoiceChip(
                label: const Text('Yesterday'),
                selected: _yesterday,
                onSelected: (_) => setState(() => _yesterday = true),
              ),
            ]),
            const SizedBox(height: 20),
            if (primary.isNotEmpty) ...[
              const _Label('Numbers'),
              const SizedBox(height: 4),
              for (final m in primary) field(m),
            ],
            if (others.isNotEmpty) ...[
              if (_showAll)
                for (final m in others) field(m)
              else
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () => setState(() => _showAll = true),
                    icon: const Icon(Icons.add_rounded),
                    label: Text(primary.isEmpty
                        ? 'Add numbers (optional)'
                        : 'More (${others.map((m) => m.label).join(', ')})'),
                  ),
                ),
              const SizedBox(height: 6),
            ],
            const _Label('Notes'),
            TextField(
              controller: _note,
              minLines: 2,
              maxLines: 5,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                hintText: 'How did it feel? What will you focus on next time?',
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Container(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
          decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: C.line, width: 2))),
          child: ChunkyButton(
            label: _routine == null ? 'Save to log' : 'Mark done',
            color: _accent,
            onPressed: _saving ? null : _save,
          ),
        ),
      ),
    );
  }
}

class _Label extends StatelessWidget {
  final String text;
  const _Label(this.text);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(text,
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
      );
}
