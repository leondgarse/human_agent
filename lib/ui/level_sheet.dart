import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/skill.dart';
import '../state/app_state.dart';
import 'theme.dart';
import 'widgets.dart';

void showLevelSheet(BuildContext context, Skill skill) => showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (_) => _LevelSheet(skill: skill),
    );

/// "What can you do already?": ticked units count as known.
class _LevelSheet extends ConsumerStatefulWidget {
  final Skill skill;

  const _LevelSheet({required this.skill});

  @override
  ConsumerState<_LevelSheet> createState() => _LevelSheetState();
}

class _LevelSheetState extends ConsumerState<_LevelSheet> {
  Skill get skill => widget.skill;

  /// Units passed when the sheet opened.
  late final Set<int> _before = _unitsWhere(ref
      .read(appProvider)
      .requireValue
      .isLessonPassed);

  /// Units finished for real, which can't be unticked.
  late final Set<int> _done =
      _unitsWhere(ref.read(appProvider).requireValue.isLessonDone);
  late final Set<int> _ticked = {..._before};

  Set<int> _unitsWhere(bool Function(String skillId, String lessonId) test) => {
        for (final (i, u) in skill.units.indexed)
          if (u.lessons.every((l) => test(skill.id, l.id))) i,
      };

  Iterable<String> _lessons(Set<int> units) =>
      [for (final i in units) ...skill.units[i].lessons.map((l) => l.id)];

  Future<void> _save() async {
    // Only units unticked here lose their marks: single lessons marked known
    // in a partly known unit stay marked.
    await ref.read(appProvider.notifier).setKnown(
          skill.id,
          add: _lessons(_ticked.difference(_before)),
          remove: _lessons(_before.difference(_ticked)),
        );
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * 0.85),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('What can you do already?',
                        style: Theme.of(context).textTheme.headlineSmall),
                    const SizedBox(height: 6),
                    const Text(
                      'Tick what you can do today. You start at the first part '
                      'you haven’t ticked, and can still open the others.',
                      style: TextStyle(color: C.inkSoft, height: 1.4),
                    ),
                  ],
                ),
              ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final (i, u) in skill.units.indexed)
                      CheckboxListTile(
                        contentPadding:
                            const EdgeInsets.symmetric(horizontal: 24),
                        controlAffinity: ListTileControlAffinity.leading,
                        activeColor: C.primary,
                        value: _ticked.contains(i),
                        onChanged: _done.contains(i)
                            ? null
                            : (v) => setState(() =>
                                v == true ? _ticked.add(i) : _ticked.remove(i)),
                        title: Text(u.check ?? u.title,
                            style:
                                const TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: Text(
                          'Unit ${i + 1}${u.check == null ? '' : ' · ${u.title}'}'
                          '${_done.contains(i) ? ' · done' : ''}',
                          style: const TextStyle(color: C.inkSoft),
                        ),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 12, 24, 20),
                child: ChunkyButton(
                  label: 'Save my level',
                  color: skillColor(skill.color),
                  onPressed: _save,
                ),
              ),
            ],
          ),
        ),
      );
}
