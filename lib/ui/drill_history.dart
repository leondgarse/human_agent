import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/skill.dart';
import '../state/app_state.dart';
import '../state/progress.dart';
import 'log_tab.dart';
import 'theme.dart';
import 'today_tab.dart';
import 'widgets.dart';

const _reps = Metric(id: 'reps', label: 'Reps', better: Better.higher);
const _time =
    Metric(id: 'time', label: 'Time', type: MetricType.duration, better: Better.higher);

String _ratingLabel(Rating r) => switch (r) {
      Rating.hard => 'Hard',
      Rating.ok => 'OK',
      Rating.easy => 'Easy',
    };

/// What was done, without the day or note: "30 reps · 18 m · OK".
String _done(DrillRecord d, Metric? metric) => [
      if (d.reps != null) plural(d.reps!, 'rep'),
      if (d.seconds != null) formatDuration(Duration(seconds: d.seconds!)),
      if (d.value != null && metric != null) metric.format(d.value!),
      if (d.rating != null) _ratingLabel(d.rating!),
    ].join(' · ');

/// One line for the drill screen: "7 Dec · 30 reps · OK · “left side tight”".
String drillSummary(DrillRecord d, Metric? metric) => [
      shortDate(parseDay(d.day)),
      if (_done(d, metric).isNotEmpty) _done(d, metric),
      if (d.note != null) '“${d.note}”',
    ].join(' · ');

/// The Log tab's list of practised drills, last done first.
class DrillList extends ConsumerStatefulWidget {
  final Skill skill;

  const DrillList({super.key, required this.skill});

  @override
  ConsumerState<DrillList> createState() => _DrillListState();
}

class _DrillListState extends ConsumerState<DrillList> {
  static const _short = 5;
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final skill = widget.skill;
    final counts = <String, int>{};
    final last = <String, DrillRecord>{};
    for (final d in ref.watch(appProvider).requireValue.drills.reversed) {
      if (d.skillId != skill.id) continue;
      counts[d.drill] = (counts[d.drill] ?? 0) + 1;
      last.putIfAbsent(d.drill, () => d);
    }
    if (last.isEmpty) return const SizedBox.shrink();
    final names = last.keys.toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 10),
        const Text(
          'DRILLS',
          style: TextStyle(
            color: C.inkSoft,
            fontWeight: FontWeight.w800,
            letterSpacing: 1.2,
            fontSize: 13,
          ),
        ),
        const SizedBox(height: 10),
        Panel(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            children: [
              for (final n in _all ? names : names.take(_short))
                ListTile(
                  title: Text(n,
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text(
                    '${counts[n] == 1 ? 'Once' : '${counts[n]} times'} · '
                    'last ${shortDate(parseDay(last[n]!.day))}',
                    style: const TextStyle(color: C.inkSoft),
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded,
                      color: C.inkSoft),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) =>
                          DrillHistoryScreen(skill: skill, drill: n))),
                ),
              if (!_all && names.length > _short)
                TextButton(
                  onPressed: () => setState(() => _all = true),
                  child: Text('Show all ${names.length}'),
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
      ],
    );
  }
}

/// Everything recorded for one drill: trends, then each time it was done.
class DrillHistoryScreen extends ConsumerWidget {
  final Skill skill;
  final String drill;

  const DrillHistoryScreen(
      {super.key, required this.skill, required this.drill});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final all =
        ref.watch(appProvider).requireValue.drillHistory(skill.id, drill);
    final color = skillColor(skill.color);
    final metricIds = {for (final d in all) ?d.metricId};
    final trends = <(Metric, List<(String, double)>)>[
      for (final id in metricIds)
        if (skill.metricById(id) case final m?)
          (
            m,
            [
              for (final d in all)
                if (d.metricId == id && d.value != null) (d.day, d.value!),
            ]
          ),
      (
        _reps,
        [
          for (final d in all)
            if (d.reps != null) (d.day, d.reps!.toDouble()),
        ]
      ),
      (
        _time,
        [
          for (final d in all)
            if (d.seconds != null) (d.day, d.seconds!.toDouble()),
        ]
      ),
    ];
    return Scaffold(
      appBar: AppBar(
        title: Text(drill, style: const TextStyle(fontWeight: FontWeight.w800)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          Text(
            all.isEmpty
                ? 'Nothing recorded.'
                : 'Done ${all.length == 1 ? 'once' : '${all.length} times'}'
                    ' since ${shortDate(parseDay(all.first.day))}',
            style: const TextStyle(color: C.inkSoft, fontSize: 15),
          ),
          const SizedBox(height: 14),
          // A chart needs a change to show.
          for (final (m, points) in trends)
            if (points.map((p) => p.$2).toSet().length > 1) ...[
              MetricCard(
                metric: m,
                points: points,
                best: m.better == null
                    ? null
                    : points
                        .map((p) => p.$2)
                        .reduce((a, b) => m.isBetter(b, a) ? b : a),
                color: color,
              ),
              const SizedBox(height: 12),
            ],
          for (final d in all.reversed) ...[
            _RecordTile(
                record: d,
                metric:
                    d.metricId == null ? null : skill.metricById(d.metricId!)),
            const SizedBox(height: 8),
          ],
        ],
      ),
    );
  }
}

class _RecordTile extends ConsumerWidget {
  final DrillRecord record;
  final Metric? metric;

  const _RecordTile({required this.record, required this.metric});

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Delete this record?'),
        content: const Text('XP already earned is kept.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Cancel')),
          TextButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Delete', style: TextStyle(color: C.bad))),
        ],
      ),
    );
    if (ok == true) {
      await ref.read(appProvider.notifier).deleteDrill(record.id);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final done = _done(record, metric);
    return Panel(
      padding: const EdgeInsets.fromLTRB(16, 10, 4, 10),
      child: Row(children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(longDate(parseDay(record.day)),
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              Text(done.isEmpty ? 'Done' : done,
                  style: const TextStyle(color: C.inkSoft)),
              if (record.note != null) ...[
                const SizedBox(height: 4),
                Text(record.note!),
              ],
            ],
          ),
        ),
        IconButton(
          tooltip: 'Delete record',
          icon: const Icon(Icons.delete_outline_rounded, color: C.inkFaint),
          onPressed: () => _delete(context, ref),
        ),
      ]),
    );
  }
}
