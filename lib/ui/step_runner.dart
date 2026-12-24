import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/skill.dart';
import '../state/progress.dart';
import 'drill_history.dart';
import 'media.dart';
import 'theme.dart';
import 'widgets.dart';

/// What happened on one step.
class StepOutcome {
  /// For quizzes: answered correctly.
  final bool? correct;

  /// For drills: the learner's rating. Null if deferred or not a drill.
  final Rating? rating;

  /// Drill postponed ("Later" / "Skip").
  final bool deferred;

  /// Value the learner recorded for the drill's `log` metric.
  final double? logged;

  /// Reps and seconds counted by the drill tracker, if it was used.
  final int? reps;
  final int? seconds;
  final String? note;

  const StepOutcome({
    this.correct,
    this.rating,
    this.deferred = false,
    this.logged,
    this.reps,
    this.seconds,
    this.note,
  });

  /// The practice history entry for [step], or null if it isn't a drill or
  /// wasn't done.
  DrillRecord? record(SkillStep step,
      {required String skillId, required String name, required String day}) {
    if (step is! DrillStep || deferred) return null;
    return DrillRecord(
      skillId: skillId,
      drill: name,
      day: day,
      rating: rating,
      reps: reps,
      seconds: seconds,
      metricId: logged == null ? null : step.logMetric,
      value: logged,
      note: note,
    );
  }
}

/// Where a step is being run.
enum StepMode {
  /// First time through a lesson: drills can be done "Later".
  lesson,

  /// Spaced review: drills can be skipped.
  practice,

  /// Part of a routine: drills are just done or skipped, no rating.
  routine,
}

/// Shows one step (learn / quiz / drill) with its own bottom action bar and
/// reports the outcome. Give it a new [Key] for each step so state resets.
class StepRunner extends StatelessWidget {
  final SkillStep step;
  final Color accent;
  final StepMode mode;
  final ValueChanged<StepOutcome> onDone;

  /// The skill's metrics, to resolve a drill's `log` option.
  final List<Metric> metrics;

  /// The last time this drill was done, shown as a reference.
  final DrillRecord? previous;

  /// Optional line above the step header, e.g. the lesson name in practice.
  final String? contextLabel;

  const StepRunner({
    super.key,
    required this.step,
    required this.accent,
    required this.onDone,
    this.mode = StepMode.lesson,
    this.metrics = const [],
    this.previous,
    this.contextLabel,
  });

  @override
  Widget build(BuildContext context) {
    Metric? metric;
    final st = step;
    if (st is DrillStep && st.logMetric != null) {
      for (final m in metrics) {
        if (m.id == st.logMetric) metric = m;
      }
    }
    return switch (step) {
      final LearnStep s => _LearnView(
        step: s,
        accent: accent,
        onDone: onDone,
        contextLabel: contextLabel,
      ),
      final QuizStep s => _QuizView(
        step: s,
        accent: accent,
        onDone: onDone,
        contextLabel: contextLabel,
      ),
      final DrillStep s => _DrillView(
        step: s,
        accent: accent,
        onDone: onDone,
        mode: mode,
        metric: metric,
        previous: previous,
        contextLabel: contextLabel,
      ),
    };
  }
}

class _StepHeader extends StatelessWidget {
  final IconData icon;
  final String kind;
  final String? title;
  final Color accent;
  final String? contextLabel;

  const _StepHeader({
    required this.icon,
    required this.kind,
    required this.title,
    required this.accent,
    this.contextLabel,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (contextLabel != null) ...[
          Text(
            contextLabel!,
            style: const TextStyle(
              color: C.inkSoft,
              fontWeight: FontWeight.w600,
              fontSize: 14,
            ),
          ),
          const SizedBox(height: 6),
        ],
        Row(
          children: [
            Icon(icon, color: accent, size: 20),
            const SizedBox(width: 6),
            Text(
              kind.toUpperCase(),
              style: TextStyle(
                color: accent,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.2,
                fontSize: 13,
              ),
            ),
          ],
        ),
        if (title != null) ...[
          const SizedBox(height: 6),
          Text(title!, style: Theme.of(context).textTheme.headlineSmall),
        ],
        const SizedBox(height: 16),
      ],
    );
  }
}

class _StepScaffold extends StatelessWidget {
  final Widget body;
  final Widget bottom;
  final Color? bottomColor;

  const _StepScaffold({
    required this.body,
    required this.bottom,
    this.bottomColor,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            child: body,
          ),
        ),
        AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          decoration: BoxDecoration(
            color: bottomColor ?? C.bg,
            border: Border(
              top: BorderSide(
                color: bottomColor == null ? C.line : Colors.transparent,
                width: 2,
              ),
            ),
          ),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
              child: bottom,
            ),
          ),
        ),
      ],
    );
  }
}

// ── Learn ────────────────────────────────────────────────────────────────────

class _LearnView extends StatelessWidget {
  final LearnStep step;
  final Color accent;
  final ValueChanged<StepOutcome> onDone;
  final String? contextLabel;

  const _LearnView({
    required this.step,
    required this.accent,
    required this.onDone,
    this.contextLabel,
  });

  @override
  Widget build(BuildContext context) {
    return _StepScaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _StepHeader(
            icon: Icons.lightbulb_rounded,
            kind: step.videos.isNotEmpty && step.body.isEmpty
                ? 'Watch'
                : 'Learn',
            title: step.title,
            accent: accent,
            contextLabel: contextLabel,
          ),
          VideoList(videos: step.videos, accent: accent),
          if (step.body.isNotEmpty) LessonMarkdown(step.body),
        ],
      ),
      bottom: ChunkyButton(
        label: 'Continue',
        color: accent,
        onPressed: () => onDone(const StepOutcome()),
      ),
    );
  }
}

// ── Quiz ─────────────────────────────────────────────────────────────────────

class _QuizView extends StatefulWidget {
  final QuizStep step;
  final Color accent;
  final ValueChanged<StepOutcome> onDone;
  final String? contextLabel;

  const _QuizView({
    required this.step,
    required this.accent,
    required this.onDone,
    this.contextLabel,
  });

  @override
  State<_QuizView> createState() => _QuizViewState();
}

class _QuizViewState extends State<_QuizView> {
  int? _selected;
  bool _checked = false;

  bool get _correct => _selected == widget.step.correctIndex;

  void _check() {
    setState(() => _checked = true);
    _correct ? HapticFeedback.lightImpact() : HapticFeedback.heavyImpact();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.step;
    return _StepScaffold(
      bottomColor: !_checked ? null : (_correct ? C.goodBg : C.badBg),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _StepHeader(
            icon: Icons.quiz_rounded,
            kind: 'Quiz',
            title: s.title,
            accent: widget.accent,
            contextLabel: widget.contextLabel,
          ),
          VideoList(videos: s.videos, accent: widget.accent),
          LessonMarkdown(s.question, fontSize: 20),
          const SizedBox(height: 20),
          for (var i = 0; i < s.options.length; i++) ...[
            _OptionTile(
              label: s.options[i],
              index: i,
              state: _optionState(i),
              accent: widget.accent,
              onTap: _checked ? null : () => setState(() => _selected = i),
            ),
            const SizedBox(height: 12),
          ],
        ],
      ),
      bottom: !_checked
          ? ChunkyButton(
              label: 'Check',
              color: widget.accent,
              onPressed: _selected == null ? null : _check,
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Icon(
                      _correct
                          ? Icons.check_circle_rounded
                          : Icons.cancel_rounded,
                      color: _correct ? C.good : C.bad,
                      size: 30,
                    ),
                    const SizedBox(width: 10),
                    Text(
                      _correct ? 'Nicely done!' : 'Not quite',
                      style: TextStyle(
                        color: _correct ? C.good : C.bad,
                        fontWeight: FontWeight.w800,
                        fontSize: 22,
                      ),
                    ),
                  ],
                ),
                if (!_correct) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Answer: ${s.options[s.correctIndex]}',
                    style: const TextStyle(
                      color: C.bad,
                      fontWeight: FontWeight.w700,
                      fontSize: 16,
                    ),
                  ),
                ],
                if (s.explanation != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    s.explanation!,
                    style: TextStyle(
                      color: shade(_correct ? C.good : C.bad, 0.1),
                      fontSize: 15,
                      height: 1.4,
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                ChunkyButton(
                  label: _correct ? 'Continue' : 'Got it',
                  color: _correct ? C.good : C.bad,
                  onPressed: () =>
                      widget.onDone(StepOutcome(correct: _correct)),
                ),
              ],
            ),
    );
  }

  _OptState _optionState(int i) {
    if (!_checked) return i == _selected ? _OptState.selected : _OptState.idle;
    if (i == widget.step.correctIndex) return _OptState.correct;
    if (i == _selected) return _OptState.wrong;
    return _OptState.dimmed;
  }
}

enum _OptState { idle, selected, correct, wrong, dimmed }

class _OptionTile extends StatelessWidget {
  final String label;
  final int index;
  final _OptState state;
  final Color accent;
  final VoidCallback? onTap;

  const _OptionTile({
    required this.label,
    required this.index,
    required this.state,
    required this.accent,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final (border, fill, fg) = switch (state) {
      _OptState.idle => (C.line, C.surface, C.ink),
      _OptState.selected => (accent, tint(accent, 0.9), shade(accent, 0.1)),
      _OptState.correct => (C.good, C.goodBg, shade(C.good, 0.1)),
      _OptState.wrong => (C.bad, C.badBg, C.bad),
      _OptState.dimmed => (C.line, C.surface, C.inkFaint),
    };
    return Semantics(
      button: true,
      selected: state == _OptState.selected,
      child: GestureDetector(
        onTap: onTap == null
            ? null
            : () {
                HapticFeedback.selectionClick();
                onTap!();
              },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            color: fill,
            borderRadius: BorderRadius.circular(16),
            border: Border(
              top: BorderSide(color: border, width: 2),
              left: BorderSide(color: border, width: 2),
              right: BorderSide(color: border, width: 2),
              bottom: BorderSide(color: border, width: 4),
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 30,
                height: 30,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: border, width: 2),
                ),
                child: Text(
                  String.fromCharCode(65 + index),
                  style: TextStyle(
                    color: fg,
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    color: fg,
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Drill ────────────────────────────────────────────────────────────────────

class _DrillView extends StatefulWidget {
  final DrillStep step;
  final Color accent;
  final ValueChanged<StepOutcome> onDone;
  final StepMode mode;
  final Metric? metric;
  final DrillRecord? previous;
  final String? contextLabel;

  const _DrillView({
    required this.step,
    required this.accent,
    required this.onDone,
    required this.mode,
    this.metric,
    this.previous,
    this.contextLabel,
  });

  @override
  State<_DrillView> createState() => _DrillViewState();
}

class _DrillViewState extends State<_DrillView> {
  bool _rating = false;
  final _value = TextEditingController();
  final _note = TextEditingController();
  bool _noting = false;
  int _reps = 0, _seconds = 0;

  @override
  void dispose() {
    _value.dispose();
    _note.dispose();
    super.dispose();
  }

  double? get _logged => widget.metric == null
      ? null
      : parseMetricInput(widget.metric!, _value.text);

  void _finish(Rating? r) => widget.onDone(StepOutcome(
    rating: r,
    logged: _logged,
    reps: _reps > 0 ? _reps : null,
    seconds: _seconds > 0 ? _seconds : null,
    note: _note.text.trim().isEmpty ? null : _note.text.trim(),
  ));

  @override
  Widget build(BuildContext context) {
    final s = widget.step;
    return _StepScaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _StepHeader(
            icon: Icons.fitness_center_rounded,
            kind: 'Drill',
            title: s.title,
            accent: widget.accent,
            contextLabel: widget.contextLabel,
          ),
          if (s.targetLabel.isNotEmpty) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: tint(widget.accent, 0.88),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                s.targetLabel,
                style: TextStyle(
                  color: shade(widget.accent, 0.12),
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(height: 16),
          ],
          VideoList(videos: s.videos, accent: widget.accent),
          if (s.body.isNotEmpty) LessonMarkdown(s.body),
          const SizedBox(height: 24),
          if (widget.previous case final p?) ...[
            Text(
              'Last time: ${drillSummary(p, widget.metric)}',
              style: const TextStyle(color: C.inkSoft, height: 1.4),
            ),
            const SizedBox(height: 12),
          ],
          DrillTracker(
            step: s,
            accent: widget.accent,
            onCount: (reps, seconds) {
              _reps = reps;
              _seconds = seconds;
            },
          ),
          if (widget.metric != null) ...[
            const SizedBox(height: 20),
            Row(
              children: [
                Icon(Icons.edit_note_rounded, color: shade(widget.accent, 0.1)),
                const SizedBox(width: 6),
                const Text(
                  'Record it',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                ),
                const SizedBox(width: 6),
                const Flexible(
                  child: Text(
                    '(optional, goes to your log)',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: C.inkSoft, fontSize: 13),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            MetricField(
              metric: widget.metric!,
              controller: _value,
              accent: widget.accent,
            ),
          ],
          const SizedBox(height: 8),
          if (_noting)
            TextField(
              controller: _note,
              autofocus: true,
              minLines: 1,
              maxLines: 4,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                hintText: 'What did you notice?',
              ),
            )
          else
            TextButton.icon(
              onPressed: () => setState(() => _noting = true),
              icon: const Icon(Icons.edit_note_rounded),
              label: const Text('Add a note'),
            ),
        ],
      ),
      bottom: _rating
          ? Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'How did it go?',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: ChunkyButton(
                        label: 'Hard',
                        color: C.bad,
                        onPressed: () => _finish(Rating.hard),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ChunkyButton(
                        label: 'OK',
                        color: widget.accent,
                        onPressed: () => _finish(Rating.ok),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ChunkyButton(
                        label: 'Easy',
                        color: C.good,
                        onPressed: () => _finish(Rating.easy),
                      ),
                    ),
                  ],
                ),
              ],
            )
          : Row(
              children: [
                Expanded(
                  child: ChunkyButton(
                    label: widget.mode == StepMode.lesson ? 'Later' : 'Skip',
                    outlined: true,
                    color: C.inkSoft,
                    onPressed: () =>
                        widget.onDone(const StepOutcome(deferred: true)),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: ChunkyButton(
                    label: widget.mode == StepMode.routine
                        ? 'Done'
                        : 'I did it',
                    color: widget.accent,
                    onPressed: widget.mode == StepMode.routine
                        ? () => _finish(null)
                        : () => setState(() => _rating = true),
                  ),
                ),
              ],
            ),
    );
  }
}

/// Rep counter or countdown timer for a drill, with set dots.
class DrillTracker extends StatefulWidget {
  final DrillStep step;
  final Color accent;

  /// Called with the total reps and seconds done so far, over all sets.
  final void Function(int reps, int seconds)? onCount;

  const DrillTracker({
    super.key,
    required this.step,
    required this.accent,
    this.onCount,
  });

  @override
  State<DrillTracker> createState() => _DrillTrackerState();
}

class _DrillTrackerState extends State<DrillTracker> {
  late final int _sets = widget.step.sets ?? 1;
  int _set = 0; // sets completed
  int _reps = 0;
  late int _remaining = widget.step.time?.inSeconds ?? 0;
  Timer? _timer;
  int _totalReps = 0, _totalSeconds = 0;

  void _count({int reps = 0, int seconds = 0}) {
    _totalReps += reps;
    _totalSeconds += seconds;
    widget.onCount?.call(_totalReps, _totalSeconds);
  }

  /// Ends a set early. The reps count as done; time only as long as it ran.
  void _finishSet() {
    if (widget.step.time == null) _count(reps: widget.step.reps! - _reps);
    _completeSet();
  }

  bool get _allDone => _set >= _sets;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _completeSet() {
    HapticFeedback.mediumImpact();
    setState(() {
      _set++;
      _reps = 0;
      _remaining = widget.step.time?.inSeconds ?? 0;
      _timer?.cancel();
      _timer = null;
    });
  }

  void _toggleTimer() {
    if (_timer != null) {
      setState(() {
        _timer!.cancel();
        _timer = null;
      });
      return;
    }
    setState(() {
      _timer = Timer.periodic(const Duration(seconds: 1), (_) {
        _count(seconds: 1);
        if (_remaining <= 1) {
          _completeSet();
        } else {
          setState(() => _remaining--);
        }
      });
    });
  }

  void _tapRep() {
    HapticFeedback.selectionClick();
    final target = widget.step.reps!;
    _count(reps: 1);
    if (_reps + 1 >= target) {
      _completeSet();
    } else {
      setState(() => _reps++);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.step;
    final accent = widget.accent;
    if (s.time == null && s.reps == null && _sets <= 1) {
      return const SizedBox.shrink();
    }

    Widget center;
    if (_allDone) {
      center = _Dial(
        accent: C.good,
        progress: 1,
        label: 'Done!',
        sub: 'Great work',
        icon: Icons.check_rounded,
        onTap: null,
      );
    } else if (s.time != null) {
      final total = s.time!.inSeconds;
      center = _Dial(
        accent: accent,
        progress: 1 - _remaining / total,
        label: formatDuration(Duration(seconds: _remaining)),
        sub: _timer == null
            ? (_remaining == total ? 'Tap to start' : 'Paused')
            : 'Tap to pause',
        icon: _timer == null ? Icons.play_arrow_rounded : Icons.pause_rounded,
        onTap: _toggleTimer,
      );
    } else if (s.reps != null) {
      center = _Dial(
        accent: accent,
        progress: _reps / s.reps!,
        label: '$_reps / ${s.reps}',
        sub: 'Tap for each rep',
        icon: Icons.add_rounded,
        onTap: _tapRep,
      );
    } else {
      center = _Dial(
        accent: accent,
        progress: _set / _sets,
        label: 'Set ${_set + 1}',
        sub: 'Tap when the set is done',
        icon: Icons.check_rounded,
        onTap: _completeSet,
      );
    }

    return Panel(
      padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
      child: Column(
        children: [
          // Makes the card as wide as the screen's other cards.
          const SizedBox(width: double.infinity),
          center,
          if (_sets > 1) ...[
            const SizedBox(height: 18),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < _sets; i++)
                  Container(
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    width: 28,
                    height: 10,
                    decoration: BoxDecoration(
                      color: i < _set ? accent : C.line,
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              _allDone ? 'All $_sets sets done' : 'Set ${_set + 1} of $_sets',
              style: const TextStyle(
                color: C.inkSoft,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
          if (!_allDone && (s.time != null || s.reps != null) && _sets > 1)
            TextButton(
              onPressed: _finishSet,
              child: const Text('Finish this set'),
            ),
        ],
      ),
    );
  }
}

class _Dial extends StatelessWidget {
  final Color accent;
  final double progress;
  final String label;
  final String sub;
  final IconData icon;
  final VoidCallback? onTap;

  const _Dial({
    required this.accent,
    required this.progress,
    required this.label,
    required this.sub,
    required this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: onTap != null,
      label: '$label. $sub',
      child: GestureDetector(
        onTap: onTap,
        child: SizedBox(
          width: 168,
          height: 168,
          child: Stack(
            alignment: Alignment.center,
            children: [
              SizedBox.expand(
                child: TweenAnimationBuilder<double>(
                  tween: Tween(end: progress.clamp(0, 1)),
                  duration: const Duration(milliseconds: 300),
                  builder: (_, v, _) => CircularProgressIndicator(
                    value: v,
                    strokeWidth: 12,
                    strokeCap: StrokeCap.round,
                    backgroundColor: C.line,
                    color: accent,
                  ),
                ),
              ),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, color: accent, size: 30),
                  Text(
                    label,
                    style: const TextStyle(
                      fontSize: 30,
                      fontWeight: FontWeight.w800,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                  Text(
                    sub,
                    style: const TextStyle(
                      color: C.inkSoft,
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
