import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/skill.dart';
import '../services/catalog.dart';
import '../services/skill_parser.dart';
import '../state/app_state.dart';
import 'shell.dart';
import 'theme.dart';
import 'widgets.dart';

class ExploreTab extends ConsumerStatefulWidget {
  const ExploreTab({super.key});

  @override
  ConsumerState<ExploreTab> createState() => _ExploreTabState();
}

class _ExploreTabState extends ConsumerState<ExploreTab> {
  final _search = TextEditingController();
  String? _tag;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final catalog = ref.watch(catalogProvider);
    final installed = ref.watch(appProvider).requireValue.installed;
    final installedSkills = {
      for (final s in ref.watch(installedSkillsProvider)) s.id: s,
    };

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: () => ref.refresh(catalogProvider.future),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 32),
            children: [
              Row(children: [
                Expanded(
                  child: Text('Explore',
                      style: Theme.of(context).textTheme.headlineMedium),
                ),
                IconButton.filledTonal(
                  tooltip: 'Import a skill',
                  icon: const Icon(Icons.download_rounded),
                  onPressed: () => showModalBottomSheet(
                    context: context,
                    isScrollControlled: true,
                    builder: (_) => const ImportSheet(),
                  ),
                ),
              ]),
              const SizedBox(height: 4),
              const Text(
                'Skills shared by the community. Anyone can publish one.',
                style: TextStyle(color: C.inkSoft, fontSize: 15),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _search,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  hintText: 'Search skills',
                  prefixIcon: Icon(Icons.search_rounded),
                ),
              ),
              const SizedBox(height: 12),
              ...catalog.when(
                loading: () => [
                  const Padding(
                    padding: EdgeInsets.all(48),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                ],
                error: (e, _) => [Text('Could not load skills: $e')],
                data: (c) => _list(c, installed, installedSkills),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _list(Catalog c, Map<String, String> installed,
      Map<String, Skill> installedSkills) {
    final tags = {for (final e in c.entries) ...e.tags}.toList()..sort();
    final q = _search.text.trim().toLowerCase();
    final shown = c.entries.where((e) {
      if (_tag != null && !e.tags.contains(_tag)) return false;
      if (q.isEmpty) return true;
      return '${e.name} ${e.description} ${e.tags.join(' ')}'
          .toLowerCase()
          .contains(q);
    }).toList();

    return [
      SizedBox(
        height: 40,
        child: ListView(
          scrollDirection: Axis.horizontal,
          children: [
            for (final t in [null, ...tags])
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(t ?? 'All'),
                  selected: _tag == t,
                  showCheckmark: false,
                  onSelected: (_) => setState(() => _tag = t),
                ),
              ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      if (!c.online)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Panel(
            color: tint(C.xp, 0.85),
            borderColor: tint(C.xp, 0.5),
            padding: const EdgeInsets.all(12),
            child: const Row(children: [
              Icon(Icons.cloud_off_rounded, color: C.inkSoft),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                    'Offline: showing skills bundled with the app. Pull to refresh.'),
              ),
            ]),
          ),
        ),
      if (shown.isEmpty)
        const EmptyState(
          icon: Icons.search_off_rounded,
          title: 'No skills found',
          message: 'Try another search, or create your own in Profile.',
        ),
      for (final e in shown) ...[
        _CatalogCard(
          entry: e,
          status: !installed.containsKey(e.id)
              ? _Status.available
              : (installedSkills[e.id]?.version ?? 0) < e.version
                  ? _Status.update
                  : _Status.added,
        ),
        const SizedBox(height: 12),
      ],
    ];
  }
}

enum _Status { available, added, update }

class _CatalogCard extends ConsumerWidget {
  final CatalogEntry entry;
  final _Status status;

  const _CatalogCard({required this.entry, required this.status});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final color = skillColor(entry.color);
    return Panel(
      onTap: () => showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        builder: (_) => _SkillDetailSheet(entry: entry, status: status),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          SkillIcon(icon: entry.icon, color: color, size: 52),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(entry.name,
                  style: const TextStyle(
                      fontWeight: FontWeight.w800, fontSize: 18)),
              const SizedBox(height: 2),
              Text(
                [
                  if (entry.level != null) _cap(entry.level!),
                  plural(entry.lessons, 'lesson'),
                  if (entry.drills > 0) plural(entry.drills, 'drill'),
                  if (entry.videos > 0) plural(entry.videos, 'video'),
                  if (entry.routines > 0) plural(entry.routines, 'routine'),
                ].join(' · '),
                style: const TextStyle(
                    color: C.inkSoft, fontWeight: FontWeight.w600),
              ),
            ]),
          ),
          _StatusBadge(status: status, color: color),
        ]),
        const SizedBox(height: 10),
        Text(entry.description,
            style: const TextStyle(fontSize: 15, height: 1.4)),
        if (entry.author != null) ...[
          const SizedBox(height: 8),
          Text('by ${entry.author}',
              style: const TextStyle(color: C.inkFaint, fontSize: 13)),
        ],
      ]),
    );
  }
}

String _cap(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

class _StatusBadge extends StatelessWidget {
  final _Status status;
  final Color color;

  const _StatusBadge({required this.status, required this.color});

  @override
  Widget build(BuildContext context) {
    return switch (status) {
      _Status.added => const Icon(Icons.check_circle_rounded, color: C.good),
      _Status.update => Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
              color: tint(C.streak, 0.85),
              borderRadius: BorderRadius.circular(10)),
          child: Text('UPDATE',
              style: TextStyle(
                  color: shade(C.streak, 0.1),
                  fontWeight: FontWeight.w800,
                  fontSize: 12)),
        ),
      _Status.available => Icon(Icons.add_circle_rounded, color: color),
    };
  }
}

class _SkillDetailSheet extends ConsumerStatefulWidget {
  final CatalogEntry entry;
  final _Status status;

  const _SkillDetailSheet({required this.entry, required this.status});

  @override
  ConsumerState<_SkillDetailSheet> createState() => _SkillDetailSheetState();
}

class _SkillDetailSheetState extends ConsumerState<_SkillDetailSheet> {
  late final Future<(String, Skill)> _load = () async {
    final md = await ref.read(catalogServiceProvider).fetch(widget.entry);
    return (md, const SkillParser().parse(md));
  }();
  bool _busy = false;

  Future<void> _add(String md) async {
    setState(() => _busy = true);
    try {
      await ref.read(appProvider.notifier).installSkill(md);
      if (!mounted) return;
      Navigator.pop(context);
      ref.read(tabProvider.notifier).go(AppTab.learn);
    } catch (e) {
      if (mounted) showToast(context, 'Could not add skill: $e');
      setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final e = widget.entry;
    final color = skillColor(e.color);
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.85,
      maxChildSize: 0.95,
      builder: (context, scroll) => FutureBuilder<(String, Skill)>(
        future: _load,
        builder: (context, snap) {
          return Column(children: [
            Expanded(
              child: ListView(
                controller: scroll,
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
                children: [
                  Row(children: [
                    SkillIcon(icon: e.icon, color: color, size: 64),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Text(e.name,
                          style: Theme.of(context).textTheme.headlineSmall),
                    ),
                  ]),
                  const SizedBox(height: 14),
                  Text(e.description,
                      style: const TextStyle(fontSize: 16, height: 1.45)),
                  const SizedBox(height: 18),
                  if (snap.hasError)
                    Text('Could not load this skill: ${snap.error}',
                        style: const TextStyle(color: C.bad))
                  else if (!snap.hasData)
                    const Center(
                        child: Padding(
                            padding: EdgeInsets.all(24),
                            child: CircularProgressIndicator()))
                  else ...[
                    if (snap.data!.$2.intro.isNotEmpty) ...[
                      LessonMarkdown(snap.data!.$2.intro, fontSize: 15),
                      const SizedBox(height: 18),
                    ],
                    for (var u = 0; u < snap.data!.$2.units.length; u++)
                      _UnitOutline(
                          index: u,
                          unit: snap.data!.$2.units[u],
                          color: color),
                  ],
                ],
              ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
                child: ChunkyButton(
                  label: switch (widget.status) {
                    _Status.available => 'Start learning',
                    _Status.update => 'Update to v${e.version}',
                    _Status.added => 'Open',
                  },
                  color: color,
                  onPressed: !snap.hasData || _busy
                      ? null
                      : widget.status == _Status.added
                          ? () {
                              ref
                                  .read(appProvider.notifier)
                                  .selectSkill(e.id);
                              Navigator.pop(context);
                              ref.read(tabProvider.notifier).go(AppTab.learn);
                            }
                          : () => _add(snap.data!.$1),
                ),
              ),
            ),
          ]);
        },
      ),
    );
  }
}

class _UnitOutline extends StatelessWidget {
  final int index;
  final SkillUnit unit;
  final Color color;

  const _UnitOutline(
      {required this.index, required this.unit, required this.color});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('UNIT ${index + 1} · ${unit.title}'.toUpperCase(),
            style: TextStyle(
                color: color,
                fontWeight: FontWeight.w800,
                fontSize: 13,
                letterSpacing: 0.8)),
        const SizedBox(height: 6),
        for (final l in unit.lessons)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(children: [
              Icon(Icons.circle, size: 8, color: tint(color, 0.4)),
              const SizedBox(width: 10),
              Expanded(
                  child: Text(l.title, style: const TextStyle(fontSize: 15))),
              Text(plural(l.steps.length, 'step'),
                  style: const TextStyle(color: C.inkFaint, fontSize: 13)),
            ]),
          ),
      ]),
    );
  }
}

/// Import a skill from a link or pasted Markdown.
class ImportSheet extends ConsumerStatefulWidget {
  const ImportSheet({super.key});

  @override
  ConsumerState<ImportSheet> createState() => _ImportSheetState();
}

class _ImportSheetState extends ConsumerState<ImportSheet> {
  final _input = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  Future<void> _import() async {
    final text = _input.text.trim();
    if (text.isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final uri = Uri.tryParse(text);
      final md = (uri != null && uri.hasScheme && uri.host.isNotEmpty)
          ? await ref.read(catalogServiceProvider).fetchUrl(uri)
          : text;
      final skill = await ref.read(appProvider.notifier).installSkill(md);
      if (!mounted) return;
      Navigator.pop(context);
      ref.read(tabProvider.notifier).go(AppTab.learn);
      showToast(context, 'Added ${skill.name}');
    } on SkillFormatException catch (e) {
      setState(() => _error = 'Not a valid skill. $e');
    } catch (e) {
      setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Import a skill',
                  style: Theme.of(context).textTheme.headlineSmall),
              const SizedBox(height: 6),
              const Text(
                'Paste a link to a skill .md file (GitHub links work), or paste the Markdown itself.',
                style: TextStyle(color: C.inkSoft, height: 1.4),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _input,
                minLines: 1,
                maxLines: 8,
                autofocus: true,
                decoration: InputDecoration(
                  hintText: 'https://github.com/…/skill.md',
                  errorText: _error,
                  errorMaxLines: 4,
                ),
              ),
              const SizedBox(height: 16),
              ChunkyButton(
                label: _busy ? 'Importing…' : 'Import',
                onPressed: _busy ? null : _import,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
