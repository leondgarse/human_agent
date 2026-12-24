import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/skill.dart';
import '../services/backup_files.dart';
import '../services/catalog.dart';
import '../services/notifications.dart';
import '../state/app_state.dart';
import '../state/backup.dart';
import '../state/progress.dart';
import 'ai_course_screen.dart';
import 'reminder_panel.dart';
import 'skill_editor.dart';
import 'theme.dart';
import 'widgets.dart';

class ProfileTab extends ConsumerWidget {
  const ProfileTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(appProvider).requireValue;
    final skills = ref.watch(installedSkillsProvider);
    final today = ref.watch(todayProvider);
    final lessons = data.completedLessons.values.fold(0, (a, b) => a + b.length);

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 40),
          children: [
            Text('Profile', style: Theme.of(context).textTheme.headlineMedium),
            const SizedBox(height: 16),
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 2.1,
              children: [
                _Stat(
                    icon: Icons.local_fire_department_rounded,
                    color: C.streak,
                    value: '${data.streak(today)}',
                    label: 'Day streak'),
                _Stat(
                    icon: Icons.bolt_rounded,
                    color: C.xp,
                    value: '${data.totalXp}',
                    label: 'Total XP'),
                _Stat(
                    icon: Icons.workspace_premium_rounded,
                    color: C.primary,
                    value: '${data.longestStreak}',
                    label: 'Best streak'),
                _Stat(
                    icon: Icons.school_rounded,
                    color: C.good,
                    value: '$lessons',
                    label: 'Lessons done'),
              ],
            ),
            const SizedBox(height: 24),
            const _Heading('Activity'),
            Panel(child: _Heatmap(data: data, today: today)),
            const SizedBox(height: 24),
            const _Heading('Daily goal'),
            Panel(
              padding: const EdgeInsets.all(12),
              child: Row(children: [
                for (final (xp, name) in const [
                  (10, 'Casual'),
                  (20, 'Regular'),
                  (30, 'Serious'),
                  (50, 'Intense'),
                ])
                  Expanded(
                    child: _GoalOption(
                      xp: xp,
                      name: name,
                      selected: data.dailyGoal == xp,
                      onTap: () =>
                          ref.read(appProvider.notifier).setDailyGoal(xp),
                    ),
                  ),
              ]),
            ),
            const SizedBox(height: 24),
            if (ref.watch(notificationsProvider).supported) ...[
              const _Heading('Reminder'),
              const ReminderPanel(),
              const SizedBox(height: 24),
            ],
            const _Heading('My skills'),
            for (final s in skills) ...[
              _MySkillRow(skill: s, done: data.lessonsPassed(s)),
              const SizedBox(height: 10),
            ],
            const SizedBox(height: 6),
            ChunkyButton(
              label: 'Create a skill',
              icon: Icons.edit_note_rounded,
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => const SkillEditorScreen())),
            ),
            const SizedBox(height: 10),
            ChunkyButton(
              label: 'Create with AI',
              icon: Icons.auto_awesome_rounded,
              outlined: true,
              onPressed: () => openAiCourse(context),
            ),
            const SizedBox(height: 10),
            const Text(
              'Write a skill in Markdown, then share it so others can learn it too.',
              textAlign: TextAlign.center,
              style: TextStyle(color: C.inkSoft),
            ),
            const SizedBox(height: 24),
            const _Heading('Backup'),
            const _BackupPanel(),
            const SizedBox(height: 24),
            Center(
              child: TextButton.icon(
                icon: const Icon(Icons.restart_alt_rounded, color: C.bad),
                label: const Text('Reset progress',
                    style: TextStyle(color: C.bad)),
                onPressed: () async {
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (c) => AlertDialog(
                      title: const Text('Reset all progress?'),
                      content: const Text(
                          'This clears XP, streaks, finished lessons and practice history. Your skills stay installed.'),
                      actions: [
                        TextButton(
                            onPressed: () => Navigator.pop(c, false),
                            child: const Text('Cancel')),
                        TextButton(
                            onPressed: () => Navigator.pop(c, true),
                            child: const Text('Reset',
                                style: TextStyle(color: C.bad))),
                      ],
                    ),
                  );
                  if (ok == true) {
                    await ref.read(appProvider.notifier).resetProgress();
                  }
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BackupPanel extends ConsumerStatefulWidget {
  const _BackupPanel();

  @override
  ConsumerState<_BackupPanel> createState() => _BackupPanelState();
}

class _BackupPanelState extends ConsumerState<_BackupPanel> {
  bool _busy = false;

  Future<void> _run(String failure, Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
    } on BackupException catch (e) {
      if (mounted) showToast(context, e.message);
    } catch (_) {
      if (mounted) showToast(context, failure);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _export() => _run('Could not save the file.', () async {
        final now = ref.read(clockProvider)();
        final data = ref.read(appProvider).requireValue;
        final saved = await ref
            .read(backupFilesProvider)
            .save(backupFileName(now), encodeBackup(data, now));
        if (saved && mounted) showToast(context, 'Progress exported');
      });

  Future<void> _import() => _run('Could not open the file.', () async {
        final text = await ref.read(backupFilesProvider).open();
        if (text == null) return;
        final backup = decodeBackup(text);
        if (!mounted) return;
        final current = ref.read(appProvider).requireValue;
        final at = backup.exportedAt;
        final ok = await showDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
            title: const Text('Replace your progress?'),
            content: SingleChildScrollView(
              child: Text(
                'Backup${at == null ? '' : ' from ${dayKey(at)}'}:\n'
                '${_summary(backup.data)}\n\n'
                'On this device now:\n${_summary(current)}\n\n'
                'Importing replaces everything on this device, including your '
                'skills. This can’t be undone, so export first if you want to '
                'keep it.',
              ),
            ),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(c, false),
                  child: const Text('Cancel')),
              TextButton(
                  onPressed: () => Navigator.pop(c, true),
                  child: const Text('Replace', style: TextStyle(color: C.bad))),
            ],
          ),
        );
        if (ok != true) return;
        await ref.read(appProvider.notifier).restore(backup.data);
        if (mounted) showToast(context, 'Progress imported');
      });

  static String _summary(AppData d) {
    final lessons = d.completedLessons.values.fold(0, (a, b) => a + b.length);
    return [
      plural(d.installed.length, 'skill'),
      plural(lessons, 'lesson done', 'lessons done'),
      '${d.totalXp} XP',
      plural(d.logs.length, 'log entry', 'log entries'),
    ].join(', ');
  }

  @override
  Widget build(BuildContext context) => Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Progress is only stored on this device. Export a file to back it '
              'up or move it to another device.',
              style: TextStyle(color: C.inkSoft, height: 1.4),
            ),
            const SizedBox(height: 14),
            ChunkyButton(
              label: 'Export progress',
              icon: Icons.upload_file_rounded,
              onPressed: _busy ? null : _export,
            ),
            const SizedBox(height: 10),
            ChunkyButton(
              label: 'Import progress',
              icon: Icons.file_open_rounded,
              outlined: true,
              onPressed: _busy ? null : _import,
            ),
          ],
        ),
      );
}

class _Heading extends StatelessWidget {
  final String text;
  const _Heading(this.text);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10, left: 4),
        child: Text(text,
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 19)),
      );
}

class _Stat extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String value;
  final String label;

  const _Stat(
      {required this.icon,
      required this.color,
      required this.value,
      required this.label});

  @override
  Widget build(BuildContext context) {
    return Panel(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(children: [
        Icon(icon, color: color, size: 30),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(value,
                  style: const TextStyle(
                      fontWeight: FontWeight.w800, fontSize: 20)),
              Text(label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: C.inkSoft, fontSize: 13)),
            ],
          ),
        ),
      ]),
    );
  }
}

/// Last 15 weeks of XP, one square per day, Monday at the top.
class _Heatmap extends StatelessWidget {
  final AppData data;
  final String today;

  const _Heatmap({required this.data, required this.today});

  static const _weeks = 15;

  @override
  Widget build(BuildContext context) {
    final t = parseDay(today);
    final thisMonday = DateTime(t.year, t.month, t.day - (t.weekday - 1));
    final start = DateTime(
        thisMonday.year, thisMonday.month, thisMonday.day - 7 * (_weeks - 1));
    final goal = data.dailyGoal;

    Color cell(int xp) {
      if (xp <= 0) return C.line;
      final f = (xp / goal).clamp(0.25, 1.0);
      return Color.lerp(tint(C.good, 0.7), C.good, f)!;
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      LayoutBuilder(builder: (context, box) {
        final size = ((box.maxWidth - (_weeks - 1) * 4) / _weeks).clamp(8.0, 18.0);
        return Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            for (var w = 0; w < _weeks; w++)
              Column(children: [
                for (var d = 0; d < 7; d++)
                  Builder(builder: (_) {
                    final day = DateTime(
                        start.year, start.month, start.day + w * 7 + d);
                    final key = dayKey(day);
                    final future = key.compareTo(today) > 0;
                    return Tooltip(
                      message: '$key · ${data.xpOn(key)} XP',
                      child: Container(
                        width: size,
                        height: size,
                        margin: const EdgeInsets.only(bottom: 4),
                        decoration: BoxDecoration(
                          color: future
                              ? Colors.transparent
                              : cell(data.xpOn(key)),
                          borderRadius: BorderRadius.circular(4),
                          border: key == today
                              ? Border.all(color: C.ink, width: 1.5)
                              : null,
                        ),
                      ),
                    );
                  }),
              ]),
          ],
        );
      }),
      const SizedBox(height: 6),
      Text('Darker green = closer to your daily goal',
          style: TextStyle(color: C.inkFaint, fontSize: 12)),
    ]);
  }
}

class _GoalOption extends StatelessWidget {
  final int xp;
  final String name;
  final bool selected;
  final VoidCallback onTap;

  const _GoalOption(
      {required this.xp,
      required this.name,
      required this.selected,
      required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          margin: const EdgeInsets.symmetric(horizontal: 3),
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: selected ? tint(C.primary, 0.88) : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
                color: selected ? C.primary : Colors.transparent, width: 2),
          ),
          child: Column(children: [
            Text('$xp',
                style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 20,
                    color: selected ? C.primary : C.ink)),
            Text(name,
                style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: selected ? C.primary : C.inkSoft)),
          ]),
        ),
      ),
    );
  }
}

enum _SkillAction { adapt, edit, share, copy, remove }

class _MySkillRow extends ConsumerWidget {
  final Skill skill;
  final int done;

  const _MySkillRow({required this.skill, required this.done});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final color = skillColor(skill.color);
    return Panel(
      padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
      child: Row(children: [
        SkillIcon(icon: skill.icon, color: color, size: 42),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(skill.name,
                style:
                    const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            Text('$done of ${skill.lessons.length} lessons · v${skill.version}',
                style: const TextStyle(color: C.inkSoft, fontSize: 13)),
          ]),
        ),
        PopupMenuButton<_SkillAction>(
          tooltip: 'Skill options',
          icon: const Icon(Icons.more_vert_rounded, color: C.inkSoft),
          onSelected: (a) => _act(context, ref, a),
          itemBuilder: (_) => const [
            PopupMenuItem(
                value: _SkillAction.adapt,
                child: ListTile(
                    leading: Icon(Icons.auto_awesome_rounded),
                    title: Text('Adapt with AI'))),
            PopupMenuItem(
                value: _SkillAction.edit,
                child: ListTile(
                    leading: Icon(Icons.edit_rounded),
                    title: Text('Edit'))),
            PopupMenuItem(
                value: _SkillAction.share,
                child: ListTile(
                    leading: Icon(Icons.ios_share_rounded),
                    title: Text('Share to community'))),
            PopupMenuItem(
                value: _SkillAction.copy,
                child: ListTile(
                    leading: Icon(Icons.copy_rounded),
                    title: Text('Copy Markdown'))),
            PopupMenuItem(
                value: _SkillAction.remove,
                child: ListTile(
                    leading: Icon(Icons.delete_outline_rounded, color: C.bad),
                    title: Text('Remove', style: TextStyle(color: C.bad)))),
          ],
        ),
      ]),
    );
  }

  Future<void> _act(BuildContext context, WidgetRef ref, _SkillAction a) async {
    switch (a) {
      case _SkillAction.adapt:
        openAiCourse(context, adapt: skill);
      case _SkillAction.edit:
        Navigator.of(context).push(MaterialPageRoute(
            builder: (_) => SkillEditorScreen(initial: skill.source)));
      case _SkillAction.share:
        await showShareDialog(context, skill);
      case _SkillAction.copy:
        await Clipboard.setData(ClipboardData(text: skill.source));
        if (context.mounted) showToast(context, 'Markdown copied');
      case _SkillAction.remove:
        final ok = await showDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
            title: Text('Remove ${skill.name}?'),
            content: const Text(
                'Your progress is kept, so adding it again picks up where you left off.'),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(c, false),
                  child: const Text('Cancel')),
              TextButton(
                  onPressed: () => Navigator.pop(c, true),
                  child:
                      const Text('Remove', style: TextStyle(color: C.bad))),
            ],
          ),
        );
        if (ok == true) {
          await ref.read(appProvider.notifier).removeSkill(skill.id);
        }
    }
  }
}

Future<void> showShareDialog(BuildContext context, Skill skill) {
  return showDialog(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('Share to the community'),
      content: const Text(
        'This opens GitHub with your skill file ready to submit. '
        'GitHub will make a copy of the skills repo for you and open a pull '
        'request. Once it is merged, everyone sees your skill in Explore.\n\n'
        'You need a free GitHub account.',
      ),
      actions: [
        TextButton(
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: skill.source));
            if (c.mounted) {
              Navigator.pop(c);
              showToast(context, 'Markdown copied');
            }
          },
          child: const Text('Just copy Markdown'),
        ),
        FilledButton(
          onPressed: () {
            Navigator.pop(c);
            launchUrl(shareToRegistryUri(skill),
                mode: LaunchMode.externalApplication);
          },
          child: const Text('Open GitHub'),
        ),
      ],
    ),
  );
}
