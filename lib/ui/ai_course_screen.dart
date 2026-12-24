import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/skill.dart';
import '../services/ai_course.dart';
import '../services/skill_parser.dart';
import '../state/app_state.dart';
import 'shell.dart';
import 'theme.dart';
import 'widgets.dart';

void openAiCourse(BuildContext context, {Skill? adapt}) =>
    Navigator.of(context).push(MaterialPageRoute(
        fullscreenDialog: true, builder: (_) => AiCourseScreen(adapt: adapt)));

/// Creates a course, or adapts [adapt], with whatever AI app the learner has:
/// copy a prompt out, paste the answer back.
class AiCourseScreen extends ConsumerStatefulWidget {
  final Skill? adapt;

  const AiCourseScreen({super.key, this.adapt});

  @override
  ConsumerState<AiCourseScreen> createState() => _AiCourseScreenState();
}

class _AiCourseScreenState extends ConsumerState<AiCourseScreen> {
  /// What's different (adapting) or the goal (creating).
  final _request = TextEditingController();
  final _level = TextEditingController();
  final _time = TextEditingController();
  final _setup = TextEditingController();
  final _reply = TextEditingController();
  bool _shareProgress = true;
  AiCourse? _course;
  String? _error;

  Skill? get _original => widget.adapt;

  @override
  void initState() {
    super.initState();
    _request.addListener(() => setState(() {}));
    _reply.addListener(_check);
  }

  @override
  void dispose() {
    for (final c in [_request, _level, _time, _setup, _reply]) {
      c.dispose();
    }
    super.dispose();
  }

  void _check() {
    AiCourse? course;
    String? error;
    if (_reply.text.trim().isNotEmpty) {
      try {
        course = readAiCourse(_reply.text,
            original: _original,
            taken: ref.read(appProvider).requireValue.installed.keys);
      } on SkillFormatException catch (e) {
        error = e.toString();
      }
    }
    setState(() {
      _course = course;
      _error = error;
    });
  }

  String? _progress(Skill s) {
    final data = ref.read(appProvider).requireValue;
    final lines = [
      for (final l in s.lessons)
        if (data.isLessonDone(s.id, l.id))
          '- Finished: ${l.title}'
        else if (data.isLessonKnown(s.id, l.id))
          '- Already knew: ${l.title}',
      for (final m in s.metrics)
        if (data.latest(s.id, m.id) case final v?)
          '- ${m.label}: latest ${m.format(v)}'
              '${data.best(s.id, m) == null ? '' : ', best ${m.format(data.best(s.id, m)!)}'}',
    ];
    return lines.isEmpty ? null : lines.join('\n');
  }

  Future<void> _copy(String text, String message) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) showToast(context, message);
  }

  Future<void> _copyPrompt() {
    final s = _original;
    return _copy(
      s != null
          ? adaptPrompt(s, _request.text,
              progress: _shareProgress ? _progress(s) : null)
          : createPrompt(
              goal: _request.text,
              level: _level.text,
              time: _time.text,
              setup: _setup.text),
      'Prompt copied. Paste it into your AI app.',
    );
  }

  Future<void> _paste() async {
    final text = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
    if (!mounted) return;
    if (text == null || text.trim().isEmpty) {
      showToast(context, 'Nothing to paste yet');
    } else {
      _reply.text = text;
    }
  }

  Future<void> _save() async {
    final course = _course!.skill;
    await ref
        .read(appProvider.notifier)
        .installAiCourse(course, original: _original);
    if (!mounted) return;
    showToast(context, 'Saved ${course.name}');
    ref.read(tabProvider.notifier).go(AppTab.learn);
    Navigator.of(context).popUntil((r) => r.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final s = _original;
    return Scaffold(
      appBar: AppBar(
        title: Text(s == null ? 'Create with AI' : 'Adapt with AI',
            style: const TextStyle(fontWeight: FontWeight.w800)),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            Text(
              s == null
                  ? 'Get a course written for you by the AI app you already '
                      'use, such as Gemini, ChatGPT or Claude.'
                  : 'Make your own version of ${s.name} with the AI app you '
                      'already use, such as Gemini, ChatGPT or Claude.',
              style: const TextStyle(color: C.inkSoft, height: 1.4),
            ),
            const SizedBox(height: 20),
            _Heading(1, s == null ? 'Describe it' : 'What’s different for you?'),
            if (s != null) ...[
              _field(_request,
                  'e.g. I use a handheld milk frother, not a machine with a steam wand',
                  lines: 3),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                activeColor: C.primary,
                value: _shareProgress,
                onChanged: (v) => setState(() => _shareProgress = v!),
                title: const Text('Include my finished lessons and log numbers'),
              ),
            ] else ...[
              _field(_request, 'What do you want to be able to do?', lines: 2),
              _field(_level, 'What can you do now? (optional)'),
              _field(_time, 'How much time do you have? (optional)'),
              _field(_setup, 'Equipment, place, limits (optional)'),
            ],
            const SizedBox(height: 8),
            ChunkyButton(
              label: 'Copy prompt',
              icon: Icons.copy_rounded,
              onPressed: _request.text.trim().isEmpty ? null : _copyPrompt,
            ),
            const SizedBox(height: 28),
            const _Heading(2, 'Ask your AI app'),
            const Text(
              'Paste the prompt there and send it. When the answer is complete, '
              'copy all of it.',
              style: TextStyle(height: 1.4),
            ),
            const SizedBox(height: 28),
            const _Heading(3, 'Paste the answer'),
            ChunkyButton(
              label: 'Paste answer',
              icon: Icons.content_paste_rounded,
              outlined: true,
              onPressed: _paste,
            ),
            const SizedBox(height: 12),
            _field(_reply, 'Or paste it here', lines: 4),
            if (_error != null) _problem(_error!),
            if (_course != null) _preview(_course!),
          ],
        ),
      ),
    );
  }

  Widget _field(TextEditingController c, String hint, {int lines = 1}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: TextField(
          controller: c,
          minLines: lines,
          maxLines: lines + 3,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(hintText: hint, hintMaxLines: 3),
        ),
      );

  Widget _problem(String error) => Panel(
        color: C.badBg,
        borderColor: C.bad,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('This answer can’t be used yet',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            const SizedBox(height: 4),
            Text(error),
            const SizedBox(height: 12),
            ChunkyButton(
              label: 'Copy fix request',
              icon: Icons.build_rounded,
              onPressed: () => _copy(fixPrompt(error),
                  'Copied. Send it in the same AI chat, then paste the new answer.'),
            ),
          ],
        ),
      );

  Widget _preview(AiCourse c) {
    final s = c.skill;
    final o = _original;
    final inPlace = o?.id == s.id;
    final redo = o == null || !inPlace
        ? 0
        : s.lessons.where((l) {
            final data = ref.read(appProvider).requireValue;
            return data.isLessonPassed(o.id, l.id) &&
                !unchangedLessons(o, s).contains(l.id);
          }).length;
    final notes = [
      if (o != null) ...[
        '${plural(c.unchanged, 'lesson')} unchanged, '
            '${s.lessons.length - c.unchanged} new or changed'
            '${c.removed > 0 ? ', ${c.removed} removed' : ''}.',
        if (inPlace)
          'This replaces your current version.'
              '${redo > 0 ? ' ${plural(redo, 'lesson')} you had finished changed, so you’ll see ${redo == 1 ? 'it' : 'them'} again.' : ''}'
        else
          'Saved as your own copy. ${o.name} stays as it is.',
      ],
      if (c.newVideos > 0)
        '${plural(c.newVideos, 'video link')} added by the AI. '
            'They may not work or may show something else.',
      'AI can be wrong. Check anything about safety before you follow it.',
    ];
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            SkillIcon(icon: s.icon, color: skillColor(s.color), size: 42),
            const SizedBox(width: 12),
            Expanded(
              child: Text(s.name,
                  style: const TextStyle(
                      fontWeight: FontWeight.w800, fontSize: 18)),
            ),
          ]),
          if (s.description.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(s.description),
          ],
          const SizedBox(height: 12),
          for (final u in s.units) ...[
            Text(u.title, style: const TextStyle(fontWeight: FontWeight.w700)),
            Text(u.lessons.map((l) => l.title).join(' · '),
                style: const TextStyle(color: C.inkSoft)),
            const SizedBox(height: 8),
          ],
          if (s.routines.isNotEmpty) ...[
            const Text('Routines',
                style: TextStyle(fontWeight: FontWeight.w700)),
            Text(s.routines.map((r) => r.title).join(' · '),
                style: const TextStyle(color: C.inkSoft)),
            const SizedBox(height: 8),
          ],
          const Divider(),
          for (final n in notes)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(n, style: const TextStyle(color: C.inkSoft)),
            ),
          const SizedBox(height: 16),
          ChunkyButton(
            label: inPlace ? 'Replace my version' : 'Save course',
            onPressed: _save,
          ),
        ],
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  final int number;
  final String text;

  const _Heading(this.number, this.text);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Text('$number. $text',
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 19)),
      );
}
