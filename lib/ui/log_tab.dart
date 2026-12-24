import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/skill.dart';
import '../state/app_state.dart';
import '../state/progress.dart';
import 'drill_history.dart';
import 'routines.dart';
import 'shell.dart';
import 'theme.dart';
import 'today_tab.dart';
import 'widgets.dart';

/// Training log: trends per metric and the history of sessions.
class LogTab extends ConsumerStatefulWidget {
  const LogTab({super.key});

  @override
  ConsumerState<LogTab> createState() => _LogTabState();
}

class _LogTabState extends ConsumerState<LogTab> {
  String? _skillId;

  @override
  Widget build(BuildContext context) {
    final data = ref.watch(appProvider).requireValue;
    final skills = ref.watch(installedSkillsProvider);
    final current = ref.watch(currentSkillProvider);
    final today = ref.watch(todayProvider);

    if (skills.isEmpty) {
      return Scaffold(
        body: SafeArea(
          child: Center(
            child: EmptyState(
              icon: Icons.insights_rounded,
              title: 'No skills yet',
              message: 'Add a skill, then log your sessions here.',
              action: ChunkyButton(
                label: 'Explore skills',
                expand: false,
                onPressed: () =>
                    ref.read(tabProvider.notifier).go(AppTab.explore),
              ),
            ),
          ),
        ),
      );
    }

    final skill = skills.firstWhere(
      (s) => s.id == _skillId,
      orElse: () => current ?? skills.first,
    );
    final color = skillColor(skill.color);
    final entries = data.logsFor(skill.id).reversed.toList();
    final week = weekStart(today);
    final thisWeek = entries.where((e) => e.day.compareTo(week) >= 0).length;
    final tracked = [
      for (final m in skill.metrics)
        if (entries.any((e) => e.values.containsKey(m.id))) m,
    ];

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        elevation: 0,
        highlightElevation: 0,
        focusElevation: 0,
        hoverElevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),

        ),
        backgroundColor: C.primary,
        foregroundColor: Colors.white,
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute(
            fullscreenDialog: true,
            builder: (_) => LogEntryScreen(skill: skill),
          ),
        ),
        icon: const Icon(Icons.add_rounded),
        label: const Text(
          'Log session',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 100),
          children: [
            Text('Log', style: Theme.of(context).textTheme.headlineMedium),
            const SizedBox(height: 4),
            const Text(
              'Your sessions and how the numbers are moving.',
              style: TextStyle(color: C.inkSoft, fontSize: 15),
            ),
            if (skills.length > 1) ...[
              const SizedBox(height: 14),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final s in skills) ...[
                      ChoiceChip(
                        label: Text(s.name),
                        selected: s.id == skill.id,
                        onSelected: (_) => setState(() => _skillId = s.id),
                      ),
                      const SizedBox(width: 8),
                    ],
                  ],
                ),
              ),
            ],
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: _Tile(
                    label: 'This week',
                    value: plural(thisWeek, 'session'),
                    icon: Icons.date_range_rounded,
                    color: color,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _Tile(
                    label: 'All time',
                    value: plural(entries.length, 'session'),
                    icon: Icons.history_rounded,
                    color: color,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            if (entries.isEmpty)
              Panel(
                child: EmptyState(
                  icon: Icons.edit_note_rounded,
                  title: 'Nothing logged yet',
                  message: skill.metrics.isEmpty
                      ? 'Log sessions with a note to keep a training diary.'
                      : 'Log a session to start tracking '
                            '${skill.metrics.map((m) => m.label.toLowerCase()).take(3).join(', ')}.',
                ),
              ),
            for (final m in tracked) ...[
              MetricCard(
                metric: m,
                points: [
                  for (final e in entries.reversed)
                    if (e.values[m.id] != null) (e.day, e.values[m.id]!),
                ],
                best: data.best(skill.id, m),
                color: color,
              ),
              const SizedBox(height: 12),
            ],
            DrillList(key: ValueKey(skill.id), skill: skill),
            if (entries.isNotEmpty) ...[
              const SizedBox(height: 10),
              const Text(
                'HISTORY',
                style: TextStyle(
                  color: C.inkSoft,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.2,
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 10),
              for (final e in entries) ...[
                _EntryTile(entry: e, skill: skill, color: color),
                const SizedBox(height: 8),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color color;

  const _Tile({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Panel(
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          Icon(icon, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 17,
                  ),
                ),
                Text(
                  label,
                  style: const TextStyle(color: C.inkSoft, fontSize: 13),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ── Metric trend ─────────────────────────────────────────────────────────────

/// Latest value, change and trend of one metric.
class MetricCard extends StatelessWidget {
  final Metric metric;

  /// (day, value), oldest first.
  final List<(String, double)> points;
  final double? best;
  final Color color;

  const MetricCard({
    super.key,
    required this.metric,
    required this.points,
    required this.best,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final latest = points.last.$2;
    final prev = points.length > 1 ? points[points.length - 2].$2 : null;
    String? change;
    bool? improved;
    if (prev != null && prev != latest) {
      final diff = (latest - prev).abs();
      final sign = latest > prev ? '+' : '−';
      change = '$sign${metric.format(diff)}';
      if (metric.better != null) improved = metric.isBetter(latest, prev);
    }
    final shown = points.length > 20
        ? points.sublist(points.length - 20)
        : points;

    return Panel(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  metric.label,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                  ),
                ),
              ),
              if (best != null)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.military_tech_rounded,
                      size: 18,
                      color: C.xp,
                    ),
                    const SizedBox(width: 2),
                    Text(
                      'Best ${metric.format(best!)}',
                      style: const TextStyle(
                        color: C.inkSoft,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
            ],
          ),
          const SizedBox(height: 2),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                metric.format(latest),
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 28,
                  color: C.ink,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(width: 8),
              if (change != null)
                Flexible(
                  child: Text(
                    '$change vs last',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: improved == null
                          ? C.inkSoft
                          : (improved ? shade(C.good, 0.1) : C.inkSoft),
                    ),
                  ),
                ),
            ],
          ),
          if (shown.length >= 2) ...[
            const SizedBox(height: 10),
            TrendChart(points: shown, metric: metric, color: color, best: best),
            const SizedBox(height: 4),
            Text(
              points.length > shown.length
                  ? 'Last ${shown.length} of ${points.length} entries'
                  : plural(points.length, 'entry', 'entries'),
              style: const TextStyle(color: C.inkFaint, fontSize: 12),
            ),
          ],
        ],
      ),
    );
  }
}

/// A single-series line chart: 2 px line, markers on the latest and best
/// points, faint min/max guides. Tap or drag to read a point.
class TrendChart extends StatefulWidget {
  final List<(String, double)> points;
  final Metric metric;
  final Color color;
  final double? best;

  const TrendChart({
    super.key,
    required this.points,
    required this.metric,
    required this.color,
    this.best,
  });

  @override
  State<TrendChart> createState() => _TrendChartState();
}

class _TrendChartState extends State<TrendChart> {
  int? _hover;

  static const _height = 110.0;
  static const _labelW = 52.0;

  int _indexAt(double dx, double width) {
    final n = widget.points.length;
    final plot = width - _labelW;
    final t = ((dx - _labelW) / plot).clamp(0.0, 1.0);
    return (t * (n - 1)).round();
  }

  @override
  Widget build(BuildContext context) {
    final pts = widget.points;
    final values = pts.map((p) => p.$2).toList();
    final lo = values.reduce(math.min), hi = values.reduce(math.max);
    final line = shade(widget.color, 0.12);
    final i = _hover;

    return Semantics(
      label:
          '${widget.metric.label} trend: ${pts.length} entries, from '
          '${widget.metric.format(values.first)} to ${widget.metric.format(values.last)}',
      child: LayoutBuilder(
        builder: (context, c) {
          void hit(Offset p) =>
              setState(() => _hover = _indexAt(p.dx, c.maxWidth));
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 20,
                child: i == null
                    ? null
                    : Text(
                        '${shortDate(parseDay(pts[i].$1))}: ${widget.metric.format(pts[i].$2)}',
                        textAlign: TextAlign.right,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          color: C.ink,
                        ),
                      ),
              ),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapDown: (d) => hit(d.localPosition),
                onHorizontalDragUpdate: (d) => hit(d.localPosition),
                onHorizontalDragEnd: (_) {},
                child: SizedBox(
                  height: _height,
                  child: Stack(children: [
                    Positioned.fill(
                      child: CustomPaint(
                        painter: _TrendPainter(
                          values: values,
                          lo: lo,
                          hi: hi,
                          line: line,
                          surface: C.surface,
                          bestIndex: widget.best == null
                              ? null
                              : values.lastIndexOf(widget.best!),
                          hover: i,
                          labelWidth: _labelW,
                        ),
                      ),
                    ),
                    // Axis labels in ink, centred on the guide lines.
                    for (final (y, text) in hi == lo
                        ? [(_height / 2, widget.metric.format(hi))]
                        : [
                            (8.0, widget.metric.format(hi)),
                            (_height - 8, widget.metric.format(lo)),
                          ])
                      Positioned(
                        left: 0,
                        width: _labelW - 6,
                        top: y - 8,
                        height: 16,
                        child: Text(text,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                color: C.inkSoft,
                                fontSize: 11,
                                height: 16 / 11,
                                fontWeight: FontWeight.w600,
                                fontFeatures: [FontFeature.tabularFigures()])),
                      ),
                  ]),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _TrendPainter extends CustomPainter {
  final List<double> values;
  final double lo, hi;
  final Color line, surface;
  final int? bestIndex;
  final int? hover;
  final double labelWidth;

  _TrendPainter({
    required this.values,
    required this.lo,
    required this.hi,
    required this.line,
    required this.surface,
    required this.bestIndex,
    required this.hover,
    required this.labelWidth,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const padY = 8.0;
    final left = labelWidth, right = size.width - 6;
    final top = padY, bottom = size.height - padY;
    final span = hi - lo;

    Offset at(int i) {
      final x = values.length == 1
          ? (left + right) / 2
          : left + (right - left) * i / (values.length - 1);
      final y = span == 0
          ? (top + bottom) / 2
          : bottom - (values[i] - lo) / span * (bottom - top);
      return Offset(x, y);
    }

    // Recessive guides at max and min (labels are Text widgets on top).
    final guide = Paint()
      ..color = C.line
      ..strokeWidth = 1;
    for (final y in span == 0 ? [(top + bottom) / 2] : [top, bottom]) {
      canvas.drawLine(Offset(left, y), Offset(right, y), guide);
    }

    if (hover != null) {
      final x = at(hover!).dx;
      canvas.drawLine(
        Offset(x, top - 4),
        Offset(x, bottom + 4),
        Paint()
          ..color = C.inkFaint
          ..strokeWidth = 1,
      );
    }

    final path = Path()..moveTo(at(0).dx, at(0).dy);
    for (var i = 1; i < values.length; i++) {
      path.lineTo(at(i).dx, at(i).dy);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = line
        ..strokeWidth = 2
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );

    // Markers with a 2 px surface ring: latest, best, hovered.
    void marker(int i, {bool hollow = false}) {
      final p = at(i);
      canvas.drawCircle(p, 6, Paint()..color = surface);
      canvas.drawCircle(
        p,
        4,
        Paint()
          ..color = line
          ..style = hollow ? PaintingStyle.stroke : PaintingStyle.fill
          ..strokeWidth = 2,
      );
    }

    if (bestIndex != null &&
        bestIndex! >= 0 &&
        bestIndex != values.length - 1) {
      marker(bestIndex!, hollow: true);
    }
    marker(values.length - 1);
    if (hover != null) marker(hover!);
  }

  @override
  bool shouldRepaint(_TrendPainter old) =>
      old.values != values || old.hover != hover || old.line != line;
}

// ── History ──────────────────────────────────────────────────────────────────

class _EntryTile extends ConsumerWidget {
  final LogEntry entry;
  final Skill skill;
  final Color color;

  const _EntryTile({
    required this.entry,
    required this.skill,
    required this.color,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final routine = entry.routineId == null
        ? null
        : skill.routineById(entry.routineId!);
    final lesson = entry.lessonId == null
        ? null
        : skill.lessonById(entry.lessonId!);
    final title =
        routine?.title ??
        (lesson != null ? 'Drill · ${lesson.title}' : 'Session');
    final icon = routine != null
        ? Icons.event_repeat_rounded
        : lesson != null
        ? Icons.fitness_center_rounded
        : Icons.edit_note_rounded;

    Future<void> delete() async {
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Delete this entry?'),
          content: const Text('XP already earned is kept.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Delete', style: TextStyle(color: C.bad)),
            ),
          ],
        ),
      );
      if (ok == true) {
        await ref.read(appProvider.notifier).deleteLog(entry.id);
      }
    }

    return Panel(
      padding: const EdgeInsets.fromLTRB(14, 12, 4, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                  ),
                ),
                Text(
                  longDate(parseDay(entry.day)),
                  style: const TextStyle(color: C.inkSoft, fontSize: 13),
                ),
                if (entry.values.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final e in entry.values.entries)
                        if (skill.metricById(e.key) case final m?)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: C.bg,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              '${m.label}: ${m.format(e.value)}',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                              ),
                            ),
                          ),
                    ],
                  ),
                ],
                if (entry.note != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    entry.note!,
                    style: const TextStyle(color: C.ink, height: 1.35),
                  ),
                ],
              ],
            ),
          ),
          IconButton(
            tooltip: 'Delete entry',
            icon: const Icon(Icons.delete_outline_rounded, color: C.inkFaint),
            onPressed: delete,
          ),
        ],
      ),
    );
  }
}
